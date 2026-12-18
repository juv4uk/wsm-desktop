# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The FPC cache evidence collector must never guess roots or publish data."""

from __future__ import annotations

import hashlib
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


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
sys.path.insert(0, str(ROOT / "scripts"))

from capture_fpc_trunk_cache_manifest import CaptureError, capture_manifest  # noqa: E402

ROOT_PATH = "/gnu/store/0123456789abcdfghijklmnpqrsvwxyz-fpc-trunk-3.3.1-0.9f09d0a"
DRV_PATH = "/gnu/store/1123456789abcdfghijklmnpqrsvwxyz-fpc-trunk-3.3.1-0.9f09d0a.drv"
DEP_PATH = "/gnu/store/2123456789abcdfghijklmnpqrsvwxyz-fpc-runtime-source"
WSM_COMMIT = "a" * 40
GUIX_COMMIT = "b" * 40
SOURCE_COMMIT = "9f09d0a4273d3a5430196b8404a32978938af0c1"
SOURCE_HASH = "0as02bjhln2dprzmrlra3lrmkx146nr0xjvxiah12fiqw8k0r93w"


def fake_runner(
    *,
    derivers: str | None = None,
    requisites: str | None = None,
    size: str = "fpc-trunk closure: 123 MiB\n",
    fail: tuple[str, int] | None = None,
):
    calls: list[list[str]] = []

    def run(argv, **kwargs):
        calls.append(argv)
        if fail and argv[1:3] == ["gc", f"--{fail[0]}"]:
            return subprocess.CompletedProcess(
                argv, fail[1], "", "deliberate failure"
            )
        if argv == ["guix", "--version"]:
            return subprocess.CompletedProcess(
                argv, 0, "guix (GNU Guix) 1.5.0\n", ""
            )
        if argv[1:3] == ["gc", "--derivers"]:
            output = derivers if derivers is not None else DRV_PATH + "\n"
            return subprocess.CompletedProcess(argv, 0, output, "")
        if argv[1:3] == ["gc", "--requisites"]:
            output = (
                requisites
                if requisites is not None
                else f"{ROOT_PATH}\n{DEP_PATH}\n"
            )
            return subprocess.CompletedProcess(argv, 0, output, "")
        if argv[1:2] == ["size"]:
            return subprocess.CompletedProcess(argv, 0, size, "")
        raise AssertionError(f"unexpected command: {argv}")

    run.calls = calls
    return run


