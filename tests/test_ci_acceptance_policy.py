# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Hosted CI stays deliberately small; integration acceptance is manual."""

from __future__ import annotations

from pathlib import Path
import unittest

import yaml


ROOT = Path(__file__).resolve().parents[1]
WORKFLOW_PATH = ROOT / ".github" / "workflows" / "ci.yml"
MAKEFILE_PATH = ROOT / "Makefile"


class CiAcceptancePolicyTests(unittest.TestCase):
    """Hosted runners are dedicated FPC/Bazar jobs, not a Python runtime."""

    WORKFLOW_DIR = ROOT / ".github" / "workflows"

    def test_legacy_python_ci_is_retired(self) -> None:
        self.assertFalse(WORKFLOW_PATH.exists(), "legacy Python-only ci.yml must stay retired")
        for required in (
            "bazar.yml",
            "fpc-build.yml",
            "fpc-draft-release.yml",
            "fpc-package.yml",
            "fpc-wasi-build.yml",
            "native-runner-guard.yml",
            "ui-core.yml",
        ):
            with self.subTest(workflow=required):
                self.assertTrue((self.WORKFLOW_DIR / required).is_file())

    def test_fpc_draft_release_skips_non_successful_automatic_runs(self) -> None:
        workflow = yaml.load(
            (self.WORKFLOW_DIR / "fpc-draft-release.yml").read_text(encoding="utf-8", errors="surrogateescape"),
            Loader=yaml.BaseLoader,
        )
        self.assertEqual(workflow["on"]["workflow_run"]["types"], ["completed"])
        self.assertEqual(
            workflow["jobs"]["draft-release"]["if"],
            "${{ (github.event_name == 'workflow_dispatch' && github.ref == 'refs/heads/main') || (github.event_name == 'workflow_run' && github.event.workflow_run.conclusion == 'success') }}",
        )
        source_step = next(
            step for step in workflow["jobs"]["draft-release"]["steps"]
            if step.get("id") == "source"
        )
        self.assertIn('[[ "$conclusion" == "success" ]] || {', source_step["run"])
        self.assertNotIn('|| "$conclusion" == "cancelled"', source_step["run"])

    def test_fpc_preview_release_is_draft_prerelease(self) -> None:
        workflow = yaml.load(
            (self.WORKFLOW_DIR / "fpc-draft-release.yml").read_text(encoding="utf-8", errors="surrogateescape"),
            Loader=yaml.BaseLoader,
        )
        release_step = next(
            step for step in workflow["jobs"]["draft-release"]["steps"]
            if step["name"] == "Створити лише чернетку prerelease"
        )
        command = release_step["run"]
        self.assertIn("--draft", command)
        self.assertIn("--prerelease", command)
        self.assertIn("gh release view", command)
        self.assertIn(".isDraft == true and .isPrerelease == true", command)

    def test_active_workflows_do_not_execute_python_or_awk(self) -> None:
        for path in sorted(self.WORKFLOW_DIR.glob("*.yml")):
            source = path.read_text(encoding="utf-8", errors="surrogateescape")
            self.assertNotIn("actions/setup-python", source, path.name)
            workflow = yaml.load(source, Loader=yaml.BaseLoader) or {}
            for job_name, job in (workflow.get("jobs") or {}).items():
                for step in job.get("steps", []):
                    command = step.get("run", "") or ""
                    executable_lines = "\n".join(
                        line for line in command.splitlines()
                        if not line.lstrip().startswith("#")
                    )
                    with self.subTest(workflow=path.name, job=job_name,
                                      step=step.get("name", "")):
                        self.assertNotRegex(
                            executable_lines,
                            r"(?m)^\s*(?:python(?:3(?:\.\d+)?)?|pypy3?)\b",
                        )
                        self.assertNotRegex(
                            executable_lines,
                            r"(?m)^\s*(?:awk|gawk|mawk)\b|\|\s*(?:awk|gawk|mawk)\b",
                        )

        smoke = (ROOT / "scripts" / "wasi-smoke.sh").read_text(encoding="utf-8", errors="surrogateescape")
        self.assertNotRegex(
            "\n".join(line for line in smoke.splitlines()
                       if not line.lstrip().startswith("#")),
            r"\b(?:awk|gawk|mawk)\b",
        )

    def test_native_runner_guard_preserves_shell_only_policy_checks(self) -> None:
        guard = (self.WORKFLOW_DIR / "native-runner-guard.yml").read_text(encoding="utf-8", errors="surrogateescape")
        for command in (
            "bash scripts/check-runner-runtime.sh",
            "bash tests/test-runner-runtime.sh",
            "sh scripts/check-python-budget.sh",
            "sh tests/test-channel-auth.sh",
            "sh scripts/check-channel-auth.sh .",
        ):
            with self.subTest(command=command):
                self.assertIn(command, guard)

    def test_bazar_remains_a_dedicated_fpc_workflow(self) -> None:
        source = (self.WORKFLOW_DIR / "bazar.yml").read_text(encoding="utf-8", errors="surrogateescape")
        self.assertIn("name: Bazar", source)
        self.assertIn("Build and test Bazar with FPC 3.2.2", source)
        self.assertIn("make -C tools/pascal bazar", source)
        self.assertIn("tools/pascal/bazar test", source)

    def test_slow_or_environmental_acceptance_is_not_in_hosted_ci(self) -> None:
        for path in self.WORKFLOW_DIR.glob("*.yml"):
            source = path.read_text(encoding="utf-8", errors="surrogateescape")
            with self.subTest(workflow=path.name):
                self.assertNotIn("guix time-machine", source)
                self.assertNotIn("guix system", source)
                self.assertNotIn("guix build", source)

    def test_read_only_permissions_are_kept_for_build_workflows(self) -> None:
        for name in ("bazar.yml", "fpc-build.yml", "fpc-wasi-build.yml", "native-runner-guard.yml", "ui-core.yml"):
            workflow = yaml.load(
                (self.WORKFLOW_DIR / name).read_text(encoding="utf-8", errors="surrogateescape"),
                Loader=yaml.BaseLoader,
            )
            with self.subTest(workflow=name):
                self.assertEqual(workflow["permissions"]["contents"], "read")


