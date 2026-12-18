# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Fixed `/tmp` paths are allowed only inside the disposable guest script.

Omarchy's November 2026 hardening batch (#19965, #19998) is mostly about
predictable paths in world-writable directories: fixed `/tmp` filenames,
`mktemp`+`rm` races, and lock files that anyone can replace.

WSM does use fixed `/tmp` names — but only inside `GUEST_INIT`, the shell script
that runs in a single-user disposable QEMU guest. That is acceptable there and
nowhere else. The danger is not today's code; it is the next agent copying the
pattern into host-side code, where `/tmp` really is shared.

So the rule this test enforces is narrow and checkable: a literal `/tmp/...`
path may exist in exactly one module, and only inside the guest script constant.
Host-side code uses `tempfile`, which produces an unpredictable name.
"""

from __future__ import annotations

import ast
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
GUEST_SCRIPT = ROOT / "scripts" / "ci_qemu_hwcheck_guest.py"
GUEST_CONSTANT = "GUEST_INIT"
SEARCH_ROOTS = ("scripts", "wsm")


def python_files() -> list[Path]:
    found: list[Path] = []
    for name in SEARCH_ROOTS:
        directory = ROOT / name
        if directory.is_dir():
            found.extend(sorted(directory.rglob("*.py")))
    return found


def fixed_temp_literals(source: Path) -> list[tuple[int, str]]:
    """Line numbers of string literals that name a fixed path under /tmp."""
    tree = ast.parse(read_source_text(source), filename=str(source))
    found: list[tuple[int, str]] = []
    for node in ast.walk(tree):
        if isinstance(node, ast.Constant) and isinstance(node.value, str):
            if node.value.startswith("/tmp/"):
                found.append((node.lineno, node.value))
    return found


def guest_constant_lines(source: Path) -> tuple[int, int]:
    tree = ast.parse(read_source_text(source), filename=str(source))
    for node in tree.body:
        if isinstance(node, ast.Assign):
            for target in node.targets:
                if isinstance(target, ast.Name) and target.id == GUEST_CONSTANT:
                    return node.lineno, node.end_lineno or node.lineno
    raise AssertionError(f"{source} has no {GUEST_CONSTANT} assignment")


class FixedTempPathTests(unittest.TestCase):
    def test_fixed_tmp_paths_exist_only_inside_the_guest_script(self) -> None:
        violations: list[str] = []
        for source in python_files():
            literals = fixed_temp_literals(source)
            if not literals:
                continue
            if source != GUEST_SCRIPT:
                violations.extend(
                    f"{source.relative_to(ROOT)}:{line}: {value!r}" for line, value in literals
                )
                continue
            start, end = guest_constant_lines(source)
            violations.extend(
                f"{source.relative_to(ROOT)}:{line}: {value!r} is outside {GUEST_CONSTANT}"
                for line, value in literals
                if not start <= line <= end
            )
        self.assertEqual(violations, [], "fixed /tmp paths leaked into host-side code")

if __name__ == "__main__":
    unittest.main()
