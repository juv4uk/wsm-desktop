# SPDX-License-Identifier: LicenseRef-Volnist
"""The FPC cache evidence workflow is exact-commit and publication-free."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "fpc-trunk-cache-evidence.yml"


class FpcTrunkCacheWorkflowTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = WORKFLOW.read_text(encoding="utf-8")

    def test_workflow_requires_manual_full_commit_input(self) -> None:
        self.assertIn("workflow_dispatch:", self.text)
        self.assertIn("wsm_commit:", self.text)
        self.assertIn("required: true", self.text)
        self.assertIn("type: string", self.text)
        self.assertIn("ref: $" + "{{ inputs.wsm_commit }}", self.text)
        self.assertIn("=~ ^[0-9a-f]{40}$", self.text)
        self.assertIn('test "$actual" = "$WSM_COMMIT_INPUT"', self.text)

    def test_guix_and_fpc_inputs_are_locked(self) -> None:
        self.assertIn('profile="$(guix time-machine -C channels.lock.scm)"', self.text)
        self.assertIn('"$PINNED_GUIX_BIN" build -L .', self.text)
        self.assertIn('--guix-bin "$PINNED_GUIX_BIN"', self.text)
        self.assertIn("(@ (wsm packages fpc-trunk) fpc-trunk)", self.text)
        self.assertIn("--derivations", self.text)
        self.assertIn('build --log-file "$root"', self.text)
        self.assertIn("fpc-build-log-reference.txt", self.text)
        self.assertIn("0as02bjhln2dprzmrlra3lrmkx146nr0xjvxiah12fiqw8k0r93w", self.text)

    def test_compiler_is_smoked_before_evidence_capture(self) -> None:
        self.assertIn('test "$version" = "3.3.1"', self.text)
        self.assertIn("fpc_cache_smoke.pas", self.text)
        self.assertIn("fpc-cache-smoke", self.text)
        self.assertIn("FPC_CACHE_SMOKE_OK", self.text)
        self.assertLess(
            self.text.index("Verify compiler version"),
            self.text.index("Capture the complete measured Guix root"),
        )

    def test_collector_emits_the_complete_measured_manifest(self) -> None:
        self.assertIn("scripts/capture_fpc_trunk_cache_manifest.py", self.text)
        self.assertIn("--root-store-path", self.text)
        self.assertIn("--derivation-path", self.text)
        self.assertIn("--output evidence/fpc-trunk-cache-root.json", self.text)
        self.assertIn("requisites and size", self.text.lower())

    def test_evidence_upload_contains_no_binary_nar_or_publisher(self) -> None:
        self.assertIn("actions/upload-artifact@v7", self.text)
        self.assertIn("path: evidence/", self.text)
        self.assertIn("retention-days: 30", self.text)
        for forbidden in (
            "guix publish",
            "guix archive --export",
            "substitute-urls",
            "actions/attest",
            "--disable-authentication",
            "--no-substitutes",
        ):
            self.assertNotIn(forbidden, self.text)

    def test_success_and_failure_boundaries_are_explicit(self) -> None:
        self.assertIn("WSM channel authentication: NOT_TESTED", self.text)
        self.assertIn("Cold-store substitute retrieval: NOT_TESTED", self.text)
        self.assertIn("NAR export, signing and publication: NOT_PERFORMED", self.text)
        self.assertIn("No success manifest should be accepted", self.text)


if __name__ == "__main__":
    unittest.main()
