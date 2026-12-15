# SPDX-License-Identifier: LicenseRef-Volnist
"""Fast contract tests for the manual FPC derivation-isolation witness."""

from __future__ import annotations

import importlib.util
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "scripts" / "check_fpc_trunk_derivation_isolation.py"

SPEC = importlib.util.spec_from_file_location("fpc_derivation_isolation", SCRIPT)
assert SPEC is not None and SPEC.loader is not None
MODULE = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(MODULE)


class SourceContractTests(unittest.TestCase):
    def test_exact_channel_has_isolated_fpc_source_and_ui_roots(self) -> None:
        report = MODULE.check_source_contract(ROOT)
        self.assertEqual(report["status"], "PASS")
        self.assertEqual(report["test_type"], "SOURCE_CONTRACT_ONLY")
        self.assertEqual(
            report["guix_lock_commit"],
            "4e5195be20d9b124df8a8bb69213412236e4668e",
        )
        self.assertEqual(
            report["fpc_source_commit"],
            "9f09d0a4273d3a5430196b8404a32978938af0c1",
        )
        self.assertTrue(
            report["assertions"]["fpc_trunk_has_no_ui_or_local_file_dependency"]
        )
        self.assertTrue(
            report["assertions"]["both_ui_source_roots_are_recursive"]
        )
        self.assertTrue(
            report["assertions"]["vyshnia_fp_selects_only_recursive_cp437_include"]
        )

    def test_cp437_filter_detection_is_narrow_and_recursive(self) -> None:
        basename_filter = (
            '(local-file "../../ui/src" "vyshnia-ui-src" '
            '#:recursive? #t #:select? '
            '(lambda (file stat) (string=? (basename file) "vy_cp437.inc")))'
        )
        suffix_filter = (
            '(local-file "../../ui/src" "vyshnia-ui-src" '
            '#:recursive? #t #:select? '
            '(lambda (file stat) (string-suffix? "vy_cp437.inc" file)))'
        )
        non_recursive = (
            '(local-file "../../ui/src" "vyshnia-ui-src" '
            '#:select? (lambda (file stat) (string-suffix? "vy_cp437.inc" file)))'
        )
        broad_recursive = (
            '(local-file "../../ui/src" "vyshnia-ui-src" #:recursive? #t)'
        )
        self.assertTrue(MODULE.has_cp437_filter(basename_filter))
        self.assertTrue(MODULE.has_cp437_filter(suffix_filter))
        self.assertFalse(MODULE.has_cp437_filter(non_recursive))
        self.assertFalse(MODULE.has_cp437_filter(broad_recursive))

    def test_selective_cp437_filter_is_found_after_full_m0_ui_src_import(self) -> None:
        source = (
            '(local-file "../../ui/src" "vyshnia-src" #:recursive? #t) '
            '(local-file "../../ui/src" "vyshnia-ui-src" '
            '#:recursive? #t #:select? '
            '(lambda (file stat) (string-suffix? "vy_cp437.inc" file))) '
            '(local-file "../../ui/fp" "vyshnia-fp-src" #:recursive? #t)'
        )
        self.assertTrue(MODULE.has_recursive_ui_source_roots(source))
        self.assertTrue(MODULE.has_cp437_filter(source))

    def test_every_duplicate_ui_src_import_must_be_recursive(self) -> None:
        source = (
            '(local-file "../../ui/src" "vyshnia-src" #:recursive? #t) '
            '(local-file "../../ui/src" "vyshnia-ui-src") '
            '(local-file "../../ui/fp" "vyshnia-fp-src" #:recursive? #t)'
        )
        self.assertFalse(MODULE.has_recursive_ui_source_roots(source))


    def test_m0_smoke_source_path_is_relative_to_repository_root(self) -> None:
        valid = '(source (local-file "../../ui/src" "vyshnia-m0-src" #:recursive? #t))'
        invalid = '(source (local-file "ui/src" "vyshnia-m0-src" #:recursive? #t))'
        self.assertTrue(MODULE.has_repo_rooted_m0_smoke_source(valid))
        self.assertFalse(MODULE.has_repo_rooted_m0_smoke_source(invalid))

    def test_both_ui_source_roots_require_recursive_local_file_imports(self) -> None:
        good = (
            '(local-file "../../ui/src" "src" #:recursive? #t) '
            '(local-file "../../ui/fp" "fp" #:recursive? #t)'
        )
        bad = (
            '(local-file "../../ui/src" "src" #:recursive? #t) '
            '(local-file "../../ui/fp" "fp")'
        )
        self.assertTrue(MODULE.has_recursive_ui_source_roots(good))
        self.assertFalse(MODULE.has_recursive_ui_source_roots(bad))

    def test_unrelated_ui_src_expectation_tracks_the_declared_filter(self) -> None:
        self.assertTrue(
            MODULE.expected_ui_fp_changes_for_unrelated_source(
                '(local-file "../../ui/src" #:recursive? #t)'
            )
        )
        self.assertFalse(
            MODULE.expected_ui_fp_changes_for_unrelated_source(
                '(local-file "../../ui/src" #:recursive? #t #:select? (lambda (file stat) (string=? (basename file) "vy_cp437.inc")))'
            )
        )


