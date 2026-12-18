# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""WASI evidence comes from the direct, pinned FPC cross-compiler workflow."""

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
LEGACY = ROOT / ".github" / "workflows" / "wasi-smoke.yml"
ACTIVE = ROOT / ".github" / "workflows" / "fpc-wasi-build.yml"


class WorkflowTests(unittest.TestCase):
    def test_obsolete_presence_only_workflow_is_retired(self) -> None:
        self.assertFalse(LEGACY.exists(), "obsolete WASI compiler-presence witness is still active")

    def test_active_wasi_workflow_builds_with_upstream_fpc(self) -> None:
        text = read_source_text(ACTIVE)
        self.assertIn("name: FPC WASI build", text)
        self.assertIn("wasm32-wasip1/fpc-3.3.1.wasm32-wasip1.", text)
        self.assertIn("ppcrosswasm32", text)
        self.assertIn("Build every module that is declared conformant", text)
        self.assertIn("Run a byte-exact witness", text)
        self.assertIn("--runtime wasmtime --runtime-version 51.0.0", text)

    def test_active_wasi_workflow_does_not_use_guix(self) -> None:
        text = read_source_text(ACTIVE)
        for forbidden in ("guix time-machine", "guix-daemon", "apt-get install -y guix"):
            self.assertNotIn(forbidden, text)


if __name__ == "__main__":
    unittest.main()
