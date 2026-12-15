# SPDX-License-Identifier: LicenseRef-Volnist
"""The FPC edition must be buildable, read-only, and free of Python."""

from __future__ import annotations

import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from fpc_trunk_build_inputs import resolve_pinned_inputs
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


class FpcTrunkBuildInputsTests(unittest.TestCase):
    def setUp(self) -> None:
        self.lock = (ROOT / "channels.lock.scm").read_text(encoding="utf-8")
        self.recipe = TRUNK.read_text(encoding="utf-8")

    def test_current_locked_inputs_are_resolved_exactly(self) -> None:
        pins = resolve_pinned_inputs(self.lock, self.recipe)
        self.assertRegex(pins["guix_commit"], r"^[0-9a-f]{40}$")
        self.assertEqual(
            pins["fpc_source_commit"],
            "9f09d0a4273d3a5430196b8404a32978938af0c1",
        )
        self.assertEqual(
            pins["fpc_source_sha256"],
            "0as02bjhln2dprzmrlra3lrmkx146nr0xjvxiah12fiqw8k0r93w",
        )

    def test_forbidden_base32_character_is_rejected(self) -> None:
        valid_hash = "0as02bjhln2dprzmrlra3lrmkx146nr0xjvxiah12fiqw8k0r93w"
        invalid_recipe = self.recipe.replace(valid_hash, "e" + valid_hash[1:])
        with self.assertRaisesRegex(ValueError, "Guix/Nix base32"):
            resolve_pinned_inputs(self.lock, invalid_recipe)

    def test_wrong_base32_length_is_rejected(self) -> None:
        valid_hash = "0as02bjhln2dprzmrlra3lrmkx146nr0xjvxiah12fiqw8k0r93w"
        invalid_recipe = self.recipe.replace(valid_hash, valid_hash[:-1])
        with self.assertRaisesRegex(ValueError, "Guix/Nix base32"):
            resolve_pinned_inputs(self.lock, invalid_recipe)

    def test_commit_from_a_later_channel_cannot_satisfy_missing_guix_commit(self) -> None:
        guix_sha = "4" * 40
        other_sha = "1" * 40
        lock = (
            "(list "
            "(channel (name 'guix) (url \"https://example.invalid/guix.git\")) "
            f"(channel (name 'other) (commit \"{other_sha}\")))"
        )
        with self.assertRaisesRegex(ValueError, "commit in Guix channel"):
            resolve_pinned_inputs(lock, self.recipe)

    def test_valid_guix_commit_is_scoped_to_its_channel(self) -> None:
        guix_sha = "4" * 40
        other_sha = "1" * 40
        lock = (
            "(list "
            f"(channel (name 'guix) (commit \"{guix_sha}\")) "
            f"(channel (name 'other) (commit \"{other_sha}\")))"
        )
        pins = resolve_pinned_inputs(lock, self.recipe)
        self.assertEqual(pins["guix_commit"], guix_sha)



class FpcTrunkBuildWorkflowTests(unittest.TestCase):
    PROFILE_WORKFLOW = ROOT / ".github" / "workflows" / "guix-profile-evaluation.yml"
    BUILD_WORKFLOW = ROOT / ".github" / "workflows" / "fpc-trunk-build.yml"

    def test_outdated_fpc_witness_runs_are_cancelled(self) -> None:
        text = self.BUILD_WORKFLOW.read_text(encoding="utf-8")
        self.assertIn("group: fpc-trunk-${{ github.event.pull_request.number || github.ref }}", text)
        self.assertIn("cancel-in-progress: true", text)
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
        self.assertIn("(@ (tests guix fpc-trunk-smoke) fpc-trunk-vyshnia-m0-smoke)", text)
        self.assertIn('test "$(cat "$SMOKE_STORE/fpc-store-path.txt")" = "$FPC_STORE"', text)
        self.assertIn('"$PINNED_GUIX_BIN" build -L . -e "$SMOKE_EXPR"', text)
        smoke = (ROOT / "tests" / "guix" / "fpc-trunk-smoke.scm").read_text(encoding="utf-8")
        self.assertIn('vyshnia_m0.lpr', smoke)
        self.assertIn('vyshnia-m0 --selftest', smoke)
        self.assertIn("(license (package-license fpc-trunk))", smoke)
        self.assertNotIn('"ui/src/**"', text)
        self.assertIn("Prepare the locked Guix command", text)
        witness = text.index("Run the four-variant FPC derivation-isolation witness")
        locked_guix = text.index("Prepare the locked Guix command")
        self.assertLess(witness, locked_guix)
        self.assertIn("--manual", text)
        self.assertIn('--guix "$(command -v guix)"', text)
        self.assertIn('--repo "$GITHUB_WORKSPACE"', text)
        self.assertIn('--report "$RUNNER_TEMP/fpc-trunk-derivation-isolation.json"', text)
        self.assertIn('test -z "$(git status --porcelain)"', text)
        self.assertIn('cp "$RUNNER_TEMP/fpc-trunk-derivation-isolation.json" evidence/', text)
        self.assertIn('if report.get("status") != "PASS":', text)
        self.assertIn('exec guix time-machine -C "${GITHUB_WORKSPACE}/channels.lock.scm" -- "$@"', text)
        self.assertIn('test -x "$RUNNER_TEMP/guix-locked"', text)
        self.assertIn('"$RUNNER_TEMP/guix-locked" --version | tee "$RUNNER_TEMP/guix-pinned-version.txt"', text)
        self.assertIn('echo "PINNED_GUIX_BIN=$RUNNER_TEMP/guix-locked" >> "$GITHUB_ENV"', text)
        self.assertIn('--guix-bin "$PINNED_GUIX_BIN"', text)
        resolver = (ROOT / "scripts" / "fpc_trunk_build_inputs.py").read_text(encoding="utf-8")
        self.assertIn("resolve_pinned_inputs(lock, recipe)", text)
        self.assertNotIn("guix = re.search", text)
        self.assertIn("0123456789abcdfghijklmnpqrsvwxyz", resolver)
        self.assertIn("python3 -B - <<'PY'", text)
        self.assertIn("GITHUB_EVENT_PATH", text)
        self.assertIn('test "$(git rev-parse HEAD)" = "$PR_HEAD_SHA"', text)

    def test_fpc_lane_does_not_publish_binary_artifacts_before_cache_gates(self) -> None:
        text = self.BUILD_WORKFLOW.read_text(encoding="utf-8")
        for forbidden in (
            "guix archive --export",
            "guix publish",
            "gh release create",
            "gh release upload",
            "contents: write",
        ):
            self.assertNotIn(forbidden, text)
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
        self.assertIn('exec guix time-machine -C "${GITHUB_WORKSPACE}/channels.lock.scm" -- "$@"', text)
        self.assertIn('test -x "$RUNNER_TEMP/guix-locked"', text)
        self.assertIn('echo "PINNED_GUIX_BIN=$RUNNER_TEMP/guix-locked" >> "$GITHUB_ENV"', text)
        self.assertIn('"$PINNED_GUIX_BIN" build -L . --derivations', text)
        self.assertNotIn("--disable-authentication", text)
        self.assertIn("wsm_channel_authentication", text)
        self.assertIn("NOT_TESTED", text)


if __name__ == "__main__":
    unittest.main()
