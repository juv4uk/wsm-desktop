# -*- coding: koi8-u -*-
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Capture exact Guix store evidence for the FPC trunk substitute root.

This is a read-only evidence collector. It does not build packages, export NARs,
sign, upload, publish, or authorize a substitute endpoint.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Callable, Sequence

GUIX_BASE32 = "0123456789abcdfghijklmnpqrsvwxyz"
STORE_PATH = re.compile(rf"^/gnu/store/[{GUIX_BASE32}]{{32}}-[^/\s]+$")
DERIVATION_PATH = re.compile(rf"^/gnu/store/[{GUIX_BASE32}]{{32}}-[A-Za-z0-9+._=-]+\.drv$")
GIT_COMMIT = re.compile(r"^[0-9a-f]{40}$")
GUIX_SHA256 = re.compile(rf"^[{GUIX_BASE32}]{{52}}$")
FPC_TRUNK_OUTPUT_NAME = "fpc-trunk-3.3.1-0.9f09d0a"
FPC_TRUNK_ROOT = re.compile(
    rf"^/gnu/store/[{GUIX_BASE32}]{{32}}-{re.escape(FPC_TRUNK_OUTPUT_NAME)}$"
)
FPC_TRUNK_DERIVATION = re.compile(
    rf"^/gnu/store/[{GUIX_BASE32}]{{32}}-{re.escape(FPC_TRUNK_OUTPUT_NAME)}\.drv$"
)
FPC_SOURCE_COMMIT = "9f09d0a4273d3a5430196b8404a32978938af0c1"
FPC_SOURCE_SHA256 = "0as02bjhln2dprzmrlra3lrmkx146nr0xjvxiah12fiqw8k0r93w"


class CaptureError(ValueError):
    """The supplied identity or observed Guix store evidence is invalid."""


def _require_match(value: str, pattern: re.Pattern[str], label: str) -> str:
    if not pattern.fullmatch(value):
        raise CaptureError(f"invalid {label}: {value!r}")
    return value


