# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The active WSM toolchain is Free Pascal; packages are managed by Bazar."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools" / "pascal" / "wsm_hwcheck.pas"


class SourceTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = SRC.read_text(encoding="utf-8")

    def test_it_is_a_program_not_a_unit(self) -> None:
        self.assertRegex(self.text, r"(?m)^program wsm_hwcheck;")

    def test_it_uses_ansi_strings(self) -> None:
        """Without {$H+} the JSON builder truncates on non-ASCII bytes."""
        self.assertIn("{$H+}", self.text)

    def test_it_emits_every_field_the_schema_requires(self) -> None:
        for field in (
            "device_id", "category", "bus", "discovery_status",
            "driver", "firmware", "functional_tests", "evidence",
        ):
            self.assertIn(f'"{field}"', self.text, f"missing required field {field}")

    def test_it_never_writes_to_a_device(self) -> None:
        """The whole product promise is read-only."""
        for forbidden in ("fpOpen", "fpWrite", "AssignFile", "Rewrite("):
            if forbidden == "AssignFile":
                continue  # used for reading; Reset only
            self.assertNotIn(forbidden, self.text, f"write path present: {forbidden}")
        self.assertNotIn("Rewrite(", self.text)

    def test_json_strings_are_escaped(self) -> None:
        self.assertIn("JsonEscape", self.text)
        self.assertIn(r'''  '"': Result := Result + '\"';''', self.text)
        self.assertIn(r"""  '\': Result := Result + '\\';""", self.text)
        self.assertIn(r"Format('\u%.4x'", self.text)

    def test_an_empty_report_is_a_failure_not_a_success(self) -> None:
        self.assertIn("no PCI devices were readable", self.text)
        self.assertIn("Halt(4)", self.text)


class LegacyWorkflowRetirementTests(unittest.TestCase):
    LEGACY_WORKFLOWS = (
        ".github/workflows/guix-profile-evaluation.yml",
        ".github/workflows/fpc-trunk-build.yml",
        ".github/workflows/fpc-wasip1.yml",
        ".github/workflows/substitutes.yml",
        ".github/workflows/h170-gp107-release.yml",
        ".github/workflows/wasi-smoke.yml",
    )

    def test_guix_system_jobs_are_not_active_workflows(self) -> None:
        for relative in self.LEGACY_WORKFLOWS:
            with self.subTest(workflow=relative):
                self.assertFalse(
                    (ROOT / relative).exists(),
                    f"legacy Guix job must not remain active: {relative}",
                )

    def test_active_build_and_package_jobs_do_not_bootstrap_guix(self) -> None:
        active = (
            ".github/workflows/fpc-build.yml",
            ".github/workflows/fpc-wasi-build.yml",
            ".github/workflows/bazar.yml",
            ".github/workflows/fpc-package.yml",
            ".github/workflows/native-runner-guard.yml",
            ".github/workflows/ui-core.yml",
            ".github/workflows/narinfo-fpc-selftest.yml",
        )
        forbidden = (
            "apt-get install -y guix",
            "guix time-machine",
            "guix-daemon",
            "guix system",
        )
        for relative in active:
            text = (ROOT / relative).read_text(encoding="utf-8")
            for marker in forbidden:
                with self.subTest(workflow=relative, marker=marker):
                    self.assertNotIn(marker, text)

    def test_hosted_workflows_use_native_fpc_bash_and_no_python_or_awk(self) -> None:
        workflows = (
            ".github/workflows/bazar.yml",
            ".github/workflows/fpc-build.yml",
            ".github/workflows/fpc-package.yml",
            ".github/workflows/native-runner-guard.yml",
            ".github/workflows/fpc-wasi-build.yml",
            ".github/workflows/ui-core.yml",
            ".github/workflows/narinfo-fpc-selftest.yml",
            ".github/workflows/profile-guard.yml",
        )
        for relative in workflows:
            text = (ROOT / relative).read_text(encoding="utf-8")
            with self.subTest(workflow=relative):
                self.assertNotIn("actions/setup-python", text)
                self.assertNotRegex(text, r"(?m)^\s*(?:python(?:3(?:\.\d+)?)?|pypy3?)\b")
                self.assertNotRegex(text, r"(?m)^\s*(?:awk|gawk|mawk)\b|\|\s*(?:awk|gawk|mawk)\b")

    def test_default_make_check_has_no_guix_channel_or_scheme_targets(self) -> None:
        makefile = (ROOT / "Makefile").read_text(encoding="utf-8")
        aggregate = next(line for line in makefile.splitlines() if line.startswith("check:"))
        for legacy in (
            "check-scheme-imports",
            "check-channel-artifacts",
            "check-channel-contract",
            "check-guix-eval",
            "check-compatibility-eval",
        ):
            with self.subTest(legacy=legacy):
                self.assertNotIn(legacy, aggregate)

    def test_bazar_is_the_dedicated_non_cancellable_package_job(self) -> None:
        text = (ROOT / ".github" / "workflows" / "bazar.yml").read_text(encoding="utf-8")
        self.assertIn("name: Bazar", text)
        self.assertIn("Build and test Bazar with FPC 3.2.2", text)
        self.assertIn("cancel-in-progress: false", text)
        self.assertIn("make -C tools/pascal bazar", text)
        self.assertIn("tools/pascal/bazar test", text)
        self.assertIn("make -C ui build/packages-selftest", text)

    def test_fpc_wasi_job_uses_the_wasip1_upstream_snapshot(self) -> None:
        text = (ROOT / ".github" / "workflows" / "fpc-wasi-build.yml").read_text(encoding="utf-8")
        self.assertIn("/wasm32-wasip1/fpc-3.3.1.wasm32-wasip1.", text)
        self.assertIn("Build a real wasm32-wasip1 module with FPC", text)
        self.assertIn("ppcrosswasm32", text)
        self.assertIn("wasmtime", text)


