# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Run a WASI module and decide, byte-exactly, whether it did what was promised.

Why this exists: ecosystem#75 asks every line for a witness - run the module
under the declared runtime and compare the output against that language's own
canonical expectation. Prose cannot be re-run, and a screenshot of a terminal is
not a comparison. This makes the witness a command with a verdict.

What it refuses to do:

  * claim a pass without an expectation file - "it ran and printed something"
    is not a witness, it is a log;
  * compare text instead of bytes - trailing newlines and encoding differences
    are exactly where a cross-language claim goes wrong;
  * report a pass when the runtime exited non-zero, even if stdout matched;
  * hide the runtime version - a witness under an unnamed runtime cannot be
    reproduced;
  * mix guest argv and guest stdin in one witness - the input transport must be
    explicit, because it changes the module's observable capability surface.

The runtime is invoked directly, never through a shell. Guest stdin is passed as
bytes, so the witness does not normalize line endings or character encoding.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Callable, Sequence


@dataclass
class RunResult:
    exit_code: int
    stdout: bytes
    stderr: bytes


Runner = Callable[[Sequence[str], bytes | None], RunResult]


def default_runner(command: Sequence[str], stdin_bytes: bytes | None = None) -> RunResult:
    """Run Wasmtime without a shell, optionally supplying exact guest stdin bytes."""
    completed = subprocess.run(
        command,
        input=stdin_bytes,
        capture_output=True,
        check=False,
    )
    return RunResult(completed.returncode, completed.stdout, completed.stderr)


def sha256_bytes(payload: bytes) -> str:
    return hashlib.sha256(payload).hexdigest()


def compare(expected: bytes, actual: bytes) -> dict[str, object]:
    """Byte-exact comparison that says where the first difference is."""
    if expected == actual:
        return {"byte_exact": True, "first_difference": None}
    limit = min(len(expected), len(actual))
    index = next((i for i in range(limit) if expected[i] != actual[i]), limit)
    return {
        "byte_exact": False,
        "first_difference": index,
        "expected_length": len(expected),
        "actual_length": len(actual),
        "expected_at_difference": expected[index:index + 16].hex() if index < len(expected) else "",
        "actual_at_difference": actual[index:index + 16].hex() if index < len(actual) else "",
    }


def build_command(
    runtime: str,
    module: Path,
    module_args: Sequence[str],
    preopen: str | None,
) -> list[str]:
    command = [runtime, "run"]
    if preopen is not None:
        command.extend(["--dir", preopen])
    command.append(str(module))
    command.extend(module_args)
    return command


def reproducible_path(path: Path) -> str:
    """A path that another machine could follow.

    An absolute path from the machine that ran the witness is not reproducible:
    it disappears with that machine, and the field looks checkable while being
    unusable. The ecosystem hit exactly this in a sibling line's evidence record
    and fixed it there; the same rule applies here.

    Relative to the working directory when the file is inside it, otherwise the
    bare file name - never an absolute path.
    """
    try:
        resolved = path.resolve()
        return str(resolved.relative_to(Path.cwd().resolve()))
    except (ValueError, OSError):
        return path.name


def terminate_line(text: str) -> bytes:
    """Encode TEXT as one complete line.

    The module does `ReadLn`. Whether an unterminated final line counts as a
    line or as an I/O error is a property of the RTL, not of this program, so
    the harness must not depend on it. A terminal always sends the newline.
    """
    if not text.endswith("\n"):
        text += "\n"
    return text.encode("utf-8")


