# SPDX-License-Identifier: LicenseRef-Volnist
"""Deterministic tests for the CPU framebuffer scanout conversion (#948).

The Pascal harness only renders into an ordinary memory buffer. It never opens
/dev/fb0, changes a display mode, or requires a graphics device.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UI = ROOT / "ui"


def find_fpc() -> str | None:
    configured = os.environ.get("FPC")
    if configured:
        executable = shutil.which(configured)
        if executable:
            return executable
    return shutil.which("fpc")


class UiFramebufferTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.fpc = find_fpc()
        cls.exe: Path | None = None
        if cls.fpc is None:
            return

        build = Path(cls.tmp.name) / "build"
        build.mkdir()
        exe = build / ("ui-fb-render-test.exe" if os.name == "nt" else "ui-fb-render-test")
        result = subprocess.run(
            [
                cls.fpc,
                "-Mobjfpc",
                "-Sh",
                "-O2",
                "-vewn",
                f"-FU{build}",
                f"-Fu{UI / 'src'}",
                f"-o{exe}",
                str(UI / "tests" / "fb_render_selftest.lpr"),
            ],
            capture_output=True,
            text=True,
            cwd=cls.tmp.name,
        )
        if result.returncode != 0:
            raise AssertionError("збирання framebuffer harness не вдалося:\n" + result.stdout + result.stderr)
        cls.exe = exe

    def test_framebuffer_conversion_harness(self) -> None:
        if self.exe is None:
            self.skipTest("Free Pascal не знайдено: framebuffer harness пропущено")
        result = subprocess.run(
            [str(self.exe)],
            capture_output=True,
            text=True,
            cwd=self.tmp.name,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn(
            "PASS: framebuffer packing, stride, scaling, centering and refusal cases",
            result.stdout,
        )


if __name__ == "__main__":
    unittest.main()
