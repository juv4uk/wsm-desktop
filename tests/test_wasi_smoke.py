# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The witness tool must be able to fail, in every way that matters."""

from __future__ import annotations

import contextlib
import hashlib
import io
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

import wasi_smoke as smoke  # noqa: E402
from wasi_smoke import RunResult, build_command, compare, witness  # noqa: E402


def runner_returning(code: int, stdout: bytes, stderr: bytes = b""):
    def run(command, stdin_bytes=None):
        run.command = command  # type: ignore[attr-defined]
        run.stdin_bytes = stdin_bytes  # type: ignore[attr-defined]
        return RunResult(code, stdout, stderr)

    return run


class CompareTests(unittest.TestCase):
    def test_identical_bytes_are_exact(self) -> None:
        self.assertTrue(compare(b"(A . B)\n", b"(A . B)\n")["byte_exact"])

    def test_a_trailing_newline_is_a_difference(self) -> None:
        """Where cross-language claims usually break."""
        result = compare(b"(A . B)\n", b"(A . B)")
        self.assertFalse(result["byte_exact"])
        self.assertEqual(result["first_difference"], 7)

    def test_the_first_difference_is_reported(self) -> None:
        result = compare(b"abc", b"abd")
        self.assertEqual(result["first_difference"], 2)

    def test_truncated_output_is_a_difference(self) -> None:
        result = compare(b"abcdef", b"abc")
        self.assertFalse(result["byte_exact"])
        self.assertEqual(result["first_difference"], 3)


class WitnessTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.module = self.dir / "m.wasm"
        self.module.write_bytes(b"\0asm\x01\0\0\0")
        self.expect = self.dir / "e.txt"
        self.expect.write_bytes(b"42\n")

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def test_a_matching_run_is_a_pass(self) -> None:
        record = witness(self.module, self.expect, runtime_version="51.0.0",
                         runner=runner_returning(0, b"42\n"))
        self.assertTrue(record["ok"], record["reasons"])
        self.assertEqual(record["input"], {"transport": "argv", "arguments": []})

    def test_a_nonzero_exit_is_not_a_pass_even_when_stdout_matches(self) -> None:
        record = witness(self.module, self.expect, runtime_version="51.0.0",
                         runner=runner_returning(1, b"42\n"))
        self.assertFalse(record["ok"])
        self.assertTrue(any("exited 1" in r for r in record["reasons"]))

    def test_an_unnamed_runtime_is_not_a_pass(self) -> None:
        """A witness under an unnamed runtime cannot be reproduced."""
        record = witness(self.module, self.expect, runtime_version="",
                         runner=runner_returning(0, b"42\n"))
        self.assertFalse(record["ok"])
        self.assertTrue(any("version" in r for r in record["reasons"]))

    def test_a_wrong_output_is_not_a_pass(self) -> None:
        record = witness(self.module, self.expect, runtime_version="51.0.0",
                         runner=runner_returning(0, b"43\n"))
        self.assertFalse(record["ok"])
        self.assertFalse(record["comparison"]["byte_exact"])

    def test_the_module_and_expectation_digests_are_recorded(self) -> None:
        record = witness(self.module, self.expect, runtime_version="51.0.0",
                         runner=runner_returning(0, b"42\n"))
        self.assertEqual(len(record["module"]["sha256"]), 64)
        self.assertEqual(len(record["expectation"]["sha256"]), 64)

    def test_stdin_bytes_are_passed_verbatim_and_recorded(self) -> None:
        payload = b"--disk /dev/nvme0n1\r\n--size 123\x00"
        runner = runner_returning(0, b"42\n")
        record = witness(
            self.module, self.expect, runtime_version="51.0.0",
            module_stdin=payload, runner=runner,
        )
        self.assertTrue(record["ok"], record["reasons"])
        self.assertEqual(runner.stdin_bytes, payload)
        self.assertEqual(record["input"], {
            "transport": "stdin",
            "bytes": len(payload),
            "sha256": hashlib.sha256(payload).hexdigest(),
        })

    def test_empty_stdin_is_distinct_from_no_stdin(self) -> None:
        runner = runner_returning(0, b"42\n")
        record = witness(
            self.module, self.expect, runtime_version="51.0.0",
            module_stdin=b"", runner=runner,
        )
        self.assertEqual(runner.stdin_bytes, b"")
        self.assertEqual(record["input"], {
            "transport": "stdin", "bytes": 0,
            "sha256": hashlib.sha256(b"").hexdigest(),
        })

    def test_argv_and_stdin_cannot_be_mixed(self) -> None:
        with self.assertRaisesRegex(ValueError, "mutually exclusive"):
            witness(
                self.module, self.expect, module_args=["--disk", "/dev/sda"],
                module_stdin=b"--disk /dev/sda",
            )


