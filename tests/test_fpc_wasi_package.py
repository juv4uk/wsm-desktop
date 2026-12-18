# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""WASI compiler acquisition is an upstream FPC toolchain, not a Guix package."""

from pathlib import Path
import unittest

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
WORKFLOW = ROOT / ".github" / "workflows" / "fpc-wasi-build.yml"
LEGACY_RECIPE = ROOT / "wsm" / "packages" / "fpc-wasi.scm"


class FpcWasiToolchainTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = read_source_text(WORKFLOW)

    def test_the_active_workflow_fetches_the_wasip1_target(self) -> None:
        self.assertIn(
            "https://downloads.freepascal.org/fpc/snapshot/trunk/wasm32-wasip1/"
            "fpc-3.3.1.wasm32-wasip1.built.on.x86_64-linux.tar.gz",
            self.text,
        )
        self.assertIn("ppcrosswasm32", self.text)
        self.assertIn("FPCUNITROOT", self.text)

    def test_the_workflow_proves_compilation_and_execution(self) -> None:
        self.assertIn("Build every module that is declared conformant", self.text)
        self.assertIn("Check the modules against the shared profile", self.text)
        self.assertIn("Run a byte-exact witness", self.text)
        self.assertIn("--runtime wasmtime --runtime-version 51.0.0", self.text)

    def test_no_guix_bootstrap_or_store_package_is_used(self) -> None:
        for forbidden in (
            "apt-get install -y guix",
            "guix time-machine",
            "guix-daemon",
            "guix build",
            "wsm/packages/fpc-wasi.scm",
        ):
            self.assertNotIn(forbidden, self.text)

    def test_legacy_recipe_is_not_part_of_the_active_workflow(self) -> None:
        self.assertTrue(LEGACY_RECIPE.is_file(), "historical source recipe remains available")
        self.assertNotIn("fpc-wasi.scm", self.text)


if __name__ == "__main__":
    unittest.main()