class FreePascalBuildTests(unittest.TestCase):
    """A Pascal file nothing compiles is source text, not a program."""

    WORKFLOW = ROOT / ".github" / "workflows" / "fpc-build.yml"

    def setUp(self) -> None:
        self.text = self.WORKFLOW.read_text(encoding="utf-8", errors="surrogateescape")

    def test_the_toolchain_version_is_pinned_and_checked(self) -> None:
        self.assertIn("uses: ./.github/actions/fpc", self.text)
        self.assertIn('test "$(fpc -iV)" = "3.3.1"', self.text)
        # Наш пакет береться з релізу лише з хешами, закріпленими в репозиторії.
        action = (ROOT / ".github" / "actions" / "fpc" / "action.yml").read_text(encoding="utf-8", errors="surrogateescape")
        self.assertIn("scripts/fpc-package.sha256", action)
        pins = (ROOT / "scripts" / "fpc-package.sha256").read_text(encoding="utf-8", errors="surrogateescape")
        for name in ("bazar", "fpc-3.3.1.nar.xz"):
            self.assertRegex(pins, rf"(?m)^[0-9a-f]{{64}}  {name.replace('.', '[.]')}$")

    def test_selftest_pascal_source_contract_runs_in_ci(self) -> None:
        """Перевірка дерева не замінює самотест самого інструмента."""
        self.assertIn("tools/pascal/wsm-pascal-sources --selftest", self.text)

    def test_it_compiles_every_program_in_the_tree(self) -> None:
        """Discovery must follow the `program` keyword, not one file extension.

        This assertion used to require the literal ``git ls-files '*.lpr'``,
        which pinned the bug instead of the property: the tree has five
        ``*.pas`` programs and no ``*.lpr`` at all, so the step printed "No
        Pascal programs in the tree yet" and passed without compiling
        anything. A test that demands the broken glob keeps the gate dead.
        """
        self.assertIn("'*.pas' '*.pp' '*.lpr'", self.text)
        self.assertIn("program[[:space:]]", self.text)
        self.assertIn("fpc -O2", self.text)

    def test_it_fails_when_sources_exist_but_no_program_is_found(self) -> None:
        """An empty filter is a broken filter, not an empty tree."""
        self.assertIn("none was recognised as a program", self.text)

    def test_a_compile_error_fails_the_run(self) -> None:
        self.assertIn("Free Pascal refused to compile", self.text)
        self.assertIn("exit 1", self.text)

    def test_it_does_not_claim_success_when_there_is_nothing_to_build(self) -> None:
        self.assertIn("WSM_FPC_PROGRAMS=0", self.text)


