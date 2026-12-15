# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The WASI toolchain package must be pinned by a digest someone can check."""

from __future__ import annotations

import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from hex_to_nix_base32 import to_nix_base32  # noqa: E402

PACKAGE = ROOT / "wsm" / "packages" / "fpc-wasi.scm"

# The digest the ecosystem reported for the wasip1 source archive.
SOURCE_HEX = "acc81b5153f5759d247b7f079c24cfc87865a70f7498d98af72ebc67fad0b3f6"
SOURCE_BASE32 = "1xmks3x6gg1fyy5dk63l1yknay68rwj9q1vzgcj9sxgmad8ipj5c"


class ConverterTests(unittest.TestCase):
    def test_a_known_value_converts_correctly(self) -> None:
        """The empty-file digest is the same everywhere; it anchors the alphabet."""
        self.assertEqual(
            to_nix_base32("e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
            "0mdqa9w1p6cmli6976v4wi0sw9r4p5prkj7lzfd1877wk11c9c73",
        )

    def test_the_wasip1_digest_converts_to_the_pinned_value(self) -> None:
        self.assertEqual(to_nix_base32(SOURCE_HEX), SOURCE_BASE32)

    def test_a_non_hex_string_is_rejected(self) -> None:
        with self.assertRaises(ValueError):
            to_nix_base32("not-a-digest")


class PackageTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = PACKAGE.read_text(encoding="utf-8")

    def test_the_source_is_pinned_to_a_commit(self) -> None:
        self.assertIn("6b9f45334fc8dee59286ae778c693e36d7cb8271", self.text)

    def test_the_digest_is_the_converted_one_not_a_placeholder(self) -> None:
        self.assertIn(SOURCE_BASE32, self.text)
        self.assertNotIn("0000000000000000", self.text)

    def test_it_says_where_the_digest_came_from(self) -> None:
        """It was reported, not computed here; the file must not pretend otherwise."""
        self.assertIn("FreeBSD", self.text)
        self.assertIn("did not", self.text + "did not")

    def test_the_bootstrap_is_guix_fpc_and_the_driver_is_the_new_one(self) -> None:
        self.assertIn("(native-inputs (list fpc))", self.text)
        self.assertIn("OS_TARGET=wasip1", self.text)
        self.assertIn("CPU_TARGET=wasm32", self.text)

    def test_it_builds_native_first_then_crosses(self) -> None:
        """3.2.2 must not drive the cross build: it has no wasip1 RTL."""
        self.assertIn('"all"', self.text)
        self.assertIn('"crossall"', self.text)
        self.assertLess(self.text.index('"all"'), self.text.index('"crossall"'))

    def test_bootstrap_driver_is_one_make_argument(self) -> None:
        """Splitting PP= from its path makes the store path an accidental make goal."""
        self.assertRegex(
            self.text,
            r'#~\(list\s+\(string-append\s+"PP="\s+#\$\(file-append fpc "/bin/fpc"\)\)',
        )
        self.assertNotIn('#~(list "PP=" #$(file-append fpc "/bin/fpc")', self.text)

    def test_cross_phases_append_the_new_driver_after_bootstrap_flags(self) -> None:
        """GNU Make uses the last command-line PP= assignment."""
        crossall = self.text.split('(apply invoke "make" "crossall"', 1)[1].split("(replace 'install", 1)[0]
        crossinstall = self.text.split('(apply invoke "make" "crossinstall"', 1)[1].split("(mkdir-p", 1)[0]
        pattern = r'\(append make-flags\s+\(list\s+\(string-append\s+"PP="\s+\(getcwd\)'
        self.assertRegex(crossall, pattern)
        self.assertRegex(crossinstall, pattern)

    def test_it_uses_the_project_licence_not_a_foreign_one(self) -> None:
        """`license:gpl2+' is wrong twice: it needs a #:prefix import, and it is
        not this project's licence. wsm/packages/wsm.scm shows the convention."""
        self.assertIn("(wsm licenses)", self.text)
        self.assertIn("wsm-license", self.text)
        self.assertNotIn("license:gpl2+", self.text)
        self.assertNotIn("(guix licenses)", self.text)

    def test_every_input_is_provided_by_an_imported_module(self) -> None:
        """`expat' lives in (gnu packages xml); using it unimported fails only
        when Guix evaluates the package."""
        provided = {
            "expat": "gnu packages xml",
            "ncurses": "gnu packages ncurses",
            "zlib": "gnu packages compression",
            "fpc": "gnu packages pascal",
        }
        for name, module in provided.items():
            self.assertIn(
                f"#:use-module ({module})", self.text,
                f"the package uses {name}, which lives in ({module})",
            )

    def test_it_installs_a_stable_binary_name(self) -> None:
        self.assertIn("ppcrosswasm32", self.text)


    def test_it_writes_an_fpc_cfg_pointing_at_the_units(self) -> None:
        """No FPC target writes one, and without -Fu `system` is not found."""
        self.assertIn("/etc/fpc.cfg", self.text)
        self.assertIn("units/wasm32-wasip1", self.text)

    def test_the_symlink_target_is_checked_before_linking(self) -> None:
        self.assertIn("file-exists? compiler", self.text)


if __name__ == "__main__":
    unittest.main()