class FpcUaProjectionTests(unittest.TestCase):
    UNIT = ROOT / "tools" / "pascal" / "wsm_pascal_ua.pas"
    SELFTEST = ROOT / "tools" / "pascal" / "wsm_pascal_ua_selftest.pas"
    MAKEFILE = ROOT / "tools" / "pascal" / "Makefile"
    WORKFLOW = ROOT / ".github" / "workflows" / "fpc-build.yml"

    def test_ukrainian_projection_is_native_pascal(self) -> None:
        unit = self.UNIT.read_text(encoding="utf-8")
        selftest = self.SELFTEST.read_text(encoding="utf-8")
        self.assertIn("unit wsm_pascal_ua;", unit)
        self.assertIn("Українська проєкція ALGO v2.0", unit)
        self.assertIn("ProjectPascalUA", unit)
        self.assertIn("DecodePascalUAIdentifier", unit)
        self.assertIn("program wsm_pascal_ua_selftest;", selftest)
        self.assertIn("wsm_pascal_ua_smoke.generated.pas", selftest)

    def test_projection_selftest_runs_on_both_fpc_toolchains(self) -> None:
        makefile = self.MAKEFILE.read_text(encoding="utf-8")
        workflow = self.WORKFLOW.read_text(encoding="utf-8")
        self.assertIn("wsm-pascal-ua-selftest:", makefile)
        self.assertIn("wsm-pascal-ua-selftest", makefile.split(".PHONY:", 1)[1])
        self.assertIn("wsm-pascal-ua-selftest", workflow)
        self.assertIn("Compile Ukrainian Pascal projection with pinned FPC 3.3.1", workflow)
        self.assertIn("tools/pascal/wsm_pascal_ua.pas", workflow)
        self.assertIn("tools/pascal/wsm_pascal_ua_smoke.generated.pas", workflow)


