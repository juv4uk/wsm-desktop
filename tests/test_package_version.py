# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The retained native-tool metadata must not carry an empty placeholder version."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = ROOT / "wsm" / "packages" / "fpc-tools.scm"


class NativePackageVersionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.text = PACKAGE.read_text(encoding="utf-8", errors="surrogateescape")
        match = re.search(r'\(version "([^"]+)"\)', cls.text)
        if match is None:
            raise AssertionError("FPC compatibility package has no version")
        cls.version = match.group(1)

    def test_native_package_version_is_not_a_placeholder(self) -> None:
        self.assertNotIn("0.0.0", self.version)

    def test_legacy_wsm_tools_package_is_absent(self) -> None:
        self.assertFalse((ROOT / "wsm" / "packages" / "wsm.scm").exists())


if __name__ == "__main__":
    unittest.main()