def _sha256(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def _run(
    argv: Sequence[str],
    runner: Callable[..., subprocess.CompletedProcess[str]],
) -> tuple[str, str, dict[str, object]]:
    """Run one Guix query without a shell and preserve command evidence."""
    try:
        result = runner(
            list(argv),
            check=False,
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
    except FileNotFoundError as exc:
        raise CaptureError(f"cannot execute {argv[0]!r}: {exc}") from exc
    except OSError as exc:
        raise CaptureError(f"cannot run {' '.join(argv)}: {exc}") from exc

    stdout = result.stdout or ""
    stderr = result.stderr or ""
    record: dict[str, object] = {
        "argv": list(argv),
        "exit_code": result.returncode,
        "encoding": "utf-8",
        "stdout_utf8": stdout,
        "stderr_utf8": stderr,
        "stdout_sha256": _sha256(stdout),
        "stderr_sha256": _sha256(stderr),
    }
    if result.returncode != 0:
        detail = stderr.strip() or stdout.strip() or "no command output"
        raise CaptureError(
            f"command failed (exit {result.returncode}): {' '.join(argv)}: {detail}"
        )
    return stdout, stderr, record


def _parse_store_paths(output: str, label: str) -> list[str]:
    paths: list[str] = []
    for line_number, raw in enumerate(output.splitlines(), start=1):
        item = raw.strip()
        if not item:
            continue
        if not STORE_PATH.fullmatch(item):
            raise CaptureError(
                f"invalid store path in {label} output at line {line_number}: {item!r}"
            )
        paths.append(item)
    if not paths:
        raise CaptureError(f"{label} returned no store paths")
    if len(paths) != len(set(paths)):
        raise CaptureError(f"{label} returned duplicate store paths")
    return sorted(paths)


def _write_json(path: Path, payload: dict[str, object], force: bool) -> None:
    if path.exists() and not force:
        raise CaptureError(f"output already exists (use --force to replace): {path}")
    path.parent.mkdir(parents=True, exist_ok=True)
    encoded = json.dumps(payload, ensure_ascii=False, indent=2, sort_keys=True) + "\n"
    temporary_name: str | None = None
    try:
        with tempfile.NamedTemporaryFile(
            "w",
            encoding="utf-8",
            dir=path.parent,
            prefix=f".{path.name}.",
            suffix=".tmp",
            delete=False,
        ) as stream:
            temporary_name = stream.name
            stream.write(encoded)
            stream.flush()
            os.fsync(stream.fileno())
        if path.exists() and not force:
            raise CaptureError(
                f"output appeared during capture (use --force to replace): {path}"
            )
        os.replace(temporary_name, path)
        temporary_name = None
    finally:
        if temporary_name is not None:
            try:
                os.unlink(temporary_name)
            except OSError:
                pass


def capture_manifest(
    *,
    root_store_path: str,
    derivation_path: str,
    wsm_channel_commit: str,
    guix_channel_commit: str,
    source_commit: str,
    source_sha256: str,
    guix_bin: str = "guix",
    runner: Callable[..., subprocess.CompletedProcess[str]] = subprocess.run,
) -> dict[str, object]:
    """Capture exact root, derivers, transitive closure and guix-size report."""
    _require_match(root_store_path, FPC_TRUNK_ROOT, "FPC trunk output path")
    _require_match(derivation_path, FPC_TRUNK_DERIVATION, "FPC trunk derivation path")
    _require_match(wsm_channel_commit, GIT_COMMIT, "WSM channel commit")
    _require_match(guix_channel_commit, GIT_COMMIT, "Guix channel commit")
    _require_match(source_commit, GIT_COMMIT, "FPC source commit")
    _require_match(source_sha256, GUIX_SHA256, "Guix source SHA-256")
    if source_commit != FPC_SOURCE_COMMIT:
        raise CaptureError("FPC source commit does not match the collector's pinned recipe")
    if source_sha256 != FPC_SOURCE_SHA256:
        raise CaptureError("FPC source SHA-256 does not match the collector's pinned recipe")

    evidence: list[dict[str, object]] = []

    version, _, record = _run([guix_bin, "--version"], runner)
    evidence.append(record)
    guix_version = version.strip()
    if not guix_version:
        raise CaptureError("guix --version returned empty output")

    derivers_text, _, record = _run(
        [guix_bin, "gc", "--derivers", root_store_path], runner
    )
    evidence.append(record)
    derivers = _parse_store_paths(derivers_text, "guix gc --derivers")
    if any(not DERIVATION_PATH.fullmatch(path) for path in derivers):
        raise CaptureError("guix gc --derivers returned a non-.drv store path")
    if derivation_path not in derivers:
        raise CaptureError(
            "provided derivation is not reported by guix gc --derivers for the root"
        )

    requisites_text, _, record = _run(
        [guix_bin, "gc", "--requisites", root_store_path], runner
    )
    evidence.append(record)
    closure = _parse_store_paths(requisites_text, "guix gc --requisites")
    if root_store_path not in closure:
        raise CaptureError("transitive closure does not contain the FPC root")

    size_report, _, record = _run([guix_bin, "size", root_store_path], runner)
    evidence.append(record)
    if not size_report.strip():
        raise CaptureError("guix size returned an empty report")

    return {
        "schema": "wsm-fpc-trunk-cache-root/1",
        "evidence_status": "captured_for_review",
        "publication_authorized": False,
        "captured_at_utc": datetime.now(timezone.utc).isoformat(),
        "package": {
            "name": "fpc-trunk",
            "version": "3.3.1",
            "license_metadata_status": "not_evaluated_by_this_collector",
        },
        # These values are caller-supplied assertions. This collector validates
        # their syntax, but cannot prove that they produced the observed root.
        "asserted_inputs": {
            "wsm_channel_commit": wsm_channel_commit,
            "guix_channel_commit": guix_channel_commit,
            "fpc_source_repository": "https://gitlab.com/freepascal.org/fpc/source.git",
            "fpc_source_commit": source_commit,
            "fpc_source_sha256_base32": source_sha256,
        },
        "input_binding": {
            "status": "UNVERIFIED",
            "required_external_evidence": (
                "A separately signed or attested build-provenance record must bind "
                "the WSM commit, Guix lock commit, FPC source commit/hash, root store "
                "path, and derivation path. This collector does not verify that binding."
            ),
        },
        "root": {
            "store_path": root_store_path,
            "derivation_path": derivation_path,
            "derivers_reported_by_guix": derivers,
        },
        "closure": {
            "store_paths": closure,
            "store_path_count": len(closure),
            "guix_size_report": size_report,
        },
        "tool": {"guix_version": guix_version},
        "command_evidence": evidence,
        "policy": {
            "scope": "fpc-trunk-root-and-its-measured-transitive-closure-only",
            "publication": "blocked_pending_channel_trust_and_license_review",
            "notes": [
                "This file records paths; it does not authorize redistribution.",
                "Review license/provenance per closure member before publication.",
                "Do not add vyshnia-m0, vyshnia-fp, or the whole image implicitly.",
                "Do not add these WSM-owned paths to the upstream H170 Free cache.",
            ],
        },
    }


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Capture measured Guix evidence for the FPC 3.3.1 cache root."
    )
    parser.add_argument("--root-store-path", required=True)
    parser.add_argument("--derivation-path", required=True)
    parser.add_argument("--wsm-channel-commit", required=True)
    parser.add_argument("--guix-channel-commit", required=True)
    parser.add_argument("--source-commit", required=True)
    parser.add_argument("--source-sha256", required=True)
    parser.add_argument("--guix-bin", default="guix")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--force", action="store_true")
    return parser


def main(argv: Sequence[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    try:
        payload = capture_manifest(
            root_store_path=args.root_store_path,
            derivation_path=args.derivation_path,
            wsm_channel_commit=args.wsm_channel_commit,
            guix_channel_commit=args.guix_channel_commit,
            source_commit=args.source_commit,
            source_sha256=args.source_sha256,
            guix_bin=args.guix_bin,
        )
        _write_json(args.output, payload, args.force)
    except (CaptureError, OSError) as exc:
        print(f"capture_fpc_trunk_cache_manifest: {exc}", file=sys.stderr)
        return 2

    print(
        f"Captured {payload['closure']['store_path_count']} measured store paths "
        f"for fpc-trunk root; publication_authorized=false; {args.output}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
