# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
"""Модуль інтерфейсу інсталятора не торкається файлової системи (ADR 0017).

Інсталятор у FPC лише показує й перевіряє план. Читання звіту, профілю й
журналу робить Python-бік; якщо у vy_install*.pas з'явиться файловий
ввід-вивід, межа відповідальності зламана — цей тест падає.
"""
from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "ui" / "src"

# Символи FPC, які означають роботу з диском.
FORBIDDEN = [
    r"\bAssignFile\b",
    r"\bReset\b",
    r"\bRewrite\b",
    r"\bAppend\b",
    r"\bTFileStream\b",
    r"\bTStringList\.LoadFromFile\b",
    r"\bFileOpen\b",
    r"\bfpOpen\b",
    r"\bfpRead\b",
    r"\bfpWrite\b",
    r"\bFileExists\b",
    r"\bDirectoryExists\b",
]


def installer_sources() -> list[Path]:
    return sorted(SRC.glob("vy_install*.pas"))


def strip_comments_and_strings(text: str) -> str:
    """Прибирає коментарі й рядкові літерали, щоб не ловити згадок у текстах."""
    text = re.sub(r"\{[^}]*\}", "", text, flags=re.S)
    text = re.sub(r"\(\*.*?\*\)", "", text, flags=re.S)
    text = re.sub(r"//[^\n]*", "", text)
    text = re.sub(r"'(?:[^']|'')*'", "''", text)
    return text


class InstallerNoFilesystemTest(unittest.TestCase):
    def test_sources_exist(self) -> None:
        if not installer_sources():
            self.skipTest(
                f"модуль інсталятора ще не в main: у {SRC} немає vy_install*.pas. "
                "Тест активується, коли модуль з'явиться."
            )
        self.assertTrue(installer_sources())

    def test_no_filesystem_calls(self) -> None:
        if not installer_sources():
            self.skipTest(f"немає vy_install*.pas у {SRC} — перевіряти нічого")
        offenders: list[str] = []
        for path in installer_sources():
            code = strip_comments_and_strings(path.read_text(encoding="utf-8"))
            for lineno, line in enumerate(code.splitlines(), start=1):
                for pattern in FORBIDDEN:
                    if re.search(pattern, line):
                        offenders.append(f"{path.name}:{lineno}: {line.strip()}")
        self.assertFalse(
            offenders,
            "модуль інтерфейсу інсталятора звертається до файлової системи "
            "(ADR 0017 забороняє):\n" + "\n".join(offenders),
        )


if __name__ == "__main__":
    unittest.main()
