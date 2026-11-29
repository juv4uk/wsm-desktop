# SPDX-License-Identifier: LicenseRef-Volnist
"""The WASI target must exist, be opt-in, and use the name upstream actually has."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAKE = ROOT / "tools" / "pascal" / "Makefile"
DOC = ROOT / "docs" / "WASI.md"


class TargetTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = MAKE.read_text(encoding="utf-8")

    def test_the_target_is_wasip1_not_wasi(self) -> None:
        """Upstream renamed it in 2025; `-T wasi` fails with 'doesn't support'."""
        self.assertIn("-Twasip1", self.text)
        self.assertNotIn("-Twasi ", self.text)

    def test_the_cross_compiler_is_named(self) -> None:
        self.assertIn("ppcrosswasm32", self.text)

    def test_wasi_is_not_part_of_the_default_build(self) -> None:
        """A host without the cross compiler must still build the installer."""
        line = [l for l in self.text.splitlines() if l.startswith("all:")][0]
        self.assertNotIn("wasi", line.lower())

    def test_the_default_build_still_names_all_six(self) -> None:
        for tool in ("wsm-hwcheck", "wsm-classify", "wsm-partition",
                     "wsm-profile", "wsm-preflight", "wsm-install"):
            self.assertIn(tool, self.text)

    def test_clean_removes_both_outputs(self) -> None:
        clean = [l for l in self.text.splitlines() if "rm -f" in l][0]
        self.assertIn("$(WASITARGETS)", clean)
        self.assertIn("$(TARGETS)", clean)


class DocumentationTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = DOC.read_text(encoding="utf-8")

    def test_it_states_the_version_requirement(self) -> None:
        self.assertIn("3.3.1", self.text)

    def test_it_states_what_wasi_does_not_solve(self) -> None:
        """sysfs and process spawning are the two real limits."""
        self.assertIn("Читання sysfs", self.text)
        self.assertIn("Запуск інших програм", self.text)

    def test_it_admits_the_build_never_ran(self) -> None:
        self.assertIn("збірка не запускалася", self.text.lower())


if __name__ == "__main__":
    unittest.main()
