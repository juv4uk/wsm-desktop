# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The compatibility package metadata must not restore a Python runtime.

Bazar owns active package management. This remaining Guix file is compatibility
metadata for the separate system configuration and packages native FPC tools.
"""

from __future__ import annotations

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
PACKAGE = ROOT / "wsm" / "packages" / "fpc-tools.scm"


class LeanClosureTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = read_source_text(PACKAGE)

    def test_compatibility_package_builds_native_pascal_tools(self) -> None:
        self.assertIn("(gnu packages pascal)", self.text)
        self.assertIn("(build-system gnu-build-system)", self.text)
        self.assertIn('"make" "-C" "tools/pascal" "all"', self.text)

    def test_compatibility_package_has_no_python_runtime_dependency(self) -> None:
        forbidden = (
            "(gnu packages python",
            "python-build-system",
            "python-minimal",
            "python-jsonschema",
            "(python ",
        )
        for marker in forbidden:
            with self.subTest(marker=marker):
                self.assertNotIn(marker, self.text)

    def test_bazar_remains_the_active_package_manager(self) -> None:
        self.assertIn("Bazar is the active package/job system", self.text)
        self.assertIn("Do not add a Python runtime", self.text)


if __name__ == "__main__":
    unittest.main()
