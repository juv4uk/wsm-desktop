# -*- coding: koi8-u -*-
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Tests for matching the Guix closure manifest to the unsigned build context."""

from __future__ import annotations

import hashlib
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from verify_fpc_trunk_cache_evidence import EvidenceError, verify_evidence  # noqa: E402

ROOT_PATH = "/gnu/store/16kqifg6yj6h56cfyc6458rdkx6zrsjb-fpc-trunk-3.3.1-0.9f09d0a"
DRV_PATH = "/gnu/store/m4nq0ykmj84sjmf83jf067dhllvsfpay-fpc-trunk-3.3.1-0.9f09d0a.drv"
DEP_PATH = "/gnu/store/11111111111111111111111111111111-glibc-2.41"
WSM_COMMIT = "a" * 40
GUIX_COMMIT = "4e5195be20d9b124df8a8bb69213412236e4668e"
SOURCE_COMMIT = "9f09d0a4273d3a5430196b8404a32978938af0c1"
SOURCE_HASH = "0as02bjhln2dprzmrlra3lrmkx146nr0xjvxiah12fiqw8k0r93w"


def command(argv, stdout):
    return {
        "argv": argv,
        "exit_code": 0,
        "encoding": "utf-8",
        "stdout_utf8": stdout,
        "stderr_utf8": "",
        "stdout_sha256": hashlib.sha256(stdout.encode("utf-8")).hexdigest(),
        "stderr_sha256": hashlib.sha256(b"").hexdigest(),
    }


class FpcTrunkEvidenceVerificationTests(unittest.TestCase):
    def fixtures(self):
        context = {
            "schema": "wsm-fpc-trunk-build-attestation/v1",
            "status": "build_and_smoke_passed",
            "publication_authorized": False,
            "github": {"repository": "juv4uk/wsm-desktop", "run_id": "12345"},
            "build": {
                "wsm_checkout_commit": WSM_COMMIT,
                "wsm_pr_head": WSM_COMMIT,
                "guix_channel_commit": GUIX_COMMIT,
                "fpc_source_commit": SOURCE_COMMIT,
                "fpc_source_sha256_base32": SOURCE_HASH,
                "channels_lock_blob": "b" * 40,
                "fpc_recipe_blob": "c" * 40,
            },
            "root": {"store_path": ROOT_PATH, "derivation_path": DRV_PATH},
            "compiler": {"version": "3.3.1"},
            "smoke": {"exit_code": 0, "selftest_log": "SELFTEST-PASS\n"},
            "build_observation": {
                "query_client_version": "guix (GNU Guix) 1.5.0",
                "local_build_log": "building " + DRV_PATH,
                "local_derivation_build_observed": True,
            },
            "trust": {
                "wsm_channel_authentication": "NOT_TESTED",
                "public_substitute_authorized": False,
            },
        }
        closure_paths = sorted([ROOT_PATH, DEP_PATH])
        manifest = {
            "schema": "wsm-fpc-trunk-cache-root/1",
            "evidence_status": "captured_for_review",
            "publication_authorized": False,
            "input_binding": {"status": "UNVERIFIED"},
            "asserted_inputs": {
                "fpc_source_repository": "https://gitlab.com/freepascal.org/fpc/source.git",
                "wsm_channel_commit": WSM_COMMIT,
                "guix_channel_commit": GUIX_COMMIT,
                "fpc_source_commit": SOURCE_COMMIT,
                "fpc_source_sha256_base32": SOURCE_HASH,
            },
            "package": {"name": "fpc-trunk", "version": "3.3.1"},
            "root": {
                "store_path": ROOT_PATH,
                "derivation_path": DRV_PATH,
                "derivers_reported_by_guix": [DRV_PATH],
            },
            "closure": {
                "store_paths": closure_paths,
                "store_path_count": len(closure_paths),
                "guix_size_report": "fpc-trunk closure: 684.8 MiB\n",
            },
            "tool": {"guix_version": "guix (GNU Guix) 1.5.0"},
            "command_evidence": [
                command(["/gnu/store/guix/bin/guix", "--version"], "guix (GNU Guix) 1.5.0\n"),
                command(["/gnu/store/guix/bin/guix", "gc", "--derivers", ROOT_PATH], DRV_PATH + "\n"),
                command(["/gnu/store/guix/bin/guix", "gc", "--requisites", ROOT_PATH], "\n".join(closure_paths) + "\n"),
                command(["/gnu/store/guix/bin/guix", "size", ROOT_PATH], "fpc-trunk closure: 684.8 MiB\n"),
            ],
        }
        return manifest, context

    def test_matching_evidence_is_reported_but_never_accepted_for_publication(self):
        manifest, context = self.fixtures()
        report = verify_evidence(manifest, context)
        self.assertEqual(report["review_status"], "MATCHED_UNSIGNED_EVIDENCE")
        self.assertFalse(report["accepted_for_cache_allowlist"])
        self.assertFalse(report["publication_authorized"])
        self.assertEqual(report["closure"]["store_path_count"], 2)
        self.assertEqual(report["command_evidence"]["raw_stdout_stderr_hashes"], "VERIFIED")
        self.assertIn("WSM_CHANNEL_AUTHENTICATION_NOT_TESTED", report["warnings"])

    def test_command_records_must_use_one_consistent_guix_executable(self):
        manifest, context = self.fixtures()
        manifest["command_evidence"][3]["argv"][0] = "/usr/bin/guix"
        with self.assertRaisesRegex(EvidenceError, "one consistent executable"):
            verify_evidence(manifest, context)

    def test_manifest_must_keep_review_and_source_repository_labels(self):
        manifest, context = self.fixtures()
        manifest["asserted_inputs"]["fpc_source_repository"] = "https://example.invalid/fpc"
        with self.assertRaisesRegex(EvidenceError, "source repository"):
            verify_evidence(manifest, context)
        manifest, context = self.fixtures()
        manifest["evidence_status"] = "accepted"
        with self.assertRaisesRegex(EvidenceError, "captured_for_review"):
            verify_evidence(manifest, context)

    def test_asserted_local_build_flag_cannot_override_missing_exact_drv_log(self):
        manifest, context = self.fixtures()
        context["build_observation"]["local_build_log"] = "substituting " + DRV_PATH
        context["build_observation"]["local_derivation_build_observed"] = True
        with self.assertRaisesRegex(EvidenceError, "disagrees with the raw build log"):
            verify_evidence(manifest, context)

    def test_absent_local_build_line_yields_warning_not_a_match(self):
        manifest, context = self.fixtures()
        context["build_observation"]["local_build_log"] = "substituting " + DRV_PATH
        context["build_observation"]["local_derivation_build_observed"] = False
        report = verify_evidence(manifest, context)
        self.assertEqual(
            report["review_status"],
            "MATCHED_UNSIGNED_EVIDENCE_WITH_BUILD_ORIGIN_WARNING",
        )
        self.assertFalse(report["local_derivation_build_observed"])
        self.assertIn("LOCAL_DERIVATION_BUILD_NOT_PROVEN_BY_BUILD_LOG", report["warnings"])

    def test_manifest_root_and_derivation_must_match_context(self):
        manifest, context = self.fixtures()
        manifest["root"]["store_path"] = DEP_PATH
        with self.assertRaisesRegex(EvidenceError, "manifest root"):
            verify_evidence(manifest, context)

    def test_wrong_asserted_guix_or_fpc_source_input_is_rejected(self):
        manifest, context = self.fixtures()
        context["build"]["guix_channel_commit"] = "d" * 40
        with self.assertRaisesRegex(EvidenceError, "asserted input mismatch"):
            verify_evidence(manifest, context)

    def test_raw_command_output_hash_must_be_reproducible(self):
        manifest, context = self.fixtures()
        manifest["command_evidence"][2]["stdout_sha256"] = "0" * 64
        with self.assertRaisesRegex(EvidenceError, "stdout SHA-256"):
            verify_evidence(manifest, context)

    def test_raw_derivers_must_equal_the_manifest_deriver_list(self):
        manifest, context = self.fixtures()
        manifest["root"]["derivers_reported_by_guix"] = [DRV_PATH, DEP_PATH + ".drv"]
        with self.assertRaisesRegex(EvidenceError, "raw derivers output"):
            verify_evidence(manifest, context)

    def test_raw_size_output_must_equal_the_manifest_size_report(self):
        manifest, context = self.fixtures()
        manifest["closure"]["guix_size_report"] = "fpc-trunk closure: 999 MiB\\n"
        with self.assertRaisesRegex(EvidenceError, "raw guix size output"):
            verify_evidence(manifest, context)

    def test_raw_requisites_must_equal_the_measured_closure(self):
        manifest, context = self.fixtures()
        manifest["command_evidence"][2]["stdout_utf8"] = ROOT_PATH + "\n"
        manifest["command_evidence"][2]["stdout_sha256"] = hashlib.sha256(
            (ROOT_PATH + "\n").encode()
        ).hexdigest()
        with self.assertRaisesRegex(EvidenceError, "raw requisites output"):
            verify_evidence(manifest, context)

    def test_smoke_failure_can_only_be_reported_as_review_only_root_evidence(self):
        manifest, context = self.fixtures()
        context["status"] = "root_built_smoke_failed"
        context["smoke"]["exit_code"] = 127
        context["smoke"]["selftest_log"] = (
            "glibc-2.33/lib/libc.so.6: version GLIBC_2.34 not found\\n"
        )
        report = verify_evidence(manifest, context)
        self.assertEqual(report["review_status"], "MATCHED_ROOT_WITH_SMOKE_FAILURE")
        self.assertEqual(report["compiler"]["vyshnia_m0_selftest"], "FAIL")
        self.assertEqual(report["compiler"]["vyshnia_m0_selftest_exit_code"], 127)
        self.assertFalse(report["accepted_for_cache_allowlist"])
        self.assertFalse(report["publication_authorized"])
        self.assertIn("VYSHNIA_M0_SELFTEST_FAILED", report["warnings"])
        self.assertIn("ROOT_CLOSURE_IS_REVIEW_ONLY_NOT_PRODUCT_ACCEPTANCE", report["warnings"])

    def test_smoke_pass_cannot_be_mislabeled_as_root_built_smoke_failed(self):
        manifest, context = self.fixtures()
        context["status"] = "root_built_smoke_failed"
        context["smoke"]["exit_code"] = 0
        with self.assertRaisesRegex(EvidenceError, "status disagrees"):
            verify_evidence(manifest, context)

    def test_failed_smoke_cannot_be_mislabeled_as_passed(self):
        manifest, context = self.fixtures()
        context["smoke"]["exit_code"] = 1
        with self.assertRaisesRegex(EvidenceError, "status disagrees"):
            verify_evidence(manifest, context)

    def test_untrusted_publication_flag_is_rejected(self):
        manifest, context = self.fixtures()
        context["publication_authorized"] = True
        with self.assertRaisesRegex(EvidenceError, "must be false"):
            verify_evidence(manifest, context)

    def test_missing_or_duplicate_closure_paths_are_rejected(self):
        manifest, context = self.fixtures()
        manifest["closure"]["store_paths"] = [DEP_PATH, DEP_PATH]
        manifest["closure"]["store_path_count"] = 2
        with self.assertRaisesRegex(EvidenceError, "duplicates"):
            verify_evidence(manifest, context)


if __name__ == "__main__":
    unittest.main()
