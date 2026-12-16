# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The FPC edition must be buildable, read-only, and free of Python."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools" / "pascal" / "wsm_hwcheck.pas"
PKG = ROOT / "wsm" / "packages" / "fpc-tools.scm"
TRUNK = ROOT / "wsm" / "packages" / "fpc-trunk.scm"
VYSHNIA = ROOT / "wsm" / "packages" / "vyshnia.scm"
IMAGE_BUILD = ROOT / "ui" / "guix" / "build-image.sh"
MAKE = ROOT / "tools" / "pascal" / "Makefile"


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
        self.assertIn("'\\\"'", self.text)

    def test_an_empty_report_is_a_failure_not_a_success(self) -> None:
        self.assertIn("no PCI devices were readable", self.text)
        self.assertIn("Halt(4)", self.text)


class PackageTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = PKG.read_text(encoding="utf-8")

    def test_it_builds_with_fpc(self) -> None:
        self.assertIn("(gnu packages pascal)", self.text)
        self.assertIn("fpc", self.text)

    def test_no_python_enters_the_closure(self) -> None:
        for marker in ("python-build-system", "python-jsonschema", "(gnu packages python"):
            self.assertNotIn(marker, self.text, f"Python dependency present: {marker}")

    def test_it_installs_exactly_one_binary(self) -> None:
        self.assertIn("install-file", self.text)
        self.assertIn("/bin", self.text)


class TrunkRecipeTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = TRUNK.read_text(encoding="utf-8")

    def test_it_is_a_channel_module(self) -> None:
        self.assertIn("(define-module (wsm packages fpc-trunk)", self.text)
        self.assertIn("(define-public fpc-trunk", self.text)

    def test_the_source_is_pinned(self) -> None:
        """An unpinned trunk checkout is a snapshot, not a channel recipe."""
        for marker in (
            "9f09d0a4273d3a5430196b8404a32978938af0c1",
            "0as02bjhln2dprzmrlra3lrmkx146nr0xjvxiah12fiqw8k0r93w",
        ):
            self.assertIn(marker, self.text, f"missing pin {marker}")

    def test_it_does_not_load_a_local_file(self) -> None:
        """A channel package must not depend on an agent's home directory."""
        for forbidden in ("/home/", "(load ", "local-file"):
            self.assertNotIn(forbidden, self.text, f"local dependency: {forbidden}")

    def test_upstream_license_is_inherited(self) -> None:
        self.assertIn("(inherit fpc)", self.text)
        self.assertNotIn("(license wsm-license)", self.text)

    def test_only_advertises_the_built_architecture(self) -> None:
        self.assertIn("(supported-systems '(\"x86_64-linux\"))", self.text)


class DownstreamArchitectureTests(unittest.TestCase):
    def test_vyshnia_fp_only_advertises_its_built_architecture(self) -> None:
        text = VYSHNIA.read_text(encoding="utf-8")
        block = text.split("(define-public vyshnia-fp", 1)[1].split("(define-public", 1)[0]
        self.assertIn("(supported-systems '(\"x86_64-linux\"))", block)


class ImageBuildProvenanceTests(unittest.TestCase):
    def test_channel_build_reads_only_the_committed_guix_lock(self) -> None:
        text = IMAGE_BUILD.read_text(encoding="utf-8")
        self.assertIn("git show HEAD:channels.lock.scm", text)
        self.assertIn('src="$src; Guix $guix_commit"', text)
        self.assertNotIn('guix_commit="$(sed -n', text)


class MakefileTests(unittest.TestCase):
    def test_the_makefile_passes_the_mode_flags(self) -> None:
        text = MAKE.read_text(encoding="utf-8")
        self.assertIn("-Mobjfpc", text)
        self.assertIn("-Sh", text)


