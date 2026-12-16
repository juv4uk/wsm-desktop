# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The retired Guix/Python product package must not return beside FPC+Bazar."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LEGACY_PACKAGE = ROOT / "wsm" / "packages" / "wsm.scm"
FPC_PACKAGE = ROOT / "wsm" / "packages" / "fpc-tools.scm"


class LegacyPackageRetirementTests(unittest.TestCase):
    def test_old_python_installer_package_is_absent(self) -> None:
        self.assertFalse(
            LEGACY_PACKAGE.exists(),
            "the retired Python installer package must not return",
        )

    def test_native_fpc_package_remains_without_python_runtime(self) -> None:
        self.assertTrue(FPC_PACKAGE.is_file(), "the native FPC package must remain")
        package = FPC_PACKAGE.read_text(encoding="utf-8")
        self.assertNotIn("python-build-system", package)
        self.assertNotIn("python-minimal", package)


if __name__ == "__main__":
    unittest.main()
