# SPDX-License-Identifier: LicenseRef-Volnist
"""Hosted CI stays deliberately small; integration acceptance is manual."""

from __future__ import annotations

from pathlib import Path
import unittest

import yaml


ROOT = Path(__file__).resolve().parents[1]
WORKFLOW_PATH = ROOT / ".github" / "workflows" / "ci.yml"
RELEASE_WORKFLOW_PATH = ROOT / ".github" / "workflows" / "release-minimal-live.yml"
MAKEFILE_PATH = ROOT / "Makefile"


class CiAcceptancePolicyTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.workflow_text = WORKFLOW_PATH.read_text(encoding="utf-8")
        cls.workflow = yaml.load(cls.workflow_text, Loader=yaml.BaseLoader)

    def test_only_fast_checks_run_in_hosted_ci(self) -> None:
        self.assertEqual(set(self.workflow["jobs"]), {"checks"})
        job = self.workflow["jobs"]["checks"]
        self.assertEqual(job["runs-on"], "ubuntu-24.04")
        self.assertLessEqual(int(job["timeout-minutes"]), 10)

    def test_ci_runs_for_main_pushes_and_pull_requests(self) -> None:
        events = self.workflow["on"]
        self.assertEqual(events["push"]["branches"], ["main"])
        self.assertIn("pull_request", events)
        self.assertNotIn("workflow_dispatch", events)
        self.assertNotIn("paths", events["push"])
        self.assertNotIn("paths", events["pull_request"] or {})

    def test_ci_runs_tests_docs_and_channel_policy(self) -> None:
        steps = self.workflow["jobs"]["checks"]["steps"]
        commands = " ".join(step.get("run", "") for step in steps)
        self.assertIn("python -m unittest discover -s tests -p 'test_*.py' -v", commands)
        self.assertIn("python scripts/check_docs.py", commands)
        self.assertIn("--lock channels.lock.scm --policy free", commands)
        self.assertIn("--lock channels/compatibility.lock.scm --policy compatibility", commands)

    def test_slow_or_environmental_acceptance_is_not_in_hosted_ci(self) -> None:
        forbidden = (
            "qemu-system",
            "qemu-acceptance",
            "grub-mkrescue",
            "apt-get",
            "guix-install.sh",
            "workflow_dispatch",
            "acceptance-gates",
        )
        for marker in forbidden:
            with self.subTest(marker=marker):
                self.assertNotIn(marker, self.workflow_text)

    def test_ci_has_read_only_permissions_and_no_secrets(self) -> None:
        self.assertEqual(self.workflow["permissions"]["contents"], "read")
        self.assertNotIn("secrets.", self.workflow_text)

    def test_slow_qemu_checks_remain_available_as_manual_commands(self) -> None:
        makefile = MAKEFILE_PATH.read_text(encoding="utf-8")
        self.assertIn("qemu-acceptance-manual:", makefile)
        for script in (
            "scripts/ci_qemu_guest_smoke.sh",
            "scripts/ci_qemu_hwcheck_guest.py",
            "scripts/ci_cxl_qemu_guest.py",
        ):
            with self.subTest(script=script):
                self.assertIn(script, makefile)
        aggregate = next(
            line.split(":", 1)[1].split()
            for line in makefile.splitlines()
            if line.startswith("check:")
        )
        self.assertNotIn("qemu-acceptance-manual", aggregate)



