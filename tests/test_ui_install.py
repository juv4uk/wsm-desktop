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

    def test_step_titles_match_the_six_step_ukrainian_contract(self) -> None:
        source = read(UI / "vy_install.pas")
        for title in (
            "Обладнання", "Профіль", "Ціль (диск)",
            "Розмітка (перегляд)", "Згода (перегляд)", "Підсумок",
        ):
            with self.subTest(title=title):
                self.assertIn(f"Result := '{title}'", source)

    def test_hardware_report_id_and_profile_gate_fail_closed(self) -> None:
        model = without_pascal_comments(read(UI / "vy_install.pas"))
        dialog = without_pascal_comments(read(UI / "vy_install_dlg.pas"))
        shell = without_pascal_comments(read(UI / "vy_install_shell.pas"))
        self.assertIn("(Trim(State.Evidence.ReportId) <> '')", model)
        self.assertIn("(Trim(Hw.ReportId) <> '')", dialog)
        self.assertIn("(Trim(Ev.ReportId) <> '')", dialog)
        self.assertIn("Звіт wsm-hwcheck не має ідентифікатора.", dialog)
        self.assertIn("'глобальне «Далі» вимкнено для звіту без ID'", shell)
        self.assertIn("'меню пояснює, чому звіт без ID заблоковано'", shell)
        self.assertIn("'черга команд не обходить gate звіту без ID'", shell)
        self.assertIn("InstallerStepAllowsNext", shell)
        handler = model[model.rindex("function InstallerHandleCommand"): ]
        next_handler = handler.split("icNext:", 1)[1].split("icCancel:", 1)[0]
        profile_branch = next_handler.split("isProfile:", 1)[1].split("isTarget:", 1)[0]
        self.assertIn("if not InstallerEvidenceAllowsDownstream(State.Evidence)", profile_branch)
        self.assertIn("Exit(False)", profile_branch)
        self.assertNotIn("State.Current := isSummary", profile_branch)

    def test_downstream_requires_fresh_report_and_exact_validated_profile(self) -> None:
        start = self.model.rindex("function InstallerEvidenceAllowsDownstream")
        end = self.model.index("procedure InstallerRefresh", start)
        gate = self.model[start:end]
        for item in (
            "Evidence.ReportPresent",
            "Evidence.ReportFresh",
            "Evidence.ProfileSelected",
            "Evidence.ProfileState = ipsValidated",
            "Evidence.ProfileMatchesReport",
        ):
            with self.subTest(item=item):
                self.assertIn(item, gate)

    def test_each_preview_step_enforces_its_own_hardware_and_target_gates(self) -> None:
        start = self.model.rindex("function InstallerStepAvailable")
        end = self.model.index("function InstallerStepDisabledReason", start)
        body = self.model[start:end]

        target = body.split("isTargetPreview:", 1)[1].split("isPartitionPreview:", 1)[0]
        self.assertIn("InstallerEvidenceAllowsDownstream(State.Evidence)", target)

        partition = body.split("isPartitionPreview:", 1)[1].split("isConsentPreview:", 1)[0]
        for item in (
            "InstallerEvidenceAllowsDownstream(State.Evidence)",
            "TargetIdentityCaptured",
            "PlanPreviewAvailable",
        ):
            with self.subTest(step="partition", item=item):
                self.assertIn(item, partition)

        consent = body.split("isConsentPreview:", 1)[1].split("else", 1)[0]
        for item in (
            "InstallerEvidenceAllowsDownstream(State.Evidence)",
            "TargetIdentityCaptured",
            "PlanPreviewAvailable",
            "PlanDigest",
            "ConsentStepPurpose",
            "ConsentStepDigest",
        ):
            with self.subTest(step="consent", item=item):
                self.assertIn(item, consent)

    def test_model_selftest_covers_target_evidence_gate(self) -> None:
        runner = without_pascal_comments(read(UI / "vy_install.pas"))
        start = runner.rindex("function InstallerSelfTest")
        selftest = runner[start:]
        for phrase in (
            "target preview must be disabled without a report",
            "target preview must be disabled without an exact profile match",
            "target preview must remain disabled for every negative profile state",
        ):
            with self.subTest(phrase=phrase):
                self.assertIn(phrase, selftest)

    def test_preview_only_is_unconditional_and_apply_is_not_a_command(self) -> None:
        self.assertIn("State.PreviewOnly := True", self.model)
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
            r"\bWmAddDialog\b", r"\bWmCreateWindow\b", r"\bRunDesktop\b",
            r"\bPollInput\b", r"\bTApplication\b", r"\bvy_proto\b",
            r"\bncurses\b", r"\bpty\b", r"\bTProcess\b",
        ):
            with self.subTest(forbidden=forbidden):
                self.assertIsNone(re.search(forbidden, self.view, re.IGNORECASE))

    def test_shell_uses_system_window_menu_and_command_queue(self) -> None:
        for item in (
            "WmAddDialog", "WmAppReplaceMenu", "WmPostAppCmd",
            "WmTakeAppCmd", "WmCloseApp", "MiDisabled",
        ):
            with self.subTest(item=item):
                self.assertIn(item, self.shell)
        for forbidden in (
            r"\bRunDesktop\b", r"\bPollInput\b", r"\bTApplication\b",
            r"\bTProcess\b", r"\bExecuteProcess\b", r"\bvy_proto\b",
            r"\bncurses\b", r"\bpty\b",
        ):
            with self.subTest(forbidden=forbidden):
                self.assertIsNone(re.search(forbidden, self.shell, re.IGNORECASE))

    def test_global_menu_uses_standard_semantic_commands_without_local_bindings(self) -> None:
        model = without_pascal_comments(read(UI / "vy_install.pas"))
        for item in (
            "icBack:    Result := 'Назад'",
            "icNext:    Result := 'Далі'",
            "icCancel:  Result := 'Скасувати'",
            "icPreview: Result := 'Попередній перегляд'",
            "icJournal: Result := 'Журнал'",
        ):
            with self.subTest(item=item):
                self.assertIn(item, model)
        self.assertIn("MenuItems[0, Index].Text := InstallerCommandLabel(Command)", self.shell)
        self.assertIn("WmAppReplaceMenu", self.shell)
        self.assertIn("InstallerShellSetHardware", self.shell)
        self.assertIn("HasHwSnapshot", self.shell)
        self.assertIn("InstallerBuildStep", self.shell)
        for binding in ("Alt+N", "Ctrl+N", "Alt+B", "Alt+J"):
            with self.subTest(binding=binding):
                self.assertNotIn(binding, self.view + self.shell)
        self.assertTrue((ROOT / "docs" / "UI-SHORTCUTS.md").is_file())
        self.assertTrue(
            (ROOT / "docs" / "decisions" / "0013-single-shortcut-standard.md").is_file()
        )

    def test_visible_installer_labels_use_ukrainian_terms(self) -> None:
        for path in (
            UI / "vy_install.pas",
            UI / "vy_install_dlg.pas",
            UI / "vy_install_view.pas",
        ):
            source = read(path)
            with self.subTest(path=path.name):
                for phrase in ("'Backend", "'Digest", "'Evidence bundle", "'metadata"):
                    self.assertNotIn(phrase, source)
        model = read(UI / "vy_install.pas")
        for fixture_text in (
            "один точний збіг (синтетичні дані)",
            "синтетичний крок згоди",
            "синтетичні дані: перелік PCI",
            "синтетичні дані: функціональність графіки не перевірено",
            "синтетичні дані: призупинення та аудіо",
        ):
            with self.subTest(fixture_text=fixture_text):
                self.assertIn(fixture_text, model)

    def test_view_displays_complete_digest_values_without_label_truncation(self) -> None:
        self.assertIn("AddListValue", self.view)
        self.assertIn("NextUtf8Chunk", self.view)
        self.assertIn("DialogListsContain", self.view)
        for item in (
            "ProfileSourceDigest", "ProfileMatchDetails", "PlanDigest",
            "ConsentStepPurpose", "ConsentStepDigest",
        ):
            with self.subTest(field=item):
                self.assertIn(item, self.view)
        self.assertIn("StringOfChar('a', 64)", self.view)
        self.assertIn("StringOfChar('b', 64)", self.view)
        self.assertIn("StringOfChar('c', 64)", self.view)
        self.assertNotIn("ViewLabel('Plan digest:", self.view)
        self.assertNotIn("ViewLabel('Consent step digest:", self.view)

    def test_view_uses_one_scrollable_list_for_evidence_and_metadata(self) -> None:
        build = self.view.rsplit("procedure InstallerViewBuild", 1)[1].split(
            "procedure InstallerViewPaint", 1
        )[0]
        self.assertEqual(build.count("DlgList("), 1)
        self.assertIn("'Підтверджено'", build)
        self.assertIn("'Обмеження'", build)
        self.assertIn("'Не оцінювалося'", build)
        self.assertIn("View.Count <= CtlMax", self.view)
        self.assertNotIn("FillChar(Evidence", self.view)

    def test_installer_modules_never_open_or_write_files(self) -> None:
        for name in (
            "vy_install.pas", "vy_install_hw.pas", "vy_install_dlg.pas",
            "vy_install_view.pas", "vy_install_shell.pas",
            "vy_install_selftest.lpr",
            "../tests/vy_install_hw_selftest.lpr",
        ):
            source = read(UI / name).lower()
            for forbidden in (
                "tfilestream", "fileopen(", "fpopen(", "assignfile(",
                "rewrite(", "blockwrite(", "loadfromfile(", "fileexists(",
                "tprocess", "executeprocess(",
            ):
                with self.subTest(module=name, forbidden=forbidden):
                    self.assertNotIn(forbidden, source)

    def test_shell_uses_the_abstract_hardware_provider(self) -> None:
        for item in (
            "THwProvider", "Provider.Snapshot",
            "InstallerShellSetHardwareFromProvider",
        ):
            with self.subTest(item=item):
                self.assertIn(item, self.shell)

    def test_global_menu_exposes_reasons_and_dispatch_rechecks_hardware_gate(self) -> None:
        self.assertIn("InstallerCommandDisabledReason", self.shell)
        self.assertIn("Menu.MenuItems[0, Index].Hint := MenuReasonText", self.shell)
        dispatch = self.shell.split("function InstallerShellDispatchAppCommand", 1)[1]
        self.assertIn("InstallerStepAllowsNext", dispatch)

    def test_ui_workflow_runs_every_read_only_replay(self) -> None:
        # Адаптований replay gate зі застарілого PR #979: перевіряємо
        # саме інтеграцію поточного системного модуля, не старий standalone UI.
        workflow = read(ROOT / ".github" / "workflows" / "ui-core.yml")
        stage = workflow.split("- name: Self-test and golden frames", 1)[1].split(
            "- name: Summarize ui failure", 1
        )[0]
        self.assertIn("set -o pipefail", stage)
        for fixture in ("no-profile", "verified-profile", "no-report", "disk-mismatch"):
            with self.subTest(fixture=fixture):
                self.assertIn(f"--replay {fixture}", stage)

    def test_replay_uses_compiled_in_scenarios_without_file_access(self) -> None:
        self.assertIn("function RunReplay(const FixtureName: string)", self.runner)
        self.assertNotIn("LoadFromFile", self.runner)
        self.assertNotIn("FileExists", self.runner)
        for fixture in ("no-profile", "verified-profile", "no-report", "disk-mismatch"):
            with self.subTest(fixture=fixture):
                self.assertIn("'" + fixture + "'", self.runner)

    def test_hardware_snapshot_runner_is_wired_into_all_builds(self) -> None:
        runner_path = ROOT / "ui" / "tests" / "vy_install_hw_selftest.lpr"
        runner = without_pascal_comments(read(runner_path))
        makefile = read(ROOT / "ui" / "Makefile")
        ui_workflow = read(ROOT / ".github" / "workflows" / "ui-core.yml")
        fpc_workflow = read(ROOT / ".github" / "workflows" / "fpc-build.yml")

        # Runtime runner must bind backend evidence to the supplied snapshot.
        for item in (
            "function MakeEv(const Snapshot: THwSnapshot",
            "Result.ReportId := Snapshot.ReportId",
            "Result.ReportSchemaVersion := Snapshot.SchemaVersion",
            "Result.ProfileSlug := Snapshot.ProfileSlug",
            "Result.SelectedDiskIndex := Snapshot.SelectedDiskIndex",
            "InstallerStepAllowsNext(isProfile",
            "InstallerStepAllowsNext(isHardware",
        ):
            with self.subTest(contract=item):
                self.assertIn(item, runner)

        # The same runtime tests must run from developer Make, UI CI and FPC CI.
        self.assertIn("installer-hw-selftest", makefile)
        self.assertIn("vy-install-hw-selftest --selftest", makefile)
        pinned = makefile.split("installer-selftest-331:", 1)[1].split(
            "\nbuild/", 1
        )[0]
        self.assertIn("vy-install-hw-selftest tests/vy_install_hw_selftest.lpr", pinned)
        self.assertIn("vy-install-hw-selftest --selftest", pinned)
        self.assertIn("vy-install-hw-selftest tests/vy_install_hw_selftest.lpr", ui_workflow)
        self.assertIn("vy-install-hw-selftest --selftest", ui_workflow)
        self.assertIn("build/fpc/vy_install_hw_selftest --selftest", fpc_workflow)

    def test_step_builder_uses_snapshot_and_evidence_data(self) -> None:
        dialog = without_pascal_comments(read(UI / "vy_install_dlg.pas"))
        for item in (
            "function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;",
            "const Hw: THwSnapshot; const Ev: TInstallerEvidence;",
            "InstallerNextBlockReason", "CtlMax", "ListMax",
        ):
            with self.subTest(item=item):
                self.assertIn(item, dialog)
        for source in (
            "wsm-hwcheck", "evidence.json", "disk_identity.py",
            "partition.py", "consent.py",
        ):
            with self.subTest(source=source):
                self.assertIn(source, dialog)


    def test_hardware_snapshot_dialog_is_exercised_for_every_synthetic_machine(self) -> None:
        dialog = without_pascal_comments(read(UI / "vy_install_dlg.pas"))
        for fixture in (
            "SyntheticVerified", "SyntheticNoProfile",
            "SyntheticNoReport", "SyntheticIdentityMismatch",
        ):
            with self.subTest(fixture=fixture):
                self.assertIn(fixture, dialog)
        self.assertIn("for Step := Low(TInstallerStep) to High(TInstallerStep)", dialog)
        self.assertIn("Dlg.Count <= CtlMax", dialog)
        self.assertIn("ListMax", dialog)
        self.assertIn("Далі вимкнено:", dialog)
        self.assertIn("InstallerShellSetHardware", self.shell)

    def test_backend_evidence_must_match_the_same_report_schema_and_profile(self) -> None:
        dialog = without_pascal_comments(read(UI / "vy_install_dlg.pas"))
        for item in (
            "InstallerReportEvidenceMatches",
            "Ev.ReportId = Hw.ReportId",
            "Ev.ReportSchemaVersion = Hw.SchemaVersion",
            "InstallerProfileEvidenceMatches",
            "Ev.ProfileSlug = Hw.ProfileSlug",
        ):
            with self.subTest(item=item):
                self.assertIn(item, dialog)

        start = dialog.rindex("function InstallerStepAllowsNext")
        end = dialog.index("function InstallerNextBlockReason", start)
        gate = dialog[start:end]
        self.assertIn("InstallerReportEvidenceMatches(Hw, Ev)", gate)
        self.assertIn("InstallerProfileEvidenceMatches(Hw, Ev)", gate)

    def test_selected_disk_mismatch_has_explicit_ukrainian_reason(self) -> None:
        dialog = without_pascal_comments(read(UI / "vy_install_dlg.pas"))
        self.assertIn("Доказ ідентичності належить іншому диску.", dialog)
        self.assertIn("Ev.SelectedDiskIndex <> Hw.SelectedDiskIndex", dialog)
        self.assertIn("InstallerNextBlockReason(isTarget, Machines[0], Evidence) <> ''", dialog)

    def test_replay_fixtures_are_never_hardware_evidence(self) -> None:
        # Перенесено з корисних гарантій старого PR #981 до нового runner-а.
        self.assertIn(
            "Fixture синтетичний: він не є доказом для фізичного обладнання.",
            self.runner,
        )
        hardware = without_pascal_comments(read(UI / "vy_install_hw.pas"))
        dialog = without_pascal_comments(read(UI / "vy_install_dlg.pas"))
        self.assertIn("TStaticHwProvider", hardware)
        self.assertIn("SyntheticVerified", dialog)

    def test_unknown_disk_identity_is_not_rendered_as_a_pass(self) -> None:
        dialog = without_pascal_comments(read(UI / "vy_install_dlg.pas"))
        self.assertIn("IdentityEvaluated", dialog)
        self.assertIn(" (ідентичність не оцінено)", dialog)
        self.assertIn("DialogHasDisabledReason", dialog)
        self.assertIn("InstallerSelectedDiskBlockReason", dialog)

    def test_screen_option_links_adr_0018_without_persistent_writes(self) -> None:
        docs = read(ROOT / "docs" / "INSTALLER-UI.md")
        self.assertIn("ADR 0018", docs)
        self.assertIn("`screen.canvas`", docs)
        self.assertIn("`screen.scale`", docs)
        self.assertIn("TFbInfo.Width", docs)
        self.assertIn("TFbInfo.Height", docs)
        self.assertIn("ScreenFitScale", docs)
        self.assertIn("ScreenEffectiveScale", docs)
        self.assertIn("SettingsSerialize(Cfg)", docs)
        self.assertIn("ScreenCfgDefault", docs)
        self.assertIn("не сьомий safety gate", docs)
        self.assertIn("не оцінено", docs)
        for module in (
            "vy_install.pas", "vy_install_dlg.pas", "vy_install_shell.pas",
        ):
            source = read(UI / module)
            self.assertNotIn("SettingsSave", source)
            self.assertNotIn("/var/lib/vyshnia/settings.conf", source)

    def test_profile_identifier_survives_header_truncation(self) -> None:
        self.assertIn("Name := Trim(Evidence.ProfileSlug)", self.view)
        self.assertIn("InstallerProfileStateText(Evidence.ProfileState)", self.view)
        self.assertIn("останній фрагмент українського тексту", self.view)

    def test_installer_modules_use_native_shortstring_encoding(self) -> None:
        modules = (
            "vy_install.pas",
            "vy_install_dlg.pas",
            "vy_install_shell.pas",
            "vy_install_view.pas",
            "vy_install_selftest.lpr",
        )
        for module in modules:
            with self.subTest(module=module):
                source = (UI / module).read_text(encoding="utf-8")
                self.assertNotIn("{$codepage UTF8}", source)

    def test_ci_propagates_selftest_failures_through_tee(self) -> None:
        workflow = read(ROOT / ".github" / "workflows" / "ui-core.yml")
        stage = workflow.split("- name: Self-test and golden frames", 1)[1]
        self.assertIn("set -o pipefail", stage)
        shell = self.shell.split("function InstallerShellDispatchAppCommand", 1)[1]
        self.assertIn("InstallerStepAllowsNext", shell)

    def test_pinned_fpc_trunk_target_isolated_from_system_compiler_units(self) -> None:
        makefile = read(ROOT / "ui" / "Makefile")
        target = makefile.split("installer-selftest-331:", 1)[1].split(
            "\nbuild/", 1
        )[0]
        self.assertIn('$$($(FPC_TRUNK) -iV)', target)
        self.assertIn('actual="$$($(FPC_TRUNK) -iV)"', target)
        self.assertIn('test "$$actual" = "3.3.1"', target)
        self.assertIn('= "3.3.1"', target)
        self.assertIn("FPC331_DIR)/units", target)
        self.assertIn("vyshnia_m0.lpr", target)
        self.assertIn("vyshnia-m0 --selftest", target)
        self.assertIn("vy-install-selftest --selftest", target)
        self.assertIn("vy-install-steps-selftest", target)

    def test_ui_ci_builds_the_pinned_fpc_trunk_package(self) -> None:
        workflow = read(ROOT / ".github" / "workflows" / "ui-core.yml")
        self.assertIn("installer-fpc-trunk:", workflow)
        self.assertIn("guix time-machine -C channels.lock.scm", workflow)
        self.assertIn("(@ (wsm packages fpc-trunk) fpc-trunk)", workflow)
        self.assertIn("make -C ui installer-selftest-331", workflow)

    def test_selftest_and_replay_cover_model_view_and_shell(self) -> None:
        for item in (
            "InstallerSelfTest", "InstallerViewSelfTest",
            "InstallerShellSelfTest", "InstallerDialogSelfTest",
            "WSM_INSTALLER_DIALOG_SELFTEST_OK", "--selftest", "--replay",
            "ViewFingerprint", "WSM_INSTALLER_FRAME_HASH=",
        ):
            with self.subTest(item=item):
                self.assertIn(item, self.runner)
        self.assertIn("InstallerGoldenFrameFingerprint = 'E2875A06'", self.view)


if __name__ == "__main__":
    unittest.main()
