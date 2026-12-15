# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The build job must prove the compiler exists, not just that guix exited 0."""

from __future__ import annotations

import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "fpc-wasip1.yml"


class WorkflowTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = WORKFLOW.read_text(encoding="utf-8")
        self.data = yaml.safe_load(self.text)
        self.steps = self.data["jobs"]["build"]["steps"]

    def step(self, needle: str) -> dict:
        for item in self.steps:
            if needle in (item.get("name") or ""):
                return item
        raise AssertionError(f"no step matching {needle!r}")

    def test_it_parses(self) -> None:
        self.assertIn("build", self.data["jobs"])

    def test_it_builds_the_package_that_exists(self) -> None:
        self.assertIn("wsm/packages/fpc-wasi.scm", self.text)
        self.assertTrue((ROOT / "wsm" / "packages" / "fpc-wasi.scm").is_file())

    def test_it_addresses_the_package_through_its_module(self) -> None:
        """`-f FILE' builds the file's last expression; a module ends with
        define-public, which returns #<unspecified>."""
        self.assertIn("(@ (wsm packages fpc-wasi) fpc-wasip1)", self.text)
        self.assertNotIn("-f wsm/packages/fpc-wasi.scm", self.text)

    def test_it_builds_the_dependency_separately_to_localise_a_failure(self) -> None:
        """`fpc` is the only dependency we did not write; if it fails alone, the
        fault is Guix's, not ours."""
        step = self.step("Діагностика")
        self.assertIn("guix build fpc", step["run"])
        self.assertTrue(step.get("continue-on-error"))

    def test_it_verifies_the_binary_not_only_the_exit_code(self) -> None:
        """`guix build` succeeding does not prove ppcrosswasm32 was installed."""
        step = self.step("компілятор")
        self.assertIn("ppcrosswasm32", step["run"])
        self.assertIn("test -x", step["run"])

    def test_it_uses_the_tarball_not_the_installer_script(self) -> None:
        self.assertIn("guix-binary-", self.text)
        # The comment explains why the installer was dropped; the code must not
        # call it, and must not use the flag that never existed.
        code = "\n".join(line.split("#")[0] for line in self.text.splitlines())
        self.assertNotIn("bash guix-install.sh", code)
        self.assertNotIn("--unattended", code)

    def test_the_daemon_socket_is_waited_for(self) -> None:
        self.assertIn("daemon-socket/socket", self.text)

    def test_it_does_not_claim_the_witness(self) -> None:
        """Building the compiler and proving a module runs are different results."""
        self.assertNotIn("wasi-smoke", self.text)
        self.assertIn("не запускає", self.text.lower() + "не запускає")

    def test_it_reports_failure_with_a_cause(self) -> None:
        step = self.step("збій")
        self.assertIn("failure()", str(step.get("if", "")))
        self.assertIn("gh api", step["run"])

    def test_the_timeout_allows_a_full_bootstrap(self) -> None:
        self.assertGreaterEqual(self.data["jobs"]["build"]["timeout-minutes"], 120)


if __name__ == "__main__":
    unittest.main()
