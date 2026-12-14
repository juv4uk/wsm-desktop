# SPDX-License-Identifier: LicenseRef-Volnist
"""Компілює й запускає self-test моделі інсталятора, якщо доступний FPC."""
from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UI = ROOT / "ui"


class InstallerModelPascalTests(unittest.TestCase):
    def test_pascal_model_selftest(self) -> None:
        fpc = shutil.which(os.environ.get("FPC", "fpc"))
        if fpc is None:
            self.skipTest("FPC не знайдено: Pascal-компіляцію виконує окремий CI workflow")

        with tempfile.TemporaryDirectory(prefix="wsm-installer-model-") as tmp:
            build = Path(tmp) / "units"
            build.mkdir()
            exe = Path(tmp) / (
                "wsm_install_steps_selftest.exe" if os.name == "nt"
                else "wsm_install_steps_selftest"
            )
            command = [
                fpc, "-Mobjfpc", "-Sh", "-O2", "-vewn",
                f"-Fu{UI / 'src'}", f"-FU{build}", f"-o{exe}",
                str(UI / "tests" / "wsm_install_steps_selftest.lpr"),
            ]
            compiled = subprocess.run(
                command, capture_output=True, text=True, cwd=tmp, check=False
            )
            self.assertEqual(
                compiled.returncode, 0, compiled.stdout + compiled.stderr
            )

            result = subprocess.run(
                [str(exe), "--selftest"],
                capture_output=True, text=True, cwd=tmp, check=False
            )
            output = result.stdout + result.stderr
            self.assertEqual(result.returncode, 0, output)
            self.assertIn("RESULT: PASS", output)
            self.assertNotIn("FAIL ", output)


if __name__ == "__main__":
    unittest.main()
