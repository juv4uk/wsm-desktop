# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The published FPC tools package must not propagate a Python runtime."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "wsm" / "packages" / "fpc-tools.scm"


class LeanClosureTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = PACKAGE.read_text(encoding="utf-8")

    def test_native_compiler_is_the_package_build_dependency(self) -> None:
        self.assertIn("(gnu packages pascal)", self.text)
        self.assertIn("(file-append fpc", self.text)

    def test_no_python_runtime_package_is_declared(self) -> None:
        for package in ("python", "python-minimal", "python-jsonschema"):
            self.assertNotIn(package, self.text)
        self.assertNotIn("(propagated-inputs", self.text)

    def test_only_native_fpc_executables_are_installed(self) -> None:
        for executable in ("wsm-hwcheck", "wsm-classify", "wsm-partition", "wsm-profile", "wsm-preflight", "wsm-install"):
            self.assertIn(executable, self.text)

    def test_retired_python_source_tree_is_absent(self) -> None:
        for path in ("wsm_install", "wsm_hwcheck", "wsm_perf"):
            self.assertFalse((ROOT / path).exists(), path)
        self.assertFalse((ROOT / "wsm_apply_runner.py").exists())


if __name__ == "__main__":
    unittest.main()