class FpcWasiBuildTests(unittest.TestCase):
    """The scheduled FPC workflow must use real repository tools and evidence."""

    WORKFLOW = ROOT / ".github" / "workflows" / "fpc-wasi-build.yml"

    def setUp(self) -> None:
        self.text = self.WORKFLOW.read_text(encoding="utf-8", errors="surrogateescape")
        self.data = yaml.load(self.text, Loader=yaml.BaseLoader)
        self.steps = self.data["jobs"]["build"]["steps"]

    def step(self, needle: str) -> dict:
        for item in self.steps:
            if needle in (item.get("name") or ""):
                return item
        raise AssertionError(f"no step matching {needle!r}")

    def test_it_fetches_the_upstream_cross_compiler(self) -> None:
        self.assertIn("downloads.freepascal.org/fpc/snapshot/trunk/wasm32-wasi/", self.text)
        self.assertIn("fpc-3.3.1.wasm32-wasip1", self.text)

    def test_it_fails_when_the_cross_compiler_is_absent(self) -> None:
        """A build that silently skips the compiler proves nothing."""
        self.assertIn("ppcrosswasm32 не знайдено", self.text)
        self.assertIn("exit 1", self.text)

    def test_it_builds_with_the_define_the_guards_need(self) -> None:
        self.assertIn("-Twasip1 -Pwasm32", self.text)
        self.assertIn("-dWSM_WASI", self.text)

    def test_it_requires_both_compiler_outputs(self) -> None:
        step = self.step("Build every module that is declared conformant")
        self.assertIn('test -s "build/wasi/$program.wasm"', step["run"])

    def test_it_uses_the_existing_import_checker_and_manifest_identity(self) -> None:
        """The workflow must call the shipped checker with its real CLI."""
        checker = ROOT / "tools" / "pascal" / "wsm_wasi_imports_check.pas"
        self.assertTrue(checker.is_file())
        run = self.step("Check the modules against the shared profile")["run"]
        self.assertIn("build/fpc/wsm_wasi_imports_check", run)
        self.assertNotIn("wasi_imports_check.py", run)
        self.assertIn("--module", run)
        self.assertIn("--name", run)
        self.assertIn("--manifest tools/pascal/wasi-capabilities.json", run)
        self.assertIn("check_imports wsm_partition wsm-partition", run)
        self.assertIn("check_imports wsm_classify wsm-classify", run)
        self.assertNotIn("wasi-check-imports.py", run)
        self.assertNotIn("--tier witness", run)

    def test_it_pins_the_profile_runtime_version(self) -> None:
        self.assertIn("v51.0.0/wasmtime-v51.0.0-x86_64-linux.tar.xz", self.text)
        self.assertIn('"wasmtime 51.0.0"*', self.text)
        self.assertNotIn("v27.0.0", self.text)

    def test_it_runs_a_byte_exact_stdin_witness(self) -> None:
        """A non-empty stdout file is not an expectation comparison."""
        step = self.step("Run a byte-exact witness")
        run = step["run"]
        self.assertIn("scripts/wasi-smoke.sh", run)
        self.assertNotIn("wasi_smoke.py", run)
        self.assertIn("--expect tools/pascal/expected/wsm-partition-uefi.json", run)
        self.assertIn("--stdin-text", run)
        self.assertIn("--runtime-version 51.0.0", run)
        self.assertIn("--output build/wasi/wsm_partition.witness.json", run)
        self.assertIn("--disk /dev/nvme0n1 --size 1000204886016", run)
        self.assertNotIn("test -s /tmp/wasi-plan.json", run)

    def test_it_uploads_the_machine_readable_witness(self) -> None:
        step = self.step("Keep the modules and the witness")
        self.assertIn("build/wasi/*.wasm", step["with"]["path"])
        self.assertIn("build/wasi/*.witness.json", step["with"]["path"])

    def test_the_runtime_version_is_compared_as_a_prefix(self) -> None:
        """`wasmtime --version` prints a commit suffix; an exact match rejects it."""
        self.assertNotIn('test "$(wasmtime --version)" = "wasmtime 51.0.0"', self.text)
        self.assertIn('"wasmtime 51.0.0"*', self.text)

    def test_the_cross_compiler_is_given_its_unit_path(self) -> None:
        """Without -Fu the cross compiler fails on system.ppu and looks like a refusal."""
        self.assertIn("units/wasm32-wasip1/rtl", self.text)
        self.assertIn("-Fu\"$FPCUNITROOT\"", self.text)

    def test_a_missing_unit_tree_fails_loudly(self) -> None:
        self.assertIn("RTL для цілі не знайдено", self.text)

    def test_it_builds_every_declared_conformant_module(self) -> None:
        """A module declared witness but never built is a claim without a build."""
        import json

        manifest = json.loads(
            (ROOT / "tools" / "pascal" / "wasi-capabilities.json").read_text(encoding="utf-8", errors="surrogateescape")
        )
        conformant = {
            name.replace("-", "_")
            for name, spec in manifest["modules"].items()
            if spec.get("tier_verdict") in ("witness", "collector")
        }
        # preflight is deliberately excluded: BaseUnix under wasip1 is unverified.
        buildable = conformant - {"wsm_preflight"}
        for program in sorted(buildable):
            with self.subTest(program=program):
                self.assertIn(program, self.text,
                              f"{program} is declared conformant but never built")

    def test_a_failure_is_attributed_to_its_module(self) -> None:
        """One module failing must not hide the state of the others."""
        self.assertIn("GITHUB_STEP_SUMMARY", self.text)
        self.assertIn("**не зібрано**", self.text)

    def test_it_does_not_run_on_every_pull_request(self) -> None:
        """80 MB of toolchain per pull request is what the workflow budget forbids."""
        triggers = self.data["on"]
        self.assertEqual(sorted(triggers), ["schedule", "workflow_dispatch"])


class FpcDualConfigurationTests(unittest.TestCase):
    """A typo inside {$ifdef WSM_WASI} must not survive to the cross-compiler."""

    WORKFLOW = ROOT / ".github" / "workflows" / "fpc-build.yml"

    def setUp(self) -> None:
        self.text = self.WORKFLOW.read_text(encoding="utf-8", errors="surrogateescape")

    def test_every_program_is_compiled_in_both_configurations(self) -> None:
        self.assertIn("fpc -O2 -Mobjfpc -Sh -FUbuild/fpc", self.text)
        self.assertIn("-dWSM_WASI -FUbuild/fpc-wasi", self.text)

    def test_a_failure_in_either_configuration_fails_the_run(self) -> None:
        self.assertIn("WASI-гілка", self.text)
        self.assertIn("Free Pascal refused to compile", self.text)
        self.assertIn("exit 1", self.text)

    def test_the_two_configurations_do_not_share_output_directories(self) -> None:
        """Shared units would let one configuration's ppu mask the other's error."""
        self.assertIn("build/fpc-wasi", self.text)
        self.assertNotIn("-FUbuild/fpc -FEbuild/fpc -dWSM_WASI", self.text)

if __name__ == "__main__":
    unittest.main()
