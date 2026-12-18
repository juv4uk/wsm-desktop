# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Статичний контракт preview-frontend-а Free Vision.

Renderer сам володіє екраном, тому його неможливо перевірити через FakeScreen.
Ці перевірки фіксують те, що не повинно змінитися:
Unicode-юніти FV, межа лише для читання та типізоване підтвердження.
Інтерактивний smoke у tty — окремий доказ, який цей файл не заявляє.
"""

from __future__ import annotations

import re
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
SRC = ROOT / "tools" / "pascal" / "wsm_tui_fv.pas"
MAKE = ROOT / "tools" / "pascal" / "Makefile"
WORKFLOW = ROOT / ".github" / "workflows" / "fpc-build.yml"


class FreeVisionFrontendTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = read_source_text(SRC)
        self.make = read_source_text(MAKE)

    def test_unicode_free_vision_units_are_selected_on_unix(self) -> None:
        self.assertIn("{$ifdef unix}{$define fv_unicode}{$endif}", self.text)
        for unit in ("UDrivers", "UViews", "UMenus", "UApp", "UDialogs", "cwstring"):
            self.assertIn(unit, self.text)
        self.assertNotIn("{$else}", self.text)
        for legacy in ("  Drivers, Views,", "uses crt", "'crt'"):
            self.assertNotIn(legacy, self.text)
        self.assertIn("wsm-tui: wsm_tui_fv.pas", self.make)
        # Нативний renderer навмисно не входить до `all`: Guix 3.2.2 не має
        # U*-юнітів, і збірка релізу не має залежати від їхньої наявності.
        self.assertNotIn("all: $(TARGETS) wsm-tui", self.make)

    def test_frontend_never_writes_to_the_disk(self) -> None:
        # Видаляємо блокові коментарі Pascal повністю, потім рядкові: у шапці
        # пояснено, чому sgdisk/mkfs/mount відсутні, але у виконуваному коді
        # їх не має бути.
        code = re.sub(r"\{[^{}]*\}", "", self.text, flags=re.DOTALL)
        code = "\n".join(line.split("//")[0] for line in code.splitlines())
        for forbidden in ("sgdisk", "mkfs", "mount", "guix system init", "applydisk"):
            self.assertNotIn(forbidden, code.lower())
        self.assertIn("PartitionBinary = 'wsm-partition'", code)
        self.assertIn("ApplyDisabled", code)
        self.assertIn("Proc.Parameters.Add('--ack')", code)

    def test_whole_disk_filter_and_confirmation_survive(self) -> None:
        for prefix in ("loop", "ram", "zram", "sr", "dm-", "md"):
            self.assertIn("'" + prefix + "'", self.text)
        self.assertIn("Typed = Candidates[Selected].Path", self.text)
        self.assertIn("Шлях не збігається", self.text)

    def test_key_mapping_keeps_both_layouts_without_polluting_confirm(self) -> None:
        # UI приймає q/й, j/о, k/л, але у стані stConfirm символи йдуть
        # дослівно у шлях диска, тому українська клавіша не вибирає диск.
        self.assertIn("(Stage = stConfirm) and (Command = '')", self.text)
        self.assertIn("(Key = 'q') or (Key = 'й')", self.text)
        self.assertIn("(Key = 'j') or (Key = 'о')", self.text)
        self.assertIn("(Key = 'k') or (Key = 'л')", self.text)
        self.assertIn("Stage <> stConfirm", self.text)
        # Вихід має повертати tty: pty-смоук перевіряє exit code 0.
        self.assertIn("Application^.Done", self.text)
        self.assertIn("Halt(0)", self.text)

    def test_ci_compiles_it_with_our_compiler(self) -> None:
        # Раннери мають наш FPC 3.3.1 з Unicode Free Vision: пропуску більше нема.
        workflow = read_source_text(WORKFLOW)
        self.assertNotIn('[ "$source" = "tools/pascal/wsm_tui_fv.pas" ]', workflow)
        self.assertIn("uses: ./.github/actions/fpc", workflow)
        self.assertIn("program wsm_tui_fv;", self.text)

    def test_pipe_read_does_not_seek(self) -> None:
        # FPC 3.3.1 кидає EPipeSeek на Output.Size, коли stderr злито.
        self.assertNotIn("Proc.Output.Size", self.text)
        self.assertIn("Proc.Output.Read(Ch, 1)", self.text)


if __name__ == "__main__":
    unittest.main()
