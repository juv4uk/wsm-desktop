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

    def test_kernel_dependency_path_checker_is_compiled_and_selftested(self) -> None:
        step = self.step("Kernel dependency path checker (FPC)")
        self.assertEqual(step["run"], "make -C ui check-kernel-path")

    def test_generated_icon_tables_are_checked_without_writing(self) -> None:
        step = self.step("Verify generated desk icons")
        run = step["run"]
        self.assertIn("tools/pascal/wsm_gen_icons.pas", run)
        self.assertIn("-oui/build/wsm-gen-icons", run)
        self.assertIn("ui/build/wsm-gen-icons --selftest", run)
        self.assertIn("ui/build/wsm-gen-icons --check --png ui/build/icons-preview.png", run)
        self.assertIn("bash scripts/test-icon-generator-cli.sh", run)
        self.assertNotIn("ui/build/wsm-gen-icons\n", run)
        self.assertNotIn("gen_icons.py", run)
        self.assertNotIn("python", run)

        makefile = (ROOT / "Makefile").read_text(encoding="utf-8")
        block = makefile.split("check-ui-m0:", 1)[1].split("\n\n", 1)[0]
        self.assertIn("ui/build/wsm-gen-icons --selftest", block)
        self.assertIn("ui/build/wsm-gen-icons --check --png ui/build/icons-preview.png", block)
        self.assertIn("bash scripts/test-icon-generator-cli.sh", block)
        self.assertNotIn("gen_icons.py", block)

    def test_runner_runtime_guard_runs_before_build(self) -> None:
        step = self.step("Enforce native hosted-runner boundary")
        self.assertEqual(step["run"], "bash scripts/check-runner-runtime.sh")

    def test_wasi_smoke_helper_is_syntax_checked_without_python_or_awk(self) -> None:
        step = self.step("Shell syntax for WASI witness helper")
        self.assertEqual(step["run"], "bash -n scripts/wasi-smoke.sh")

    def test_initial_build_places_binary_and_units_in_ui_build(self) -> None:
        build = self.step("Build the UI core")
        self.assertEqual(build["working-directory"], "ui/src")
        self.assertIn("mkdir -p ../build", build["run"])
        self.assertIn("-FU../build", build["run"])
        self.assertIn("-Fu../../tools/pascal", build["run"])
        self.assertIn("-o../build/vyshnia-m0", build["run"])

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

    def test_root_check_ui_m0_runs_both_parser_hostile_input_selftests(self) -> None:
        makefile = (ROOT / "Makefile").read_text(encoding="utf-8")
        block = makefile.split("check-ui-m0:", 1)[1].split("\ncheck-ui-font:", 1)[0]
        for path in ("ui/tests/vy_card_selftest.lpr", "ui/tests/vy_access_selftest.lpr"):
            with self.subTest(path=path):
                self.assertIn(path, block)
        self.assertIn("ui/build/card-selftest --selftest", block)
        self.assertIn("ui/build/access-selftest --selftest", block)

    def test_agent_access_selftest_is_compiled_and_run_by_ci(self) -> None:
        run = self.step("Agent access model self-test")["run"]
        self.assertIn("ui/tests/vy_access_selftest.lpr", run)
        self.assertIn("ui/build/access-selftest --selftest", run)
    def test_wasm_engine_selftest_is_compiled_and_run_by_ci(self) -> None:
        run = self.step("WebAssembly engine self-test")["run"]
        self.assertIn("ui/tests/vy_wasm_selftest.lpr", run)
        self.assertIn("ui/build/wasm-selftest --selftest", run)

    def test_wasi_host_selftest_is_compiled_and_run_by_ci(self) -> None:
        run = self.step("WASI host self-test")["run"]
        self.assertIn("ui/tests/vy_wasi_selftest.lpr", run)
        self.assertIn("ui/build/wasi-selftest --selftest", run)

    def test_package_card_selftest_is_compiled_and_run_from_the_repo_root(self) -> None:
        run = self.step("Package card rules self-test")["run"]
        self.assertIn("ui/tests/vy_card_selftest.lpr", run)
        self.assertIn("-FUui/build -Fuui/src", run)
        self.assertIn("ui/build/card-selftest --selftest", run)

    def test_desktop_package_cards_are_compiled_and_run_by_ci(self) -> None:
        run = self.step("Desktop package-card self-test")["run"]
        self.assertIn("ui/tests/vy_desk_packages_selftest.lpr", run)
        self.assertIn("-FUui/build -Fuui/src", run)
        self.assertIn("ui/build/vy-desk-packages-selftest --selftest", run)
        self.assertEqual(run.count("fpc -Mobjfpc"), 1)

    def test_bazar_package_window_selftest_is_compiled_and_run_by_ci(self) -> None:
        step = self.step("Bazar package-window self-test")
        run = step["run"]
        self.assertIn("ui/tests/vy_packages_selftest.lpr", run)
        self.assertIn("-FUui/build -Fuui/src -Futools/pascal", run)
        self.assertIn("ui/build/packages-selftest", run)
        self.assertEqual(run.count("fpc -Mobjfpc"), 1)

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

    def test_all_ui_selftests_can_resolve_bazar_units(self) -> None:
        run = self.step("Every vy_* self-test")["run"]
        self.assertIn("-Futools/pascal", run)
        self.assertIn('ui/tests/vy_*_selftest.lpr', run)

    def test_golden_ui_selftest_runs_from_repository_root(self) -> None:
        run = self.step("Self-test and golden frames")["run"]
        self.assertIn(
            "ui/build/golden-selftest ui/build/vyshnia-m0 ui ui/build/golden-tmp",
            run,
        )


if __name__ == "__main__":
    unittest.main()
