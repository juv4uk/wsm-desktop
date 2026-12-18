# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Статичний контракт preview-frontend-а Free Vision.

Renderer сам волод╕╓ екраном, тому його неможливо перев╕рити через FakeScreen.
Ц╕ перев╕рки ф╕ксують те, що не повинно зм╕нитися:
Unicode-юн╕ти FV, межа лише для читання та тип╕зоване п╕дтвердження.
╤нтерактивний smoke у tty - окремий доказ, який цей файл не заявля╓.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "tools" / "pascal" / "wsm_tui_fv.pas"
MAKE = ROOT / "tools" / "pascal" / "Makefile"
WORKFLOW = ROOT / ".github" / "workflows" / "fpc-build.yml"


class FreeVisionFrontendTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = SRC.read_text(encoding="utf-8")
        self.make = MAKE.read_text(encoding="utf-8")

    def test_unicode_free_vision_units_are_selected_on_unix(self) -> None:
        self.assertIn("{$ifdef unix}{$define fv_unicode}{$endif}", self.text)
        for unit in ("UDrivers", "UViews", "UMenus", "UApp", "UDialogs", "cwstring"):
            self.assertIn(unit, self.text)
        self.assertNotIn("{$else}", self.text)
        for legacy in ("  Drivers, Views,", "uses crt", "'crt'"):
            self.assertNotIn(legacy, self.text)
        self.assertIn("wsm-tui: wsm_tui_fv.pas", self.make)
        # Нативний renderer навмисно не входить до `all`: Guix 3.2.2 не ма╓
        # U*-юн╕т╕в, ╕ зб╕рка рел╕зу не ма╓ залежати в╕д ╖хньо╖ наявност╕.
        self.assertNotIn("all: $(TARGETS) wsm-tui", self.make)

    def test_frontend_never_writes_to_the_disk(self) -> None:
        # Видаля╓мо блоков╕ коментар╕ Pascal повн╕стю, пот╕м рядков╕: у шапц╕
        # пояснено, чому sgdisk/mkfs/mount в╕дсутн╕, але у виконуваному код╕
        # ╖х не ма╓ бути.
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
        self.assertIn("Шлях не зб╕га╓ться", self.text)

    def test_key_mapping_keeps_both_layouts_without_polluting_confirm(self) -> None:
        # UI прийма╓ q/й, j/о, k/л, але у стан╕ stConfirm символи йдуть
        # досл╕вно у шлях диска, тому укра╖нська клав╕ша не вибира╓ диск.
        self.assertIn("(Stage = stConfirm) and (Command = '')", self.text)
        self.assertIn("(Key = 'q') or (Key = 'й')", self.text)
        self.assertIn("(Key = 'j') or (Key = 'о')", self.text)
        self.assertIn("(Key = 'k') or (Key = 'л')", self.text)
        self.assertIn("Stage <> stConfirm", self.text)
        # Вих╕д ма╓ повертати tty: pty-смоук перев╕ря╓ exit code 0.
        self.assertIn("Application^.Done", self.text)
        self.assertIn("Halt(0)", self.text)

    def test_ci_compiles_it_with_our_compiler(self) -> None:
        # Раннери мають наш FPC 3.3.1 з Unicode Free Vision: пропуску б╕льше нема.
        workflow = WORKFLOW.read_text(encoding="utf-8")
        self.assertNotIn('[ "$source" = "tools/pascal/wsm_tui_fv.pas" ]', workflow)
        self.assertIn("uses: ./.github/actions/fpc", workflow)
        self.assertIn("program wsm_tui_fv;", self.text)

    def test_pipe_read_does_not_seek(self) -> None:
        # FPC 3.3.1 кида╓ EPipeSeek на Output.Size, коли stderr злито.
        self.assertNotIn("Proc.Output.Size", self.text)
        self.assertIn("Proc.Output.Read(Ch, 1)", self.text)


if __name__ == "__main__":
    unittest.main()
