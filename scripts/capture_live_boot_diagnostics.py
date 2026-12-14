# SPDX-License-Identifier: LicenseRef-Volnist
"""Capture read-only early-boot process and Guile evidence for WSM Live.

The script is intentionally safe to run from the live system's Shepherd
service: it reads /proc and kernel diagnostics, writes only to /dev/console,
and never starts or mutates an installer target.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import struct
import subprocess
import sys
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

STATUS_FIELDS = (
    "Name",
    "State",
    "Pid",
    "PPid",
    "Tgid",
    "Threads",
    "SigBlk",
    "SigIgn",
    "SigCgt",
)
PROCESS_HINTS = ("guile", "shepherd", "init")
KERNEL_HINTS = (
    "segfault at",
    "general protection fault",
    "oops:",
    "kernel panic",
    "bug: unable to handle",
    "guile[",
    "init[1]",
    "shepherd[1]",
)
MAX_PROGRAM_HEADERS = 8192
MAX_NOTE_SEGMENT_BYTES = 16 * 1024 * 1024


def read_text(path: Path, *, limit: int = 256 * 1024) -> str:
    """Read a bounded UTF-8 diagnostic file without failing the whole report."""
    try:
        with path.open("rb") as stream:
            raw = stream.read(limit + 1)
    except OSError as error:
        return f"<unavailable: {type(error).__name__}: {error}>"
    if len(raw) > limit:
        raw = raw[:limit] + b"\n<diagnostic truncated>\n"
    return raw.decode("utf-8", errors="replace")


def parse_status(text: str) -> dict[str, str]:
    wanted = set(STATUS_FIELDS)
    result: dict[str, str] = {}
    for line in text.splitlines():
        name, separator, value = line.partition(":")
        if separator and name in wanted:
            result[name] = value.strip()
    return result


def _align4(value: int) -> int:
    return (value + 3) & ~3


def elf_build_id(path: str | Path) -> str | None:
    """Read a GNU ELF build ID from PT_NOTE without external binutils."""
    try:
        with Path(path).open("rb") as stream:
            ident = stream.read(16)
            if len(ident) != 16 or ident[:4] != b"\x7fELF":
                return None
            elf_class = ident[4]
            if ident[5] == 1:
                endian = "<"
            elif ident[5] == 2:
                endian = ">"
            else:
                return None

            if elf_class == 2:
                stream.seek(0)
                header = stream.read(64)
                if len(header) < 64:
                    return None
                fields = struct.unpack(endian + "HHIQQQIHHHHHH", header[16:64])
                program_offset, entry_size, entry_count = fields[4], fields[8], fields[9]
                header_format = endian + "IIQQQQQQ"
                expected_entry_size = 56
            elif elf_class == 1:
                stream.seek(0)
                header = stream.read(52)
                if len(header) < 52:
                    return None
                fields = struct.unpack(endian + "HHIIIIIHHHHHH", header[16:52])
                program_offset, entry_size, entry_count = fields[4], fields[8], fields[9]
                header_format = endian + "IIIIIIII"
                expected_entry_size = 32
            else:
                return None

            if (
                entry_size < expected_entry_size
                or entry_count > MAX_PROGRAM_HEADERS
                or program_offset < 0
            ):
                return None

            for index in range(entry_count):
                stream.seek(program_offset + index * entry_size)
                raw_header = stream.read(entry_size)
                if len(raw_header) < expected_entry_size:
                    return None
                program = struct.unpack(header_format, raw_header[:expected_entry_size])
                if elf_class == 2:
                    segment_type, segment_offset, segment_size = (
                        program[0], program[2], program[5]
                    )
                else:
                    segment_type, segment_offset, segment_size = (
                        program[0], program[1], program[4]
                    )
                if segment_type != 4 or not 0 < segment_size <= MAX_NOTE_SEGMENT_BYTES:
                    continue

                stream.seek(segment_offset)
                segment = stream.read(segment_size)
                cursor = 0
                while cursor + 12 <= len(segment):
                    name_size, description_size, note_type = struct.unpack_from(
                        endian + "III", segment, cursor
                    )
                    name_start = cursor + 12
                    name_end = name_start + name_size
                    description_start = _align4(name_end)
                    description_end = description_start + description_size
                    next_note = _align4(description_end)
                    if (
                        name_end > len(segment)
                        or description_end > len(segment)
                        or next_note <= cursor
                        or next_note > len(segment)
                    ):
                        break
                    name = segment[name_start:name_end].rstrip(b"\0")
                    description = segment[description_start:description_end]
                    if name == b"GNU" and note_type == 3 and description:
                        return description.hex()
                    cursor = next_note
    except (OSError, ValueError, struct.error):
        return None
    return None


def _proc_processes(proc_root: str | Path = "/proc") -> list[dict[str, Any]]:
    """Return PID 1 and processes plausibly involved in Guile init/Shepherd."""
    root = Path(proc_root)
    try:
        process_dirs = sorted(
            (entry for entry in root.iterdir() if entry.name.isdecimal()),
            key=lambda entry: int(entry.name),
        )
    except OSError:
        return []

    records: list[dict[str, Any]] = []
    for process_dir in process_dirs:
        pid = process_dir.name
        comm = read_text(process_dir / "comm", limit=4096).strip()
        raw_cmdline = read_text(process_dir / "cmdline", limit=16 * 1024)
        cmdline = raw_cmdline.replace("\0", " ").strip()
        try:
            executable = os.readlink(process_dir / "exe")
        except OSError as error:
            executable = f"<unavailable: {type(error).__name__}>"

        identity = " ".join((comm, cmdline, executable)).lower()
        if pid != "1" and not any(hint in identity for hint in PROCESS_HINTS):
            continue

        status_text = read_text(process_dir / "status", limit=64 * 1024)
        maps_text = read_text(process_dir / "maps", limit=2 * 1024 * 1024)
        mapped: list[dict[str, str | None]] = []
        seen_paths: set[str] = set()
        for line in maps_text.splitlines():
            parts = line.split(maxsplit=5)
            if len(parts) < 6:
                continue
            mapped_path = parts[5]
            if mapped_path.endswith(" (deleted)"):
                mapped_path = mapped_path[:-10]
            lowered = mapped_path.lower()
            if not mapped_path.startswith("/") or not any(
                hint in lowered for hint in ("guile", "shepherd")
            ):
                continue
            if mapped_path in seen_paths:
                continue
            seen_paths.add(mapped_path)
            mapped.append(
                {
                    "path": mapped_path,
                    "elf_build_id": elf_build_id(mapped_path),
                }
            )

        executable_path = executable.removesuffix(" (deleted)")
        records.append(
            {
                "pid": pid,
                "comm": comm,
                "cmdline": cmdline,
                "executable": executable,
                "executable_elf_build_id": elf_build_id(executable_path),
                "status": parse_status(status_text),
                "guile_shepherd_mappings": mapped[:32],
            }
        )
    return records


def _kernel_messages(command_runner=subprocess.run) -> dict[str, Any]:
    dmesg = shutil.which("dmesg")
    if not dmesg:
        return {"status": "dmesg-not-found", "lines": []}
    try:
        completed = command_runner(
            [dmesg, "--color=never"],
            capture_output=True,
            text=True,
            errors="replace",
            timeout=8,
            check=False,
        )
    except (OSError, subprocess.SubprocessError) as error:
        return {"status": f"unavailable: {type(error).__name__}", "lines": []}
    if completed.returncode != 0:
        return {
            "status": f"dmesg-exit-{completed.returncode}",
            "stderr": (completed.stderr or "")[-1000:],
            "lines": [],
        }
    matched = [
        line
        for line in completed.stdout.splitlines()
        if any(hint in line.lower() for hint in KERNEL_HINTS)
    ]
    return {"status": "captured", "lines": matched[-40:]}


def collect_report(
    proc_root: str | Path = "/proc",
    *,
    command_runner=subprocess.run,
) -> dict[str, Any]:
    root = Path(proc_root)
    return {
        "schema": "wsm-live-boot-diagnostics/1",
        "captured_at_utc": datetime.now(timezone.utc).isoformat(),
        "kernel": {
            "release": read_text(root / "sys/kernel/osrelease").strip(),
            "cmdline": read_text(root / "cmdline").strip(),
            "core_pattern": read_text(root / "sys/kernel/core_pattern").strip(),
            "core_uses_pid": read_text(root / "sys/kernel/core_uses_pid").strip(),
        },
        "processes": _proc_processes(root),
        "kernel_messages": _kernel_messages(command_runner),
    }


def main() -> int:
    report = collect_report()
    console_path = Path("/dev/console")
    try:
        with console_path.open("w", encoding="utf-8", errors="replace", buffering=1) as output:
            output.write("WSM_BOOT_DIAGNOSTICS_BEGIN\n")
            output.write(json.dumps(report, ensure_ascii=False, indent=2, sort_keys=True))
            output.write("\nWSM_BOOT_DIAGNOSTICS_OK\n")
    except OSError as error:
        print(
            f"WSM_BOOT_DIAGNOSTICS_FAIL: cannot write console: {error}",
            file=sys.stderr,
        )
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