class ReleaseAcceptanceTimeoutTests(unittest.TestCase):
    """A hung acceptance step must not be able to eat the whole release budget.

    qemu_boot_smoke.py bounds its own serial read (--timeout-seconds), but the
    release job ceiling is six hours. On 2026-11-28 the RC5 draft sat in "BIOS boot
    acceptance" for hours with no diagnosis: either the kill path did not take
    effect or the runner stopped reporting, and nothing at the workflow level
    bounded the step. The step-level timeout is the fail-closed backstop: the
    release fails with a diagnostic inside the job budget instead of hanging.
    """

    @classmethod
    def setUpClass(cls) -> None:
        cls.workflow = yaml.load(
            RELEASE_WORKFLOW_PATH.read_text(encoding="utf-8"), Loader=yaml.BaseLoader
        )

    def _steps(self) -> list[dict]:
        jobs = self.workflow["jobs"]
        self.assertIn("build-and-publish", jobs)
        return jobs["build-and-publish"]["steps"]

    def test_release_job_keeps_a_bounded_ceiling(self) -> None:
        job = self.workflow["jobs"]["build-and-publish"]
        self.assertLessEqual(int(job["timeout-minutes"]), 360)

    def test_every_qemu_acceptance_step_bounds_itself(self) -> None:
        qemu_steps = [
            step for step in self._steps()
            if "qemu_boot_smoke.py" in (step.get("run") or "")
        ]
        self.assertTrue(
            qemu_steps,
            "the release workflow no longer runs the QEMU boot smoke; update this test",
        )
        for step in qemu_steps:
            name = step.get("name", "<unnamed>")
            self.assertIn(
                "timeout-minutes", step,
                f"acceptance step {name!r} has no step-level timeout; a hung QEMU "
                "would consume the six-hour job budget",
            )
            self.assertLessEqual(
                int(step["timeout-minutes"]), 15,
                f"acceptance step {name!r} may not wait longer than 15 minutes",
            )

class PackageArchiveWorkflowTests(unittest.TestCase):
    """Legacy archive entry is read-only; binary publication uses scoped H170 lanes."""

    WORKFLOW = ROOT / ".github" / "workflows" / "package-archives.yml"

    def setUp(self) -> None:
        self.text = self.WORKFLOW.read_text(encoding="utf-8")
        self.workflow = yaml.load(self.text, Loader=yaml.BaseLoader)

    def test_the_fixed_plan_job_is_enabled_on_main(self) -> None:
        job = self.workflow["jobs"]["plan"]
        self.assertNotEqual(job.get("if"), "${{ false }}")
        self.assertEqual(job["if"], "${{ github.ref == 'refs/heads/main' }}")

    def test_workflow_is_manual_only_and_read_only(self) -> None:
        self.assertEqual(set(self.workflow["on"]), {"workflow_dispatch"})
        self.assertEqual(self.workflow["permissions"], {"contents": "read"})
        self.assertNotIn("ВЛАСНИК ДАВ ДОЗВІЛ", self.text)

    def test_only_the_fixed_h170_free_manifest_is_evaluated(self) -> None:
        steps = self.workflow["jobs"]["plan"]["steps"]
        plan = next(step for step in steps if step.get("name") == "Evaluate the fixed H170 Free package plan")
        self.assertIn("guix time-machine -C channels.lock.scm", plan["run"])
        self.assertIn("--dry-run --no-grafts", plan["run"])
        self.assertIn("--manifest=drivers/profiles/h170-free-packages.scm", plan["run"])
        self.assertNotIn("wsm-tools", plan["run"])
        self.assertNotIn("inputs", plan["run"])

    def test_no_arbitrary_shell_input_or_binary_export_remains(self) -> None:
        for forbidden in (
            "inputs:",
            "github.event.inputs",
            "${{ inputs.",
            "packages-*",
            "*[!A-Za-z0-9._+-]*",
            "actions/upload-artifact",
            "guix archive --export",
            "gh release",
            "guix publish",
            "GH_TOKEN",
            "contents: write",
            "pages: write",
        ):
            with self.subTest(forbidden=forbidden):
                self.assertNotIn(forbidden, self.text)

    def test_the_fixed_h170_substitute_lane_remains_separate(self) -> None:
        substitutes = (ROOT / ".github" / "workflows" / "substitutes.yml").read_text(encoding="utf-8")
        self.assertIn("drivers/profiles/h170-free-packages.scm", substitutes)
        self.assertIn("guix publish", substitutes)


class StartupBenchmarkTests(unittest.TestCase):
    """The cost of starting the installer must be measurable, not argued about."""

    SCRIPT = ROOT / "scripts" / "bench_installer_startup.py"

    def test_the_benchmark_exists_and_measures_three_things(self) -> None:
        text = self.SCRIPT.read_text(encoding="utf-8")
        for expected in ("interpreter floor", "entry point import", "wsm-install --version"):
            with self.subTest(expected=expected):
                self.assertIn(expected, text)

    def test_it_can_compare_a_compiled_candidate(self) -> None:
        self.assertIn("--compare", self.SCRIPT.read_text(encoding="utf-8"))

    def test_it_reports_and_does_not_gate(self) -> None:
        """A threshold nobody agreed to is how a measurement becomes a flaky gate."""
        text = self.SCRIPT.read_text(encoding="utf-8")
        self.assertIn("It reports; it never fails a build", text)
        self.assertNotIn("sys.exit(1)", text)

    def test_it_refuses_a_meaningless_sample_size(self) -> None:
        self.assertIn("--runs below 3 is noise", self.SCRIPT.read_text(encoding="utf-8"))


