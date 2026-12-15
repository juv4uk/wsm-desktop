#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Ізольований ескізний генератор гліфа «з» на сітці 16×16.

Це НЕ заміна шрифту «Вишнева» 5×7 і не запозичення контурів «Рутенії».
Матриці — авторські експериментальні пропозиції для подальшого огляду.
'#' — заповнений піксель, '.' — порожній.

Запуск:
  python3 ui/tools/glyph16_draft.py --check
  python3 ui/tools/glyph16_draft.py --png /tmp/znak-z-16x16.png
"""

from __future__ import annotations

import argparse
import struct
import zlib
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable

SIZE = 16


@dataclass(frozen=True)
class Candidate:
    key: str
    idea: str
    rows: tuple[str, ...]


CANDIDATES = (
    Candidate(
        "u0437-01-ribbon",
        "Відкрита стрічка: дві нерівні дуги з довгим нижнім виходом.",
        (
            "................",
            "................",
            "....######......",
            "..##......##....",
            ".##........##...",
            "............##..",
            "...........##...",
            ".......#####....",
            "......##........",
            "......##........",
            "......##........",
            "......##........",
            "......########..",
            "................",
            "................",
            "................",
        ),
    ),
    Candidate(
        "u0437-02-asymmetric-bowls",
        "Асиметричні чаші: верхня компактніша, нижня ширша; без латинського псевдоніма.",
        (
            "................",
            "....########....",
            "..##........##..",
            ".............##.",
            "............##..",
            "..........###...",
            ".........##.....",
            "........###.....",
            "............##..",
            ".............##.",
            ".............##.",
            "..##.........##.",
            "...##.......##..",
            ".....#######....",
            "................",
            "................",
        ),
    ),
    Candidate(
        "u0437-03-spiral",
        "Спіральний рух: розірваний контур із центральним поворотом.",
        (
            "................",
            "......####......",
            "....##....##....",
            "...##......##...",
            "..........##....",
            "........###.....",
            "......###.......",
            "....##..........",
            "....##..........",
            "......###.......",
            ".........##.....",
            "..........##....",
            "...##......##...",
            "....##....##....",
            "......####......",
            "................",
        ),
    ),
)


class GlyphError(ValueError):
    pass


def validate(rows: Iterable[str]) -> tuple[str, ...]:
    matrix = tuple(rows)
    if len(matrix) != SIZE:
        raise GlyphError(f"потрібно рівно {SIZE} рядків, отримано {len(matrix)}")
    for index, row in enumerate(matrix, 1):
        if len(row) != SIZE:
            raise GlyphError(f"рядок {index}: потрібно {SIZE} пікселів, отримано {len(row)}")
        invalid = set(row) - {"#", "."}
        if invalid:
            raise GlyphError(f"рядок {index}: сторонні символи {sorted(invalid)!r}")
    if not any("#" in row for row in matrix):
        raise GlyphError("гліф не може бути порожнім")
    return matrix


def check() -> None:
    keys = [candidate.key for candidate in CANDIDATES]
    if len(keys) != len(set(keys)):
        raise GlyphError("ключі кандидатів мають бути унікальними")
    if len(CANDIDATES) != 3:
        raise GlyphError("для першого огляду мають бути рівно три кандидати")
    if any(not candidate.key.startswith("u0437-") for candidate in CANDIDATES):
        raise GlyphError("усі кандидати мають бути малою українською U+0437")
    shapes = [candidate.rows for candidate in CANDIDATES]
    if len(set(shapes)) != len(shapes):
        raise GlyphError("кожен кандидат повинен мати окрему піксельну матрицю")
    for candidate in CANDIDATES:
        validate(candidate.rows)
    # Негативні випадки: тестуємо справжній валідатор, не текстові згадки.
    for bad in (("." * SIZE,) * 15, ("." * 14 + "#",) * 16, ("." * 15 + "x",) * 16):
        try:
            validate(bad)
        except GlyphError:
            continue
        raise GlyphError("валідатор прийняв некоректну матрицю")


def png_chunk(kind: bytes, payload: bytes) -> bytes:
    body = kind + payload
    return struct.pack(">I", len(payload)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)


def render_png(path: Path, scale: int = 12, gap: int = 3) -> None:
    """Записує чорно-білу контактну таблицю без Pillow чи інших залежностей."""
    check()
    width = len(CANDIDATES) * SIZE * scale + (len(CANDIDATES) + 1) * gap
    height = SIZE * scale + 2 * gap
    pixels = [[238] * width for _ in range(height)]
    for index, candidate in enumerate(CANDIDATES):
        ox = gap + index * (SIZE * scale + gap)
        oy = gap
        for y, row in enumerate(candidate.rows):
            for x, cell in enumerate(row):
                value = 24 if cell == "#" else 252
                for dy in range(scale):
                    py = oy + y * scale + dy
                    for dx in range(scale):
                        px = ox + x * scale + dx
                        pixels[py][px] = value
        # Сітка показує геометрію 16×16, не перетинаючи чорні пікселі.
        for i in range(1, SIZE):
            pos = i * scale
            py = oy + pos
            for x in range(SIZE * scale):
                if candidate.rows[py // scale][x // scale] == ".":
                    pixels[py][ox + x] = 180
            for y in range(SIZE * scale):
                if candidate.rows[y // scale][i] == ".":
                    pixels[oy + y][ox + pos] = 180
    raw = b"".join(b"\x00" + bytes(row) for row in pixels)
    png = (
        b"\x89PNG\r\n\x1a\n"
        + png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0))
        + png_chunk(b"IDAT", zlib.compress(raw, 9))
        + png_chunk(b"IEND", b"")
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def main() -> int:
    parser = argparse.ArgumentParser(description="Ескізи гліфа «з» 16×16")
    parser.add_argument("--check", action="store_true", help="перевірити всі матриці й негативні випадки")
    parser.add_argument("--png", type=Path, help="створити PNG-контактний аркуш трьох варіантів")
    args = parser.parse_args()
    check()
    for candidate in CANDIDATES:
        print(f"OK {candidate.key}: 16×16 — {candidate.idea}")
    if args.png:
        render_png(args.png)
        print(f"PNG: {args.png}")
    if not args.check and not args.png:
        parser.print_help()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