class NativeFpcPackageTests(unittest.TestCase):
    LOCK = ROOT / "tools" / "pascal" / "fpc-trunk.lock"
    BUILD_SCRIPT = ROOT / "scripts" / "build-fpc-package.sh"
    INSTALL_SCRIPT = ROOT / "scripts" / "install-fpc-package.sh"
    WORKFLOW = ROOT / ".github" / "workflows" / "fpc-package.yml"
    INSTALLER_SELFTEST = ROOT / "tests" / "test_fpc_package_installer.sh"
    BAZAR_WORKFLOW = ROOT / ".github" / "workflows" / "bazar.yml"
    MAKEFILE = ROOT / "Makefile"

    def setUp(self) -> None:
        self.lock = self.LOCK.read_text(encoding="utf-8")
        self.build = self.BUILD_SCRIPT.read_text(encoding="utf-8")
        self.install = self.INSTALL_SCRIPT.read_text(encoding="utf-8")
        self.workflow = self.WORKFLOW.read_text(encoding="utf-8")

    def test_compiler_source_is_pinned_in_a_native_lock(self) -> None:
        values = dict(
            line.split("=", 1)
            for line in self.lock.splitlines()
            if line and not line.startswith("#")
        )
        self.assertEqual(values["format"], "1")
        self.assertEqual(values["version"], "3.3.1")
        self.assertEqual(values["repository"], "https://gitlab.com/freepascal.org/fpc/source.git")
        self.assertRegex(values["commit"], r"^[0-9a-f]{40}$")
        self.assertNotIn("wsm/packages/fpc-trunk.scm", self.build)

    def test_bootstrap_is_native_fpc_and_the_package_is_built_by_bazar(self) -> None:
        self.assertIn('bootstrap_version=$(fpc -iV)', self.build)
        self.assertIn('[[ "$bootstrap_version" == "3.2.2" ]]', self.build)
        self.assertIn('make -C "$src" all FPC=', self.build)
        self.assertIn('make -C "$src" install FPC="$src/compiler/ppcx64"', self.build)
        self.assertIn('ln -sfn "../lib/fpc/$version/ppcx64" "$prefix/bin/ppcx64"', self.build)
        self.assertIn('native_version=$("$native_compiler" -iV)', self.build)
        self.assertIn('installed_version=$(PATH="$prefix/bin:$PATH" PPC_EXEC_PATH="$prefix/lib/fpc/$version"', self.build)
        self.assertIn('"$dist/bazar" pack "$prefix" "$dist/fpc-$version.nar"', self.build)
        self.assertIn('git -C "$src" rev-parse HEAD', self.build)
        self.assertIn('git -C "$src" archive --prefix=', self.build)
        self.assertIn('share/licenses/fpc', self.build)
        for forbidden in ("guix time-machine", "guix-daemon", "guix build", "wsm/packages/fpc-trunk.scm"):
            self.assertNotIn(forbidden, self.build)

    def test_relocated_compiler_package_cannot_escape_its_store(self) -> None:
        self.assertIn('case "$resolved" in', self.build)
        self.assertIn('fail "symlink escapes the package:', self.build)
        self.assertIn('find "$prefix" -type l -print0', self.build)

    def test_installer_checks_all_release_assets_before_bazar_runs(self) -> None:
        self.assertIn('sha256sum --strict --check SHA256SUMS', self.install)
        self.assertIn('fpc-source-[0-9a-f]{7}\\.tar\\.xz', self.install)
        self.assertIn('[[ "$source_entries" == "0" || "$source_entries" == "1" ]]', self.install)
        self.assertIn('expected_entries=$((2 + source_entries))', self.install)
        self.assertIn('if [[ "$source_entries" == "1" ]]; then', self.install)
        self.assertIn('"$dist/bazar" install', self.install)
        self.assertIn('"$dist/bazar" check "$package_dir"', self.install)
        self.assertIn('[[ "$(dirname "$package_dir")" == "$root" ]]', self.install)

    def test_binary_only_and_source_distributed_installs_have_a_behavior_test(self) -> None:
        self.assertTrue(self.INSTALLER_SELFTEST.is_file())
        test_script = self.INSTALLER_SELFTEST.read_text(encoding="utf-8")
        self.assertIn("binary-only no", test_script)
        self.assertIn("with-source yes", test_script)
        self.assertIn("tampered", test_script)
        self.assertIn("unsupported", test_script)
        makefile = self.MAKEFILE.read_text(encoding="utf-8")
        target = makefile.split("check-fpc-package:", 1)[1].split("\n\n", 1)[0]
        self.assertIn("bash tests/test_fpc_package_installer.sh", target)
        workflow = self.BAZAR_WORKFLOW.read_text(encoding="utf-8")
        self.assertIn("Verify FPC package installer manifest contracts", workflow)
        self.assertIn("run: bash tests/test_fpc_package_installer.sh", workflow)
        self.assertEqual(workflow.count('      - "tests/test_fpc_package_installer.sh"'), 2)

    def test_binary_only_and_source_distributed_manifests_run_in_workflow(self) -> None:
        self.assertIn("tests/test_fpc_package_installer.sh", self.workflow)
        self.assertIn("Test binary-only and source-distributed installer manifests", self.workflow)

    def test_package_workflow_builds_exact_pr_head_and_preserves_evidence(self) -> None:
        self.assertIn('ref: ${{ github.event.pull_request.head.sha || github.sha }}', self.workflow)
        self.assertIn('cancel-in-progress: false', self.workflow)
        self.assertIn('fp-compiler-3.2.2', self.workflow)
        self.assertIn('scripts/build-fpc-package.sh', self.workflow)
        self.assertIn('scripts/install-fpc-package.sh', self.workflow)
        self.assertIn('test "$(fpc -iV)" = "3.2.2"', self.workflow)
        self.assertIn('test -s "$PPC_CONFIG_PATH/fpc.cfg"', self.workflow)
        self.assertIn('installed_fpc="$FPC_PREFIX/bin/fpc"', self.workflow)
        self.assertIn('export PPC_CONFIG_PATH PPC_EXEC_PATH', self.workflow)
        self.assertIn('installed_version="$(PPC_CONFIG_PATH="$PPC_CONFIG_PATH" PPC_EXEC_PATH="$PPC_EXEC_PATH" "$installed_fpc" -iV)"', self.workflow)
        self.assertIn('test "$installed_version" = "3.3.1"', self.workflow)
        self.assertIn('FPC="$installed_fpc"', self.workflow)
        self.assertEqual(self.workflow.count("-Futools/pascal"), 2)
        self.assertIn('-Fuui/src -Fuui/tools -Futools/pascal -o"$RUNNER_TEMP/out/vy"', self.workflow)
        self.assertIn('-Fuui/src -Fuui/tools -Futools/pascal -o"$RUNNER_TEMP/out/golden"', self.workflow)
        self.assertIn('needs: package', self.workflow)
        self.assertIn('if: github.event_name != \'pull_request\' && github.ref == \'refs/heads/main\'', self.workflow)
        self.assertIn('tag="fpc-${version}-${commit:0:7}-wsm-${GITHUB_SHA:0:7}"', self.workflow)
        self.assertNotIn('tag="fpc-3.3.1-', self.workflow)
        for forbidden in ("apt-get install -y guix", "guix time-machine", "guix-daemon", "wsm/packages/fpc-trunk.scm"):
            self.assertNotIn(forbidden, self.workflow)


