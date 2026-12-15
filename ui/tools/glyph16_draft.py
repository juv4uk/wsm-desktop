#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Ізольований ескізний генератор спорідненої пари «З/з» на сітці 16×16.

Це НЕ заміна шрифту «Вишнева» 5×7 і не запозичення контурів «Рутенії».
Матриці — авторські експериментальні пропозиції для подальшого огляду.
'#' — заповнений піксель, '.' — порожній.

Запуск:
  python3 ui/tools/glyph16_draft.py --check
  python3 ui/tools/glyph16_draft.py --png /tmp/znak-ze-pair-16x16.png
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
            "..........##....",
            "...........##...",
            "............##..",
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


UPPER_CANDIDATES = (
    Candidate(
        "u0417-01-ribbon",
        "Стрічкова пара: широка верхня й нижня дуги з правим з'єднанням.",
        (
            "................",
            "..########......",
            ".##......##.....",
            "..........##....",
            "..........##....",
            ".........##.....",
            "......####......",
            ".........##.....",
            "..........##....",
            "..........##....",
            ".##......##.....",
            "..########......",
            "................",
            "................",
            "................",
            "................",
        ),
    ),
    Candidate(
        "u0417-02-asymmetric-bowls",
        "Асиметрична пара: коротша верхня дуга, ширший нижній вихід.",
        (
            "................",
            "...########.....",
            ".##.......##....",
            "...........##...",
            "..........##....",
            "........###.....",
            "......###.......",
            "........##......",
            "..........##....",
            "...........##...",
            ".##.........##..",
            "..###########...",
            "................",
            "................",
            "................",
            "................",
        ),
    ),
    Candidate(
        "u0417-03-spiral",
        "Спіральна пара: поворот у центрі формує неперервний рух контуру.",
        (
            "................",
            ".....######.....",
            "...##......##...",
            "..##........##..",
            "............##..",
            ".........####...",
            "........##......",
            "......###.......",
            "........##......",
            ".........##.....",
            "..........##...."
            "....########....",
            "................",
            "................",
            "................",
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
    ink = {(x, y) for y, row in enumerate(matrix) for x, cell in enumerate(row) if cell == "#"}
    if not ink:
        raise GlyphError("гліф не може бути порожнім")
    pending = [next(iter(ink))]
    reached = {pending[0]}
    while pending:
        x, y = pending.pop()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                neighbor = (x + dx, y + dy)
                if (dx or dy) and neighbor in ink and neighbor not in reached:
                    reached.add(neighbor)
                    pending.append(neighbor)
    if reached != ink:
        raise GlyphError("контур гліфа розірваний на окремі фрагменти")
    return matrix


def _check_group(candidates: tuple[Candidate, ...], prefix: str, label: str) -> None:
    keys = [candidate.key for candidate in candidates]
    if len(keys) != len(set(keys)):
        raise GlyphError(f"ключі групи {label} мають бути унікальними")
    if len(candidates) != 3:
        raise GlyphError(f"для {label} потрібні рівно три родинні варіанти")
    if any(not candidate.key.startswith(prefix) for candidate in candidates):
        raise GlyphError(f"група {label} містить чужий код Unicode")
    shapes = [validate(candidate.rows) for candidate in candidates]
    if len(set(shapes)) != len(shapes):
        raise GlyphError(f"матриці групи {label} мають бути різними")


def check() -> None:
    _check_group(UPPER_CANDIDATES, "u0417-", "великої З U+0417")
    _check_group(CANDIDATES, "u0437-", "малої з U+0437")
    upper_families = {candidate.key.split("-", 2)[2] for candidate in UPPER_CANDIDATES}
    lower_families = {candidate.key.split("-", 2)[2] for candidate in CANDIDATES}
    if upper_families != lower_families:
        raise GlyphError("кожна велика З повинна мати споріднений ескіз малої з")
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
    """Записує таблицю пар З/з: кожен стовпець — одна графічна родина."""
    check()
    width = len(CANDIDATES) * SIZE * scale + (len(CANDIDATES) + 1) * gap
    height = 2 * SIZE * scale + 3 * gap
    pixels = [[238] * width for _ in range(height)]

    for column, (upper, lower) in enumerate(zip(UPPER_CANDIDATES, CANDIDATES)):
        ox = gap + column * (SIZE * scale + gap)
        for line, candidate in enumerate((upper, lower)):
            oy = gap + line * (SIZE * scale + gap)
            for y, row in enumerate(candidate.rows):
                for x, cell in enumerate(row):
                    value = 24 if cell == "#" else 252
                    for dy in range(scale):
                        py = oy + y * scale + dy
                        for dx in range(scale):
                            px = ox + x * scale + dx
                            pixels[py][px] = value
            # Сітка показує геометрію 16×16 і не перекриває чорні пікселі.
            for index in range(1, SIZE):
                pos = index * scale
                py = oy + pos
                for x in range(SIZE * scale):
                    if candidate.rows[index][x // scale] == ".":
                        pixels[py][ox + x] = 180
                for y in range(SIZE * scale):
                    if candidate.rows[y // scale][index] == ".":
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
    parser = argparse.ArgumentParser(description="Ескізи спорідненої пари «З/з» 16×16")
    parser.add_argument("--check", action="store_true", help="перевірити всі матриці й негативні випадки")
    parser.add_argument("--png", type=Path, help="створити PNG-таблицю трьох пар «З/з»")
    args = parser.parse_args()
    check()
    for candidate in UPPER_CANDIDATES + CANDIDATES:
        print(f"OK {candidate.key}: 16×16 — {candidate.idea}")
    if args.png:
        render_png(args.png)
        print(f"PNG: {args.png}")
    if not args.check and not args.png:
        parser.print_help()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
