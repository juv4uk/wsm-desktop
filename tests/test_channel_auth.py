# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The channel artefact inventory is implemented and tested by native FPC."""

from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "tools" / "pascal" / "wsm_channel_artifacts.pas"
FPC_WORKFLOW = ROOT / ".github" / "workflows" / "fpc-build.yml"


class NativeChannelArtifactReporterTests(unittest.TestCase):
    def test_reporter_is_native_pascal_with_an_executable_selftest(self) -> None:
        source = SOURCE.read_text(encoding="utf-8")
        self.assertIn("program wsm_channel_artifacts;", source)
        self.assertIn("function SelfTest", source)
        self.assertIn("State.AuthenticationStatus := 'unknown by design';", source)
        self.assertIn("State.AuthenticationStatus = 'unknown by design'", source)
        self.assertIn("authenticated: ', State.AuthenticationStatus", source)

    def test_fpc_workflow_runs_the_reporter_and_its_selftest(self) -> None:
        workflow = FPC_WORKFLOW.read_text(encoding="utf-8")
        self.assertIn("make -C tools/pascal wsm-channel-artifacts-selftest", workflow)
        self.assertIn("tools/pascal/wsm-channel-artifacts .", workflow)

    def test_python_channel_reporter_is_not_used_by_any_runner(self) -> None:
        workflow_sources = [
            path.read_text(encoding="utf-8")
            for path in (ROOT / ".github" / "workflows").glob("*.yml")
        ]
        workflow_text = "\n".join(workflow_sources)
        self.assertNotIn("check_channel_auth.py", workflow_text)
        self.assertFalse((ROOT / "scripts" / "check_channel_auth.py").exists())

    def test_foreign_distro_installer_remains_upstream_owned(self) -> None:
        upstreams = (ROOT / "docs" / "UPSTREAMS.md").read_text(encoding="utf-8")
        self.assertIn("https://guix.gnu.org/guix-install.sh", upstreams)
        self.assertFalse((ROOT / "scripts" / "install-guix.sh").exists())
        self.assertFalse((ROOT / ".github" / "workflows" / "guix-installer.yml").exists())


if __name__ == "__main__":
    unittest.main()