class FpcBackendActionTests(unittest.TestCase):
    ACTION = ROOT / ".github" / "actions" / "fpc" / "action.yml"

    def test_composite_action_exports_the_native_compiler_backend(self) -> None:
        action = self.ACTION.read_text(encoding="utf-8")
        self.assertIn('echo "PPC_EXEC_PATH=$PPC_EXEC_PATH" >> "$GITHUB_ENV"', action)
        self.assertIn('PPC_EXEC_PATH="$PPC_EXEC_PATH"', action)


class BazarPackageManagerTests(unittest.TestCase):
    BAZAR = ROOT / "tools" / "pascal" / "bazar.pas"
    MANAGER = ROOT / "tools" / "pascal" / "bazar_manager.pas"
    CARD = ROOT / "ui" / "src" / "vy_card.pas"
    FPC_WORKFLOW = ROOT / ".github" / "workflows" / "fpc-build.yml"

    def setUp(self) -> None:
        self.text = self.MANAGER.read_text(encoding="utf-8")
        # Search executable bodies after declarations, not the interface prototypes.
        self.manager_text = self.text.split("implementation", 1)[1]
        self.cli_text = self.BAZAR.read_text(encoding="utf-8")
        self.card_text = self.CARD.read_text(encoding="utf-8")

    def test_remove_accepts_only_a_canonical_package_id(self) -> None:
        # Bazar delegates to the single package-card ID grammar; it must not
        # carry a second, subtly divergent copy of the same validation rules.
        block = self.text.split("implementation", 1)[1].split("function ValidInstallId", 1)[1].split("procedure RequireRegularInputFile", 1)[0]
        self.assertIn("Result := CardPackageIdValid(Id);", block)

        grammar = self.card_text.split("function ValidInstallId", 1)[1].split(
            "function CardPackageIdValid", 1
        )[0]
        self.assertIn("Length(Id) > CardPackageIdMax", grammar)
        self.assertIn("SimpleName(IdPart, 63, False)", grammar)
        self.assertIn("SimpleName(VersionPart, 31, True)", grammar)
        self.assertIn("Hash[I] in ['0'..'9', 'a'..'f']", grammar)
        card_bridge = self.card_text.split("function CardPackageIdValid", 1)[1].split(
            "function CardParse", 1
        )[0]
        self.assertIn("Result := ValidInstallId(Id);", card_bridge)

    def test_remove_joins_the_id_to_the_normalized_store_root(self) -> None:
        block = self.manager_text.split("procedure RemoveInstalled", 1)[1].split("function InstalledNarHash", 1)[0]
        self.assertIn("StoreRoot := NormalizeBazarRoot(Root, True);", block)
        self.assertIn("Dest := StoreRoot + PackageId;", block)
        self.assertIn("FindInstalledDependents(PackageId, StoreRoot,", block)
        self.assertIn("if IsLink(Dest) then", block)
        self.assertIn("RemoveTree(Dest)", block)

    def test_verify_uses_only_the_normalized_package_path(self) -> None:
        block = self.manager_text.split("function BazarManagerVerify", 1)[1].split(
            "function BazarManagerGcPreview", 1
        )[0]
        self.assertIn("PackagePath := ExcludeTrailingPathDelimiter(ExpandFileName(PackageDir));", block)
        self.assertIn("CheckCard(PackagePath, Heading)", block)
        self.assertIn("ReadPackageTrustReceiptForDir(StoreRoot, PackageId, PackagePath,", block)
        self.assertNotIn("CheckCard(PackageDir", block)
        self.assertNotIn("PackageId, PackageDir,", block)

    def test_cli_and_ui_inventory_only_return_canonical_package_ids(self) -> None:
        cli_list = self.manager_text.split("procedure ListBazar", 1)[1].split(
            "function BazarManagerList", 1
        )[0]
        ui_list = self.manager_text.split("function BazarManagerList", 1)[1].split(
            "function BazarManagerInstall", 1
        )[0]
        self.assertIn("ValidInstallId(SR.Name)", cli_list)
        self.assertIn("ValidInstallId(SR.Name)", ui_list)

    def test_gc_preview_validates_root_and_remains_read_only(self) -> None:
        block = self.manager_text.split("function BazarManagerGcPreview", 1)[1]
        self.assertIn("StoreRoot := NormalizeBazarRoot(Root, False);", block)
        self.assertIn("GC не виконано: корінь сховища відхилено.", block)
        self.assertIn("Жоден пакет не позначено кандидатом", block)
        self.assertIn("жоден файл не змінено", block.lower())

        fixture = (ROOT / "tools" / "pascal" / "bazar_manager_gc_selftest.pas").read_text(
            encoding="utf-8"
        )
        self.assertIn("BazarManagerGcPreview('', Report, ErrorText)", fixture)
        self.assertIn("fpSymlink(PChar(StoreRoot), PChar(LinkRoot))", fixture)
        self.assertIn("DirectoryExists(StoreRoot)", fixture)

        workflow = (ROOT / ".github" / "workflows" / "bazar.yml").read_text(
            encoding="utf-8"
        )
        self.assertIn("make -C tools/pascal bazar-manager-gc-selftest", workflow)

    def test_trust_command_uses_the_root_guarded_manager_api(self) -> None:
        manager = self.manager_text.split("function BazarManagerTrust", 1)[1].split(
            "function BazarManagerVerify", 1
        )[0]
        self.assertIn("NormalizeBazarRoot(Root, True)", manager)
        self.assertIn("PackagePath := StoreRoot + PackageId;", manager)
        self.assertIn("ReadPackageTrustReceiptForDir(StoreRoot, PackageId, PackagePath,", manager)

        trust_command = self.cli_text.split(
            "else if (ParamStr(1) = 'trust')", 1
        )[1].split("else if (ParamStr(1) = 'check')", 1)[0]
        self.assertIn("BazarManagerTrust(Args[0], Root", trust_command)
        self.assertNotIn("ReadPackageTrustReceiptForDir", trust_command)

    def test_trust_receipt_open_is_nofollow_and_descriptor_verified(self) -> None:
        trust_store = (ROOT / "tools" / "pascal" / "bazar_trust_store.pas").read_text(
            encoding="utf-8"
        )
        self.assertIn("O_RDONLY or O_NOFOLLOW or O_NONBLOCK", trust_store)
        self.assertIn("fpFStat(FD, St)", trust_store)
        self.assertIn("fpRead(FD,", trust_store)
        self.assertNotIn("SafeReceiptFile", trust_store)

        fixture = (ROOT / "tools" / "pascal" / "bazar_trust_store_selftest.pas").read_text(
            encoding="utf-8"
        )
        self.assertIn("symlink to an otherwise valid receipt", fixture)
        self.assertIn("FIFO receipt is rejected without blocking", fixture)
        self.assertIn("'Signer-Key-SHA256: ' + KeyHash", fixture)

    def test_remove_command_and_symlink_regression_are_present(self) -> None:
        # The CLI stays a thin front-end over the extracted manager unit.
        self.assertIn("bazar_manager", self.cli_text)
        self.assertIn("ParamStr(1) = 'remove'", self.cli_text)
        self.assertIn("fpSymlink(PChar(Outside", self.cli_text)
        self.assertIn("outside-link", self.cli_text)
        self.assertIn("FileExists(Outside + PathDelim + 'keep')", self.cli_text)

    def test_bazar_ci_is_separate_from_the_cancellable_system_build(self) -> None:
        workflow = self.FPC_WORKFLOW.read_text(encoding="utf-8")
        jobs = workflow.split("jobs:", 1)[1]
        self.assertRegex(jobs, r"(?m)^  build:$")
        self.assertNotRegex(jobs, r"(?m)^  bazar:$")
        bazar_workflow = ROOT / ".github" / "workflows" / "bazar.yml"
        self.assertTrue(bazar_workflow.is_file())

    def test_pack_publishes_only_a_complete_archive(self) -> None:
        block = self.manager_text.split("procedure PackNarSafely", 1)[1].split("procedure ListBazar", 1)[0]
        self.assertIn("CreateStageDir(Parent, '.bazar-pack-')", block)
        self.assertIn("NarPack(SourceDir, F)", block)
        self.assertIn("RenameFile(Payload, Dest)", block)
        self.assertIn("RemoveTree(Stage)", block)
        self.assertIn("procedure PackNarSafely", self.text)
        self.assertIn("PackNarSafely(Args[0], Args[1])", self.cli_text)

    def test_pack_preserves_existing_output_and_rejects_missing_source(self) -> None:
        self.assertIn("наявний архів не перезаписується", self.cli_text)
        self.assertIn("хибне джерело не залишає архіву або staging", self.cli_text)
        self.assertIn("preserve-existing-archive", self.cli_text)

    def test_unpack_publishes_only_a_complete_directory(self) -> None:
        block = self.manager_text.split("procedure UnpackNarSafely", 1)[1].split("procedure PackNarSafely", 1)[0]
        self.assertIn("CreateStageDir(Parent, '.bazar-unpack-')", block)
        self.assertIn("NarUnpack(S, Payload)", block)
        self.assertIn("IsLink(Payload) or not DirectoryExists(Payload)", block)
        self.assertIn("RenameFile(Payload, Dest)", block)
        self.assertIn("RemoveTree(Stage)", block)
        self.assertIn("UnpackNarSafely(F, Args[1])", self.cli_text)

    def test_unpack_regresses_partial_failure_and_existing_destination(self) -> None:
        self.assertIn("atomic-broken", self.cli_text)
        self.assertIn("пошкоджений NAR не лишає часткового каталогу або stage", self.cli_text)
        self.assertIn("наявне призначення не перезаписується", self.cli_text)

    def test_install_normalizes_root_before_reserving_exclusive_staging(self) -> None:
        stage = self.manager_text.split("function CreateStageDir", 1)[1].split("function ReadWhole", 1)[0]
        install = self.manager_text.split("function InstallNarWithHardware", 1)[1].split("function InstallNarWithTrust", 1)[0]
        self.assertIn("if CreateDir(Candidate) then", stage)
        self.assertIn("DirectoryExists(Candidate) or FileExists(Candidate) or IsLink(Candidate)", stage)
        self.assertIn("StoreRoot := NormalizeBazarRoot(Root, False);", install)
        self.assertIn("TmpRoot := CreateStageDir(StoreRoot, '.bazar-stage-')", install)
        self.assertIn("Dest := StoreRoot + Name + '-'", install)
        self.assertNotIn("RemoveTree(Tmp);", install)
        self.assertIn("ForeignStage", self.cli_text)
        self.assertIn("must survive", self.cli_text)




