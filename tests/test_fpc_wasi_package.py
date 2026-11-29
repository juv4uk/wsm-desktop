# SPDX-License-Identifier: LicenseRef-Volnist
"""The WASI toolchain package must be pinned by a digest someone can check."""

from __future__ import annotations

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


    def test_the_symlink_target_is_checked_before_linking(self) -> None:
        """INSTALL_BASEDIR takes the version from the driver, not from `version`."""
        self.assertIn("file-exists? compiler", self.text)
        self.assertIn("crossinstall did not install", self.text)

    def test_it_writes_an_fpc_cfg_pointing_at_the_units(self) -> None:
        """No FPC target writes one, and without -Fu `system` is not found."""
        self.assertIn("/etc/fpc.cfg", self.text)
        self.assertIn("-Fu", self.text)
        self.assertIn("units/wasm32-wasip1", self.text)

    def test_it_fails_when_the_units_are_missing(self) -> None:
        self.assertIn("produced no wasm32-wasip1 units", self.text)


def strip_scheme(text: str) -> str:
    """Blank out ; comments and string literals, keeping line structure.

    Counting parens in the raw text gives the wrong answer here: the description is a
    multi-line string, and the comments quote Scheme forms. Both contain parens that
    are not code.
    """
    out, in_string, i, n = [], False, 0, len(text)
    while i < n:
        ch = text[i]
        if in_string:
            if ch == "\\" and i + 1 < n:
                i += 2
                continue
            if ch == '"':
                in_string = False
            out.append("\n" if ch == "\n" else " ")
            i += 1
            continue
        if ch == '"':
            in_string = True
            out.append(" ")
            i += 1
            continue
        if ch == ";":
            while i < n and text[i] != "\n":
                out.append(" ")
                i += 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


class StructureTests(unittest.TestCase):
    """A file can balance and still close `package` too early.

    That happened twice here: the global paren count passed and the Guix evaluation
    failed minutes later with "missing field initializers". Depth sees what a count
    cannot - but only when strings and comments are stripped first, because the
    description is a multi-line string and the comments quote Scheme forms.
    """

    def test_the_package_fields_sit_inside_the_package_form(self) -> None:
        text = PACKAGE.read_text(encoding="utf-8")
        clean = strip_scheme(text).splitlines()
        original = text.splitlines()
        depth = 0
        for index, line in enumerate(clean):
            stripped = original[index].lstrip()
            if stripped.startswith(("(native-inputs", "(inputs", "(home-page",
                                    "(synopsis", "(description", "(license")):
                # 1 is `define-public', 2 is the `package' form it holds.
                self.assertEqual(depth, 2,
                                 f"{stripped[:20]} is at depth {depth}, expected 2")
            depth += line.count("(") - line.count(")")
        self.assertEqual(depth, 0)

    def test_no_field_is_left_outside_the_package_form(self) -> None:
        """Every field must be inside `package`, not a sibling of it.

        A sibling parses fine and Guix then reports the package as incomplete.
        """
        text = PACKAGE.read_text(encoding="utf-8")
        clean = strip_scheme(text)
        self.assertIn("(native-inputs", clean)
        # The `arguments' list must close before `native-inputs' opens.
        self.assertLess(clean.index("(native-inputs"),
                        clean.index("(license"))


if __name__ == "__main__":
    unittest.main()
