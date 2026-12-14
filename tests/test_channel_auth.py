# SPDX-License-Identifier: LicenseRef-Volnist
"""The channel artefact reporter must report, not adjudicate."""

from __future__ import annotations

import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

import check_channel_auth as channel_auth  # noqa: E402
from check_channel_auth import inspect  # noqa: E402
import check_channel_authorizations as checker  # noqa: E402


class InspectTests(unittest.TestCase):
    def make(self, directory: Path, *, metadata=True, authorizations=False, doc=True) -> None:
        if metadata:
            (directory / ".guix-channel").write_text("(channel)\n", encoding="utf-8")
        if authorizations:
            (directory / ".guix-authorizations").write_text("()\n", encoding="utf-8")
        if doc:
            (directory / "docs").mkdir(exist_ok=True)
            (directory / "docs" / "GUIX-CHANNEL.md").write_text("# канал\n", encoding="utf-8")

    def test_missing_authorizations_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            self.make(directory)
            state = inspect(directory)
        self.assertIn("authorizations", state["missing"])

    def test_missing_keyring_branch_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            self.make(directory, authorizations=True)
            state = inspect(directory)
        self.assertIn("keyring-branch", state["missing"])

    def test_configured_main_branch_satisfies_keyring_reference(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            self.make(directory, authorizations=True)
            (directory / ".guix-channel").write_text(
                '(channel (version 0) (keyring-reference "main"))\n',
                encoding="utf-8",
            )
            completed = subprocess.CompletedProcess(
                args=["git"], returncode=0, stdout="main\n", stderr=""
            )
            with mock.patch.object(channel_auth.subprocess, "run", return_value=completed):
                state = inspect(directory)

        self.assertEqual(state["keyring_reference"], "main")
        self.assertEqual(state["keyring_branches"], ["main"])
        self.assertNotIn("keyring-branch", state["missing"])

    def test_remote_branch_for_configured_reference_is_accepted(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            self.make(directory, authorizations=True)
            (directory / ".guix-channel").write_text(
                '(channel (version 0) (keyring-reference "main"))\n',
                encoding="utf-8",
            )
            completed = subprocess.CompletedProcess(
                args=["git"], returncode=0, stdout="origin/main\n", stderr=""
            )
            with mock.patch.object(channel_auth.subprocess, "run", return_value=completed):
                state = inspect(directory)

        self.assertEqual(state["keyring_branches"], ["origin/main"])
        self.assertNotIn("keyring-branch", state["missing"])

    def test_unconfigured_metadata_uses_guix_default_keyring_branch(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            self.make(directory, authorizations=True)
            completed = subprocess.CompletedProcess(
                args=["git"], returncode=0, stdout="origin/keyring\n", stderr=""
            )
            with mock.patch.object(channel_auth.subprocess, "run", return_value=completed):
                state = inspect(directory)

        self.assertEqual(state["keyring_reference"], "keyring")
        self.assertEqual(state["keyring_branches"], ["origin/keyring"])
        self.assertNotIn("keyring-branch", state["missing"])

    def test_wrong_keyring_branch_does_not_satisfy_configured_reference(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            self.make(directory, authorizations=True)
            (directory / ".guix-channel").write_text(
                '(channel (version 0) (keyring-reference "main"))\n',
                encoding="utf-8",
            )
            completed = subprocess.CompletedProcess(
                args=["git"], returncode=0, stdout="keyring\n", stderr=""
            )
            with mock.patch.object(channel_auth.subprocess, "run", return_value=completed):
                state = inspect(directory)

        self.assertEqual(state["keyring_reference"], "main")
        self.assertEqual(state["keyring_branches"], [])
        self.assertIn("keyring-branch", state["missing"])

    def test_duplicate_or_malformed_keyring_reference_is_refused(self) -> None:
        cases = {
            "duplicate": '(channel (version 0) (keyring-reference "main") (keyring-reference "keyring"))',
            "empty": '(channel (version 0) (keyring-reference ""))',
            "non-string": "(channel (version 0) (keyring-reference main))",
        }
        for label, metadata in cases.items():
            with self.subTest(label=label), tempfile.TemporaryDirectory() as tmp:
                directory = Path(tmp)
                self.make(directory, authorizations=True)
                (directory / ".guix-channel").write_text(metadata + "\n", encoding="utf-8")
                state = inspect(directory)
                self.assertIn("keyring-reference", state["missing"])
                self.assertIsNotNone(state["keyring_error"])

    def test_authentication_is_never_claimed(self) -> None:
        """Only guix git authenticate can decide; a file listing cannot."""
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            self.make(directory, authorizations=True)
            state = inspect(directory)
        self.assertIsInstance(state["authenticated"], str)
        self.assertIn("unknown", state["authenticated"])

    def test_the_repository_reports_without_failing(self) -> None:
        result = subprocess.run(
            [sys.executable, "scripts/check_channel_auth.py", "."],
            capture_output=True, text=True, cwd=ROOT,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("authenticated: unknown by design", result.stdout)

    def test_foreign_distro_installer_remains_upstream_owned(self) -> None:
        upstreams = (ROOT / "docs" / "UPSTREAMS.md").read_text(encoding="utf-8")
        self.assertIn("https://guix.gnu.org/guix-install.sh", upstreams)
        self.assertFalse((ROOT / "scripts" / "install-guix.sh").exists())
        self.assertFalse((ROOT / ".github" / "workflows" / "guix-installer.yml").exists())



FINGERPRINT_A = "A1" * 20
FINGERPRINT_B = "B2" * 20


def authorization_fixture(*fingerprints: str) -> str:
    entries = " ".join(f'("{fingerprint}")' for fingerprint in fingerprints)
    return f"(authorizations (version 0) ({entries}))\n"


def colon_key_output(fingerprint: str, *, primary_keys: int = 1) -> str:
    public_records = "".join(
        f"pub:u:255:22:{fingerprint[:16]}:0:0:::::\n"
        for _ in range(primary_keys)
    )
    fingerprint_record = ":".join(["fpr"] + [""] * 8 + [fingerprint, ""])
    return public_records + fingerprint_record + "\n"


class ParseAuthorizationsTests(unittest.TestCase):
    def test_valid_fingerprint_is_normalized_to_grouped_uppercase(self) -> None:
        compact = FINGERPRINT_A.lower()
        parsed = checker.parse_authorizations(authorization_fixture(compact))
        expected = " ".join(compact.upper()[i : i + 4] for i in range(0, 40, 4))
        self.assertEqual(parsed, [expected])

    def test_nested_scheme_comments_are_ignored(self) -> None:
        source = (
            "#| outer comment #| nested comment |# still outer |#\n"
            + authorization_fixture(FINGERPRINT_A)
        )
        self.assertEqual(len(checker.parse_authorizations(source)), 1)

    def test_invalid_authorization_documents_are_rejected(self) -> None:
        valid_entry = f'("{FINGERPRINT_A}")'
        cases = {
            "empty document": "",
            "multiple top-level forms": authorization_fixture(FINGERPRINT_A) + authorization_fixture(FINGERPRINT_B),
            "wrong root": f"(channel (version 0) ({valid_entry}))",
            "wrong version": f"(authorizations (version 1) ({valid_entry}))",
            "empty entries": "(authorizations (version 0) ())",
            "empty entry": "(authorizations (version 0) (()))",
            "non-string fingerprint": "(authorizations (version 0) ((123)))",
            "placeholder fingerprint": '(authorizations (version 0) (("FULL OPENPGP FINGERPRINT")))',
            "short fingerprint": '(authorizations (version 0) (("ABCD")))',
            "non-hex fingerprint": '(authorizations (version 0) (("' + ("G" * 40) + '")))',
            "duplicate normalized fingerprint": authorization_fixture(FINGERPRINT_A, FINGERPRINT_A.lower()),
            "malformed metadata": f'(authorizations (version 0) (("{FINGERPRINT_A}" (name))))',
        }
        for label, source in cases.items():
            with self.subTest(label=label):
                with self.assertRaises(ValueError):
                    checker.parse_authorizations(source)


class KeyringFingerprintTests(unittest.TestCase):
    def test_public_key_file_maps_to_its_primary_fingerprint(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            keyring = Path(temporary)
            (keyring / "owner.key").write_text("public key fixture\n", encoding="utf-8")
            completed = subprocess.CompletedProcess(
                args=["gpg"],
                returncode=0,
                stdout=colon_key_output(FINGERPRINT_A),
                stderr="",
            )
            with (
                mock.patch.object(checker.shutil, "which", return_value="/usr/bin/gpg"),
                mock.patch.object(checker.subprocess, "run", return_value=completed),
            ):
                result = checker.key_file_fingerprints(keyring)

        expected = " ".join(FINGERPRINT_A[i : i + 4] for i in range(0, 40, 4))
        self.assertEqual(result, {expected: "owner.key"})

    def test_multiple_primary_keys_in_one_export_are_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            keyring = Path(temporary)
            (keyring / "mixed.key").write_text("fixture\n", encoding="utf-8")
            completed = subprocess.CompletedProcess(
                args=["gpg"],
                returncode=0,
                stdout=colon_key_output(FINGERPRINT_A, primary_keys=2),
                stderr="",
            )
            with (
                mock.patch.object(checker.shutil, "which", return_value="/usr/bin/gpg"),
                mock.patch.object(checker.subprocess, "run", return_value=completed),
            ):
                with self.assertRaisesRegex(ValueError, "exactly one primary"):
                    checker.key_file_fingerprints(keyring)

    def test_duplicate_exports_for_one_fingerprint_are_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            keyring = Path(temporary)
            (keyring / "first.key").write_text("fixture\n", encoding="utf-8")
            (keyring / "second.key").write_text("fixture\n", encoding="utf-8")
            completed = subprocess.CompletedProcess(
                args=["gpg"],
                returncode=0,
                stdout=colon_key_output(FINGERPRINT_A),
                stderr="",
            )
            with (
                mock.patch.object(checker.shutil, "which", return_value="/usr/bin/gpg"),
                mock.patch.object(checker.subprocess, "run", return_value=completed),
            ):
                with self.assertRaisesRegex(ValueError, "duplicate public-key exports"):
                    checker.key_file_fingerprints(keyring)


class AuthorizationHistoryTests(unittest.TestCase):
    def make_git_repo(self, root: Path) -> None:
        subprocess.run(
            ["git", "init", "-b", "main"],
            cwd=root,
            check=True,
            capture_output=True,
            text=True,
        )
        subprocess.run(["git", "config", "user.name", "WSM tests"], cwd=root, check=True)
        subprocess.run(
            ["git", "config", "user.email", "wsm-tests@example.invalid"],
            cwd=root,
            check=True,
        )

    def commit(self, root: Path, message: str) -> None:
        subprocess.run(["git", "add", ".guix-authorizations"], cwd=root, check=True)
        subprocess.run(
            ["git", "commit", "-m", message],
            cwd=root,
            check=True,
            capture_output=True,
            text=True,
        )

    def test_rotation_keeps_all_historically_authorized_fingerprints(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            self.make_git_repo(root)

            auth_file = root / ".guix-authorizations"
            auth_file.write_text(authorization_fixture(FINGERPRINT_A), encoding="utf-8")
            self.commit(root, "authorize initial key")

            auth_file.write_text(authorization_fixture(FINGERPRINT_B), encoding="utf-8")
            self.commit(root, "rotate channel key")

            found = checker.historical_authorization_fingerprints(
                root, auth_file.read_text(encoding="utf-8")
            )

        expected = {
            " ".join(FINGERPRINT_A[i : i + 4] for i in range(0, 40, 4)),
            " ".join(FINGERPRINT_B[i : i + 4] for i in range(0, 40, 4)),
        }
        self.assertEqual(found, expected)

    def test_deleting_authorizations_after_use_is_not_treated_as_unbootstrapped(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            self.make_git_repo(root)
            auth_file = root / ".guix-authorizations"
            auth_file.write_text(authorization_fixture(FINGERPRINT_A), encoding="utf-8")
            self.commit(root, "bootstrap channel")
            subprocess.run(["git", "rm", ".guix-authorizations"], cwd=root, check=True)
            subprocess.run(
                ["git", "commit", "-m", "remove authorizations"],
                cwd=root,
                check=True,
                capture_output=True,
                text=True,
            )
            problems = checker.problems(root)

        self.assertTrue(any("absent at HEAD but exists in channel history" in item for item in problems))

    def test_require_bootstrapped_fails_when_no_authorization_exists(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            self.make_git_repo(root)
            (root / "README").write_text("test\n", encoding="utf-8")
            subprocess.run(["git", "add", "README"], cwd=root, check=True)
            subprocess.run(
                ["git", "commit", "-m", "empty channel baseline"],
                cwd=root,
                check=True,
                capture_output=True,
                text=True,
            )
            problems = checker.problems(root, require_bootstrapped=True)

        self.assertTrue(any("channel is not bootstrapped" in item for item in problems))

    def test_authorized_key_without_matching_export_is_reported(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            self.make_git_repo(root)
            auth_file = root / ".guix-authorizations"
            auth_file.write_text(authorization_fixture(FINGERPRINT_A), encoding="utf-8")
            self.commit(root, "authorize owner key")
            keyring = root / "keyring"
            keyring.mkdir()

            problems = checker.problems(root, keyring_dir=keyring)

        self.assertTrue(any("no public .key export" in item for item in problems))



if __name__ == "__main__":
    unittest.main()
