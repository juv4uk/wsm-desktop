# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The FPC planner's output must match the committed reference byte for byte.

Why this exists: `wsm-partition` is the recommended first WASI module, and until now
the tests compared refusal codes in the two sources. That checks that the Pascal and
Python files mention the same strings; it says nothing about what the planner prints.
So "the module works" could only ever have meant "it compiled".

`tools/pascal/expected/` holds the reference. This test regenerates it from a
transcription of `BuildPlan` and `EmitLayout`, so the reference cannot drift away from
the code that is supposed to produce it: changing either without the other fails.

The transcription was written from the Pascal source, not from a run - there is no
FPC in this environment. That is stated so nobody reads these fixtures as a receipt of
a build. They are the thing the first build will be compared against.
"""

from __future__ import annotations

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_source_text(path):
    """Текст джерела в KOI8-U або UTF-8 (вказівка власника: усе дерево KOI8-U)."""
    from pathlib import Path as _P
    data = _P(str(path)).read_bytes()
    for encoding in ("utf-8", "koi8-u"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise ValueError(f"{path}: текст не є ні UTF-8, ні KOI8-U")
EXPECTED = ROOT / "tools" / "pascal" / "expected"

ESP_MIB = 512
BIOS_BOOT_MIB = 1

# Reference file -> (disk, firmware, size). Taken from the committed file itself, so
# this test checks what is in the repository rather than a copy of someone's choice.
CASES = {
    "wsm-partition-uefi.json": ("/dev/nvme0n1", "uefi", 1000204886016),
    "wsm-partition-bios.json": ("/dev/nvme0n1", "bios", 1000204886016),
}


def build_plan(disk: str, firmware: str, size_bytes: int) -> dict:
    """Transcription of BuildPlan: the two firmware branches and the root tail."""
    parts = []
    cursor = 1
    if firmware == "bios":
        parts.append(dict(number=1, start=cursor, end=cursor + BIOS_BOOT_MIB,
                          typecode="ef02", name="wsm-bios-boot", role="bios-grub"))
        cursor += BIOS_BOOT_MIB
    else:
        parts.append(dict(number=1, start=cursor, end=cursor + ESP_MIB,
                          typecode="ef00", name="wsm-esp", role="esp"))
        cursor += ESP_MIB
    # End 0 means "rest of the disk"; sgdisk reads it that way.
    parts.append(dict(number=len(parts) + 1, start=cursor, end=0,
                      typecode="8300", name="wsm-root", role="root"))
    return dict(firmware=firmware, disk=disk, size=size_bytes, parts=parts)


def emit(layout: dict) -> str:
    """Transcription of EmitLayout, including its punctuation and trailing newline."""
    out = ['{"firmware":"%s"' % layout["firmware"],
           ',"disk":"%s"' % layout["disk"],
           ',"disk_size_bytes":%d' % layout["size"],
           ',"partitions":[']
    for index, part in enumerate(layout["parts"]):
        if index > 0:
            out.append(",")
        end_text = "0" if part["end"] == 0 else "%dMiB" % part["end"]
        out.append('{"number":%d' % part["number"])
        out.append(',"start":"%dMiB"' % part["start"])
        out.append(',"end":"%s"' % end_text)
        out.append(',"typecode":"%s"' % part["typecode"])
        out.append(',"name":"%s"' % part["name"])
        out.append(',"role":"%s"}' % part["role"])
    out.append('],"commands":[')
    out.append('["sgdisk","--zap-all","%s"]' % layout["disk"])
    for part in layout["parts"]:
        end = "0" if part["end"] == 0 else "%dMiB" % part["end"]
        out.append(',["sgdisk","--new=%d:%dMiB:%s"' % (part["number"], part["start"], end))
        out.append(',"--typecode=%d:%s"' % (part["number"], part["typecode"]))
        out.append(',"--change-name=%d:%s"' % (part["number"], part["name"]))
        out.append(',"%s"]' % layout["disk"])
    out.append('],"executed":false}')
    out.append("\n")
    return "".join(out)


class GoldenOutputTests(unittest.TestCase):
    def test_every_committed_reference_is_covered(self) -> None:
        """A reference nobody regenerates is a file, not a criterion."""
        committed = {path.name for path in EXPECTED.glob("*.json")}
        self.assertEqual(committed, set(CASES),
                         "a reference exists that this test does not regenerate")

    def test_the_transcription_reproduces_the_reference(self) -> None:
        for name, (disk, firmware, size) in CASES.items():
            with self.subTest(name=name):
                produced = emit(build_plan(disk, firmware, size))
                recorded = read_source_text(EXPECTED / name)
                self.assertEqual(produced, recorded,
                                 f"{name}: transcription and reference disagree")

    def test_the_reference_is_valid_json(self) -> None:
        for name in CASES:
            with self.subTest(name=name):
                record = json.loads(read_source_text(EXPECTED / name))
                self.assertFalse(record["executed"])
                self.assertTrue(record["partitions"])
                self.assertEqual(record["partitions"][-1]["role"], "root")

    def test_the_uefi_esp_boundary_is_pinned(self) -> None:
        """A silent change to ESP_MIB would move every partition on every disk."""
        record = json.loads(read_source_text(EXPECTED / "wsm-partition-uefi.json"))
        esp = record["partitions"][0]
        self.assertEqual(esp["role"], "esp")
        self.assertEqual(esp["start"], "1MiB")
        self.assertEqual(esp["end"], "513MiB")


if __name__ == "__main__":
    unittest.main()