class BazarSecureUnpackTests(unittest.TestCase):
    """Security invariants for Bazar's Unix NAR extraction path."""

    def setUp(self) -> None:
        self.nar = (ROOT / "tools" / "pascal" / "bazar_nar.pas").read_text(encoding="utf-8")
        self.manager = (ROOT / "tools" / "pascal" / "bazar_manager.pas").read_text(encoding="utf-8")

    def test_unix_unpack_is_descriptor_relative(self) -> None:
        self.assertIn("external 'c' name 'openat'", self.nar)
        self.assertIn("external 'c' name 'mkdirat'", self.nar)
        self.assertIn("external 'c' name 'symlinkat'", self.nar)
        self.assertIn("O_DIRECTORY or O_NOFOLLOW", self.nar)
        self.assertIn("O_EXCL or O_NOFOLLOW", self.nar)
        self.assertIn("UnpackNodeAt(S, NodeFD, EntryName", self.nar)

    def test_unix_unpack_never_creates_files_by_rechecked_path(self) -> None:
        block = self.nar.split("procedure UnpackNodeAt", 1)[1].split("{$ENDIF}", 1)[0]
        self.assertIn("BazarOpenAt(ParentFD, PChar(Name)", block)
        self.assertIn("BazarFChmod(FileFD", block)
        self.assertNotIn("TFileStream.Create(Path, fmCreate)", block)
        self.assertNotIn("fpChmod(Path", block)

    def test_parent_path_is_walked_without_following_symlinks(self) -> None:
        block = self.nar.split("function OpenDirectoryPathNoFollow", 1)[1].split("procedure WriteFDAll", 1)[0]
        self.assertIn("O_RDONLY or O_DIRECTORY or O_NOFOLLOW", block)
        self.assertIn("BazarOpenAt(Result, PChar(Part)", block)

    def test_staging_is_private_at_creation(self) -> None:
        block = self.manager.split("function CreateStageDir", 1)[1].split("{ True: встановлено", 1)[0]
        self.assertIn("fpMkdir(PChar(Candidate), &700)", block)
        self.assertIn("if CreateDir(Candidate) then", block)

    def test_non_unix_fallback_remains_explicit(self) -> None:
        self.assertIn("{$IFNDEF UNIX}", self.nar)
        self.assertIn("UnpackNodePath(S,", self.nar)


if __name__ == "__main__":
    unittest.main()