def witness(
    module: Path,
    expectation: Path,
    *,
    runtime: str = "wasmtime",
    runtime_version: str = "",
    module_args: Sequence[str] = (),
    module_stdin: bytes | None = None,
    preopen: str | None = None,
    runner: Runner | None = None,
) -> dict[str, object]:
    """Run MODULE and return the witness record. Never raises on an output mismatch."""
    if module_stdin is not None and module_args:
        raise ValueError("guest argv and guest stdin are mutually exclusive input transports")

    expected = expectation.read_bytes()
    command = build_command(runtime, module, module_args, preopen)
    run = runner if runner is not None else default_runner
    result = run(command, module_stdin)

    comparison = compare(expected, result.stdout)
    reasons: list[str] = []
    if result.exit_code != 0:
        reasons.append(f"runtime exited {result.exit_code}")
    if not comparison["byte_exact"]:
        reasons.append(
            "stdout differs at byte "
            f"{comparison['first_difference']} "
            f"(expected {comparison['expected_length']} bytes, "
            f"got {comparison['actual_length']})"
        )
    if not runtime_version:
        # A witness under an unnamed runtime cannot be reproduced, so it is not
        # a pass. This is the same rule the ecosystem applies to placeholders.
        reasons.append("runtime version was not named")

    input_record: dict[str, object]
    if module_stdin is None:
        input_record = {"transport": "argv", "arguments": list(module_args)}
    else:
        input_record = {
            "transport": "stdin",
            "bytes": len(module_stdin),
            "sha256": sha256_bytes(module_stdin),
        }

    return {
        "schema": "wsm-wasi-witness/1",
        "runtime": {"name": runtime, "version": runtime_version or None},
        "command": command,
        "input": input_record,
        "module": {
            "path": reproducible_path(module),
            "sha256": sha256_bytes(module.read_bytes()) if module.is_file() else None,
        },
        "expectation": {
            "path": reproducible_path(expectation),
            "sha256": sha256_bytes(expected),
            "bytes": len(expected),
        },
        "observed": {
            "exit_code": result.exit_code,
            "stdout_sha256": sha256_bytes(result.stdout),
            "stdout_bytes": len(result.stdout),
            "stderr_tail": result.stderr.decode("utf-8", "replace")[-400:],
        },
        "comparison": comparison,
        "ok": not reasons,
        "reasons": reasons,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="wasi-smoke", description=__doc__.splitlines()[0]
    )
    parser.add_argument("--module", type=Path, required=True)
    parser.add_argument("--expect", type=Path, required=True,
                        help="file holding the exact expected stdout bytes")
    parser.add_argument("--runtime", default="wasmtime")
    parser.add_argument("--runtime-version", default="",
                        help="required for a pass; a witness under an unnamed runtime cannot be reproduced")
    transport = parser.add_mutually_exclusive_group()
    transport.add_argument("--arg", action="append", default=[],
                           help="argument passed to the guest module; repeatable")
    transport.add_argument("--stdin-text", default=None,
                           help="UTF-8 text passed verbatim to guest stdin")
    transport.add_argument("--stdin-file", type=Path, default=None,
                           help="file whose exact bytes are passed to guest stdin")
    parser.add_argument("--dir", default=None,
                        help="preopen this directory (WASI --dir)")
    parser.add_argument("--output", type=Path, default=None)
    args = parser.parse_args(argv)

    if not args.module.is_file():
        print(f"wasi-smoke: no such module: {args.module}", file=sys.stderr)
        return 2
    if not args.expect.is_file():
        print(f"wasi-smoke: no expectation file: {args.expect}", file=sys.stderr)
        return 2

    module_stdin: bytes | None = None
    if args.stdin_text is not None:
        module_stdin = terminate_line(args.stdin_text)
    elif args.stdin_file is not None:
        try:
            module_stdin = args.stdin_file.read_bytes()
        except OSError as exc:
            print(f"wasi-smoke: cannot read stdin file {args.stdin_file}: {exc}", file=sys.stderr)
            return 2

    try:
        record = witness(
            args.module,
            args.expect,
            runtime=args.runtime,
            runtime_version=args.runtime_version,
            module_args=args.arg,
            module_stdin=module_stdin,
            preopen=args.dir,
        )
    except OSError as exc:
        print(f"wasi-smoke: could not start runtime: {exc}", file=sys.stderr)
        return 2

    output_text = json.dumps(record, ensure_ascii=False, indent=2)
    if args.output is not None:
        args.output.write_text(output_text + "\n", encoding="utf-8")
    else:
        print(output_text)
    return 0 if record["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
