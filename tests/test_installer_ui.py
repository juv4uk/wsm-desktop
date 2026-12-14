# SPDX-License-Identifier: LicenseRef-Volnist
"""Регресійні перевірки чистої FPC-моделі інсталятора.

Статичні контрактні перевірки виконуються завжди. Компіляція та replay
виконуються лише за наявності точної версії FPC trunk 3.3.1.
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
SRC = UI / "src"
MODEL = SRC / "inst_steps.pas"
RUNNER = SRC / "inst_selftest.lpr"
FIXTURES = UI / "expected"
EXPECTED_FPC = "3.3.1"


def fpc_trunk() -> str | None:
    candidate = os.environ.get("FPC_TRUNK") or shutil.which("fpc")
    if not candidate:
        return None
    try:
        result = subprocess.run(
            [candidate, "-iV"],
            check=True,
            capture_output=True,
            text=True,
            timeout=10,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    return candidate if result.stdout.strip() == EXPECTED_FPC else None


class InstallerUiContractTests(unittest.TestCase):
    def setUp(self) -> None:
        self.model = MODEL.read_text(encoding="utf-8")
        self.runner = RUNNER.read_text(encoding="utf-8")

    def test_model_has_no_window_or_event_loop_ownership(self) -> None:
        forbidden = (
            "Forms,",
            "Interfaces,",
            "LCL",
            "TApplication",
            "RunDesktop",
            "OpenInput",
            "PollInput",
            "ExecuteProcess",
            "TProcess",
            "fpOpen(",
            "fpWrite(",
            "CreateWindow",
        )
        joined = self.model + self.runner
        for token in forbidden:
            with self.subTest(token=token):
                self.assertNotIn(token, joined)

    def test_model_does_not_define_an_apply_command_or_permission(self) -> None:
        for token in ("cmdApply", "MayApply", "ApplyInProgress"):
            with self.subTest(token=token):
                self.assertNotIn(token, self.model)
        self.assertIn("function IsPreviewOnly", self.model)
        self.assertIn("Result := True", self.model)
        self.assertIn("APPLY: недоступний", self.model)

    def test_hardware_and_profile_states_are_not_collapsed(self) -> None:
        self.assertIn("hrsInventoryOnly", self.model)
        self.assertIn("hrsSchemaValidated", self.model)
        self.assertIn("pesSelectedNoEvidence", self.model)
        self.assertIn("pesEvidenceInvalid", self.model)
        self.assertIn("pesEvidenceValidated", self.model)
        self.assertIn("pmsNoMatch", self.model)
        self.assertIn("pmsExact", self.model)
        self.assertIn("pmsAmbiguous", self.model)
        self.assertIn("HasProfileForCurrentReport", self.model)
        self.assertIn("KnownLimitations", self.model)
        self.assertIn("NotAssessed", self.model)
        self.assertIn("VerifiedFunctions", self.model)

    def test_module_commands_are_semantic_and_have_no_local_shortcuts(self) -> None:
        for identifier in (
            "installer.back",
            "installer.next",
            "installer.cancel",
            "installer.preview",
            "installer.journal",
        ):
            with self.subTest(identifier=identifier):
                self.assertIn(identifier, self.model)
        self.assertNotIn("ParseBinding", self.model)
        self.assertNotIn("Shortcut", self.model)
        self.assertNotIn("RegisterCommand", self.model)

    def test_late_install_steps_require_a_usable_hardware_report(self) -> None:
        start = self.model.rindex("function CanAdvance")
        end = self.model.index("function AvailableCommands", start)
        transition_rules = self.model[start:end]
        for step in ("stProfile:", "stTarget:", "stPartition:", "stConsent:"):
            with self.subTest(step=step):
                block_start = transition_rules.index(step)
                next_rule = transition_rules.find("\n    st", block_start + len(step))
                block = transition_rules[block_start:next_rule if next_rule >= 0 else len(transition_rules)]
                self.assertIn("HasUsableReport(AState)", block)

    def test_model_does_not_parse_or_redefine_hardware_schemas(self) -> None:
        self.assertNotIn("fpjson", self.model.lower())
        self.assertNotIn("jsonparser", self.model.lower())
        self.assertNotIn("hardware-report.schema", self.model)
        self.assertNotIn("profile-evidence.schema", self.model)

    def test_replay_runner_reads_fixtures_but_does_not_write_a_journal(self) -> None:
        self.assertIn("LoadFromFile", self.runner)
        self.assertIn("TStringList", self.runner)
        self.assertIn("read-only snapshot", self.runner)
        self.assertNotIn("SaveToFile", self.runner)
        self.assertNotIn("AppendFile", self.runner)
        self.assertNotIn("O_APPEND", self.runner)
        self.assertNotIn("fsync", self.runner)
        self.assertIn("--selftest", self.runner)
        self.assertIn("--replay", self.runner)

    def test_no_profile_fixture_routes_to_preview_only(self) -> None:
        replay = (FIXTURES / "installer-no-profile.replay").read_text(encoding="utf-8")
        golden = (FIXTURES / "installer-no-profile.txt").read_text(encoding="utf-8")
        commands = [
            line.strip().lower()
            for line in replay.splitlines()
            if line.strip() and not line.lstrip().startswith("#")
        ]
        self.assertTrue(any(line.startswith("report inventory-only ") for line in commands))
        self.assertFalse(any(line.startswith("profile ") for line in commands))
        self.assertIn("preview", golden.lower())
        self.assertIn("лише", golden.lower())
        self.assertIn("APPLY: недоступний", golden)

    def test_validated_profile_fixture_still_cannot_apply(self) -> None:
        replay = (FIXTURES / "installer-verified-profile.replay").read_text(encoding="utf-8")
        golden = (FIXTURES / "installer-verified-profile.txt").read_text(encoding="utf-8")
        self.assertIn("profile verified", replay)
        self.assertIn("match exact", replay)
        self.assertIn("match=exact", golden)
        self.assertIn("єдиний профіль збігається", golden)
        self.assertIn("plan available", replay)
        self.assertIn("preview-only", golden)
        self.assertIn("APPLY: недоступний", golden)
        self.assertIn("synthetic", golden.lower())
        self.assertNotIn("hardware verified", golden.lower())

    def test_replay_fixtures_are_not_claimed_as_hardware_evidence(self) -> None:
        replay = (FIXTURES / "installer-verified-profile.replay").read_text(encoding="utf-8")
        golden = (FIXTURES / "installer-verified-profile.txt").read_text(encoding="utf-8")
        self.assertIn("синтетичн", replay.lower())
        self.assertIn("не є доказом реального обладнання", golden.lower())


class InstallerUiFpc331Tests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.fpc = fpc_trunk()

    def test_fpc_331_selftest_and_replay_goldens(self) -> None:
        if not self.fpc:
            self.skipTest("FPC trunk 3.3.1 is not available in this environment")

        with tempfile.TemporaryDirectory(prefix="wsm-installer-fpc-") as temp:
            exe = Path(temp) / "inst_selftest"
            compile_result = subprocess.run(
                [
                    self.fpc,
                    "-Mobjfpc",
                    "-Sh",
                    "-O2",
                    f"-Fu{SRC}",
                    f"-FU{temp}",
                    f"-FE{temp}",
                    f"-o{exe}",
                    str(RUNNER),
                ],
                cwd=UI,
                capture_output=True,
                text=True,
                timeout=90,
            )
            self.assertEqual(
                compile_result.returncode,
                0,
                compile_result.stdout + compile_result.stderr,
            )

            selftest = subprocess.run(
                [str(exe), "--selftest"],
                capture_output=True,
                text=True,
                timeout=20,
            )
            self.assertEqual(selftest.returncode, 0, selftest.stdout + selftest.stderr)
            self.assertIn("РЕЗУЛЬТАТ: PASS", selftest.stdout)

            for name in ("installer-no-profile", "installer-verified-profile"):
                with self.subTest(replay=name):
                    actual = subprocess.run(
                        [str(exe), "--replay", str(FIXTURES / f"{name}.replay")],
                        capture_output=True,
                        text=True,
                        timeout=20,
                    )
                    self.assertEqual(actual.returncode, 0, actual.stdout + actual.stderr)
                    expected = (FIXTURES / f"{name}.txt").read_text(encoding="utf-8")
                    self.assertEqual(
                        actual.stdout.replace("\r\n", "\n"),
                        expected.replace("\r\n", "\n"),
                    )


if __name__ == "__main__":
    unittest.main()