class LockAndChannelTests(unittest.TestCase):
    def test_reads_the_single_locked_guix_commit(self) -> None:
        lock = """(list
  (channel
    (name 'guix)
    (url "https://git.guix.gnu.org/guix.git")
    (commit "4e5195be20d9b124df8a8bb69213412236e4668e")))"""
        self.assertEqual(
            MODULE.extract_guix_commit(lock),
            "4e5195be20d9b124df8a8bb69213412236e4668e",
        )

    def test_rejects_missing_or_ambiguous_guix_lock(self) -> None:
        with self.assertRaises(ValueError):
            MODULE.extract_guix_commit("(list)")
        with self.assertRaises(ValueError):
            MODULE.extract_guix_commit(
                "(list (channel (name 'guix) (commit \""
                + "a" * 40
                + "\")) (channel (name 'guix) (commit \""
                + "b" * 40
                + "\")))"
            )

class StorePathTests(unittest.TestCase):

    def test_nix_base32_uses_the_exact_alphabet(self) -> None:
        self.assertTrue(MODULE.is_valid_nix_base32("a" * 32, 32))
        self.assertTrue(MODULE.is_valid_nix_base32("a" * 52, 52))
        for forbidden in "eotu":
            self.assertFalse(MODULE.is_valid_nix_base32("a" * 31 + forbidden, 32))
            self.assertFalse(MODULE.is_valid_nix_base32("a" * 51 + forbidden, 52))

    def test_store_paths_with_forbidden_base32_letters_are_rejected(self) -> None:
        for forbidden in "eotu":
            invalid = "/gnu/store/" + "a" * 31 + forbidden + "-fpc-trunk.drv"
            with self.assertRaises(ValueError):
                MODULE.extract_single_store_path(invalid, ".drv")

    def test_source_hash_parser_rejects_forbidden_base32_letters(self) -> None:
        self.assertEqual(
            MODULE.FPC_SOURCE_HASH_RE.findall('(base32 "' + "a" * 52 + '")'),
            ["a" * 52],
        )
        for forbidden in "eotu":
            invalid = '(base32 "' + "a" * 51 + forbidden + '")'
            self.assertEqual(MODULE.FPC_SOURCE_HASH_RE.findall(invalid), [])

    def test_extracts_exactly_one_derivation_or_output(self) -> None:
        drv = "/gnu/store/" + "a" * 32 + "-fpc-trunk.drv"
        output = "/gnu/store/" + "b" * 32 + "-fpc-trunk-3.3.1"
        self.assertEqual(MODULE.extract_single_store_path(drv, ".drv"), drv)
        self.assertEqual(MODULE.extract_single_store_path(output, ""), output)


    def test_derivation_extraction_ignores_unrelated_guix_stderr_paths(self) -> None:
        from types import SimpleNamespace

        fpc_drv = "/gnu/store/" + "a" * 32 + "-fpc-trunk.drv"
        guix_bootstrap_drv = "/gnu/store/" + "b" * 32 + "-guix-bootstrap.drv"
        profile_drv = "/gnu/store/" + "c" * 32 + "-guix-profile.drv"
        runner = SimpleNamespace(
            run=lambda *_args, **_kwargs: SimpleNamespace(
                stdout=fpc_drv + "\n",
                stderr=guix_bootstrap_drv + "\n" + profile_drv + "\n",
            )
        )
        result = MODULE.evaluate_derivation(
            runner, "/usr/bin/guix", Path("/tmp/channels.lock.scm"),
            Path("/tmp/snapshot"), MODULE.FPC_EXPR, Path("/tmp"),
        )
        self.assertEqual(result, fpc_drv)

    def test_rejects_ambiguous_store_path_output(self) -> None:
        one = "/gnu/store/" + "a" * 32 + "-one.drv"
        two = "/gnu/store/" + "b" * 32 + "-two.drv"
        with self.assertRaises(ValueError):
            MODULE.extract_single_store_path(one + "\n" + two, ".drv")


