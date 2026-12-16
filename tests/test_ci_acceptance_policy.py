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

    def test_native_fpc_ci_runs_the_wasm_import_auditor_selftest(self) -> None:
        workflow = (ROOT / ".github" / "workflows" / "fpc-build.yml").read_text(encoding="utf-8")
        source = ROOT / "tools" / "pascal" / "wsm_wasi_imports.pas"
        self.assertTrue(source.is_file())
        self.assertIn("git ls-files '*.pas' '*.pp' '*.lpr'", workflow)
        self.assertIn("- name: WASM import auditor self-test", workflow)
        self.assertIn("build/fpc/wsm_wasi_imports --selftest", workflow)


    def test_native_fpc_ci_runs_the_byte_exact_witness_selftest(self) -> None:
        source = ROOT / "tools" / "pascal" / "wsm_wasi_witness.pas"
        self.assertTrue(source.is_file())
        workflow = (ROOT / ".github" / "workflows" / "fpc-build.yml").read_text(encoding="utf-8")
        self.assertIn("- name: WASM byte-exact witness self-test", workflow)
        self.assertIn("build/fpc/wsm_wasi_witness --selftest", workflow)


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
        self.assertIn("ppcwasm32.wasm WASI-компілятор не знайдено", self.text)
        self.assertIn("exit 1", self.text)

    def test_the_wasi_cross_compiler_runs_under_wasmtime(self) -> None:
        """Run the WASI compiler with one root preopen and disjoint host staging."""
        self.assertIn("wasmtime run", self.text)
        self.assertIn('cross_guest="/.fpc-wasi-toolchain', self.text)
        self.assertIn('export PPCROSS_WASM="$cross"', self.text)
        self.assertIn('echo "PPCROSS_GUEST=$cross_guest" >> "$GITHUB_ENV"', self.text)
        self.assertIn('toolchain_dir="$GITHUB_WORKSPACE/.fpc-wasi-toolchain"', self.text)
        self.assertIn('--dir "$GITHUB_WORKSPACE::/"', self.text)
        self.assertNotIn('--dir "$GITHUB_WORKSPACE::/workspace"', self.text)
        self.assertNotIn('--dir "/tmp/fpc-wasi::/toolchain"', self.text)
        self.assertIn('guest_unitroot="/.fpc-wasi-toolchain', self.text)
        self.assertIn('--env PWD=/', self.text)
        self.assertNotIn('chmod +x "$cross"', self.text)

    def test_it_builds_with_the_define_the_guards_need(self) -> None:
        self.assertIn("-Twasip1 -Pwasm32", self.text)
        self.assertIn("-dWSM_WASI", self.text)

    def test_it_requires_both_compiler_outputs(self) -> None:
        step = self.step("Build every module that is declared conformant")
        self.assertIn('test -s "build/wasi/$program.wasm"', step["run"])

    def test_wasi_capability_audit_uses_the_native_fpc_tool(self) -> None:
        """The build's capability comparison must not depend on Python."""
        source = ROOT / "tools" / "pascal" / "wsm_wasi_imports.pas"
        self.assertTrue(source.is_file())
        self.assertIn("program wsm_wasi_imports;", source.read_text(encoding="utf-8"))
        build = self.step("Build the native FPC WASM import auditor")["run"]
        self.assertIn("fpc -Mobjfpc -Sh", build)
        self.assertIn("wsm-wasi-imports --selftest", build)
        run = self.step("Record capability profile comparison (non-blocking until ratification)")["run"]
        self.assertIn("build/fpc-tools/wsm-wasi-imports", run)
        self.assertNotIn("python3 scripts/wasi_imports_check.py", run)
        self.assertIn("--module", run)
        self.assertIn("--name", run)
        self.assertIn("--manifest tools/pascal/wasi-capabilities.json", run)
        for module in ("wsm_partition", "wsm_classify", "wsm_profile", "wsm_install"):
            self.assertIn(f"audit_imports {module} {module.replace('_', '-')}", run)
        self.assertIn('if [ "$status" -eq 1 ]; then', run)
        self.assertIn("pending (profile mismatch)", run)
        self.assertIn('exit "$status"', run)
        self.assertIn("non-blocking until ratification", self.text)
        self.assertIn("--module build/wasi/bazar.wasm --observe", run)
        self.assertIn("bazar.imports.json", run)
        self.assertIn("NOT_VERIFIED", run)
        self.assertNotIn("audit_imports bazar", run)
        self.assertIn("capability_authorized", source.read_text(encoding="utf-8"))
        makefile = (ROOT / "tools" / "pascal" / "Makefile").read_text(encoding="utf-8")
        self.assertIn("wasi-observe-bazar:", makefile)
        self.assertIn("./wsm-wasi-imports --module bazar.wasm --observe", makefile)


    def test_nar_limits_are_preflighted_before_filesystem_mutation(self) -> None:
        source = (ROOT / "tools/pascal/bazar_nar.pas").read_text(encoding="utf-8")
        implementation = source[source.index("implementation"):]
        preflight = implementation[implementation.index("procedure ValidateNode"):implementation.index("procedure UnpackNode")]
        unpack = implementation[implementation.index("procedure NarUnpack(S: TStream; const Dir: string);"):]
        self.assertIn("NodeCount >= NarMaxNodes", preflight)
        self.assertIn("Depth > NarMaxDepth", preflight)
        self.assertIn("S.Seek(Int64(Len), soCurrent)", preflight)
        self.assertLess(unpack.index("ValidateNode(S, 0, NodeCount)"),
                        unpack.index("UnpackNode(S, ExcludeTrailingPathDelimiter(Dir)"))
        self.assertIn("if S.Position <> S.Size then", unpack)
        self.assertIn("nar-node-limit", (ROOT / "tools/pascal/bazar.pas").read_text(encoding="utf-8"))

    def test_nar_cleanup_uses_filesystem_directory_checks_on_wasi(self) -> None:
        source = (ROOT / "tools/pascal/bazar_nar.pas").read_text(encoding="utf-8")
        implementation = source[source.index("implementation"):]
        cleanup = implementation[implementation.index("procedure RemoveTree"):implementation.index("function BazarTempDirectory")]
        self.assertIn("if IsLink(P) then", cleanup)
        self.assertIn("else if DirectoryExists(P) then", cleanup)
        self.assertIn("PathExistsNoFollow(P)", cleanup)
        self.assertIn("StillExists := PathExistsNoFollow(Dir)", cleanup)
        self.assertIn("if StillExists then", cleanup)
        self.assertIn("не вдалося видалити каталог під час очищення", cleanup)
        self.assertNotIn("(SR.Attr and faDirectory)", cleanup)
        self.assertIn("SnapshotDirectoryNames(Dir, Names)", cleanup)
        self.assertIn("procedure SnapshotDirectoryNames(const Dir: string; Names: TStrings);", implementation)
        snapshot = implementation[implementation.index("procedure SnapshotDirectoryNames"):implementation.index("procedure RemoveTree")]
        self.assertIn("fpOpenDir(PChar(Dir))", snapshot)
        self.assertIn("fpReadDir(Directory^)", snapshot)
        self.assertIn("@Entry^.d_name[0]", snapshot)
        self.assertIn("Names.Add(Name)", snapshot)
        self.assertIn("FindFirst(IncludeTrailingPathDelimiter(Dir) + '*'", snapshot)
        self.assertIn("FindClose(SR)", snapshot)
        self.assertIn("function UnlinkPath(const Path: string): Boolean;", implementation)
        self.assertIn("fpUnlink(PChar(Path)) = 0", implementation)
        bazar = (ROOT / "tools/pascal/bazar.pas").read_text(encoding="utf-8")
        remove_installed = bazar[bazar.index("procedure RemoveInstalled"):bazar.index("function InstalledNarHash")]
        self.assertIn("RemoveTree(Dest)", remove_installed)
        self.assertIn("if PathExistsNoFollow(Dest) then", remove_installed)

    def test_bazar_resolves_a_guest_temp_directory_for_wasi(self) -> None:
        nar = (ROOT / "tools/pascal/bazar_nar.pas").read_text(encoding="utf-8")
        bazar = (ROOT / "tools/pascal/bazar.pas").read_text(encoding="utf-8")
        self.assertIn("function BazarTempDirectory: string;", nar)
        self.assertIn("GetEnvironmentVariable('TMPDIR')", nar)
        self.assertIn("{$IFDEF WSM_WASI}", nar)
        self.assertIn("Candidate := '/tmp';", nar)
        self.assertNotIn("GetTempDir", bazar)
        self.assertIn("DirectoryExists(BazarTempDirectory)", bazar)
        step = self.step("Run Bazar self-tests under Wasmtime")
        self.assertIn('TEMP_GUEST="/tmp/bazar-$GITHUB_RUN_ID"', step["run"])
        self.assertIn('--env TMPDIR="$TEMP_GUEST"', step["run"])
        self.assertIn('--dir "$GITHUB_WORKSPACE::/"', step["run"])
        bazar = (ROOT / "tools/pascal/bazar.pas").read_text(encoding="utf-8")
        self.assertIn("if DirectoryExists(Candidate) or FileExists(Candidate) or IsLink(Candidate) then", bazar)

    def test_wasi_witness_uses_the_native_fpc_runner(self) -> None:
        source = ROOT / "tools" / "pascal" / "wsm_wasi_witness.pas"
        self.assertTrue(source.is_file())
        workflow = (ROOT / ".github" / "workflows" / "fpc-wasi-build.yml").read_text(encoding="utf-8")
        self.assertIn("build/fpc-tools/wsm-wasi-witness --selftest", workflow)
        self.assertIn("build/fpc-tools/wsm-wasi-witness", workflow)
        self.assertNotIn("python3 scripts/wasi_smoke.py", workflow)
        makefile = (ROOT / "tools" / "pascal" / "Makefile").read_text(encoding="utf-8")
        self.assertNotIn("python3 ../../scripts/wasi_smoke.py", makefile)
        self.assertIn("./wsm-wasi-witness", makefile)


    def test_it_pins_the_profile_runtime_version(self) -> None:
        self.assertIn("v51.0.0/wasmtime-v51.0.0-x86_64-linux.tar.xz", self.text)
        self.assertIn('"wasmtime 51.0.0"*', self.text)
        self.assertNotIn("v27.0.0", self.text)

    def test_it_runs_a_byte_exact_stdin_witness(self) -> None:
        """A non-empty stdout file is not an expectation comparison."""
        step = self.step("Run a byte-exact witness")
        run = step["run"]
        self.assertIn("build/fpc-tools/wsm-wasi-witness", run)
        self.assertNotIn("python3 scripts/wasi_smoke.py", run)
        self.assertIn("--expect tools/pascal/expected/wsm-partition-uefi.json", run)
        self.assertIn("--stdin-text", run)
        self.assertIn("--runtime-version 51.0.0", run)
        self.assertIn("--output build/wasi/wsm_partition.witness.json", run)
        self.assertIn("--disk /dev/nvme0n1 --size 1000204886016", run)
        self.assertNotIn("test -s /tmp/wasi-plan.json", run)

    def test_bazar_self_tests_execute_under_the_wasi_runtime(self) -> None:
        step = self.step("Run Bazar self-tests under Wasmtime")
        run = step["run"]
        self.assertIn("timeout 180s wasmtime run", run)
        self.assertIn("build/wasi/bazar.wasm test", run)
        self.assertIn("grep -Fx 'усі перевірки пройдено'", run)
        self.assertIn('--env BAZAR_ROOT="$TEMP_GUEST/store"', run)
        self.assertIn("--env BAZAR_TRACE_REMOVE=1", run)
        self.assertIn("fpc-wasi-build-${{ github.sha }}", self.text)
        bazar = (ROOT / "tools/pascal/bazar.pas").read_text(encoding="utf-8")
        self.assertIn("bazar WASI self-test: hardware variants", bazar)
        self.assertIn("bazar WASI self-test: dependencies", bazar)
        self.assertIn('build/wasi/*.selftest.txt', self.step("Keep the modules and the witness")["with"]["path"])

    def test_it_uploads_the_machine_readable_witness(self) -> None:
        step = self.step("Keep the modules and the witness")
        self.assertIn("build/wasi/*.wasm", step["with"]["path"])
        self.assertIn("build/wasi/*.witness.json", step["with"]["path"])
        self.assertIn("build/wasi/*.imports.json", step["with"]["path"])

    def test_the_runtime_version_is_compared_as_a_prefix(self) -> None:
        """`wasmtime --version` prints a commit suffix; an exact match rejects it."""
        self.assertNotIn('test "$(wasmtime --version)" = "wasmtime 51.0.0"', self.text)
        self.assertIn('"wasmtime 51.0.0"*', self.text)

    def test_the_cross_compiler_is_given_its_unit_path(self) -> None:
        """The host discovers RTL folders and passes their guest-mounted paths."""
        self.assertIn("units/wasm32-wasip1/rtl", self.text)
        self.assertIn("FPCUNITROOT_HOST", self.text)
        self.assertIn("system.ppu", self.text)
        self.assertIn("FPC_SYSTEM_UNIT", self.text)
        self.assertIn('-Fu"$FPC_SYSTEM_UNIT"', self.text)
        self.assertIn('-Fu$guest_dir', self.text)
        self.assertIn('guest_dir="$FPCUNITROOT${directory#"$FPCUNITROOT_HOST"}"', self.text)
        self.assertNotIn('/toolchain${directory#/tmp/fpc-wasi}', self.text)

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

    def test_bazar_build_is_attempted_even_if_a_reader_fails(self) -> None:
        """The package manager has its own compile gate; reader failures must not skip it."""
        build_index = self.text.index("Build every module that is declared conformant")
        bazar_index = self.text.index("Build Bazar for wasm32-wasip1")
        enforce_index = self.text.index("Enforce declared WASI reader builds")
        self.assertLess(build_index, bazar_index)
        self.assertLess(bazar_index, enforce_index)
        self.assertIn('echo "WASI_READER_FAILURES=$failed" >> "$GITHUB_ENV"', self.text)
        self.assertIn("if: always()", self.text)

    def test_unit_search_failure_emits_a_compiler_trace(self) -> None:
        self.assertIn("-vt -vu", self.text)
        self.assertIn(".search.log", self.text)

    def test_guix_signature_does_not_load_dynlibs_under_wasi(self) -> None:
        source = (ROOT / "tools/pascal/bazar_guix_signature.pas").read_text(encoding="utf-8")
        self.assertIn("{$IFNDEF WSM_WASI}", source)
        self.assertIn("TLibHandle = PtrUInt;", source)
        self.assertIn("{$IFDEF WSM_WASI}", source)
        self.assertIn("перевірка Guix Signature недоступна в WASI", source)
        self.assertIn("{$ENDIF}\nend;", source)

    def test_it_does_not_run_on_every_pull_request(self) -> None:
        """The 78 MB toolchain runs on schedule/manual or an explicitly CI-labelled PR."""
        triggers = self.data["on"]
        self.assertEqual(sorted(triggers), ["pull_request", "schedule", "workflow_dispatch"])
        self.assertEqual(triggers["pull_request"]["types"], ["labeled"])
        self.assertIn("contains(github.event.pull_request.labels.*.name, 'ci')", self.text)
        self.assertIn("github.event_name != 'pull_request'", self.text)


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
