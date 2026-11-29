# SPDX-License-Identifier: LicenseRef-Volnist
"""The witness tool must be able to fail, in every way that matters."""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from wasi_smoke import RunResult, build_command, compare, witness  # noqa: E402


def runner_returning(code: int, stdout: bytes, stderr: bytes = b""):
    def run(command):
        run.command = command  # type: ignore[attr-defined]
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


if __name__ == "__main__":
    unittest.main()
