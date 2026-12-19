# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The hosted runner boundary stays native: FPC, Bazar and shell only."""

from __future__ import annotations

from pathlib import Path
import re
import unittest

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOWS = ROOT / ".github" / "workflows"


class CiParityTests(unittest.TestCase):
    """Local policy test: all hosted workflows must remain Python/AWK free."""

    def test_the_legacy_generic_python_workflow_is_absent(self) -> None:
        self.assertFalse((WORKFLOWS / "ci.yml").exists())

    def test_each_hosted_workflow_has_no_python_or_awk_commands(self) -> None:
        forbidden_python = re.compile(r"(?m)^\s*(?:python(?:3(?:\.\d+)?)?|pypy3?)\b")
        forbidden_awk = re.compile(r"(?m)^\s*(?:awk|gawk|mawk)\b|\|\s*(?:awk|gawk|mawk)\b")
        for path in sorted(WORKFLOWS.glob("*.yml")):
            text = path.read_text(encoding="utf-8", errors="surrogateescape")
            self.assertNotIn("actions/setup-python", text, path.name)
            document = yaml.load(text, Loader=yaml.BaseLoader) or {}
            for job_name, job in (document.get("jobs") or {}).items():
                for step in job.get("steps", []):
                    command = step.get("run", "") or ""
                    command = "\n".join(
                        line for line in command.splitlines()
                        if not line.lstrip().startswith("#")
                    )
                    with self.subTest(workflow=path.name, job=job_name,
                                      step=step.get("name", "")):
                        self.assertIsNone(forbidden_python.search(command))
                        self.assertIsNone(forbidden_awk.search(command))

    def test_native_runner_guard_checks_all_active_workflows(self) -> None:
        guard = (WORKFLOWS / "native-runner-guard.yml").read_text(encoding="utf-8", errors="surrogateescape")
        self.assertIn("pull_request:", guard)
        self.assertIn("bash scripts/check-runner-runtime.sh", guard)
        self.assertIn("bash tests/test-runner-runtime.sh", guard)
        self.assertIn("sh scripts/check-python-budget.sh", guard)
        self.assertIn("sh tests/test-channel-auth.sh", guard)
        self.assertIn("sh scripts/check-channel-auth.sh .", guard)

    def test_wasi_witness_helper_uses_bash_builtins_not_awk(self) -> None:
        source = (ROOT / "scripts" / "wasi-smoke.sh").read_text(encoding="utf-8", errors="surrogateescape")
        executable = "\n".join(
            line for line in source.splitlines()
            if not line.lstrip().startswith("#")
        )
        self.assertIn("read -r diff_byte _ <<<", executable)
        self.assertNotRegex(executable, r"\b(?:awk|gawk|mawk)\b")

    def test_native_fpc_and_bazar_workflows_remain_present(self) -> None:
        required = (
            "bazar.yml",
            "fpc-build.yml",
            "fpc-package.yml",
            "fpc-wasi-build.yml",
            "native-runner-guard.yml",
            "ui-core.yml",
        )
        for name in required:
            with self.subTest(workflow=name):
                self.assertTrue((WORKFLOWS / name).is_file())


if __name__ == "__main__":
    unittest.main()
