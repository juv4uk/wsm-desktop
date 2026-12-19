# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The active WASI check is the direct FPC toolchain, not a Guix package job."""

from pathlib import Path
import unittest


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
LEGACY = ROOT / ".github" / "workflows" / "fpc-wasip1.yml"
ACTIVE = ROOT / ".github" / "workflows" / "fpc-wasi-build.yml"


class FpcWasiWorkflowTests(unittest.TestCase):
    def test_guix_bootstrap_workflow_is_retired(self) -> None:
        self.assertFalse(LEGACY.exists(), "the Guix-based WASI toolchain job must be retired")

    def test_the_active_job_builds_and_runs_a_real_wasip1_module(self) -> None:
        text = _wsm_text(ACTIVE)
        self.assertIn("name: FPC WASI build", text)
        self.assertIn("Build a real wasm32-wasip1 module with FPC", text)
        self.assertIn("wasm32-wasip1/fpc-3.3.1.wasm32-wasip1.", text)
        self.assertIn("ppcrosswasm32", text)
        self.assertIn("wasmtime", text)
        self.assertIn("wsm_partition", text)
        self.assertIn("wsm_partition.witness.json", text)

    def test_the_active_job_does_not_install_or_run_guix(self) -> None:
        text = _wsm_text(ACTIVE)
        for forbidden in (
            "apt-get install -y guix",
            "guix time-machine",
            "guix-daemon",
            "guix build",
        ):
            self.assertNotIn(forbidden, text)


if __name__ == "__main__":
    unittest.main()