class SnapshotScopeTests(unittest.TestCase):
    def test_source_variants_touch_one_allowed_path_at_a_time(self) -> None:
        self.assertEqual(
            set(MODULE.VARIANTS) - {"baseline"},
            {"unrelated_ui_src", "selected_cp437", "ui_fp"},
        )
        self.assertEqual(
            len([path for path in MODULE.VARIANTS.values() if path]),
            3,
        )
        self.assertEqual(
            MODULE.VARIANTS["selected_cp437"], "ui/src/vy_cp437.inc"
        )



class ManualWitnessTests(unittest.TestCase):

    def test_authentication_is_left_enabled_for_the_pinned_guix_channel(self) -> None:
        self.assertEqual(
            MODULE.AUTHENTICATION_SCOPE,
            ("pinned official GNU Guix channel",),
        )
        self.assertIn("default", MODULE.AUTHENTICATION_SCOPE_NOTE)
        self.assertIn("local Git checkouts", MODULE.AUTHENTICATION_SCOPE_NOTE)
        self.assertIn("not Phase B trust evidence", MODULE.AUTHENTICATION_SCOPE_NOTE)
        import inspect
        source = inspect.getsource(MODULE.evaluate_derivation) + inspect.getsource(MODULE.build_output)
        self.assertNotIn("--disable-authentication", source)
        self.assertIn('"time-machine"', source)
        self.assertIn('"--"', source)
        self.assertIn('"-L"', source)

    def test_derivation_evaluation_uses_locked_guix_and_local_snapshot(self) -> None:
        from types import SimpleNamespace

        calls = []
        drv = "/gnu/store/" + "a" * 32 + "-fpc-trunk.drv"

        def fake_run(argv, cwd):
            calls.append((argv, cwd))
            return SimpleNamespace(stdout=drv + "\n")

        runner = SimpleNamespace(run=fake_run)
        result = MODULE.evaluate_derivation(
            runner,
            "/usr/bin/guix",
            Path("/repo/channels.lock.scm"),
            Path("/tmp/snapshot"),
            MODULE.FPC_EXPR,
            Path("/repo"),
        )
        self.assertEqual(result, drv)
        self.assertEqual(
            calls[0][0],
            [
                "/usr/bin/guix", "time-machine", "-C",
                "/repo/channels.lock.scm", "--", "build", "-L",
                "/tmp/snapshot", "--derivations", "-e", MODULE.FPC_EXPR,
            ],
        )
        self.assertEqual(calls[0][1], Path("/repo"))


    def test_manual_mode_is_an_explicit_guix_operation(self) -> None:
        from contextlib import redirect_stderr
        from io import StringIO

        with redirect_stderr(StringIO()):
            with self.assertRaises(SystemExit):
                MODULE.main([])

    def test_build_output_keeps_upstream_substitutes_available(self) -> None:
        import inspect
        source = inspect.getsource(MODULE.build_output)
        self.assertIn('"build"', source)
        self.assertNotIn("--no-substitutes", source)
        self.assertIn('"-L"', source)
        self.assertNotIn("--disable-authentication", source)

    def test_report_contains_recomputable_full_command_streams(self) -> None:
        import inspect
        source = inspect.getsource(MODULE.CommandRunner.run)
        self.assertIn('"stdout": proc.stdout', source)
        self.assertIn('"stderr": proc.stderr', source)
        self.assertIn('"stdout_sha256"', source)
        self.assertIn('"stderr_sha256"', source)
        self.assertIn('"elapsed_seconds"', source)

if __name__ == "__main__":
    unittest.main()
