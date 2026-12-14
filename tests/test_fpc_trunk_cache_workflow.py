# SPDX-License-Identifier: LicenseRef-Volnist
"""Contract checks for the manual FPC evidence workflow."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "fpc-trunk-cache-evidence.yml"


class FpcTrunkCacheWorkflowTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = WORKFLOW.read_text(encoding="utf-8")

    def test_workflow_is_manual_and_requires_exact_commit(self):
        self.assertIn("workflow_dispatch:", self.text)
        self.assertIn("wsm_commit:", self.text)
        self.assertIn("required: true", self.text)
        self.assertIn("ref: $" + "{{ inputs.wsm_commit }}", self.text)
        self.assertIn("^[0-9a-f]{40}$", self.text)

    def test_resolves_locked_guix_and_uses_it_for_all_store_queries(self):
        self.assertIn('profile="$(guix time-machine -C channels.lock.scm)"', self.text)
        self.assertIn('"$PINNED_GUIX_BIN" build -L .', self.text)
        self.assertIn('--guix-bin "$PINNED_GUIX_BIN"', self.text)
        self.assertIn("4e5195be20d9b124df8a8bb69213412236e4668e", self.text)

    def test_fpc_version_and_real_m0_selftest_precede_manifest(self):
        self.assertIn('test "$version" = "3.3.1"', self.text)
        self.assertIn("vyshnia_m0.lpr", self.text)
        self.assertIn("vyshnia-m0 --selftest", self.text)
        self.assertLess(
            self.text.index("Verify FPC 3.3.1"),
            self.text.index("Capture full FPC Guix closure"),
        )

    def test_collector_captures_root_and_full_closure(self):
        self.assertIn("scripts/capture_fpc_trunk_cache_manifest.py", self.text)
        self.assertIn("--root-store-path", self.text)
        self.assertIn("--derivation-path", self.text)
        self.assertIn("--output evidence/fpc-trunk-cache-root.json", self.text)

    def test_only_text_evidence_is_uploaded_and_publication_is_blocked(self):
        self.assertIn("actions/upload-artifact@v7", self.text)
        self.assertIn("path: evidence/", self.text)
        self.assertIn("NAR export, signing and publication: NOT_PERFORMED", self.text)
        for forbidden in (
            "guix publish",
            "guix archive --export",
            "substitute-urls",
            "actions/attest",
            "--disable-authentication",
            "--no-substitutes",
        ):
            self.assertNotIn(forbidden, self.text)

    def test_workflow_marks_unverified_trust_boundaries(self):
        self.assertIn("WSM channel authentication: NOT_TESTED", self.text)
        self.assertIn("Collector input binding: UNVERIFIED", self.text)
        self.assertIn("Cold-store substitute retrieval: NOT_TESTED", self.text)


if __name__ == "__main__":
    unittest.main()
