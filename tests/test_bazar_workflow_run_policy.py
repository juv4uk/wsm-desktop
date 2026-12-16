# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The package manager has its own FPC job, independent of the system build."""

from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "fpc-build.yml"


def _text() -> str:
    return WORKFLOW.read_text(encoding="utf-8")


class BazarJobPolicy(unittest.TestCase):
    def test_workflow_exists(self) -> None:
        self.assertTrue(WORKFLOW.is_file(), "FPC build workflow відсутній")

    def test_bazar_job_is_independent(self) -> None:
        text = _text()
        jobs = text.split("\njobs:\n", 1)[1]
        self.assertIn("\n  bazar:\n", jobs)
        build_job = jobs.split("\n  build:\n", 1)[1].split("\n  bazar:\n", 1)[0]
        bazar = jobs.split("\n  bazar:\n", 1)[1]
        self.assertNotIn("Bazar package manager integration tests", build_job)
        self.assertIn("name: Bazar package manager (Free Pascal 3.2.2)", bazar)
        self.assertNotIn("needs: build", bazar)
        self.assertIn("make -C tools/pascal bazar", bazar)
        self.assertIn("tools/pascal/bazar test", bazar)
        self.assertIn("tools/pascal/bazar narinfo-test", bazar)
        self.assertIn("Bazar narinfo signature compatibility tests", bazar)
        self.assertIn("Bazar trust receipt tests", bazar)

    def test_bazar_job_uses_the_pinned_fpc_compiler(self) -> None:
        text = _text()
        jobs = text.split("\njobs:\n", 1)[1]
        bazar = jobs.split("\n  bazar:\n", 1)[1]
        self.assertIn("fp-compiler-3.2.2", bazar)
        self.assertIn('test "$(fpc -iV)" = "3.2.2"', bazar)
        self.assertNotIn("apt-get install -y guix", bazar)
        self.assertNotIn("guix time-machine", bazar)



if __name__ == "__main__":
    unittest.main()
