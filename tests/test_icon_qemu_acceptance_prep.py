# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Safety tests for the disposable icon-QEMU acceptance image preparer."""

from __future__ import annotations

import hashlib
import json
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from scripts import prepare_icon_qemu_acceptance as acceptance


class IconQemuAcceptancePrepTests(unittest.TestCase):
    def setUp(self) -> None:
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.root = Path(self.temporary.name)
        self.image = self.root / "vyshnia-test.qcow2"
        self.image.write_bytes(b"QFI\xfb" + bytes(range(256)) * 19)
        self.image.with_suffix(".info").write_text(
            "коміт: abcdef1234567890\n"
            "дерево: чисте дерево\n"
            "джерело: канал WSM\n",
            encoding="utf-8",
        )

    def digest(self, path: Path) -> str:
        return hashlib.sha256(path.read_bytes()).hexdigest()

    def test_prepare_creates_byte_identical_copy_and_complete_manifest(self) -> None:
        source_before = self.digest(self.image)
        output = self.root / "acceptance-copy"
        manifest_path = acceptance.prepare(self.image, output)
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        disposable = Path(manifest["disposable"]["path"])

        self.assertEqual(disposable.read_bytes(), self.image.read_bytes())
        self.assertEqual(manifest["source"]["sha256_initial"], source_before)
        self.assertEqual(manifest["disposable"]["sha256_initial"], source_before)
        self.assertEqual(manifest["source"]["build_info"]["коміт"], "abcdef1234567890")
        self.assertEqual(manifest["schema"], acceptance.SCHEMA)
        self.assertEqual(manifest["acceptance"]["flat_mode"]["status"], "NOT_CAPTURED")
        self.assertEqual(manifest["acceptance"]["mixed_dither_mode"]["status"], "NOT_CAPTURED")
        self.assertEqual(manifest["acceptance"]["mixed_mode_after_restart"]["status"], "NOT_CAPTURED")
        self.assertIn("-Persist", manifest["qemu"]["arguments"])
        self.assertIn(str(disposable), manifest["qemu"]["command_windows"])
        self.assertNotIn(str(self.image) + " -Persist", manifest["qemu"]["command_windows"])
        self.assertEqual(self.digest(self.image), source_before)
        self.assertTrue(manifest_path.is_file())

    def test_verify_records_after_qemu_hashes_without_requiring_copy_to_stay_unchanged(self) -> None:
        manifest_path = acceptance.prepare(self.image, self.root / "acceptance-copy")
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        disposable = Path(manifest["disposable"]["path"])
        disposable.write_bytes(disposable.read_bytes() + b"persisted preference state")

        unchanged, source_sha, disposable_sha, returned_manifest = acceptance.verify(manifest_path)
        updated = json.loads(returned_manifest.read_text(encoding="utf-8"))

        self.assertTrue(unchanged)
        self.assertEqual(source_sha, updated["source"]["sha256_initial"])
        self.assertEqual(disposable_sha, self.digest(disposable))
        self.assertEqual(updated["verification"]["disposable_sha256_after_qemu"], disposable_sha)
        self.assertTrue(updated["verification"]["source_unchanged"])

    def test_verify_reports_when_original_image_was_modified(self) -> None:
        manifest_path = acceptance.prepare(self.image, self.root / "acceptance-copy")
        initial_sha = self.digest(self.image)
        self.image.write_bytes(self.image.read_bytes() + b"unexpected write")

        unchanged, source_sha, _disposable_sha, returned_manifest = acceptance.verify(manifest_path)
        updated = json.loads(returned_manifest.read_text(encoding="utf-8"))

        self.assertFalse(unchanged)
        self.assertNotEqual(source_sha, initial_sha)
        self.assertFalse(updated["verification"]["source_unchanged"])

    def test_existing_output_directory_is_never_overwritten(self) -> None:
        output = self.root / "already-exists"
        output.mkdir()
        sentinel = output / "keep.txt"
        sentinel.write_text("keep", encoding="utf-8")
        with self.assertRaises(FileExistsError):
            acceptance.prepare(self.image, output)
        self.assertEqual(sentinel.read_text(encoding="utf-8"), "keep")

    def test_non_qcow2_source_is_rejected_without_creating_copy(self) -> None:
        raw = self.root / "not-qcow2.img"
        raw.write_bytes(b"not a qcow2")
        output = self.root / "must-not-exist"
        with self.assertRaisesRegex(ValueError, r"\.qcow2"):
            acceptance.prepare(raw, output)
        self.assertFalse(output.exists())

    def test_qcow2_extension_without_qcow2_header_is_rejected(self) -> None:
        forged = self.root / "forged.qcow2"
        forged.write_bytes(b"not a qcow2 image")
        output = self.root / "must-not-exist"
        with self.assertRaisesRegex(ValueError, "сигнатури QCOW2"):
            acceptance.prepare(forged, output)
        self.assertFalse(output.exists())

    def test_verify_refuses_to_overwrite_a_manifest_used_as_an_image(self) -> None:
        manifest_path = acceptance.prepare(self.image, self.root / "manifest-alias")
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        manifest["source"]["path"] = str(manifest_path.resolve())
        manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "маніфест не може бути"):
            acceptance.verify(manifest_path)

    def test_verify_rejects_non_hex_sha256(self) -> None:
        manifest_path = acceptance.prepare(self.image, self.root / "bad-hash")
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        manifest["source"]["sha256_initial"] = "g" * 64
        manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "SHA-256"):
            acceptance.verify(manifest_path)

    def test_copy_is_rejected_if_source_changes_during_copy(self) -> None:
        output = self.root / "racing-copy"
        real_copy = acceptance.shutil.copy2

        def mutate_source(source: Path, target: Path) -> Path:
            result = real_copy(source, target)
            Path(source).write_bytes(Path(source).read_bytes() + b"concurrent change")
            return result

        with patch.object(acceptance.shutil, "copy2", side_effect=mutate_source):
            with self.assertRaisesRegex(RuntimeError, "змінилося під час копіювання"):
                acceptance.prepare(self.image, output)

        self.assertFalse((output / self.image.name).exists())
        self.assertFalse(list(output.glob("*.partial")))

    def test_verify_rejects_manifest_that_aliases_source_and_copy(self) -> None:
        manifest_path = acceptance.prepare(self.image, self.root / "alias-copy")
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        manifest["disposable"]["path"] = manifest["source"]["path"]
        manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "той самий файл"):
            acceptance.verify(manifest_path)

    def test_verify_rejects_unknown_manifest_schema(self) -> None:
        manifest_path = self.root / "bad-evidence.json"
        manifest_path.write_text('{"schema":"future/unknown"}', encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "невідома схема"):
            acceptance.verify(manifest_path)


if __name__ == "__main__":
    unittest.main()
