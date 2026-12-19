# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The retained native-tool metadata must not carry an empty placeholder version."""

from __future__ import annotations

import re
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


class NativePackageVersionTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.text = _wsm_text(PACKAGE)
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