class FreePascalBuildTests(unittest.TestCase):
    """A Pascal file nothing compiles is source text, not a program."""

    WORKFLOW = ROOT / ".github" / "workflows" / "fpc-build.yml"

    def setUp(self) -> None:
        self.text = self.WORKFLOW.read_text(encoding="utf-8")

    def test_the_toolchain_version_is_pinned_and_checked(self) -> None:
        self.assertIn("fp-compiler-3.2.2", self.text)
        self.assertIn('test "$(fpc -iV)" = "3.2.2"', self.text)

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


class PascalSourceContractTests(unittest.TestCase):
    """fpc accepts a file with no licence, no mode and a mismatched name. This does not."""

    SCRIPT = ROOT / "scripts" / "check_pascal_sources.py"

    def setUp(self) -> None:
        import importlib.util

        spec = importlib.util.spec_from_file_location("check_pascal_sources", self.SCRIPT)
        self.module = importlib.util.module_from_spec(spec)
        assert spec.loader is not None
        spec.loader.exec_module(self.module)

    def write(self, name: str, text: str) -> "object":
        import tempfile
        from pathlib import Path as _Path

        directory = tempfile.mkdtemp()
        path = _Path(directory) / name
        path.write_text(text, encoding="utf-8")
        return path

    def test_a_conforming_unit_passes(self) -> None:
        path = self.write(
            "demo.pas",
            "// SPDX-License-Identifier: LicenseRef-Volnist\n"
            "unit demo;\n{$mode objfpc}\ninterface\nimplementation\nend.\n",
        )
        self.assertEqual(self.module.check(path), [])

    def test_a_missing_licence_line_is_named(self) -> None:
        path = self.write("demo.pas", "unit demo;\n{$mode objfpc}\nend.\n")
        self.assertTrue(any("LicenseRef-Volnist" in p for p in self.module.check(path)))

    def test_a_missing_mode_directive_is_named(self) -> None:
        path = self.write(
            "demo.pas",
            "// SPDX-License-Identifier: LicenseRef-Volnist\nunit demo;\nend.\n",
        )
        self.assertTrue(any("{$mode" in p for p in self.module.check(path)))

    def test_a_unit_named_after_another_file_is_named(self) -> None:
        path = self.write(
            "demo.pas",
            "// SPDX-License-Identifier: LicenseRef-Volnist\n"
            "unit other;\n{$mode objfpc}\nend.\n",
        )
        self.assertTrue(any("declares 'other'" in p for p in self.module.check(path)))

    def test_a_debug_block_on_stdout_is_named(self) -> None:
        path = self.write(
            "demo.pas",
            "// SPDX-License-Identifier: LicenseRef-Volnist\n"
            "unit demo;\n{$mode objfpc}\n{$ifdef DEBUG}writeln('x');{$endif}\nend.\n",
        )
        self.assertTrue(any("DEBUG" in p for p in self.module.check(path)))

    def test_an_empty_tree_is_not_a_failure(self) -> None:
        """The check runs before any Pascal exists; it must not block the tree."""
        self.assertIn("no Pascal sources yet", self.SCRIPT.read_text(encoding="utf-8"))


class FpcWasiBuildTests(unittest.TestCase):
    """The scheduled FPC workflow must use real repository tools and evidence."""

    WORKFLOW = ROOT / ".github" / "workflows" / "fpc-wasi-build.yml"

    def setUp(self) -> None:
        self.text = self.WORKFLOW.read_text(encoding="utf-8")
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
        checker = ROOT / "scripts" / "wasi_imports_check.py"
        self.assertTrue(checker.is_file())
        run = self.step("Check the modules against the shared profile")["run"]
        self.assertIn("scripts/wasi_imports_check.py", run)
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
        self.assertIn("scripts/wasi_smoke.py", run)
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
            (ROOT / "tools" / "pascal" / "wasi-capabilities.json").read_text(encoding="utf-8")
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
        self.text = self.WORKFLOW.read_text(encoding="utf-8")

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
