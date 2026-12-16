# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Static contract tests for the Guix-free active-system build entrypoint."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "build-fpc-system.sh"
MAKEFILE = ROOT / "Makefile"
DOC = ROOT / "docs" / "FPC-ONLY-BUILD.md"


class FpcSystemBuildTests(unittest.TestCase):
    def setUp(self) -> None:
        self.script = SCRIPT.read_text(encoding="utf-8")
        self.makefile = MAKEFILE.read_text(encoding="utf-8")
        self.doc = DOC.read_text(encoding="utf-8")

    def test_entrypoint_and_documentation_exist(self) -> None:
        self.assertTrue(SCRIPT.is_file())
        self.assertTrue(DOC.is_file())
        self.assertIn("fpc-system:", self.makefile)
        self.assertIn("FPC-ONLY-BUILD.md", self.makefile)

    def test_requires_both_native_and_embedded_fpc(self) -> None:
        self.assertIn('FPC_BIN=${FPC:-fpc}', self.script)
        self.assertIn('EMBEDDED_COMPILER=${FPC_COMPILER:-}', self.script)
        self.assertIn('EMBEDDED_RTL=${FPC_RTL:-}', self.script)
        self.assertIn("native FPC 3.3.1 is required", self.script)
        self.assertIn("FPC_COMPILER must point to ppcrossx64", self.script)
        self.assertIn("FPC_RTL must point to the x86_64-embedded RTL", self.script)

    def test_builds_all_three_active_layers(self) -> None:
        self.assertIn('make -C "$ROOT/tools/pascal" clean all', self.script)
        self.assertIn('make -C "$ROOT/ui" clean all', self.script)
        self.assertIn('bash "$ROOT/kernel/build-uefi-image.sh" "$OUT/kernel"', self.script)
        self.assertIn('wsm-k0-uefi.img', self.script)
        self.assertIn('SHA256SUMS', self.script)

    def test_entrypoint_does_not_introduce_guix_or_python_build_calls(self) -> None:
        executable_calls = re.findall(r"(?im)^\s*(?:guix|python(?:3)?)\b", self.script)
        self.assertEqual(executable_calls, [])
        self.assertIn("без GNU Guix", self.doc)
        self.assertIn("не викликає Guix, Python", self.doc)

    def test_target_is_phony(self) -> None:
        phony = next(line for line in self.makefile.splitlines() if line.startswith(".PHONY:"))
        self.assertIn("fpc-system", phony.split(":", 1)[1].split())


if __name__ == "__main__":
    unittest.main()
