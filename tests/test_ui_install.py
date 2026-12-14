# SPDX-License-Identifier: LicenseRef-Volnist
"""Статичні контракти нативного модуля інсталятора Вишні."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UI = ROOT / "ui" / "src"


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def without_pascal_comments(source: str) -> str:
    source = re.sub(r"\{.*?\}", "", source, flags=re.S)
    return re.sub(r"\(\*.*?\*\)", "", source, flags=re.S)


class InstallerModelTests(unittest.TestCase):
    def setUp(self) -> None:
        self.model = without_pascal_comments(read(UI / "vy_install.pas"))

    def test_downstream_requires_fresh_report_and_exact_validated_profile(self) -> None:
        gate = self.model.split(
            "function InstallerEvidenceAllowsDownstream", 1
        )[1].split("procedure InstallerRefresh", 1)[0]
        for item in (
            "Evidence.ReportPresent",
            "Evidence.ReportFresh",
            "Evidence.ProfileSelected",
            "Evidence.ProfileState = ipsValidated",
            "Evidence.ProfileMatchesReport",
        ):
            with self.subTest(item=item):
                self.assertIn(item, gate)

    def test_partition_and_consent_require_target_and_read_only_plan(self) -> None:
        body = self.model.split(
            "function InstallerStepAvailable", 1
        )[1].split("function InstallerStepDisabledReason", 1)[0]
        for item in ("TargetIdentityCaptured", "PlanPreviewAvailable"):
            with self.subTest(item=item):
                self.assertIn(item, body)
        consent = body.split("isConsentPreview:", 1)[1].split("else", 1)[0]
        for item in ("PlanDigest", "ConsentStepDigest", "ConsentStepPurpose"):
            with self.subTest(item=item):
                self.assertIn(item, consent)

    def test_preview_only_is_unconditional_and_apply_is_not_a_command(self) -> None:
        refresh = self.model.split(
            "procedure InstallerRefresh", 1
        )[1].split("procedure InstallerEvidenceClear", 1)[0]
        self.assertIn("State.PreviewOnly := True", refresh)
        self.assertNotIn("icApply", self.model)
        self.assertNotIn("InstallerApply", self.model)
        for forbidden in ("ExecuteProcess", "TProcess", "fpOpen(", "fpWrite("):
            with self.subTest(forbidden=forbidden):
                self.assertNotIn(forbidden.lower(), self.model.lower())

    def test_three_evidence_categories_and_provenance_are_preserved(self) -> None:
        for item in (
            "ConfirmedCount", "KnownLimitationsCount", "NotAssessedCount",
            "ConfirmedDetails", "KnownLimitationsDetails", "NotAssessedDetails",
            "ReportId", "ReportSchemaVersion", "ProfileSourceDigest",
            "ProfileMatchDetails", "PlanDigest", "ConsentStepDigest",
        ):
            with self.subTest(item=item):
                self.assertIn(item, self.model)

    def test_disabled_transitions_explain_missing_evidence(self) -> None:
        self.assertIn("function InstallerStepDisabledReason", self.model)
        self.assertIn("function InstallerCommandEnabled", self.model)
        for phrase in (
            "застарів", "профіль не обрано", "не збігається",
            "неоднозначний", "ідентичність", "digest",
        ):
            with self.subTest(phrase=phrase):
                self.assertIn(phrase, self.model.lower())


class InstallerSystemIntegrationTests(unittest.TestCase):
    def setUp(self) -> None:
        self.view = without_pascal_comments(read(UI / "vy_install_view.pas"))
        self.shell = without_pascal_comments(read(UI / "vy_install_shell.pas"))
        self.runner = without_pascal_comments(read(UI / "vy_install_selftest.lpr"))

    def test_view_uses_native_controls_without_own_window_or_loop(self) -> None:
        for item in ("vy_ctrl", "TDialog", "DlgPaint", "DlgKey", "DlgClick"):
            with self.subTest(item=item):
                self.assertIn(item, self.view)
        for forbidden in (
            "WmAddDialog", "WmCreateWindow", "RunDesktop", "PollInput",
            "TApplication", "vy_proto", "ncurses", "pty", "TProcess",
        ):
            with self.subTest(forbidden=forbidden):
                self.assertNotIn(forbidden.lower(), self.view.lower())

    def test_shell_uses_system_window_menu_and_command_queue(self) -> None:
        for item in (
            "WmAddDialog", "WmAppReplaceMenu", "WmPostAppCmd",
            "WmTakeAppCmd", "WmCloseApp", "MiDisabled",
        ):
            with self.subTest(item=item):
                self.assertIn(item, self.shell)
        for forbidden in (
            "RunDesktop", "PollInput", "TApplication", "TProcess",
            "ExecuteProcess", "vy_proto", "ncurses", "pty",
        ):
            with self.subTest(forbidden=forbidden):
                self.assertNotIn(forbidden.lower(), self.shell.lower())

    def test_module_does_not_invent_shortcuts(self) -> None:
        combined = self.view + self.shell
        self.assertIn("installer.back", combined)
        self.assertIn("installer.next", combined)
        self.assertNotIn("Alt+N", combined)
        self.assertNotIn("Ctrl+N", combined)
        self.assertTrue((ROOT / "docs" / "UI-SHORTCUTS.md").is_file())
        self.assertTrue(
            (ROOT / "docs" / "decisions" / "0013-single-shortcut-standard.md").is_file()
        )

    def test_selftest_and_replay_cover_model_view_and_shell(self) -> None:
        for item in (
            "InstallerSelfTest", "InstallerViewSelfTest",
            "InstallerShellSelfTest", "--selftest", "--replay",
            "FrameFingerprint",
        ):
            with self.subTest(item=item):
                self.assertIn(item, self.runner)


if __name__ == "__main__":
    unittest.main()
