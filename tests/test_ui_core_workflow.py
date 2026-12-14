# SPDX-License-Identifier: LicenseRef-Volnist
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
"""Крок «Self-test and golden frames» у ui-core.yml викликає кожну
самоперевірку з --selftest.

Регресія, яку ловить: install-hw-selftest викликався без --selftest,
друкував підказку й повертав код 2 — job падав, хоча всі перевірки
перед ним проходили.
"""
from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "ui-core.yml"

# Виклики бінарників самоперевірки: ui/build/<щось>-selftest
SELFTEST_CALL = re.compile(r"^\s*(?:ui/build|\.\./build)/([a-z0-9-]+-selftest)\b(.*)$")


def selftest_invocations() -> list[tuple[int, str, str]]:
    lines = WORKFLOW.read_text(encoding="utf-8").splitlines()
    found = []
    for lineno, line in enumerate(lines, start=1):
        m = SELFTEST_CALL.match(line)
        if m:
            found.append((lineno, m.group(1), m.group(2).strip()))
    return found


class UiCoreWorkflowTest(unittest.TestCase):
    def test_workflow_exists(self) -> None:
        self.assertTrue(WORKFLOW.is_file(), f"немає {WORKFLOW}")

    def test_every_selftest_gets_selftest_flag(self) -> None:
        calls = selftest_invocations()
        self.assertTrue(calls, "у ui-core.yml не знайдено жодного виклику *-selftest")
        missing = [
            f"рядок {lineno}: {name} викликано без --selftest"
            for lineno, name, args in calls
            if "--selftest" not in args
        ]
        self.assertFalse(missing, "\n".join(missing))


if __name__ == "__main__":
    unittest.main()
