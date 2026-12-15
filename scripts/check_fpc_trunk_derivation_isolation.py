# SPDX-License-Identifier: LicenseRef-Volnist
"""Prove FPC derivation stability across isolated UI-source mutations.

Fast CI runs --check-source-contract (static boundary only). The manual mode
uses two-snapshot Guix evaluations and builds; it is not channel-authentication,
compiler-smoke, cache-publication, or cold-store evidence.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import shlex
import subprocess
import sys
import tempfile
from pathlib import Path
from typing import Any, Sequence

NIX_BASE32 = "0123456789abcdfghijklmnpqrsvwxyz"
AUTHENTICATION_SCOPE = (
    "pinned official GNU Guix channel",
    "local WSM channel",
)
AUTHENTICATION_FLAG_NOTE = (
    "The --disable-authentication flag is passed to every guix time-machine "
    "invocation and therefore disables channel authentication for every "
    "channel in the temporary channel list, including both the pinned "
    "official GNU Guix channel and the local WSM channel."
)
AUTHENTICATION_SCOPE_NOTE = (
    AUTHENTICATION_FLAG_NOTE
    + " No introduction or signature was verified for either channel; "
    + "this is not Phase B trust evidence."
)

GUIX_COMMIT_RE = re.compile(
    r"\(name\s+'guix\).*?\(commit\s+\"([0-9a-f]{40})\"\)", re.DOTALL
)
FPC_SOURCE_COMMIT_RE = re.compile(
    r'\(define\s+%fpc-trunk-commit\s+"([0-9a-f]{40})"\)'
)
FPC_SOURCE_HASH_RE = re.compile(
    rf'\(base32\s+"([{NIX_BASE32}]{{52}})"\)'
  )
STORE_PATH_RE = re.compile(
    rf"/gnu/store/[{NIX_BASE32}]{{32}}-[^\s\"'()]+"
  )
FPC_EXPR = "(@ (wsm packages fpc-trunk) fpc-trunk)"
UI_PACKAGE_EXPRESSIONS = {
    "vyshnia-m0": "(@ (wsm packages vyshnia) vyshnia-m0)",
    "vyshnia-fp": "(@ (wsm packages vyshnia) vyshnia-fp)",
}
VARIANTS = {
    "baseline": None,
    "unrelated_ui_src": "ui/src/__wsm_fpc_isolation_probe.txt",
    "selected_cp437": "ui/src/vy_cp437.inc",
    "ui_fp": "ui/fp/__wsm_fpc_isolation_probe.txt",
}


def extract_guix_commit(lock_text: str) -> str:
    matches = GUIX_COMMIT_RE.findall(lock_text)
    if len(matches) != 1:
        raise ValueError(
            f"expected exactly one locked Guix commit, found {len(matches)}"
        )
    return matches[0]


def is_valid_nix_base32(value: str, length: int) -> bool:
    return len(value) == length and all(character in NIX_BASE32 for character in value)


def local_file_forms(source: str, directory: str) -> list[str]:
    """Extract every balanced local-file form for one UI directory."""
    marker = f'(local-file "../../ui/{directory}"'
    forms: list[str] = []
    search_from = 0
    while True:
        start = source.find(marker, search_from)
        if start < 0:
            break

        depth = 0
        in_string = False
        escaped = False
        end = -1
        for index in range(start, len(source)):
            char = source[index]
            if in_string:
                if escaped:
                    escaped = False
                elif char == "\\":
                    escaped = True
                elif char == '"':
                    in_string = False
                continue
            if char == '"':
                in_string = True
            elif char == "(":
                depth += 1
            elif char == ")":
                depth -= 1
                if depth == 0:
                    end = index
                    break
        if end < 0:
            break
        forms.append(source[start:end + 1])
        search_from = end + 1
    return forms


def local_file_form(source: str, directory: str) -> str:
    """Return the selective source form when present, otherwise the first form."""
    forms = local_file_forms(source, directory)
    if directory == "src":
        selected = next((form for form in forms if "#:select?" in form), None)
        if selected is not None:
            return selected
    return forms[0] if forms else ""


def has_recursive_ui_source_roots(vyshnia_source: str) -> bool:
    """Every declared ui/src and ui/fp local-file input must be recursive."""
    forms = local_file_forms(vyshnia_source, "src") + local_file_forms(
        vyshnia_source, "fp"
    )
    return bool(forms) and all("#:recursive? #t" in form for form in forms)


def has_cp437_filter(vyshnia_source: str) -> bool:
    """The recursive ui/src input must select only the shared CP437 include."""
    form = local_file_form(vyshnia_source, "src")
    return (
        "#:recursive? #t" in form
        and "#:select?" in form
        and "vy_cp437.inc" in form
        and (
            "(basename file)" in form
            or "string-suffix?" in form
        )
    )


def expected_ui_fp_changes_for_unrelated_source(vyshnia_source: str) -> bool:
    """Full ui/src import changes fp; a CP437-only filter deliberately ignores it."""
    return not has_cp437_filter(vyshnia_source)


def has_repo_rooted_m0_smoke_source(source: str) -> bool:
    """The smoke module lives under tests/guix, so ui/src must be repo-root-relative."""
    return (
        '(local-file "../../ui/src"' in source
        and '(local-file "ui/src"' not in source
    )


def check_source_contract(repo: Path) -> dict[str, Any]:
    """Cheap CI guard for the package/source boundary; does not run Guix."""
    lock_path = repo / "channels.lock.scm"
    recipe_path = repo / "wsm/packages/fpc-trunk.scm"
    ui_recipe_path = repo / "wsm/packages/vyshnia.scm"
    smoke_module_path = repo / "tests/guix/fpc-trunk-smoke.scm"
    for path in (lock_path, recipe_path, ui_recipe_path, smoke_module_path, repo / "ui/src/vy_cp437.inc"):
        if not path.exists():
            raise ValueError(f"required channel input is missing: {path}")

    lock = lock_path.read_text(encoding="utf-8")
    recipe = recipe_path.read_text(encoding="utf-8")
    ui_recipe = ui_recipe_path.read_text(encoding="utf-8")
    smoke_recipe = smoke_module_path.read_text(encoding="utf-8")
    if not has_repo_rooted_m0_smoke_source(smoke_recipe):
        raise ValueError("M0 smoke must import ui/src using the repo-rooted ../../ui/src path")
    guix_commit = extract_guix_commit(lock)
    source_commits = FPC_SOURCE_COMMIT_RE.findall(recipe)
    source_hashes = FPC_SOURCE_HASH_RE.findall(recipe)
    if len(source_commits) != 1 or len(source_hashes) != 1:
        raise ValueError("fpc-trunk must have one fixed upstream source commit and hash")

    forbidden = ("local-file", "ui/src", "ui/fp")
    present = [marker for marker in forbidden if marker in recipe]
    if present:
        raise ValueError(
            f"fpc-trunk recipe must not depend on UI/local sources: {present}"
        )

    required_ui_markers = (
        '(local-file "../../ui/src"',
        '(local-file "../../ui/fp"',
    )
    missing = [marker for marker in required_ui_markers if marker not in ui_recipe]
    if missing:
        raise ValueError(f"UI packages no longer declare both source roots: {missing}")
    if not has_recursive_ui_source_roots(ui_recipe):
        raise ValueError("both ui/src and ui/fp local-file imports must use #:recursive? #t")

    selective = has_cp437_filter(ui_recipe)
    if not selective:
        raise ValueError(
            "vyshnia-fp must recursively select vy_cp437.inc from ui/src"
        )
    return {
        "schema": "wsm.fpc-trunk-derivation-isolation-source-contract/v1",
        "status": "PASS",
        "test_type": "SOURCE_CONTRACT_ONLY",
        "publication_allowed": False,
        "guix_lock_commit": guix_commit,
        "fpc_source_commit": source_commits[0],
        "fpc_source_hash_nix_base32": source_hashes[0],
        "vyshnia_fp_selective_ui_src": selective,
        "assertions": {
            "fpc_trunk_has_fixed_upstream_source": True,
            "fpc_trunk_has_no_ui_or_local_file_dependency": True,
            "ui_packages_declare_ui_src_and_ui_fp_separately": True,
            "both_ui_source_roots_are_recursive": True,
            "vyshnia_fp_selects_only_recursive_cp437_include": True,
            "m0_smoke_uses_repo_rooted_ui_src_path": True,
        },
        "limitations": [
            "This static source check does not compare Guix derivations.",
            "The manual multi-variant Guix experiment is still required.",
        ],
    }


def _skip_scheme_trivia(source: str, index: int) -> int:
    """Skip whitespace and Scheme line/block comments from index."""
    while index < len(source):
        if source[index].isspace():
            index += 1
            continue
        if source[index] == ";":
            newline = source.find("\n", index)
            index = len(source) if newline < 0 else newline + 1
            continue
        if source.startswith("#|", index):
            depth = 1
            index += 2
            while index < len(source) and depth:
                if source.startswith("#|", index):
                    depth += 1
                    index += 2
                elif source.startswith("|#", index):
                    depth -= 1
                    index += 2
                else:
                    index += 1
            if depth:
                raise ValueError("unterminated Scheme block comment in channels.lock.scm")
            continue
        break
    return index


def _top_level_list_bounds(source: str) -> tuple[int, int]:
    """Return the only top-level (list ...) expression, excluding Scheme trivia."""
    start = _skip_scheme_trivia(source, 0)
    if not source.startswith("(list", start):
        raise ValueError("channels.lock.scm must contain one top-level list")
    after_name = start + len("(list")
    if after_name < len(source) and not (
        source[after_name].isspace() or source[after_name] == ")"
    ):
        raise ValueError("channels.lock.scm top-level expression must be list")

    depth = 0
    in_string = False
    escaped = False
    line_comment = False
    block_depth = 0
    closing_index = -1
    index = start
    while index < len(source):
        if line_comment:
            if source[index] == "\n":
                line_comment = False
            index += 1
            continue
        if block_depth:
            if source.startswith("#|", index):
                block_depth += 1
                index += 2
            elif source.startswith("|#", index):
                block_depth -= 1
                index += 2
            else:
                index += 1
            continue
        if in_string:
            if escaped:
                escaped = False
            elif source[index] == "\\":
                escaped = True
            elif source[index] == '"':
                in_string = False
            index += 1
            continue
        if source.startswith("#|", index):
            block_depth = 1
            index += 2
        elif source[index] == ";":
            line_comment = True
            index += 1
        elif source[index] == '"':
            in_string = True
            index += 1
        elif source[index] == "(":
            depth += 1
            index += 1
        elif source[index] == ")":
            depth -= 1
            if depth < 0:
                raise ValueError("channels.lock.scm has an unmatched closing parenthesis")
            if depth == 0:
                closing_index = index
                break
            index += 1
        else:
            index += 1

    if closing_index < 0 or depth != 0 or in_string or block_depth:
        raise ValueError("channels.lock.scm top-level list is not balanced")
    if _skip_scheme_trivia(source, closing_index + 1) != len(source):
        raise ValueError("channels.lock.scm must contain one top-level list")
    return start, closing_index


def append_wsm_channel(lock_text: str, url: str, commit: str) -> str:
    if not re.fullmatch(r"[0-9a-f]{40}", commit):
        raise ValueError("WSM channel commit must be a full 40-character SHA")
    if not url.startswith("file://"):
        raise ValueError("the experiment requires a disposable local file:// channel")
    _, closing_index = _top_level_list_bounds(lock_text)
    return (
        lock_text[:closing_index]
        + f"\n (channel (name 'wsm) (url {json.dumps(url)}) "
        + f"(commit {json.dumps(commit)}))"
        + lock_text[closing_index:]
    )


def extract_single_store_path(output: str, suffix: str) -> str:
    matches = list(dict.fromkeys(
        path for path in STORE_PATH_RE.findall(output) if path.endswith(suffix)
    ))
    if len(matches) != 1:
        raise ValueError(
            f"expected exactly one store path ending in {suffix!r}, "
            f"found {len(matches)}: {matches!r}"
        )
    return matches[0]


def git_value(runner: "CommandRunner", repo: Path, *args: str) -> str:
    return runner.run(["git", *args], repo).stdout.strip()


class CommandRunner:
    def __init__(self) -> None:
        self.records: list[dict[str, Any]] = []

    def run(self, argv: Sequence[str], cwd: Path) -> subprocess.CompletedProcess[str]:
        command = [str(part) for part in argv]
        proc = subprocess.run(
            command,
            cwd=cwd,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
        self.records.append({
            "argv": command,
            "display": shlex.join(command),
            "cwd": str(cwd),
            "exit_code": proc.returncode,
            "stdout_sha256": hashlib.sha256(proc.stdout.encode()).hexdigest(),
            "stderr_sha256": hashlib.sha256(proc.stderr.encode()).hexdigest(),
            # Keep complete streams so either digest can be recomputed from this report.
            "stdout": proc.stdout,
            "stderr": proc.stderr,
        })
        if proc.returncode != 0:
            raise RuntimeError(
                f"command failed with exit {proc.returncode}: "
                f"{shlex.join(command)}\n{proc.stderr[-4000:]}"
            )
        return proc


def clone_snapshot(
    runner: CommandRunner, repo: Path, destination: Path, base_sha: str
) -> None:
    runner.run(
        ["git", "clone", "--quiet", "--no-hardlinks", "--no-checkout",
         str(repo), str(destination)],
        repo,
    )
    runner.run(
        ["git", "-C", str(destination), "checkout", "--quiet", "--detach", base_sha],
        repo,
    )


def mutate_snapshot(
    runner: CommandRunner,
    repo: Path,
    snapshot: Path,
    base_sha: str,
    variant: str,
    relative_path: str,
) -> str:
    """Create one committed mutation, constrained to exactly one intended file."""
    runner.run(
        ["git", "-C", str(snapshot), "switch", "--quiet", "--create",
         f"probe/{variant}"],
        repo,
    )
    target = snapshot / relative_path
    if variant == "selected_cp437":
        if not target.is_file():
            raise RuntimeError(f"selected CP437 input is missing: {relative_path}")
        with target.open("a", encoding="utf-8") as stream:
            stream.write("\n{ WSM derivation-isolation probe; temporary snapshot only }\n")
    else:
        if target.exists():
            raise RuntimeError(f"probe path already exists in source: {relative_path}")
        target.write_text(
            "Generated by the FPC derivation-isolation acceptance test.\n"
            f"Base source commit: {base_sha}\n"
            f"Variant: {variant}\n",
            encoding="utf-8",
        )
    runner.run(["git", "-C", str(snapshot), "add", "--", relative_path], repo)
    runner.run(
        ["git", "-C", str(snapshot),
         "-c", "user.name=WSM derivation-isolation test",
         "-c", "user.email=derivation-isolation@invalid",
         "commit", "--quiet", "-m", f"test: isolate {variant} source dependency"],
        repo,
    )
    snapshot_sha = git_value(runner, snapshot, "rev-parse", "HEAD")
    changed = git_value(
        runner, snapshot, "diff-tree", "--no-commit-id", "--name-only",
        "-r", base_sha, snapshot_sha,
    ).splitlines()
    if changed != [relative_path]:
        raise RuntimeError(
            f"{variant} snapshot changed unexpected paths: {changed!r}"
        )
    return snapshot_sha


def write_channels_file(
    lock_text: str, snapshot: Path, commit: str, destination: Path
) -> str:
    text = append_wsm_channel(lock_text, snapshot.as_uri(), commit)
    destination.write_text(text, encoding="utf-8")
    return hashlib.sha256(text.encode()).hexdigest()


def evaluate_derivation(
    runner: CommandRunner,
    guix: str,
    channels_file: Path,
    expression: str,
    cwd: Path,
) -> str:
    proc = runner.run(
        [guix, "time-machine", "-C", str(channels_file),
         "--disable-authentication", "--", "build", "--derivations",
         "-e", expression],
        cwd,
    )
    return extract_single_store_path(proc.stdout, ".drv")


def build_output(
    runner: CommandRunner,
    guix: str,
    channels_file: Path,
    expression: str,
    cwd: Path,
) -> str:
    proc = runner.run(
        [guix, "time-machine", "-C", str(channels_file),
         "--disable-authentication", "--", "build",
         "-e", expression],
        cwd,
    )
    return extract_single_store_path(proc.stdout, "")


def run_experiment(repo: Path, guix: str, runner: CommandRunner) -> dict[str, Any]:
    top = runner.run(["git", "rev-parse", "--show-toplevel"], repo).stdout.strip()
    repo = Path(top).resolve()
    base_sha = git_value(runner, repo, "rev-parse", "HEAD")
    dirty = git_value(runner, repo, "status", "--porcelain")
    if dirty:
        raise RuntimeError(
            "worktree must be clean; refusing evidence from an uncommitted "
            "or mixed snapshot:\n" + dirty
        )

    lock_path = repo / "channels.lock.scm"
    fpc_recipe = repo / "wsm/packages/fpc-trunk.scm"
    ui_recipe = repo / "wsm/packages/vyshnia.scm"
    for path in (lock_path, fpc_recipe, ui_recipe, repo / "ui/src/vy_cp437.inc",
                 repo / "ui/fp"):
        if not path.exists():
            raise RuntimeError(f"required channel input is missing: {path}")

    lock_text = lock_path.read_text(encoding="utf-8")
    guix_commit = extract_guix_commit(lock_text)
    fpc_text = fpc_recipe.read_text(encoding="utf-8")
    ui_text = ui_recipe.read_text(encoding="utf-8")
    source_commits = FPC_SOURCE_COMMIT_RE.findall(fpc_text)
    source_hashes = FPC_SOURCE_HASH_RE.findall(fpc_text)
    if len(source_commits) != 1 or len(source_hashes) != 1:
        raise RuntimeError("could not identify one pinned FPC source commit and hash")

    report: dict[str, Any] = {
        "schema": "wsm.fpc-trunk-derivation-isolation/v2",
        "status": "RUNNING",
        "authentication": {
            "status": "DISABLED_FOR_LOCAL_EXPERIMENT_ONLY",
            "verified": False,
            "scope": list(AUTHENTICATION_SCOPE),
            "mechanism": "--disable-authentication on every guix time-machine invocation",
            "scope_note": AUTHENTICATION_SCOPE_NOTE,
        },
        "publication_allowed": False,
        "inputs": {
            "wsm_base_commit": base_sha,
            "guix_lock_commit": guix_commit,
            "channels_lock_blob": git_value(
                runner, repo, "rev-parse", f"{base_sha}:channels.lock.scm"
            ),
            "fpc_source_commit": source_commits[0],
            "fpc_source_hash_nix_base32": source_hashes[0],
            "vyshnia_fp_selective_ui_src": has_cp437_filter(ui_text),
        },
        "commands": runner.records,
    }

    with tempfile.TemporaryDirectory(prefix="wsm-fpc-trunk-isolation-") as work:
        temp = Path(work)
        snapshots: dict[str, Path] = {}
        channels_files: dict[str, Path] = {}
        snapshot_shas: dict[str, str] = {"baseline": base_sha}
        channel_hashes: dict[str, str] = {}
        for variant, relative_path in VARIANTS.items():
            snapshot = temp / f"snapshot-{variant}"
            clone_snapshot(runner, repo, snapshot, base_sha)
            snapshots[variant] = snapshot
            sha = base_sha
            if relative_path is not None:
                sha = mutate_snapshot(
                    runner, repo, snapshot, base_sha, variant, relative_path
                )
            snapshot_shas[variant] = sha
            channel_file = temp / f"channels-{variant}.scm"
            channel_hashes[variant] = write_channels_file(
                lock_text, snapshot, sha, channel_file
            )
            channels_files[variant] = channel_file

        lock_blobs = {
            variant: git_value(
                runner, snapshots[variant], "rev-parse",
                f"{snapshot_shas[variant]}:channels.lock.scm",
            )
            for variant in VARIANTS
        }
        if len(set(lock_blobs.values())) != 1:
            raise RuntimeError("Guix lock blob changed across source snapshots")

        derivations: dict[str, dict[str, str]] = {}
        outputs: dict[str, str] = {}
        for variant in VARIANTS:
            channel_file = channels_files[variant]
            derivations[variant] = {
                "fpc-trunk": evaluate_derivation(
                    runner, guix, channel_file, FPC_EXPR, repo
                )
            }
            for package_name, expression in UI_PACKAGE_EXPRESSIONS.items():
                derivations[variant][package_name] = evaluate_derivation(
                    runner, guix, channel_file, expression, repo
                )
            outputs[variant] = build_output(
                runner, guix, channel_file, FPC_EXPR, repo
            )

        fpc_drvs = {values["fpc-trunk"] for values in derivations.values()}
        if len(fpc_drvs) != 1:
            raise RuntimeError("FAIL: UI-only source mutations altered fpc-trunk .drv")
        if len(set(outputs.values())) != 1:
            raise RuntimeError("FAIL: UI-only source mutations altered fpc-trunk output")

        base = derivations["baseline"]
        unrelated = derivations["unrelated_ui_src"]
        cp437 = derivations["selected_cp437"]
        ui_fp = derivations["ui_fp"]
        selective = has_cp437_filter(ui_text)

        if unrelated["vyshnia-m0"] == base["vyshnia-m0"]:
            raise RuntimeError("FAIL: vyshnia-m0 did not react to an ui/src mutation")
        if unrelated["vyshnia-fp"] == base["vyshnia-fp"] and not selective:
            raise RuntimeError(
                "FAIL: full ui/src import was expected to alter vyshnia-fp derivation"
            )
        if unrelated["vyshnia-fp"] != base["vyshnia-fp"] and selective:
            raise RuntimeError(
                "FAIL: vyshnia-fp selective CP437 filter included unrelated ui/src file"
            )
        if cp437["vyshnia-m0"] == base["vyshnia-m0"]:
            raise RuntimeError("FAIL: vyshnia-m0 did not react to vy_cp437.inc")
        if cp437["vyshnia-fp"] == base["vyshnia-fp"]:
            raise RuntimeError("FAIL: vyshnia-fp did not react to selected CP437 input")
        if ui_fp["vyshnia-m0"] != base["vyshnia-m0"]:
            raise RuntimeError("FAIL: ui/fp mutation unexpectedly altered vyshnia-m0")
        if ui_fp["vyshnia-fp"] == base["vyshnia-fp"]:
            raise RuntimeError("FAIL: vyshnia-fp did not react to its ui/fp source")

        report.update({
            "status": "PASS",
            "source_snapshots": {
                variant: {
                    "commit": snapshot_shas[variant],
                    "changed_path": VARIANTS[variant],
                    "channels_lock_blob": lock_blobs[variant],
                    "generated_channels_sha256": channel_hashes[variant],
                }
                for variant in VARIANTS
            },
            "derivations": derivations,
            "fpc_trunk_output_store_paths": outputs,
            "assertions": {
                "fpc_trunk_drv_identical_across_all_variants": True,
                "fpc_trunk_output_identical_across_all_variants": True,
                "vyshnia_m0_depends_on_ui_src": True,
                "vyshnia_m0_ignores_ui_fp": True,
                "vyshnia_fp_depends_on_selected_cp437": True,
                "vyshnia_fp_depends_on_ui_fp": True,
                "vyshnia_fp_ignores_unrelated_ui_src_when_cp437_filter_present": selective,
                "vyshnia_fp_tracks_full_ui_src_when_filter_absent": not selective,
                "guix_lock_blob_identical": True,
            },
            "limitations": [
                AUTHENTICATION_SCOPE_NOTE,
                "All variants use one shared Guix store; this is not a cold-store or substitute-retrieval test.",
                "This proves derivation isolation only, not FPC compiler correctness, installer smoke, or image acceptance.",
            ],
        })
    return report


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group(required=True)
    modes.add_argument(
        "--manual", action="store_true",
        help="explicitly run the Guix multi-variant acceptance experiment",
    )
    modes.add_argument(
        "--check-source-contract", action="store_true",
        help="run the lightweight source boundary check (no Guix required)",
    )
    parser.add_argument("--guix", default="guix", help="Guix executable")
    parser.add_argument("--repo", type=Path, default=Path.cwd())
    parser.add_argument("--report", type=Path)
    args = parser.parse_args(argv)

    if args.check_source_contract:
        try:
            report = check_source_contract(args.repo.resolve())
        except Exception as exc:
            print(f"FPC source contract FAILED: {exc}", file=sys.stderr)
            return 1
        print(json.dumps(report, ensure_ascii=False, indent=2))
        return 0

    runner = CommandRunner()
    report: dict[str, Any] = {
        "schema": "wsm.fpc-trunk-derivation-isolation/v2",
        "status": "FAILED",
        "publication_allowed": False,
        "commands": runner.records,
    }
    try:
        report = run_experiment(args.repo.resolve(), args.guix, runner)
    except Exception as exc:
        report["status"] = "FAILED"
        report["error"] = str(exc)
        report["commands"] = runner.records
        print(f"FPC derivation isolation FAILED: {exc}", file=sys.stderr)

    rendered = json.dumps(report, ensure_ascii=False, indent=2) + "\n"
    if args.report:
        args.report.parent.mkdir(parents=True, exist_ok=True)
        args.report.write_text(rendered, encoding="utf-8")
        print(f"FPC derivation isolation: {report.get('status')}; report saved to {args.report}")
    else:
        print(rendered, end="")
    return 0 if report.get("status") == "PASS" else 1


if __name__ == "__main__":
    raise SystemExit(main())
