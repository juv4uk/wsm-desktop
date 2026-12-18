# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The native FPC preflight owns the verdict contract."""

from __future__ import annotations

import sys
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
SRC = ROOT / "tools" / "pascal" / "wsm_preflight.pas"

# The configuration model lives in the capabilities suite; reusing it keeps one
# reading of `{$ifdef WSM_WASI}` instead of two that can disagree.
sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_wasi_capabilities import (  # noqa: E402
    configuration_lines,
    marker_lines,
    source_text,
)


class FpcVerdictTests(unittest.TestCase):
    def setUp(self) -> None:
        self.pas = read_source_text(SRC)

    def test_incomplete_is_not_a_pass(self) -> None:
        """The one rule the whole check exists to enforce."""
        self.assertIn("incomplete is not a pass", self.pas)

    def test_the_three_states_exist(self) -> None:
        for state in ("'pass'", "'fail'", "'not-run'"):
            self.assertIn(state, self.pas)

    def test_the_same_criteria_are_checked(self) -> None:
        for identifier in ("tools", "guix", "root", "mount-point",
                           "system-file", "report", "isa"):
            self.assertIn(f"'{identifier}'", self.pas, f"missing criterion {identifier}")

    def test_a_missing_report_is_not_run_not_fail(self) -> None:
        """No report is a gap in evidence, not a broken machine."""
        self.assertIn("'report', 'not-run'", self.pas)

    def test_an_existing_mount_point_is_refused(self) -> None:
        self.assertIn("would hide under it", self.pas)


class SafetyTests(unittest.TestCase):
    def setUp(self) -> None:
        self.pas = read_source_text(SRC)

    def test_it_never_writes_or_executes(self) -> None:
        for forbidden in ("Rewrite(", "fpOpen", "ExecuteProcess", "popen", "Shell("):
            self.assertNotIn(forbidden, self.pas, f"side effect present: {forbidden}")

    def test_it_reads_only_proc_and_path(self) -> None:
        self.assertIn("/proc/mounts", self.pas)
        self.assertIn("/proc/cpuinfo", self.pas)

    def test_failure_and_incomplete_use_different_exit_codes(self) -> None:
        self.assertIn("Halt(1)", self.pas)
        self.assertIn("Halt(6)", self.pas)


class TwoConfigurationTests(unittest.TestCase):
    """The module now has two build configurations; both must behave.

    The native one is untouched - `tests/test_wasi_capabilities.py` compares it
    with a frozen copy of the file from before the change, statement for
    statement. These tests are about the other one: the WASI build must still
    emit the same JSON document and still refuse input it cannot accept, even
    though it reads that input from stdin instead of argv.
    """

    MODULE = "wsm-preflight"

    def setUp(self) -> None:
        self.text = source_text(self.MODULE)
        self.wasi = configuration_lines(self.text, "wasi")
        self.native = configuration_lines(self.text, "native")

    def test_the_file_carries_both_configurations(self) -> None:
        self.assertIn("{$ifdef WSM_WASI}", self.text)
        self.assertIn("{$else}", self.text)
        self.assertNotEqual(self.wasi, self.native)

    def test_the_wasi_build_emits_the_same_json_document(self) -> None:
        """Same shape means same emit statements, not merely similar ones."""
        def emit_block(view: list[tuple[int, str]]) -> list[str]:
            lines = [line for _, line in view]
            start = next(index for index, line in enumerate(lines) if '"schema"' in line)
            return lines[start:]

        self.assertEqual(emit_block(self.wasi), emit_block(self.native))
        emitted = "\n".join(emit_block(self.wasi))
        self.assertIn('"overall"', emitted)
        self.assertIn('"criteria"', emitted)
        self.assertIn('"note"', emitted)

    def test_the_wasi_build_checks_the_same_seven_criteria(self) -> None:
        text = "\n".join(line for _, line in self.wasi)
        for identifier in ("tools", "guix", "root", "mount-point",
                           "system-file", "report", "isa"):
            self.assertIn(f"'{identifier}'", text, f"the WASI build lost criterion {identifier}")

    def test_the_wasi_build_refuses_input_it_cannot_accept(self) -> None:
        """The same exit code, for the same class of mistake: an unknown key."""
        text = "\n".join(line for _, line in self.wasi)
        self.assertIn("Halt(2)", text)
        self.assertIn("usage: wsm-preflight", text)
        self.assertIn("unknown host fact", text)
        native_text = "\n".join(line for _, line in self.native)
        self.assertIn("Halt(2)", native_text)
        self.assertIn("usage: wsm-preflight", native_text)

    def test_the_wasi_build_reads_no_environment_and_does_not_stat_permissions(self) -> None:
        self.assertEqual(marker_lines(self.wasi, "environment"), [])
        code = "\n".join(line for _, line in self.wasi)
        for forbidden in ("GetEnvironmentVariable", "FpAccess", "FpGeteuid"):
            self.assertNotIn(forbidden, code)

    def test_the_native_build_still_has_all_three(self) -> None:
        """Removing them from the WASI build must not have removed them here."""
        self.assertTrue(marker_lines(self.native, "environment"))
        code = "\n".join(line for _, line in self.native)
        for required in ("GetEnvironmentVariable", "FpAccess", "FpGeteuid"):
            self.assertIn(required, code)


if __name__ == "__main__":
    unittest.main()
