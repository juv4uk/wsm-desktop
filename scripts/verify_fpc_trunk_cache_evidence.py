# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Cross-check a Guix FPC closure manifest against its unsigned build context.

This verifier checks internal consistency and evidence integrity. It does not
authenticate the WSM channel, sign/attest provenance, license a closure, prove
cold-store substitute retrieval, or authorize publication.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


def read_source_text(path):
    """Текст джерела в KOI8-U або UTF-8 (вказівка власника: усе дерево KOI8-U)."""
    from pathlib import Path as _P
    data = _P(str(path)).read_bytes()
    for encoding in ("utf-8", "koi8-u"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise ValueError(f"{path}: текст не є ні UTF-8, ні KOI8-U")

GUIX_BASE32 = "0123456789abcdfghijklmnpqrsvwxyz"
STORE_HASH = rf"[{GUIX_BASE32}]{{32}}"
ROOT_NAME = "fpc-trunk-3.3.1-0.9f09d0a"
STORE_PATH_RE = re.compile(rf"^/gnu/store/{STORE_HASH}-[^/\s]+$")
ROOT_PATH_RE = re.compile(rf"^/gnu/store/{STORE_HASH}-{re.escape(ROOT_NAME)}$")
DRV_PATH_RE = re.compile(rf"^/gnu/store/{STORE_HASH}-{re.escape(ROOT_NAME)}\.drv$")
GIT_SHA_RE = re.compile(r"^[0-9a-f]{40}$")
GUIX_HASH_RE = re.compile(rf"^[{GUIX_BASE32}]{{52}}$")
EXPECTED_SOURCE_COMMIT = "9f09d0a4273d3a5430196b8404a32978938af0c1"
EXPECTED_SOURCE_HASH = "0as02bjhln2dprzmrlra3lrmkx146nr0xjvxiah12fiqw8k0r93w"


class EvidenceError(ValueError):
    """The evidence records are incomplete, invalid or inconsistent."""


def _object(value: Any, label: str) -> dict[str, Any]:
    if not isinstance(value, dict):
        raise EvidenceError(f"{label} must be a JSON object")
    return value


def _string(mapping: dict[str, Any], key: str, label: str | None = None) -> str:
    value = mapping.get(key)
    if not isinstance(value, str) or not value.strip():
        raise EvidenceError(f"{label or key} must be a non-empty string")
    return value


def _false(mapping: dict[str, Any], key: str, label: str) -> None:
    if mapping.get(key) is not False:
        raise EvidenceError(f"{label} must be false")


def _sha256(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def _check_commit(value: str, label: str) -> None:
    if not GIT_SHA_RE.fullmatch(value):
        raise EvidenceError(f"{label} is not a full 40-character Git commit")


def _check_command_evidence(
    manifest: dict[str, Any], root: str, expected_guix_version: str
) -> dict[str, Any]:
    commands = manifest.get("command_evidence")
    if not isinstance(commands, list):
        raise EvidenceError("command_evidence must be an array")

    expected = {
        ("--version",): "guix --version",
        ("gc", "--derivers", root): "guix gc --derivers",
        ("gc", "--requisites", root): "guix gc --requisites",
        ("size", root): "guix size",
    }
    found: dict[str, dict[str, Any]] = {}
    for index, raw in enumerate(commands):
        item = _object(raw, f"command_evidence[{index}]")
        argv = item.get("argv")
        if not isinstance(argv, list) or len(argv) < 2 or not all(
            isinstance(token, str) for token in argv
        ):
            raise EvidenceError(f"command_evidence[{index}].argv is invalid")
        key = tuple(argv[1:])
        if key not in expected:
            raise EvidenceError(
                f"unexpected Guix query in command_evidence[{index}]: {argv!r}"
            )
        if key in found:
            raise EvidenceError(f"duplicate Guix query record: {expected[key]}")

        if item.get("exit_code") != 0:
            raise EvidenceError(f"{expected[key]} did not exit successfully")
        if item.get("encoding") != "utf-8":
            raise EvidenceError(f"{expected[key]} did not retain UTF-8 output")

        stdout = item.get("stdout_utf8")
        stderr = item.get("stderr_utf8")
        if not isinstance(stdout, str) or not isinstance(stderr, str):
            raise EvidenceError(f"{expected[key]} is missing raw stdout/stderr")
        if item.get("stdout_sha256") != _sha256(stdout):
            raise EvidenceError(f"{expected[key]} stdout SHA-256 does not match")
        if item.get("stderr_sha256") != _sha256(stderr):
            raise EvidenceError(f"{expected[key]} stderr SHA-256 does not match")
        found[key] = item

    missing = set(expected) - set(found)
    if missing:
        labels = ", ".join(expected[key] for key in sorted(missing))
        raise EvidenceError(f"missing Guix command evidence: {labels}")

    executables = {
        item["argv"][0]
        for item in found.values()
        if isinstance(item.get("argv"), list) and item["argv"]
    }
    if len(executables) != 1:
        raise EvidenceError("collector Guix queries did not use one consistent executable")

    version_output = found[("--version",)]["stdout_utf8"].strip()
    if version_output != expected_guix_version:
        raise EvidenceError(
            "collector Guix version differs from the build context query client version"
        )

    derivers_output = [
        line.strip()
        for line in found[("gc", "--derivers", root)]["stdout_utf8"].splitlines()
        if line.strip()
    ]
    reported_derivers = manifest["root"].get("derivers_reported_by_guix")
    if not isinstance(reported_derivers, list) or sorted(derivers_output) != sorted(reported_derivers):
        raise EvidenceError("raw derivers output does not match derivers_reported_by_guix")
    if manifest["root"]["derivation_path"] not in derivers_output:
        raise EvidenceError("raw guix gc --derivers output does not contain the attested .drv")

    requisites_output = [
        line.strip()
        for line in found[("gc", "--requisites", root)]["stdout_utf8"].splitlines()
        if line.strip()
    ]
    if sorted(requisites_output) != manifest["closure"]["store_paths"]:
        raise EvidenceError("raw requisites output does not match the stored closure list")

    size_output = found[("size", root)]["stdout_utf8"]
    if size_output != manifest["closure"].get("guix_size_report"):
        raise EvidenceError("raw guix size output does not match guix_size_report")

    tool = manifest.get("tool")
    if not isinstance(tool, dict) or tool.get("guix_version") != version_output:
        raise EvidenceError("manifest tool.guix_version does not match raw guix --version output")

    return {
        "command_count": len(found),
        "raw_stdout_stderr_hashes": "VERIFIED",
        "guix_version": version_output,
    }


def verify_evidence(
    manifest: dict[str, Any], context: dict[str, Any]
) -> dict[str, Any]:
    if manifest.get("schema") != "wsm-fpc-trunk-cache-root/1":
        raise EvidenceError("unsupported collector manifest schema")
    if manifest.get("evidence_status") != "captured_for_review":
        raise EvidenceError("collector manifest is not marked captured_for_review")
    if context.get("schema") != "wsm-fpc-trunk-build-attestation/v1":
        raise EvidenceError("unsupported build-context schema")
    context_status = context.get("status")
    allowed_context_statuses = {
        "build_and_smoke_passed",
        "root_built_smoke_failed",
    }
    if context_status not in allowed_context_statuses:
        raise EvidenceError("build context status is neither passed nor an explicit root_built_smoke_failed review")

    _false(manifest, "publication_authorized", "manifest.publication_authorized")
    _false(context, "publication_authorized", "context.publication_authorized")

    binding = _object(manifest.get("input_binding"), "manifest.input_binding")
    if binding.get("status") != "UNVERIFIED":
        raise EvidenceError("collector input_binding must remain explicitly UNVERIFIED")

    asserted = _object(manifest.get("asserted_inputs"), "manifest.asserted_inputs")
    build = _object(context.get("build"), "context.build")
    root_context = _object(context.get("root"), "context.root")
    compiler = _object(context.get("compiler"), "context.compiler")
    smoke = _object(context.get("smoke"), "context.smoke")
    observation = _object(context.get("build_observation"), "context.build_observation")
    workflow = _object(context.get("github"), "context.github")
    trust = _object(context.get("trust"), "context.trust")
    root_manifest = _object(manifest.get("root"), "manifest.root")
    closure = _object(manifest.get("closure"), "manifest.closure")
    package = _object(manifest.get("package"), "manifest.package")

    wsm_commit = _string(build, "wsm_checkout_commit")
    guix_commit = _string(build, "guix_channel_commit")
    source_commit = _string(build, "fpc_source_commit")
    source_hash = _string(build, "fpc_source_sha256_base32")
    _check_commit(wsm_commit, "context WSM commit")
    _check_commit(guix_commit, "context Guix commit")
    _check_commit(source_commit, "context FPC source commit")
    if source_commit != EXPECTED_SOURCE_COMMIT or source_hash != EXPECTED_SOURCE_HASH:
        raise EvidenceError("context FPC source pins do not match the reviewed recipe")
    if not GUIX_HASH_RE.fullmatch(source_hash):
        raise EvidenceError("context FPC source hash is not valid Guix base32")
    if _string(build, "wsm_pr_head") != wsm_commit:
        raise EvidenceError("checked-out WSM commit differs from the exact PR head")
    _check_commit(_string(build, "channels_lock_blob"), "channels.lock blob")
    _check_commit(_string(build, "fpc_recipe_blob"), "FPC recipe blob")

    asserted_values = {
        "wsm_channel_commit": wsm_commit,
        "guix_channel_commit": guix_commit,
        "fpc_source_commit": source_commit,
        "fpc_source_sha256_base32": source_hash,
    }
    if asserted.get("fpc_source_repository") != "https://gitlab.com/freepascal.org/fpc/source.git":
        raise EvidenceError("manifest FPC source repository does not match the pinned recipe")
    for key, expected_value in asserted_values.items():
        if asserted.get(key) != expected_value:
            raise EvidenceError(f"manifest asserted input mismatch: {key}")

    root = _string(root_context, "store_path")
    drv = _string(root_context, "derivation_path")
    if not ROOT_PATH_RE.fullmatch(root):
        raise EvidenceError("context root is not the pinned FPC trunk output name")
    if not DRV_PATH_RE.fullmatch(drv):
        raise EvidenceError("context .drv is not the pinned FPC trunk derivation name")
    if root_manifest.get("store_path") != root:
        raise EvidenceError("manifest root does not match build context")
    if root_manifest.get("derivation_path") != drv:
        raise EvidenceError("manifest .drv does not match build context")
    derivers = root_manifest.get("derivers_reported_by_guix")
    if not isinstance(derivers, list) or drv not in derivers:
        raise EvidenceError("manifest deriver set does not include the exact context .drv")

    if package.get("name") != "fpc-trunk" or package.get("version") != "3.3.1":
        raise EvidenceError("manifest package identity is not fpc-trunk 3.3.1")
    if compiler.get("version") != "3.3.1":
        raise EvidenceError("FPC compiler version is not 3.3.1")
    smoke_exit_code = smoke.get("exit_code")
    if not isinstance(smoke_exit_code, int) or isinstance(smoke_exit_code, bool):
        raise EvidenceError("Vyshnia M0 self-test exit_code must be an integer")
    smoke_passed = smoke_exit_code == 0
    if (context_status == "build_and_smoke_passed") != smoke_passed:
        raise EvidenceError("build context status disagrees with the Vyshnia M0 self-test exit code")
    if not _string(smoke, "selftest_log"):
        raise EvidenceError("Vyshnia M0 self-test log is empty")

    paths = closure.get("store_paths")
    if not isinstance(paths, list) or not paths or not all(
        isinstance(path, str) and STORE_PATH_RE.fullmatch(path) for path in paths
    ):
        raise EvidenceError("closure.store_paths contains invalid store paths")
    if len(paths) != len(set(paths)):
        raise EvidenceError("closure.store_paths contains duplicates")
    if root not in paths:
        raise EvidenceError("closure does not contain the exact FPC root")
    if closure.get("store_path_count") != len(paths):
        raise EvidenceError("closure.store_path_count does not match the path list")
    closure_sha256 = _sha256("\n".join(sorted(paths)) + "\n")

    query_version = _string(observation, "query_client_version")
    command_report = _check_command_evidence(manifest, root, query_version)
    run_id = _string(workflow, "run_id")
    repository = _string(workflow, "repository")
    if trust.get("wsm_channel_authentication") != "NOT_TESTED":
        raise EvidenceError("build context must explicitly mark WSM channel authentication NOT_TESTED")
    _false(trust, "public_substitute_authorized", "context.trust.public_substitute_authorized")

    local_build_log = observation.get("local_build_log")
    if not isinstance(local_build_log, str):
        raise EvidenceError("build observation is missing its raw build log")
    # Never trust the caller-supplied Boolean by itself. Derive the claim from
    # the raw log and the exact .drv that was checked above, then require the
    # redundant Boolean to agree with that observation.
    local_build_observed = f"building {drv}" in local_build_log
    reported_local_build = observation.get("local_derivation_build_observed")
    if not isinstance(reported_local_build, bool):
        raise EvidenceError("local_derivation_build_observed must be an explicit Boolean")
    if reported_local_build != local_build_observed:
        raise EvidenceError(
            "local_derivation_build_observed disagrees with the raw build log and exact .drv"
        )

    warnings = [
        "BUILD_CONTEXT_IS_UNSIGNED",
        "MANIFEST_INPUT_BINDING_REMAINS_UNVERIFIED",
        "WSM_CHANNEL_AUTHENTICATION_NOT_TESTED",
        "COLD_STORE_SUBSTITUTE_RETRIEVAL_NOT_TESTED",
        "CLOSURE_WIDE_LICENSE_REVIEW_REQUIRED",
        "PUBLICATION_NOT_AUTHORIZED",
    ]
    if not local_build_observed:
        warnings.append("LOCAL_DERIVATION_BUILD_NOT_PROVEN_BY_BUILD_LOG")
    if not smoke_passed:
        warnings.append("VYSHNIA_M0_SELFTEST_FAILED")
        warnings.append("ROOT_CLOSURE_IS_REVIEW_ONLY_NOT_PRODUCT_ACCEPTANCE")

    if smoke_passed and local_build_observed:
        review_status = "MATCHED_UNSIGNED_EVIDENCE"
    elif smoke_passed:
        review_status = "MATCHED_UNSIGNED_EVIDENCE_WITH_BUILD_ORIGIN_WARNING"
    elif local_build_observed:
        review_status = "MATCHED_ROOT_WITH_SMOKE_FAILURE"
    else:
        review_status = "MATCHED_ROOT_WITH_SMOKE_FAILURE_AND_BUILD_ORIGIN_WARNING"

    return {
        "schema": "wsm-fpc-trunk-evidence-review/v1",
        "review_status": review_status,
        "accepted_for_cache_allowlist": False,
        "publication_authorized": False,
        "workflow": {"repository": repository, "run_id": run_id},
        "inputs": asserted_values,
        "root": {"store_path": root, "derivation_path": drv},
        "closure": {
            "store_path_count": len(paths),
            "canonical_store_path_list_sha256": closure_sha256,
            "guix_size_report": _string(closure, "guix_size_report"),
        },
        "compiler": {
            "version": "3.3.1",
            "vyshnia_m0_selftest": "PASS" if smoke_passed else "FAIL",
            "vyshnia_m0_selftest_exit_code": smoke_exit_code,
        },
        "command_evidence": command_report,
        "local_derivation_build_observed": local_build_observed,
        "warnings": warnings,
        "reviewed_at_utc": datetime.now(timezone.utc).isoformat(),
    }


def _write_json(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    encoded = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    temp_name: str | None = None
    try:
        with tempfile.NamedTemporaryFile(
            "w", encoding="utf-8", dir=path.parent, prefix=f".{path.name}.",
            suffix=".tmp", delete=False
        ) as stream:
            temp_name = stream.name
            stream.write(encoded)
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temp_name, path)
        temp_name = None
    finally:
        if temp_name is not None:
            try:
                os.unlink(temp_name)
            except OSError:
                pass


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Cross-check FPC closure manifest against its unsigned build context."
    )
    parser.add_argument("--manifest", type=Path, required=True)
    parser.add_argument("--build-context", type=Path, required=True)
    parser.add_argument("--output", type=Path)
    args = parser.parse_args(argv)
    try:
        manifest = json.loads(read_source_text(args.manifest))
        context = json.loads(read_source_text(args.build_context))
        report = verify_evidence(
            _object(manifest, "manifest"), _object(context, "build context")
        )
        if args.output:
            _write_json(args.output, report)
        else:
            print(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True))
    except (EvidenceError, OSError, json.JSONDecodeError) as exc:
        print(f"verify_fpc_trunk_cache_evidence: {exc}", file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
