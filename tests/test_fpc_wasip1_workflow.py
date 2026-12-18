# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The active WASI check is the direct FPC toolchain, not a Guix package job."""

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
LEGACY = ROOT / ".github" / "workflows" / "fpc-wasip1.yml"
ACTIVE = ROOT / ".github" / "workflows" / "fpc-wasi-build.yml"


class FpcWasiWorkflowTests(unittest.TestCase):
    def test_guix_bootstrap_workflow_is_retired(self) -> None:
        self.assertFalse(LEGACY.exists(), "the Guix-based WASI toolchain job must be retired")

    def test_the_active_job_builds_and_runs_a_real_wasip1_module(self) -> None:
        text = read_source_text(ACTIVE)
        self.assertIn("name: FPC WASI build", text)
        self.assertIn("Build a real wasm32-wasip1 module with FPC", text)
        self.assertIn("wasm32-wasip1/fpc-3.3.1.wasm32-wasip1.", text)
        self.assertIn("ppcrosswasm32", text)
        self.assertIn("wasmtime", text)
        self.assertIn("wsm_partition", text)
        self.assertIn("wsm_partition.witness.json", text)

    def test_the_active_job_does_not_install_or_run_guix(self) -> None:
        text = read_source_text(ACTIVE)
        for forbidden in (
            "apt-get install -y guix",
            "guix time-machine",
            "guix-daemon",
            "guix build",
        ):
            self.assertNotIn(forbidden, text)


if __name__ == "__main__":
    unittest.main()
