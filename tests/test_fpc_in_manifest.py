# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The FPC readers are published; retired Python installer sources are absent."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "drivers" / "profiles" / "h170-free-packages.scm"
PACKAGES = ROOT / "wsm" / "packages" / "fpc-tools.scm"

FPC_TOOLS = (
    "wsm-hwcheck-fpc",
    "wsm-classify-fpc",
    "wsm-partition-fpc",
    "wsm-profile-fpc",
    "wsm-preflight-fpc",
    "wsm-install-fpc",
)


class ManifestTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = MANIFEST.read_text(encoding="utf-8")

    def test_every_fpc_reader_is_published(self) -> None:
        for name in FPC_TOOLS:
            self.assertIn(f'"{name}"', self.text, f"{name} is not in the pack")

    def test_every_published_reader_is_defined(self) -> None:
        """A manifest naming a package nobody defines fails only at build time."""
        definitions = PACKAGES.read_text(encoding="utf-8")
        for name in FPC_TOOLS:
            self.assertIn(f"(define-public {name}", definitions)

    def test_the_retired_python_payload_is_absent_from_the_repository(self) -> None:
        for path in ("wsm_install", "wsm_hwcheck", "wsm_perf"):
            self.assertFalse((ROOT / path).exists(), path)
        self.assertFalse((ROOT / "wsm_apply_runner.py").exists())
        self.assertNotIn('"wsm-tools"', self.text)

    def test_the_reason_for_the_exclusion_is_recorded(self) -> None:
        self.assertIn("#367", self.text)

    def test_the_language_ratification_is_recorded(self) -> None:
        self.assertIn("2026-11-28", self.text)


if __name__ == "__main__":
    unittest.main()
