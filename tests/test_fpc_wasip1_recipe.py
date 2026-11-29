# SPDX-License-Identifier: LicenseRef-Volnist
"""The FPC WASI recipe must not look finished while it is not.

`tools/guix/fpc-wasip1.scm` cannot be built here: there is no Guix and no FPC in this
environment. What can be checked is that the file is honest about that - that the
hash is a visible placeholder rather than a plausible-looking number, that the pin is
recorded, and that the reasoning which produced the pin is written down next to it.

A recipe whose placeholder hash is quietly a wrong real hash is worse than one with
zeros: the first fails at fetch with a message anyone can act on, the second fails
later and looks like a different problem.
"""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
RECIPE = ROOT / "tools" / "guix" / "fpc-wasip1.scm"


class RecipeHonestyTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = RECIPE.read_text(encoding="utf-8")

    def test_the_recipe_exists(self) -> None:
        self.assertTrue(RECIPE.is_file())

    def test_the_hash_is_a_visible_placeholder(self) -> None:
        """All zeros, not something that looks like a real base32 digest."""
        self.assertIn('(base32 "0000000000000000000000000000000000000000000000000000")',
                      self.text)

    def test_the_hash_placeholder_comes_with_the_command_to_replace_it(self) -> None:
        self.assertIn("guix hash --exclude-vcs --serializer=nar", self.text)

    def test_the_pin_is_recorded(self) -> None:
        self.assertIn("526324253153", self.text)

    def test_it_says_it_was_never_built(self) -> None:
        self.assertIn("has never been built", self.text)

    def test_it_records_why_the_snapshot_was_rejected(self) -> None:
        """The next reader must not re-litigate the decision from scratch."""
        for phrase in ("snapshot", "11fa6d51", "404"):
            with self.subTest(phrase=phrase):
                self.assertIn(phrase, self.text)

    def test_it_does_not_install_a_second_native_compiler(self) -> None:
        """Two `fpc` binaries in one profile is a PATH-order bug waiting to happen."""
        self.assertIn("crossinstall", self.text)
        self.assertNotIn('"install"', self.text.split("(replace 'install")[0].split("(replace 'build")[-1])

    def test_it_writes_an_fpc_cfg(self) -> None:
        """No target in the tree produces one, and without it `system` is not found.

        `samplecfg` is installed only when CROSSINSTALL is unset, and it is never run.
        """
        self.assertIn("fpc.cfg", self.text)
        self.assertIn("call-with-output-file", self.text)

    def test_it_records_the_silent_bootstrap_risk(self) -> None:
        """The version check is wrapped in `ifndef CROSSCOMPILE` upstream.

        A wrong native compiler therefore passes the check and fails much later inside
        compiler/pp.pas, which reads as an unrelated problem.
        """
        self.assertIn("CROSSCOMPILE", self.text)

    def test_it_fails_when_units_are_missing(self) -> None:
        """A cross compiler without its unit path cannot find `system`."""
        self.assertIn("units/wasm32-wasip1", self.text)
        self.assertIn("error", self.text)


if __name__ == "__main__":
    unittest.main()
