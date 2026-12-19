# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The compatibility package metadata must not restore a Python runtime.

Bazar owns active package management. This remaining Guix file is compatibility
metadata for the separate system configuration and packages native FPC tools.
"""

from __future__ import annotations

import unittest
from pathlib import Path


def _wsm_text(path):
    """Читає текст так, як він лежить у дереві: JSON і YAML - UTF-8 (їхні
    специфікації іншого не знають), решта джерел - KOI8-U або UTF-8."""
    path = __import__("pathlib").Path(path)
    raw = path.read_bytes()
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        return raw.decode("koi8-u")

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "wsm" / "packages" / "fpc-tools.scm"


class LeanClosureTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = _wsm_text(PACKAGE)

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
