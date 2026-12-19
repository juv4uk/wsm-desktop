# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""WASI evidence comes from the direct, pinned FPC cross-compiler workflow."""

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
LEGACY = ROOT / ".github" / "workflows" / "wasi-smoke.yml"
ACTIVE = ROOT / ".github" / "workflows" / "fpc-wasi-build.yml"


class WorkflowTests(unittest.TestCase):
    def test_obsolete_presence_only_workflow_is_retired(self) -> None:
        self.assertFalse(LEGACY.exists(), "obsolete WASI compiler-presence witness is still active")

    def test_active_wasi_workflow_builds_with_upstream_fpc(self) -> None:
        text = _wsm_text(ACTIVE)
        self.assertIn("name: FPC WASI build", text)
        self.assertIn("wasm32-wasip1/fpc-3.3.1.wasm32-wasip1.", text)
        self.assertIn("ppcrosswasm32", text)
        self.assertIn("Build every module that is declared conformant", text)
        self.assertIn("Run a byte-exact witness", text)
        self.assertIn("--runtime wasmtime --runtime-version 51.0.0", text)

    def test_active_wasi_workflow_does_not_use_guix(self) -> None:
        text = _wsm_text(ACTIVE)
        for forbidden in ("guix time-machine", "guix-daemon", "apt-get install -y guix"):
            self.assertNotIn(forbidden, text)


if __name__ == "__main__":
    unittest.main()
