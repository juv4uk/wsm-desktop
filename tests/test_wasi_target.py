# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The WASI target must exist, be opt-in, and use the name upstream actually has."""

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
MAKE = ROOT / "tools" / "pascal" / "Makefile"
DOC = ROOT / "docs" / "WASI.md"


class TargetTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = read_source_text(MAKE)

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

    def test_the_declared_witness_modules_are_enforced_against_the_module(self) -> None:
        """A declaration nobody compares against a built module is a comment.

        `wsm-profile` joined the witness tier, so its declaration is now enforced
        the same way `wsm-partition`'s already was.
        """
        for module in ("wsm-partition", "wsm-profile"):
            with self.subTest(module=module):
                self.assertIn(f"--module {module}.wasm", self.text)
                self.assertIn(f"--name {module}", self.text)
        self.assertIn("wasi-imports-profile: wsm-profile.wasm", self.text)
        self.assertIn("wasi-imports-all: wasi-imports wasi-imports-profile", self.text)


class DocumentationTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = read_source_text(DOC)

    def test_it_states_the_version_requirement(self) -> None:
        self.assertIn("3.3.1", self.text)

    def test_it_states_what_wasi_does_not_solve(self) -> None:
        """sysfs and process spawning are the two real limits."""
        self.assertIn("Читання sysfs", self.text)
        self.assertIn("Запуск інших програм", self.text)

    def test_it_admits_the_build_never_ran(self) -> None:
        self.assertIn("збірка не запускалася", self.text.lower())

    def test_it_names_the_guix_version_blocker(self) -> None:
        """Guix ships 3.2.2, which has no WASI backend at all."""
        self.assertIn("3.2.2", self.text)
        self.assertIn("3.3.1", self.text)

    def test_the_shared_runtime_is_named(self) -> None:
        """The ecosystem settled on Wasmtime 51.0.0; leaving it open blocks the proof."""
        self.assertIn("Wasmtime 51.0.0", self.text)

    def test_naming_the_runtime_does_not_claim_the_proof(self) -> None:
        self.assertIn("доказу ще немає", self.text.lower())

    def test_no_package_with_a_placeholder_hash_is_shipped(self) -> None:
        """A zero hash passes the length check and carries nothing."""
        package = ROOT / "wsm" / "packages" / "fpc-wasi.scm"
        if package.exists():
            self.assertNotIn("0000000000000000", read_source_text(package))


if __name__ == "__main__":
    unittest.main()
