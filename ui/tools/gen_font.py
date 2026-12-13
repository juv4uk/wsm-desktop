#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Volnist
"""Перетворює ui/fonts/vyshneva.txt на ui/src/vy_fontdata.pas.

    python ui/tools/gen_font.py            # записати vy_fontdata.pas
    python ui/tools/gen_font.py --check    # лише перевірити, що файл актуальний

Джерело правди це текстовий файл шрифту, Pascal-модуль із нього породжений і
комітиться (збірка Guix не потребує Python). Перевірка падає на будь-якій
помилці формату: нерівні рядки, зайві символи, дубль коду, відсутній псевдонім,
виход за 9 рядків комірки або ширину 8.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "ui" / "fonts" / "vyshneva.txt"
OUT = ROOT / "ui" / "src" / "vy_fontdata.pas"
CELL = 9
MAX_W = 8

ALIAS = re.compile(r"^U\+([0-9A-F]{4,6})\s+(\S+)\s*=\s*U\+([0-9A-F]{4,6})$")
HEAD = re.compile(r"^U\+([0-9A-F]{4,6})\s+(\S+)(?:\s+y=(\d+))?$")


class FontError(Exception):
    pass


def parse(text: str) -> dict[int, tuple[int, list[int]]]:
    """Код -> (ширина, 9 байтів-рядків; старший біт це лівий піксель)."""
    glyphs: dict[int, tuple[int, list[int]]] = {}
    aliases: dict[int, int] = {}
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        raw = lines[i].rstrip()
        i += 1
        if not raw or raw.startswith("#"):
            continue
        m = ALIAS.match(raw)
        if m:
            code = int(m.group(1), 16)
            if code in glyphs or code in aliases:
                raise FontError(f"U+{code:04X} задано двічі")
            aliases[code] = int(m.group(3), 16)
            continue
        m = HEAD.match(raw)
        if not m:
            raise FontError(f"рядок {i}: не заголовок літери: {raw!r}")
        code = int(m.group(1), 16)
        y = int(m.group(3) or 0)
        if code in glyphs or code in aliases:
            raise FontError(f"U+{code:04X} задано двічі")
        rows: list[str] = []
        while i < len(lines) and lines[i].strip() and set(lines[i].strip()) <= {"#", "."}:
            rows.append(lines[i].strip())
            i += 1
        if not rows:
            raise FontError(f"U+{code:04X}: немає рядків")
        width = len(rows[0])
        if any(len(r) != width for r in rows):
            raise FontError(f"U+{code:04X}: рядки різної довжини")
        if not 1 <= width <= MAX_W:
            raise FontError(f"U+{code:04X}: ширина {width} поза 1..{MAX_W}")
        if y + len(rows) > CELL:
            raise FontError(f"U+{code:04X}: виходить за {CELL} рядків комірки")
        data = [0] * CELL
        for k, r in enumerate(rows):
            data[y + k] = sum(1 << (7 - c) for c, ch in enumerate(r) if ch == "#")
        glyphs[code] = (width, data)
    for code, target in aliases.items():
        if target not in glyphs:
            raise FontError(f"U+{code:04X}: псевдонім на відсутню U+{target:04X}")
        glyphs[code] = glyphs[target]
    if 0xFFFD not in glyphs:
        raise FontError("потрібна літера-заміна U+FFFD")
    return glyphs


def render(glyphs: dict[int, tuple[int, list[int]]]) -> str:
    codes = sorted(glyphs)
    n = len(codes)
    out = [
        "{ SPDX-License-Identifier: LicenseRef-Volnist }",
        "{ ЗГЕНЕРОВАНО з ui/fonts/vyshneva.txt командою ui/tools/gen_font.py. Не правити вручну. }",
        "unit vy_fontdata;",
        "",
        "{$mode objfpc}{$H+}",
        "",
        "interface",
        "",
        "const",
        f"  FontCellH = {CELL};   " + "{ рядків у комірці; великі літери займають 0..6 }",
        "  FontBaseRow = 6;   { рядок базової лінії }",
        f"  GlyphCount = {n};",
        "",
        f"  GlyphCode: array[0..{n - 1}] of LongInt = (",
    ]
    out.append("    " + ",\n    ".join(", ".join(f"${c:04X}" for c in codes[k:k + 8]) for k in range(0, n, 8)))
    out.append("  );")
    out.append("")
    out.append(f"  GlyphWidth: array[0..{n - 1}] of Byte = (")
    out.append("    " + ",\n    ".join(", ".join(str(glyphs[c][0]) for c in codes[k:k + 16]) for k in range(0, n, 16)))
    out.append("  );")
    out.append("")
    out.append("  { 9 байтів на літеру, старший біт це лівий піксель }")
    out.append(f"  GlyphBits: array[0..{n * CELL - 1}] of Byte = (")
    rows = []
    for c in codes:
        rows.append(", ".join(f"${b:02X}" for b in glyphs[c][1]))
    out.append("    " + ",\n    ".join(rows))
    out.append("  );")
    out.append("")
    out.append("implementation")
    out.append("")
    out.append("end.")
    return "\n".join(out) + "\n"


def main(argv: list[str]) -> int:
    try:
        text = render(parse(SRC.read_text(encoding="utf-8")))
    except FontError as exc:
        print(f"ПОМИЛКА ШРИФТА: {exc}", file=sys.stderr)
        return 1
    if "--check" in argv:
        if not OUT.exists() or OUT.read_text(encoding="utf-8") != text:
            print("vy_fontdata.pas застарів: python ui/tools/gen_font.py", file=sys.stderr)
            return 1
        print("vy_fontdata.pas актуальний")
        return 0
    OUT.write_text(text, encoding="utf-8", newline="\n")
    print(f"записано {OUT.relative_to(ROOT)}: {len(parse(SRC.read_text(encoding='utf-8')))} літер")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