class FpcTrunkCacheManifestTests(unittest.TestCase):
    def kwargs(self):
        return {
            "root_store_path": ROOT_PATH,
            "derivation_path": DRV_PATH,
            "wsm_channel_commit": WSM_COMMIT,
            "guix_channel_commit": GUIX_COMMIT,
            "source_commit": SOURCE_COMMIT,
            "source_sha256": SOURCE_HASH,
        }

    def test_captures_exact_root_deriver_closure_and_size_without_authorizing(self):
        runner = fake_runner()
        payload = capture_manifest(**self.kwargs(), runner=runner)
        self.assertEqual(payload["root"]["store_path"], ROOT_PATH)
        self.assertEqual(payload["root"]["derivation_path"], DRV_PATH)
        self.assertEqual(
            payload["closure"]["store_paths"], sorted([ROOT_PATH, DEP_PATH])
        )
        self.assertEqual(payload["closure"]["store_path_count"], 2)
        self.assertIn("123 MiB", payload["closure"]["guix_size_report"])
        self.assertFalse(payload["publication_authorized"])
        self.assertEqual(payload["evidence_status"], "captured_for_review")
        self.assertEqual(len(payload["command_evidence"]), 4)
        self.assertEqual(payload["input_binding"]["status"], "UNVERIFIED")
        self.assertIn("separately signed or attested", payload["input_binding"]["required_external_evidence"])
        self.assertNotIn("inputs", payload)
        self.assertEqual(payload["asserted_inputs"]["wsm_channel_commit"], WSM_COMMIT)
        for command in payload["command_evidence"]:
            self.assertEqual(
                hashlib.sha256(command["stdout_utf8"].encode("utf-8")).hexdigest(),
                command["stdout_sha256"],
            )
            self.assertEqual(
                hashlib.sha256(command["stderr_utf8"].encode("utf-8")).hexdigest(),
                command["stderr_sha256"],
            )

    def test_derivation_must_be_reported_for_the_root(self):
        runner = fake_runner(derivers=DEP_PATH + ".drv\n")
        with self.assertRaisesRegex(CaptureError, "not reported"):
            capture_manifest(**self.kwargs(), runner=runner)

    def test_requisites_must_include_the_exact_root(self):
        runner = fake_runner(requisites=DEP_PATH + "\n")
        with self.assertRaisesRegex(CaptureError, "does not contain"):
            capture_manifest(**self.kwargs(), runner=runner)

    def test_malformed_or_non_store_closure_entry_fails_closed(self):
        runner = fake_runner(requisites=f"{ROOT_PATH}\nnot-a-store-path\n")
        with self.assertRaisesRegex(CaptureError, "invalid store path"):
            capture_manifest(**self.kwargs(), runner=runner)

    def test_failed_guix_query_fails_closed(self):
        runner = fake_runner(fail=("requisites", 1))
        with self.assertRaisesRegex(CaptureError, "exit 1"):
            capture_manifest(**self.kwargs(), runner=runner)

    def test_invalid_nix_base32_store_hash_fails_before_any_command_runs(self):
        runner = fake_runner()
        values = self.kwargs()
        values["root_store_path"] = (
            "/gnu/store/0123456789abcdefghijklmnopqrstuv-fpc-trunk-3.3.1"
        )
        with self.assertRaisesRegex(CaptureError, "invalid FPC trunk output path"):
            capture_manifest(**values, runner=runner)
        self.assertEqual(runner.calls, [])

    def test_another_valid_store_package_cannot_be_used_as_fpc_root(self):
        runner = fake_runner()
        values = self.kwargs()
        values["root_store_path"] = (
            "/gnu/store/0123456789abcdfghijklmnpqrsvwxyz-some-other-package-1.0"
        )
        with self.assertRaisesRegex(CaptureError, "invalid FPC trunk output path"):
            capture_manifest(**values, runner=runner)
        self.assertEqual(runner.calls, [])

    def test_source_pin_must_match_the_fpc_trunk_recipe(self):
        runner = fake_runner()
        values = self.kwargs()
        values["source_commit"] = "8" * 40
        with self.assertRaisesRegex(CaptureError, "does not match the collector"):
            capture_manifest(**values, runner=runner)
        self.assertEqual(runner.calls, [])

    def test_user_values_are_validated_before_any_command_runs(self):
        runner = fake_runner()
        values = self.kwargs()
        values["wsm_channel_commit"] = "not-a-commit"
        with self.assertRaisesRegex(CaptureError, "invalid WSM channel commit"):
            capture_manifest(**values, runner=runner)
        self.assertEqual(runner.calls, [])

    def test_guix_is_invoked_without_a_shell(self):
        seen = []
        base = fake_runner()

        def run(argv, **kwargs):
            seen.append(kwargs)
            return base(argv, **kwargs)

        capture_manifest(**self.kwargs(), runner=run)
        self.assertTrue(
            all("shell" not in call or call["shell"] is False for call in seen)
        )

    def test_manifest_is_atomic_and_refuses_overwrite_without_force(self):
        from capture_fpc_trunk_cache_manifest import _write_json

        payload = capture_manifest(**self.kwargs(), runner=fake_runner())
        with tempfile.TemporaryDirectory() as tmp:
            output = Path(tmp) / "manifest.json"
            _write_json(output, payload, force=False)
            parsed = json.loads(read_source_text(output))
            self.assertFalse(parsed["publication_authorized"])
            self.assertEqual(parsed["schema"], "wsm-fpc-trunk-cache-root/1")
            with self.assertRaisesRegex(CaptureError, "already exists"):
                _write_json(output, payload, force=False)
            _write_json(output, payload, force=True)
            self.assertEqual(json.loads(output.read_text())["schema"], payload["schema"])


if __name__ == "__main__":
    unittest.main()