class FpcTrunkBuildWorkflowTests(unittest.TestCase):
    PROFILE_WORKFLOW = ROOT / ".github" / "workflows" / "guix-profile-evaluation.yml"
    BUILD_WORKFLOW = ROOT / ".github" / "workflows" / "fpc-trunk-build.yml"

    def test_profile_evaluation_does_not_publish_or_upload_artifacts(self) -> None:
        text = self.PROFILE_WORKFLOW.read_text(encoding="utf-8")
        self.assertNotIn("actions/upload-artifact", text)
        self.assertNotIn("guix archive --export", text)
        self.assertNotIn("guix publish", text)

    def test_exact_recipe_build_has_compiler_and_ui_smoke(self) -> None:
        text = self.BUILD_WORKFLOW.read_text(encoding="utf-8")
        self.assertIn("Build exact fpc-trunk root and record its derivation", text)
        self.assertIn('(@ (wsm packages fpc-trunk) fpc-trunk)', text)
        self.assertIn('test "$FPC_VERSION" = "3.3.1"', text)
        self.assertIn("vyshnia-m0 --selftest", text)
        self.assertIn("-Xd", text)
        self.assertIn("GUIX_LD_WRAPPER_ALLOW_IMPURITIES=no", text)
        self.assertNotIn('"ui/src/**"', text)
        self.assertIn("Resolve the exact locked Guix profile", text)
        self.assertIn('PINNED_GUIX_PROFILE="$(guix time-machine -C channels.lock.scm)"', text)
        self.assertIn('test -x "$PINNED_GUIX_PROFILE/bin/guix"', text)
        self.assertIn('echo "PINNED_GUIX_BIN=$PINNED_GUIX_PROFILE/bin/guix" >> "$GITHUB_ENV"', text)
        self.assertIn('--guix-bin "$PINNED_GUIX_BIN"', text)
        self.assertIn('0123456789abcdfghijklmnpqrsvwxyz', text)
        self.assertIn("GITHUB_EVENT_PATH", text)
        self.assertIn('test "$(git rev-parse HEAD)" = "$PR_HEAD_SHA"', text)

    def test_draft_release_export_uses_the_pinned_guix_executable(self) -> None:
        text = self.BUILD_WORKFLOW.read_text(encoding="utf-8")
        self.assertIn('"$PINNED_GUIX_BIN" archive --export "$FPC_STORE"', text)
        self.assertNotIn('"$PINNED_GUIX_BIN/bin/guix"', text)

    def test_draft_release_uses_a_disposable_archive_key_and_publishes_only_its_public_half(self) -> None:
        text = self.BUILD_WORKFLOW.read_text(encoding="utf-8")
        key_generation = text.index('sudo "$PINNED_GUIX_BIN" archive --generate-key')
        archive_export = text.index('"$PINNED_GUIX_BIN" archive --export "$FPC_STORE"')
        self.assertLess(key_generation, archive_export)
        self.assertIn("refusing to reuse a pre-existing Guix archive signing key", text)
        self.assertIn('sudo install -m 0644 /etc/guix/signing-key.pub "$PUBKEY"', text)
        self.assertIn('cp "$PUBKEY" evidence/fpc-trunk-archive-signing-key.pub', text)
        self.assertIn('"$NAME" "$NAME.sha256" "$PUBKEY"', text)
        self.assertIn('sudo "$PINNED_GUIX_BIN" archive --export "$FPC_STORE"', text)
        self.assertIn('sudo rm -f /etc/guix/signing-key.sec', text)
        self.assertEqual(text.count("trap cleanup_archive_signing_key EXIT"), 1)
        self.assertNotIn('gh release upload "$TAG" "$NAME" "$NAME.sha256" /etc/guix/signing-key.sec', text)
        self.assertIn("disposable per-run CI key", text)
        self.assertNotIn("if: github.event_name == 'push' && github.ref == 'refs/heads/main'", text)
        self.assertIn('if [ "$GITHUB_EVENT_NAME" = "push" ] && [ "$GITHUB_REF" = "refs/heads/main" ]; then', text)
        self.assertIn("Pull request validation: signed NAR export passed; release upload skipped.", text)
        self.assertIn("WSM channel authentication remains NOT_TESTED.", text)

    def test_archive_export_failure_boundary_distinguishes_a_completed_nar_export(self) -> None:
        text = self.BUILD_WORKFLOW.read_text(encoding="utf-8")
        self.assertIn("evidence/fpc-trunk-archive-exported.txt", text)
        self.assertIn("No owner-authorized substitute publication or client trust change was performed.", text)
        self.assertIn("FPC root/closure evidence was captured; the failure is in a later stage.", text)
        self.assertIn("No completed signed NAR export was recorded.", text)

    def test_root_closure_is_captured_and_uploaded(self) -> None:
        text = self.BUILD_WORKFLOW.read_text(encoding="utf-8")
        self.assertIn("cache-tools/scripts/capture_fpc_trunk_cache_manifest.py", text)
        self.assertIn("f226e4737f0a8ef6c502f279257eb6d4036fdd14", text)
        self.assertIn("--root-store-path", text)
        self.assertIn("--derivation-path", text)
        self.assertIn("--output evidence/fpc-trunk-cache-manifest.json", text)
        self.assertIn("fpc-trunk-build-evidence", text)
        self.assertIn("actions/upload-artifact@v7", text)

    def test_build_uses_the_locked_guix_and_does_not_disable_authentication(self) -> None:
        text = self.BUILD_WORKFLOW.read_text(encoding="utf-8")
        self.assertIn('PINNED_GUIX_PROFILE="$(guix time-machine -C channels.lock.scm)"', text)
        self.assertIn('test -x "$PINNED_GUIX_PROFILE/bin/guix"', text)
        self.assertIn('echo "PINNED_GUIX_BIN=$PINNED_GUIX_PROFILE/bin/guix" >> "$GITHUB_ENV"', text)
        self.assertIn('"$PINNED_GUIX_BIN" build -L . --derivations', text)
        self.assertNotIn("--disable-authentication", text)
        self.assertIn("wsm_channel_authentication", text)
        self.assertIn("NOT_TESTED", text)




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

    def test_remove_command_and_symlink_regression_are_present(self) -> None:
        # The CLI stays a thin front-end over the extracted manager unit.
        self.assertIn("bazar_manager", self.cli_text)
        self.assertIn("ParamStr(1) = 'remove'", self.cli_text)
        self.assertIn("fpSymlink(PChar(Outside", self.cli_text)
        self.assertIn("outside-link", self.cli_text)
        self.assertIn("FileExists(Outside + PathDelim + 'keep')", self.cli_text)

    def test_bazar_has_an_independent_fpc_ci_job(self) -> None:
        workflow = self.FPC_WORKFLOW.read_text(encoding="utf-8")
        jobs = workflow.split("\\njobs:\\n", 1)[1]
        self.assertIn("\\n  bazar:\\n", jobs)
        build_job = jobs.split("\\n  build:\\n", 1)[1].split("\\n  bazar:\\n", 1)[0]
        bazar_job = jobs.split("\\n  bazar:\\n", 1)[1]
        self.assertNotIn("Bazar package manager integration tests", build_job)
        self.assertIn("name: Bazar package manager (Free Pascal 3.2.2)", bazar_job)
        self.assertIn("make -C tools/pascal bazar", bazar_job)
        self.assertIn("tools/pascal/bazar test", bazar_job)
        self.assertIn("tools/pascal/bazar narinfo-test", bazar_job)
        self.assertIn("Bazar narinfo signature compatibility tests", bazar_job)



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


if __name__ == "__main__":
    unittest.main()
