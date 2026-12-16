# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Кожен apt-get update спершу прибирає джерела Microsoft.

GitHub дає Ubuntu-раннеру образ із прописаним packages.microsoft.com.
Він не має до нас жодного відношення, але `apt-get update` обходить усі
джерела й падає з кодом 100, якщо хоч одне відповіло помилкою. CDN
Microsoft регулярно віддає 403 на адреси хмарних раннерів, і крок умирає
до того, як запуститься наш код — у лозі це виглядає як зламана збірка.

Тест ловить регресію: новий workflow із голим `apt-get update` не пройде.
"""

from __future__ import annotations

from pathlib import Path
import unittest


ROOT = Path(__file__).resolve().parents[1]
DROP_SCRIPT = "apt-drop-microsoft.sh"
SEARCH_DIRS = (ROOT / ".github",)


def yaml_and_shell_files() -> list[Path]:
    found: list[Path] = []
    for base in SEARCH_DIRS:
        for pattern in ("*.yml", "*.yaml", "*.sh"):
            found.extend(sorted(base.rglob(pattern)))
    return found


class AptSourcesPolicyTests(unittest.TestCase):
    """Жодного голого apt-get update."""

    def test_every_apt_update_drops_microsoft_first(self) -> None:
        offenders: list[str] = []
        for path in yaml_and_shell_files():
            lines = path.read_text(encoding="utf-8").splitlines()
            for index, line in enumerate(lines):
                if "apt-get update" not in line:
                    continue
                # Дивимось на кілька рядків вище: скрипт міг стояти не поруч.
                window = "\n".join(lines[max(0, index - 6) : index])
                if DROP_SCRIPT not in window:
                    offenders.append(f"{path.relative_to(ROOT)}:{index + 1}")
        self.assertEqual(offenders, [], "apt-get update без " + DROP_SCRIPT)

    def test_drop_script_exists_and_is_executable(self) -> None:
        script = ROOT / "scripts" / DROP_SCRIPT
        self.assertTrue(script.is_file(), "scripts/" + DROP_SCRIPT + " відсутній")
        self.assertTrue(script.stat().st_mode & 0o111, "скрипт не виконуваний")

    def test_drop_script_is_idempotent(self) -> None:
        text = (ROOT / "scripts" / DROP_SCRIPT).read_text(encoding="utf-8")
        self.assertIn("set -euo pipefail", text)
        self.assertIn("нічого робити", text)


if __name__ == "__main__":
    unittest.main()
