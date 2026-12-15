# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Keep the UI-core FPC workflow paths and self-test CLI contract coherent."""

from __future__ import annotations

import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "ui-core.yml"


class UiCoreWorkflowContractTests(unittest.TestCase):
    def setUp(self) -> None:
        self.data = yaml.safe_load(WORKFLOW.read_text(encoding="utf-8"))
        self.steps = self.data["jobs"]["ui"]["steps"]

    def step(self, name: str) -> dict:
        for step in self.steps:
            if step.get("name") == name:
                return step
        raise AssertionError(f"workflow step not found: {name}")

    def test_ukrainian_ze_16x16_study_is_compiled_and_exercised(self) -> None:
        run = self.step("Ukrainian ze 16×16 study self-test")["run"]
        self.assertIn("ui/fonts/studies/ukr_ze_16x16_render.lpr", run)
        self.assertIn("-Fuui/fonts/studies", run)
        self.assertIn("ui/build/ze16-study --selftest", run)
        self.assertIn("ui/build/ze16-study --pbm ui/build/ze16-study.pbm", run)
        self.assertIn("ZE_16X16_PBM_OK", run)

    def test_generated_icon_tables_are_checked_without_writing(self) -> None:
        step = self.step("Verify generated desk icons")
        self.assertEqual(
            step["run"],
            "python3 -X utf8 ui/tools/gen_icons.py --check",
        )

    def test_initial_build_places_binary_and_units_in_ui_build(self) -> None:
        build = self.step("Build the UI core")
        self.assertEqual(build["working-directory"], "ui/src")
        self.assertIn("mkdir -p ../build", build["run"])
        self.assertIn("-FU../build", build["run"])
        self.assertIn("-o../build/vyshnia-m0", build["run"])

    def test_system_icon_selftest_is_compiled_and_run_by_ci(self) -> None:
        step = self.step("System icon self-test")
        run = step["run"]
        self.assertIn("ui/tests/vy_sysicons_selftest.lpr", run)
        self.assertIn("-oui/build/sysicons-selftest", run)
        self.assertIn("ui/build/sysicons-selftest", run)
        self.assertIn("--preview ui/build/sysicons-preview.pbm", run)
        self.assertEqual(run.count("fpc -Mobjfpc"), 1)

    def test_root_check_ui_m0_compiles_and_runs_system_icon_selftest(self) -> None:
        makefile = (ROOT / "Makefile").read_text(encoding="utf-8")
        block = makefile.split("check-ui-m0:", 1)[1].split("\ncheck-ui-font:", 1)[0]
        self.assertIn("ui/tests/vy_sysicons_selftest.lpr", block)
        self.assertIn("ui/build/sysicons-selftest", block)
        self.assertIn("\tui/build/sysicons-selftest --preview ui/build/sysicons-preview.pbm", block)

    def test_system_icon_scene_is_compiled_and_rendered_by_ci(self) -> None:
        run = self.step("System icon scene self-test")["run"]
        self.assertIn("ui/tests/vy_sysicons_scene_selftest.lpr", run)
        self.assertIn("ui/build/sysicons-scene-selftest", run)
        self.assertIn("--scene sysicons --pbm ui/build/sysicons-scene.pbm", run)

    def test_root_check_ui_m0_runs_the_system_icon_scene_selftest(self) -> None:
        makefile = (ROOT / "Makefile").read_text(encoding="utf-8")
        block = makefile.split("check-ui-m0:", 1)[1].split("\ncheck-ui-font:", 1)[0]
        self.assertIn("ui/tests/vy_sysicons_scene_selftest.lpr", block)
        self.assertIn("ui/build/sysicons-scene-selftest", block)
        self.assertIn("--scene sysicons --pbm ui/build/sysicons-scene.pbm", block)

    def test_root_check_ui_m0_keeps_frame_input_and_sysinfo_selftests(self) -> None:
        makefile = (ROOT / "Makefile").read_text(encoding="utf-8")
        block = makefile.split("check-ui-m0:", 1)[1].split("\ncheck-ui-font:", 1)[0]
        for source, binary in (
            ("ui/tests/vy_frame_selftest.lpr", "ui/build/vy-frame-selftest"),
            ("ui/tests/vy_input_selftest.lpr", "ui/build/vy-input-selftest"),
            ("ui/tests/vy_sysinfo_selftest.lpr", "ui/build/vy-sysinfo-selftest"),
        ):
            with self.subTest(source=source):
                self.assertIn(source, block)
                self.assertIn(binary, block)

    def test_root_check_ui_m0_keeps_core_selftest_from_main(self) -> None:
        makefile = (ROOT / "Makefile").read_text(encoding="utf-8")
        block = makefile.split("check-ui-m0:", 1)[1].split("\ncheck-ui-font:", 1)[0]
        self.assertIn("ui/tests/vy_core_selftest.lpr", block)
        self.assertIn("ui/build/vy-core-selftest --selftest", block)

    def test_root_check_ui_m0_keeps_shepherd_and_output_selftests_from_main(self) -> None:
        makefile = (ROOT / "Makefile").read_text(encoding="utf-8")
        block = makefile.split("check-ui-m0:", 1)[1].split("\\ncheck-ui-font:", 1)[0]
        for source, binary in (
            ("ui/tests/vy_shepherd_selftest.lpr", "ui/build/vy-shepherd-selftest"),
            ("ui/tests/vy_out_selftest.lpr", "ui/build/vy-out-selftest"),
        ):
            with self.subTest(source=source):
                self.assertIn(source, block)
                self.assertIn(binary, block)

    def test_standalone_ui_makefile_runs_icon_and_frame_manager_selftests(self) -> None:
        makefile = (ROOT / "ui" / "Makefile").read_text(encoding="utf-8")
        self.assertNotIn("<<<<<<<", makefile)
        self.assertNotIn("=======", makefile)
        self.assertNotIn(">>>>>>>", makefile)
        self.assertIn("SRC = src/vyshnia_m0.lpr src/vy_frame.pas src/vy_out.pas src/vy_scene.pas src/vy_sysicons.pas", makefile)
        for target in ("build/icons-selftest:", "build/fm-selftest:",
                       "build/sysicons-selftest:", "build/sysicons-scene-selftest:"):
            with self.subTest(target=target):
                self.assertIn(target, makefile)
        for command in ("build/icons-selftest --selftest",
                        "build/fm-selftest --selftest",
                        "build/sysicons-selftest --selftest",
                        "build/sysicons-scene-selftest --selftest",
                        "--scene sysicons --pbm build/sysicons-scene.pbm"):
            with self.subTest(command=command):
                self.assertIn(command, makefile)

    def test_ui_core_keeps_the_frame_manager_selftest(self) -> None:
        run = self.step("Self-test and golden frames")["run"]
        self.assertIn("ui/tests/vy_fm_selftest.lpr", run)
        self.assertIn("ui/build/fm-selftest --selftest", run)

    def test_system_icon_preview_is_uploaded(self) -> None:
        step = self.step("Upload system icon atlas")
        self.assertEqual(step["uses"], "actions/upload-artifact@v7")
        self.assertIn("ui/build/sysicons-preview.pbm", step["with"]["path"])
        self.assertIn("ui/build/sysicons-scene.pbm", step["with"]["path"])
        self.assertEqual(step["with"]["name"], "wsm-system-icons-32x32")

    def test_root_selftests_use_repository_root_relative_fpc_paths(self) -> None:
        step = self.step("Self-test and golden frames")
        self.assertIsNone(step.get("working-directory"))
        run = step["run"]
        for path in (
            "ui/src/vy_install_selftest.lpr",
            "ui/tests/vy_install_hw_selftest.lpr",
            "ui/tests/wsm_install_steps_selftest.lpr",
            "ui/tests/vy_fontdata_selftest.lpr",
            "ui/tests/vy_region_selftest.lpr",
            "ui/tests/vy_ornament_selftest.lpr",
            "ui/tests/vy_galaxy_selftest.lpr",
            "ui/tests/vy_layout_selftest.lpr",
            "ui/tests/hw_modules_selftest.lpr",
            "ui/build/install-selftest",
            "ui/build/install-hw-selftest",
            "ui/build/install-steps-selftest",
            "ui/build/fontdata-selftest",
            "ui/build/region-selftest",
            "ui/build/ornament-selftest",
            "ui/build/galaxy-selftest",
            "ui/build/layout-selftest",
            "ui/build/hw-modules-selftest",
        ):
            with self.subTest(path=path):
                self.assertIn(path, run)
        self.assertGreaterEqual(run.count("-FUui/build"), 12)
        self.assertGreaterEqual(run.count("-Fuui/src"), 11)
        self.assertNotIn("-FU../build", run)
        self.assertNotIn("-Fu./src", run)
        self.assertNotIn("-o../build", run)

    def test_root_check_ui_m0_compiles_and_runs_the_ornament_selftest(self) -> None:
        makefile = (ROOT / "Makefile").read_text(encoding="utf-8")
        block = makefile.split("check-ui-m0:", 1)[1].split("\ncheck-ui-font:", 1)[0]
        self.assertIn("ui/tests/vy_ornament_selftest.lpr", block)
        self.assertIn("ui/build/ornament-selftest --selftest", block)

    def test_all_selftest_executables_receive_their_cli_contract(self) -> None:
        run = self.step("Self-test and golden frames")["run"]
        self.assertIn("ui/build/vyshnia-m0 --selftest", run)
        self.assertIn("ui/build/install-selftest --selftest", run)
        self.assertIn("ui/build/install-hw-selftest --selftest", run)
        self.assertIn("ui/build/install-steps-selftest", run)
        self.assertIn("ui/build/ornament-selftest --selftest", run)

    def test_framebuffer_regression_runs_before_installer_selftests(self) -> None:
        names = [step.get("name") for step in self.steps]
        fb_index = names.index("Framebuffer scanout regression")
        installer_index = names.index("Self-test and golden frames")
        self.assertLess(fb_index, installer_index)
        self.assertIn(
            "ui/build/fb-render-selftest",
            self.steps[fb_index]["run"],
        )

    def test_agent_access_selftest_is_compiled_and_run_by_ci(self) -> None:
        run = self.step("Agent access model self-test")["run"]
        self.assertIn("ui/tests/vy_access_selftest.lpr", run)
        self.assertIn("ui/build/access-selftest --selftest", run)
    def test_package_card_selftest_is_compiled_and_run_from_the_repo_root(self) -> None:
        run = self.step("Package card rules self-test")["run"]
        self.assertIn("ui/tests/vy_card_selftest.lpr", run)
        self.assertIn("-FUui/build -Fuui/src", run)
        self.assertIn("ui/build/card-selftest --selftest", run)

    def test_protocol_parser_selftest_is_compiled_and_run_by_ci(self) -> None:
        step = self.step("Protocol parser boundary self-test")
        run = step["run"]
        self.assertIn("ui/tests/vy_proto_selftest.lpr", run)
        self.assertIn("-FUui/build -Fuui/src", run)
        self.assertIn("-oui/build/vy-proto-selftest", run)
        self.assertIn("ui/build/vy-proto-selftest --selftest", run)
        self.assertEqual(run.count("fpc -Mobjfpc"), 1)

    def test_frame_timing_selftest_keeps_its_own_compile_command(self) -> None:
        step = self.step("Frame time self-test")
        run = step["run"]
        self.assertIn("ui/tests/vy_frametime_selftest.lpr", run)
        self.assertIn("ui/build/frametime-selftest", run)
        self.assertEqual(run.count("fpc -Mobjfpc"), 1)

    def test_python_ui_unittests_run_from_repository_root(self) -> None:
        run = self.step("Self-test and golden frames")["run"]
        self.assertIn(
            "ui/build/golden-selftest ui/build/vyshnia-m0 ui ui/build/golden-tmp",
            run,
        )


if __name__ == "__main__":
    unittest.main()
