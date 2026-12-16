# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Security invariants for Bazar's Unix NAR extraction path."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
NAR = ROOT / "tools" / "pascal" / "bazar_nar.pas"
MANAGER = ROOT / "tools" / "pascal" / "bazar_manager.pas"


class BazarSecureUnpackTests(unittest.TestCase):
    def setUp(self) -> None:
        self.nar = NAR.read_text(encoding="utf-8")
        self.manager = MANAGER.read_text(encoding="utf-8")

    def test_unix_unpack_is_descriptor_relative(self) -> None:
        self.assertIn("external 'c' name 'openat'", self.nar)
        self.assertIn("external 'c' name 'mkdirat'", self.nar)
        self.assertIn("external 'c' name 'symlinkat'", self.nar)
        self.assertIn("O_DIRECTORY or O_NOFOLLOW", self.nar)
        self.assertIn("O_EXCL or O_NOFOLLOW", self.nar)
        self.assertIn("UnpackNodeAt(S, NodeFD, EntryName", self.nar)

    def test_unix_unpack_never_creates_files_by_rechecked_path(self) -> None:
        block = self.nar.split("procedure UnpackNodeAt", 1)[1].split("{$ENDIF}", 1)[0]
        self.assertIn("BazarOpenAt(ParentFD, PChar(Name)", block)
        self.assertIn("BazarFChmod(FileFD", block)
        self.assertNotIn("TFileStream.Create(Path, fmCreate)", block)
        self.assertNotIn("fpChmod(Path", block)

    def test_parent_path_is_walked_without_following_symlinks(self) -> None:
        block = self.nar.split("function OpenDirectoryPathNoFollow", 1)[1].split("procedure WriteFDAll", 1)[0]
        self.assertIn("O_RDONLY or O_DIRECTORY or O_NOFOLLOW", block)
        self.assertIn("BazarOpenAt(Result, PChar(Part)", block)

    def test_staging_is_private_at_creation(self) -> None:
        block = self.manager.split("function CreateStageDir", 1)[1].split("{ True: встановлено", 1)[0]
        self.assertIn("fpMkdir(PChar(Candidate), &700)", block)
        self.assertIn("if CreateDir(Candidate) then", block)

    def test_non_unix_fallback_remains_explicit(self) -> None:
        self.assertIn("{$IFNDEF UNIX}", self.nar)
        self.assertIn("UnpackNodePath(S,", self.nar)


if __name__ == "__main__":
    unittest.main()
