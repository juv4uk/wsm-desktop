# SPDX-License-Identifier: LicenseRef-Volnist
"""Regression tests for read-only live boot process diagnostics."""

from __future__ import annotations

import re
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

import capture_live_boot_diagnostics as diagnostics


class ElfBuildIdTests(unittest.TestCase):
    def test_reads_the_host_python_elf_build_id(self) -> None:
        build_id = diagnostics.elf_build_id(sys.executable)
        self.assertIsNotNone(build_id)
        self.assertRegex(build_id or "", r"^[0-9a-f]{16,128}$")

    def test_non_elf_files_have_no_build_id(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            text_file = Path(directory) / "not-elf"
            text_file.write_text("not an ELF executable", encoding="utf-8")
            self.assertIsNone(diagnostics.elf_build_id(text_file))


class ProcSnapshotTests(unittest.TestCase):
    def _write_process(
        self,
        root: Path,
        pid: str,
        *,
        comm: str,
        cmdline: bytes,
        executable: str,
        status: str,
        maps: str = "",
    ) -> None:
        process = root / pid
        process.mkdir()
        (process / "comm").write_text(comm + "\n", encoding="utf-8")
        (process / "cmdline").write_bytes(cmdline)
        (process / "status").write_text(status, encoding="utf-8")
        (process / "maps").write_text(maps, encoding="utf-8")
        (process / "exe").symlink_to(executable)

    def test_captures_pid1_guile_and_shepherd_identity_but_not_unrelated_processes(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            proc = Path(directory)
            executable = Path(sys.executable).resolve()
            status = (
                "Name:\tshepherd\n"
                "State:\tS (sleeping)\n"
                "Pid:\t1\n"
                "PPid:\t0\n"
                "Tgid:\t1\n"
                "Threads:\t1\n"
                "SigCgt:\t0000000000000400\n"
                "SigIgn:\t0000000000000000\n"
            )
            maps = (
                "00400000-00401000 r-xp 00000000 00:00 0 /gnu/store/example-guile/bin/guile\n"
                "00600000-00601000 r-xp 00000000 00:00 0 /usr/lib/libc.so.6\n"
            )
            self._write_process(
                proc,
                "1",
                comm="shepherd",
                cmdline=b"/gnu/store/example-guile/bin/guile\0--system\0",
                executable=str(executable),
                status=status,
                maps=maps,
            )
            self._write_process(
                proc,
                "42",
                comm="guile",
                cmdline=b"guile\0--version\0",
                executable=str(executable),
                status=status.replace("Pid:\t1", "Pid:\t42").replace(
                    "Name:\tshepherd", "Name:\tguile"
                ),
            )
            self._write_process(
                proc,
                "77",
                comm="bash",
                cmdline=b"bash\0",
                executable=str(executable),
                status=status.replace("Pid:\t1", "Pid:\t77").replace(
                    "Name:\tshepherd", "Name:\tbash"
                ),
            )

            records = diagnostics._proc_processes(proc)
            pids = {record["pid"] for record in records}
            self.assertEqual(pids, {"1", "42"})
            pid1 = next(record for record in records if record["pid"] == "1")
            self.assertEqual(pid1["comm"], "shepherd")
            self.assertIn("--system", pid1["cmdline"])
            self.assertEqual(pid1["status"]["SigCgt"], "0000000000000400")
            self.assertEqual(
                pid1["guile_shepherd_mappings"][0]["path"],
                "/gnu/store/example-guile/bin/guile",
            )

    def test_report_uses_explicit_diagnostic_schema(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            proc = Path(directory)
            (proc / "sys/kernel").mkdir(parents=True)
            (proc / "sys/kernel/osrelease").write_text("test-kernel\n", encoding="utf-8")
            (proc / "sys/kernel/core_pattern").write_text("core.%p\n", encoding="utf-8")
            (proc / "sys/kernel/core_uses_pid").write_text("1\n", encoding="utf-8")
            (proc / "cmdline").write_text("console=ttyS0\n", encoding="utf-8")
            report = diagnostics.collect_report(
                proc,
                command_runner=lambda *args, **kwargs: type(
                    "Result",
                    (),
                    {"returncode": 1, "stderr": "denied", "stdout": ""},
                )(),
            )
            self.assertEqual(report["schema"], "wsm-live-boot-diagnostics/1")
            self.assertEqual(report["kernel"]["release"], "test-kernel")
            self.assertEqual(report["kernel"]["core_pattern"], "core.%p")
            self.assertEqual(report["kernel_messages"]["status"], "dmesg-exit-1")


if __name__ == "__main__":
    unittest.main()
