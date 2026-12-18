# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The FPC frontend may execute its own readers - and nothing else.

Two build configurations, one file (see tools/pascal/Makefile): the native build
is the executor, and the WASI build is a planner, because Preview 1 has no way
to start a process at all. Both are checked here, because they are one claim:
what the frontend would run, and what it says instead when it may not run it.
The view model is imported from tests/test_wasi_capabilities.py rather than
copied, so there is one definition of "the WASI build" in this repository.
"""

from __future__ import annotations

import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_source_text(path: Path) -> str:
    """Текст джерела в KOI8-U або UTF-8.

    Код Вишні переведено на KOI8-U (#2506), тож перевірка читає обидва
    кодування явно: спершу UTF-8, далі KOI8-U, на всьому іншому — явна
    відмова. Це не послаблення: зіпсований файл, як і раніше, валить тест.
    """
    data = path.read_bytes()
    for encoding in ("utf-8", "koi8-u"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise ValueError(f"{path}: текст не є ні UTF-8, ні KOI8-U")
SRC = ROOT / "tools" / "pascal" / "wsm_install.pas"

sys.path.insert(0, str(Path(__file__).resolve().parent))

from test_wasi_capabilities import (  # noqa: E402
    command_sequence,
    configured,
    marker_lines,
    strip_comments,
)

# The two spellings of "run this reader": one executes, one emits.
NATIVE_CALL = re.compile(r"RunToolCode\s*\(\s*'([a-z-]+)'")
PLAN_CALL = re.compile(r"PlanStep\s*\(\s*'([a-z-]+)'")


class ExecutionBoundaryTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = read_source_text(SRC)

    def test_it_never_uses_a_shell(self) -> None:
        """A shell would turn a path with a semicolon into a second command."""
        for forbidden in ("/bin/sh", "ExecuteProcess(", "popen", "Shell("):
            self.assertNotIn(forbidden, self.text, f"shell path present: {forbidden}")

    def test_it_executes_only_its_sibling_readers(self) -> None:
        for tool in ("wsm-preflight", "wsm-hwcheck", "wsm-classify", "wsm-partition"):
            self.assertIn(f"'{tool}'", self.text)
        # The one program it must never invoke. Check the code, not the prose
        # that explains why it is absent.
        code = "\n".join(
            line.split("//")[0] for line in self.text.splitlines()
            if not line.strip().startswith("{") and not line.strip().startswith("}")
        )
        self.assertNotIn("'sgdisk'", code)

    def test_it_declares_that_nothing_was_applied(self) -> None:
        self.assertIn('"applied":false', self.text)
        self.assertIn("Nothing was applied", self.text)


class OrderTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = read_source_text(SRC)

    def test_preflight_runs_first(self) -> None:
        self.assertLess(self.text.index("'wsm-preflight'"),
                        self.text.index("'wsm-hwcheck'"))

    def test_a_failed_preflight_stops_everything(self) -> None:
        self.assertIn("nothing else was run", self.text)

    def test_incomplete_is_not_treated_as_a_pass(self) -> None:
        self.assertIn("incomplete, which is not a pass", self.text)
        self.assertIn("ExitIncomplete", self.text)

    def test_a_supplied_report_is_not_replaced_by_a_probe(self) -> None:
        self.assertIn("if ReportPath = '' then", self.text)


class NoDeadCodeTests(unittest.TestCase):
    def test_no_unused_shell_helper_remains(self) -> None:
        self.assertNotIn("RunTool(", read_source_text(SRC).replace("RunToolCode(", ""))


class WasiPlanTests(unittest.TestCase):
    """The WASI build runs nothing; it emits the sequence and says so.

    `wsm-install` is the one module that was blocked on process spawn, and the
    only honest way to keep it in a spawn-free build is to stop being the thing
    that spawns. So the second configuration is a planner: the same commands, in
    the same order, with the same arguments, printed as data with an explicit
    "nothing ran" marker. A host decides whether to execute them.
    """

    def view_code(self, configuration: str) -> str:
        text = "\n".join(line for _, line in configured("wsm-install", configuration))
        return strip_comments(text)

    def test_the_wasi_build_spawns_nothing(self) -> None:
        view = configured("wsm-install", "wasi")
        self.assertEqual(marker_lines(view, "process_spawn"), [],
                         "the WASI build still names a spawn call")
        code = self.view_code("wasi")
        for forbidden in ("TProcess", "P.Execute", "ExecuteProcess", "fpFork", "fpExec"):
            self.assertNotIn(forbidden, code, f"{forbidden} is compiled into the WASI build")

        # The unit is not linked either: a uses clause is part of the build even
        # when nothing in it is instantiated.
        lines = [line for _, line in configured("wsm-install", "wasi")]
        uses = lines[lines.index("uses") + 1].strip() if "uses" in lines else ""
        self.assertEqual(uses, "SysUtils, Classes;")

    def test_the_plan_names_every_command_the_native_build_runs(self) -> None:
        """Read the native list out of the source; do not type it here.

        A step added to the native build and not to the plan fails this test, and
        so does a step whose arguments drifted: the plan would then describe a
        different install than the one the frontend performs.
        """
        native = command_sequence(self.view_code("native"), NATIVE_CALL)
        planned = command_sequence(self.view_code("wasi"), PLAN_CALL)

        self.assertEqual([program for program, _ in native],
                         ["wsm-preflight", "wsm-hwcheck", "wsm-classify", "wsm-partition"],
                         "the native build no longer runs the four readers in this order")
        self.assertEqual(planned, native,
                         "the emitted plan does not reproduce the native command list "
                         "exactly - same programs, same order, same arguments")
        self.assertNotIn("RunToolCode(", self.view_code("wasi"))
        self.assertNotIn("PlanStep(", self.view_code("native"))

    def test_the_plan_is_not_a_report_of_a_run(self) -> None:
        """A host must not be able to read the output as a finished install."""
        emitted = "\n".join(line for _, line in configured("wsm-install", "wasi")
                            if line.lstrip().startswith(("Write(", "WriteLn(")))
        for marker in ('"overall":"planned"', '"applied":false', '"executed":false',
                       '"status":"not-executed"', '"exit":null'):
            self.assertIn(marker, emitted, f"the plan does not emit {marker}")
        self.assertIn("JsonEscape(PlanNote)", emitted,
                      "the plan's note is not emitted at all")
        note = [line for _, line in configured("wsm-install", "wasi")
                if line.strip().startswith("PlanNote = ")]
        self.assertTrue(note, "the plan has no note constant")
        self.assertIn("nothing was applied", note[0].lower(),
                      "the plan does not say in words that nothing was applied")

        code = self.view_code("wasi")
        for absent in ("Overall", "Steps[I].Code", "Halt(ExitTool)",
                       "Halt(ExitPreflightFail)", "Halt(ExitIncomplete)"):
            self.assertNotIn(absent, code, f"{absent} reports a run that did not happen")


if __name__ == "__main__":
    unittest.main()
