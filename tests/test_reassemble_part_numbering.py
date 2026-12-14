# SPDX-License-Identifier: LicenseRef-Volnist
"""Нумерація частин ISO мусить починатись з нуля.

`split -d -a 3` у release-minimal-live.yml створює part000, part001, ...
Якщо reassemble-iso.sh починає з part001, перша частина губиться і
склеєний образ не збігається за хешем.
"""

from pathlib import Path
import hashlib
import re
import subprocess
import tempfile
import unittest

SCRIPT = Path("scripts/reassemble-iso.sh")


class PartNumbering(unittest.TestCase):
    def test_script_exists(self) -> None:
        self.assertTrue(SCRIPT.is_file(), "scripts/reassemble-iso.sh відсутній")

    def test_numbering_starts_at_zero(self) -> None:
        text = SCRIPT.read_text(encoding="utf-8")
        match = re.search(r"^n=(\d+)$", text, re.M)
        self.assertIsNotNone(match, "не знайдено початкового n=")
        self.assertEqual(
            match.group(1),
            "0",
            "нумерація мусить починатись з 0: split -d -a 3 дає part000",
        )


    def test_no_parts_is_rejected_even_when_empty_checksum_matches(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            prefix = root / "live.iso"
            output = root / "assembled.iso"
            sums = root / "SHA256SUMS"
            sums.write_text(
                f"{hashlib.sha256(b'').hexdigest()}  {output.name}\\n",
                encoding="utf-8",
            )
            result = subprocess.run(
                ["sh", str(SCRIPT), str(prefix), str(output), str(sums)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertNotEqual(result.returncode, 0)
            self.assertIn("no parts found", result.stderr)

    def test_single_part_reassembles_and_verifies_hash(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            prefix = root / "live.iso"
            payload = b"single ISO part"
            (root / "live.iso.part000").write_bytes(payload)
            output = root / "assembled.iso"
            sums = root / "SHA256SUMS"
            sums.write_text(
                f"{hashlib.sha256(payload).hexdigest()}  {output.name}\\n",
                encoding="utf-8",
            )
            result = subprocess.run(
                ["sh", str(SCRIPT), str(prefix), str(output), str(sums)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(output.read_bytes(), payload)
            self.assertIn("from 1 parts", result.stdout)

    def test_multiple_parts_reassemble_in_numeric_order(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            prefix = root / "live.iso"
            first, second, third = b"part-zero", b"part-one", b"part-two"
            (root / "live.iso.part000").write_bytes(first)
            (root / "live.iso.part001").write_bytes(second)
            (root / "live.iso.part002").write_bytes(third)
            payload = first + second + third
            output = root / "assembled.iso"
            sums = root / "SHA256SUMS"
            sums.write_text(
                f"{hashlib.sha256(payload).hexdigest()}  {output.name}\\n",
                encoding="utf-8",
            )
            result = subprocess.run(
                ["sh", str(SCRIPT), str(prefix), str(output), str(sums)],
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(output.read_bytes(), payload)
            self.assertIn("from 3 parts", result.stdout)


if __name__ == "__main__":
    unittest.main()