class RunnerTests(unittest.TestCase):
    def test_default_runner_passes_exact_bytes_as_subprocess_input(self) -> None:
        completed = type("Completed", (), {
            "returncode": 0, "stdout": b"42\n", "stderr": b""
        })()
        payload = b"line one\r\nline two\n"
        with patch.object(smoke.subprocess, "run", return_value=completed) as run:
            result = smoke.default_runner(["wasmtime", "run", "m.wasm"], payload)
        run.assert_called_once_with(
            ["wasmtime", "run", "m.wasm"],
            input=payload,
            capture_output=True,
            check=False,
        )
        self.assertEqual(result, RunResult(0, b"42\n", b""))

    def test_default_runner_leaves_stdin_unset_for_argv_transport(self) -> None:
        completed = type("Completed", (), {
            "returncode": 0, "stdout": b"42\n", "stderr": b""
        })()
        with patch.object(smoke.subprocess, "run", return_value=completed) as run:
            smoke.default_runner(["wasmtime", "run", "m.wasm"])
        run.assert_called_once_with(
            ["wasmtime", "run", "m.wasm"],
            input=None,
            capture_output=True,
            check=False,
        )


class ReproduciblePathTests(unittest.TestCase):
    """A record with a sandbox path looks checkable and is not."""

    def test_a_path_inside_the_working_directory_is_relative(self) -> None:
        from wasi_smoke import reproducible_path

        with tempfile.TemporaryDirectory(dir=".") as tmp:
            candidate = Path(tmp) / "m.wasm"
            candidate.write_bytes(b"\0asm")
            recorded = reproducible_path(candidate)
        self.assertFalse(recorded.startswith("/"), recorded)
        self.assertTrue(recorded.endswith("m.wasm"))

    def test_a_path_outside_the_working_directory_is_a_bare_name(self) -> None:
        from wasi_smoke import reproducible_path

        self.assertFalse(reproducible_path(Path("/tmp/elsewhere/m.wasm")).startswith("/"))

    def test_the_witness_record_contains_no_absolute_paths(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            directory = Path(tmp)
            module = directory / "m.wasm"
            module.write_bytes(b"\0asm")
            expectation = directory / "e.txt"
            expectation.write_bytes(b"42\n")
            record = witness(module, expectation, runtime_version="51.0.0",
                             runner=runner_returning(0, b"42\n"))
        self.assertFalse(record["module"]["path"].startswith("/"))
        self.assertFalse(record["expectation"]["path"].startswith("/"))


class StdinTerminationTests(unittest.TestCase):
    """`--stdin-text` must arrive as a complete line.

    The module does `ReadLn`; whether an unterminated last line is a line or an
    I/O error is the RTL's business, so the harness must not rely on it.
    """

    def capture_stdin(self, text: str) -> bytes:
        """Mirror what main() does with --stdin-text, then check the bytes."""
        from wasi_smoke import terminate_line

        return terminate_line(text)

    def test_a_text_without_a_newline_gets_one(self) -> None:
        self.assertTrue(self.capture_stdin("--disk /dev/x").endswith(b"\n"))

    def test_a_text_that_already_ends_with_a_newline_is_not_doubled(self) -> None:
        self.assertFalse(self.capture_stdin("--disk /dev/x\n").endswith(b"\n\n"))


class CommandTests(unittest.TestCase):
    def test_no_shell_is_used(self) -> None:
        source = (ROOT / "scripts" / "wasi_smoke.py").read_text(encoding="utf-8")
        for forbidden in ("shell=True", "/bin/sh", "os.system", "popen"):
            self.assertNotIn(forbidden, source, f"shell path present: {forbidden}")

    def test_the_preopen_is_passed_only_when_asked(self) -> None:
        without = build_command("wasmtime", Path("m.wasm"), [], None)
        self.assertNotIn("--dir", without)
        with_dir = build_command("wasmtime", Path("m.wasm"), [], ".")
        self.assertIn("--dir", with_dir)

    def test_module_arguments_come_after_the_module(self) -> None:
        command = build_command("wasmtime", Path("m.wasm"), ["--disk", "/dev/x"], None)
        self.assertLess(command.index("m.wasm"), command.index("--disk"))


class MakefileWiringTests(unittest.TestCase):
    """Exercise Make recipes without requiring a compiler or built guest module."""

    def smoke_command(self, target: str) -> str:
        completed = subprocess.run(
            ["make", "--dry-run", "--assume-old=wsm-partition.wasm", target],
            cwd=ROOT / "tools" / "pascal",
            capture_output=True,
            text=True,
            check=False,
        )
        self.assertEqual(completed.returncode, 0, completed.stderr)
        lines = completed.stdout.splitlines()
        starts = [
            index for index, line in enumerate(lines)
            if "../../scripts/wasi_smoke.py" in line
        ]
        self.assertEqual(len(starts), 1, completed.stdout)
        command_parts: list[str] = []
        index = starts[0]
        while index < len(lines):
            part = lines[index].strip()
            continued = part.endswith("\\")
            command_parts.append(part[:-1].rstrip() if continued else part)
            index += 1
            if not continued:
                break
        return " ".join(command_parts)

    def assert_stdin_transport(self, target: str, firmware: str) -> None:
        command = self.smoke_command(target)
        expected_input = (
            f"--disk /dev/nvme0n1 --size 1000204886016 "
            f"--firmware {firmware} --ack /dev/nvme0n1"
        )
        self.assertIn("./wsm-wasi-witness", command)
        self.assertIn(f'--stdin-text "{expected_input}"', command)
        self.assertIn("--runtime wasmtime --runtime-version 51.0.0", command)
        self.assertIn("--module wsm-partition.wasm", command)
        self.assertNotIn("python3", command)
        self.assertNotIn("scripts/wasi_smoke.py", command)
        self.assertNotIn("--arg", command)
        self.assertNotIn("printf ", command)

    def test_uefi_smoke_passes_guest_stdin_explicitly(self) -> None:
        self.assert_stdin_transport("wasi-smoke-uefi", "uefi")

    def test_bios_smoke_passes_guest_stdin_explicitly(self) -> None:
        self.assert_stdin_transport("wasi-smoke-bios", "bios")


class CliTests(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.dir = Path(self.tmp.name)
        self.module = self.dir / "m.wasm"
        self.module.write_bytes(b"\0asm\x01\0\0\0")
        self.expect = self.dir / "e.txt"
        self.expect.write_bytes(b"42\n")

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def test_stdin_text_cli_passes_utf8_bytes_to_runner(self) -> None:
        payload = "--disk /dev/sda\n--firmware uefi"
        seen: list[bytes | None] = []

        def fake_runner(command, stdin_bytes):
            seen.append(stdin_bytes)
            return RunResult(0, b"42\n", b"")

        output = io.StringIO()
        with patch.object(smoke, "default_runner", fake_runner), contextlib.redirect_stdout(output):
            result = smoke.main([
                "--module", str(self.module), "--expect", str(self.expect),
                "--runtime-version", "51.0.0", "--stdin-text", payload,
            ])
        self.assertEqual(result, 0)
        # One complete line: the module does ReadLn, so the newline is added.
        self.assertEqual(seen, [(payload + "\n").encode("utf-8")])
        self.assertEqual(json.loads(output.getvalue())["input"]["transport"], "stdin")

    def test_stdin_file_cli_passes_exact_file_bytes_to_runner(self) -> None:
        payload = b"\xff\x00line\r\n"
        input_file = self.dir / "input.bin"
        input_file.write_bytes(payload)
        seen: list[bytes | None] = []

        def fake_runner(command, stdin_bytes):
            seen.append(stdin_bytes)
            return RunResult(0, b"42\n", b"")

        output = io.StringIO()
        with patch.object(smoke, "default_runner", fake_runner), contextlib.redirect_stdout(output):
            result = smoke.main([
                "--module", str(self.module), "--expect", str(self.expect),
                "--runtime-version", "51.0.0", "--stdin-file", str(input_file),
            ])
        self.assertEqual(result, 0)
        self.assertEqual(seen, [payload])

    def test_stdin_and_argv_are_mutually_exclusive(self) -> None:
        with self.assertRaises(SystemExit) as caught:
            smoke.main([
                "--module", str(self.module), "--expect", str(self.expect),
                "--arg=--disk", "--stdin-text=--disk /dev/sda",
            ])
        self.assertEqual(caught.exception.code, 2)

    def test_stdin_text_and_file_are_mutually_exclusive(self) -> None:
        input_file = self.dir / "input.txt"
        input_file.write_text("payload", encoding="utf-8")
        with self.assertRaises(SystemExit) as caught:
            smoke.main([
                "--module", str(self.module), "--expect", str(self.expect),
                "--stdin-text", "payload", "--stdin-file", str(input_file),
            ])
        self.assertEqual(caught.exception.code, 2)

    def test_missing_stdin_file_is_not_a_runtime_witness(self) -> None:
        output = io.StringIO()
        errors = io.StringIO()
        with contextlib.redirect_stdout(output), contextlib.redirect_stderr(errors):
            result = smoke.main([
                "--module", str(self.module), "--expect", str(self.expect),
                "--stdin-file", str(self.dir / "missing.bin"),
            ])
        self.assertEqual(result, 2)
        self.assertIn("cannot read stdin file", errors.getvalue())
        self.assertEqual(output.getvalue(), "")


if __name__ == "__main__":
    unittest.main()
