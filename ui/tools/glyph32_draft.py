#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Ізольоване дослідження великої української «З» на сітці 32×32.

Це продовження дослідження малої U+0437, але окрема велика графема U+0417.
Не змінює продукційний шрифт «Вишнева» і не є готовою затвердженою літерою.

Три авторські піксельні конструкції:
  A — «земля»: верхній гачок, косий перехід і нижній зворотний вихід;
  B — «стрічка»: дві асиметричні дуги з не горизонтальним перехопленням;
  C — «подвійний гак»: протилежні завитки з виразним центральним вузлом.

Історичний контекст U+A640/U+A641 використано як напрям дослідження,
але жоден готовий контур або растровий зразок не копіюється.

'#' — зафарбований піксель, '.' — прозорий/порожній піксель у матриці.
Запуск:
  python3 ui/tools/glyph32_draft.py --check
  python3 ui/tools/glyph32_draft.py --png /tmp/ukr-Z-32x32.png
"""

from __future__ import annotations

import argparse
import struct
import zlib
from collections import deque
from dataclasses import dataclass
from pathlib import Path
from typing import Iterable, Sequence

SIZE = 32
STROKE_RADIUS = 1
PANEL_SCALE = 10
PANEL_GAP = 8
LABEL_HEIGHT = 8


@dataclass(frozen=True)
class Candidate:
    key: str
    name: str
    idea: str
    rows: tuple[str, ...]


class GlyphError(ValueError):
    """Некоректна матриця або конструкція гліфа."""


class Canvas:
    """Мінімальний детермінований растеризатор для авторських кривих."""

    def __init__(self) -> None:
        self.pixels = [[False] * SIZE for _ in range(SIZE)]

    def brush(self, x: int, y: int, radius: int = STROKE_RADIUS) -> None:
        for py in range(y - radius, y + radius + 1):
            for px in range(x - radius, x + radius + 1):
                if 0 <= px < SIZE and 0 <= py < SIZE:
                    self.pixels[py][px] = True

    def line(self, start: tuple[int, int], end: tuple[int, int]) -> None:
        """Bresenham із квадратним пензлем, щоб діагональ не мала розривів."""
        x0, y0 = start
        x1, y1 = end
        dx = abs(x1 - x0)
        sx = 1 if x0 < x1 else -1
        dy = -abs(y1 - y0)
        sy = 1 if y0 < y1 else -1
        error = dx + dy

        while True:
            self.brush(x0, y0)
            if x0 == x1 and y0 == y1:
                break
            twice = 2 * error
            if twice >= dy:
                error += dy
                x0 += sx
            if twice <= dx:
                error += dx
                y0 += sy

    @staticmethod
    def cubic(
        p0: tuple[int, int],
        p1: tuple[int, int],
        p2: tuple[int, int],
        p3: tuple[int, int],
        steps: int = 60,
    ) -> tuple[tuple[int, int], ...]:
        points: list[tuple[int, int]] = []
        for index in range(steps + 1):
            t = index / steps
            u = 1.0 - t
            x = u**3 * p0[0] + 3 * u**2 * t * p1[0] + 3 * u * t**2 * p2[0] + t**3 * p3[0]
            y = u**3 * p0[1] + 3 * u**2 * t * p1[1] + 3 * u * t**2 * p2[1] + t**3 * p3[1]
            point = (round(x), round(y))
            if not points or point != points[-1]:
                points.append(point)
        return tuple(points)

    def curve(
        self,
        segments: Sequence[
            tuple[
                tuple[int, int],
                tuple[int, int],
                tuple[int, int],
                tuple[int, int],
            ]
        ],
    ) -> None:
        previous_end: tuple[int, int] | None = None
        for segment in segments:
            points = self.cubic(*segment)
            if previous_end is not None and points[0] != previous_end:
                raise GlyphError("сусідні криві не мають спільної точки")
            for start, end in zip(points, points[1:]):
                self.line(start, end)
            previous_end = points[-1]

    def rows(self) -> tuple[str, ...]:
        return tuple(
            "".join("#" if pixel else "." for pixel in row)
            for row in self.pixels
        )


def draw(
    segments: Sequence[
        tuple[
            tuple[int, int],
            tuple[int, int],
            tuple[int, int],
            tuple[int, int],
        ]
    ],
) -> tuple[str, ...]:
    canvas = Canvas()
    canvas.curve(segments)
    return canvas.rows()


def build_candidates() -> tuple[Candidate, ...]:
    """Будує три різні накреслення U+0417 з координатних кривих."""
    zemlia = draw(
        (
            ((7, 8), (9, 5), (14, 5), (22, 5)),
            ((22, 5), (26, 5), (27, 8), (24, 10)),
            ((24, 10), (20, 14), (14, 19), (10, 23)),
            ((10, 23), (7, 26), (12, 28), (18, 28)),
            ((18, 28), (23, 28), (26, 26), (27, 23)),
        )
    )
    ribbon = draw(
        (
            ((8, 7), (11, 3), (20, 3), (24, 7)),
            ((24, 7), (28, 11), (24, 14), (18, 16)),
            ((18, 16), (12, 18), (7, 21), (9, 25)),
            ((9, 25), (12, 29), (22, 29), (26, 24)),
        )
    )
    double_hook = draw(
        (
            ((7, 11), (8, 6), (14, 3), (21, 5)),
            ((21, 5), (27, 7), (27, 12), (21, 14)),
            ((21, 14), (16, 16), (11, 17), (8, 21)),
            ((8, 21), (5, 25), (10, 29), (17, 28)),
            ((17, 28), (23, 28), (26, 24), (24, 20)),
            ((24, 20), (23, 18), (21, 18), (19, 19)),
        )
    )
    return (
        Candidate(
            "u0417-01-zemlia-flow",
            "Земля",
            "Історичний напрям: верхній гачок, косий перехід і нижній зворотний вихід.",
            zemlia,
        ),
        Candidate(
            "u0417-02-open-ribbon",
            "Стрічка",
            "Дві нерівні дуги з діагональним перехопленням; без трьох горизонтальних полиць.",
            ribbon,
        ),
        Candidate(
            "u0417-03-double-hook",
            "Подвійний гак",
            "Протилежні завитки сходяться в центральному вузлі й утворюють власний силует.",
            double_hook,
        ),
    )


def ink_count(rows: Sequence[str]) -> int:
    return sum(row.count("#") for row in rows)


def component_count(rows: Sequence[str]) -> int:
    """Рахує 4-зв'язні компоненти чорнильного штриха."""
    ink = {
        (x, y)
        for y, row in enumerate(rows)
        for x, cell in enumerate(row)
        if cell == "#"
    }
    visited: set[tuple[int, int]] = set()
    components = 0

    for origin in ink:
        if origin in visited:
            continue
        components += 1
        queue = deque([origin])
        visited.add(origin)
        while queue:
            x, y = queue.popleft()
            for neighbour in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
                if neighbour in ink and neighbour not in visited:
                    visited.add(neighbour)
                    queue.append(neighbour)
    return components


def bounds(rows: Sequence[str]) -> tuple[int, int, int, int]:
    points = [
        (x, y)
        for y, row in enumerate(rows)
        for x, cell in enumerate(row)
        if cell == "#"
    ]
    if not points:
        raise GlyphError("порожній гліф не має меж")
    return (
        min(x for x, _ in points),
        min(y for _, y in points),
        max(x for x, _ in points),
        max(y for _, y in points),
    )


def validate(rows: Iterable[str]) -> tuple[str, ...]:
    matrix = tuple(rows)
    if len(matrix) != SIZE:
        raise GlyphError(f"потрібно рівно {SIZE} рядків, отримано {len(matrix)}")
    for index, row in enumerate(matrix, 1):
        if len(row) != SIZE:
            raise GlyphError(
                f"рядок {index}: потрібно {SIZE} пікселів, отримано {len(row)}"
            )
        invalid = set(row) - {"#", "."}
        if invalid:
            raise GlyphError(f"рядок {index}: сторонні символи {sorted(invalid)!r}")
    if ink_count(matrix) == 0:
        raise GlyphError("гліф не може бути порожнім")
    if component_count(matrix) != 1:
        raise GlyphError("основний штрих має бути однією 4-зв'язною формою")
    x0, y0, x1, y1 = bounds(matrix)
    if min(x0, y0) < 2 or max(x1, y1) > SIZE - 3:
        raise GlyphError("гліф має залишати щонайменше два прозорі пікселі до краю")
    return matrix


def check() -> None:
    candidates = build_candidates()
    if len(candidates) != 3:
        raise GlyphError("потрібно рівно три варіанти для першого огляду")
    keys = [candidate.key for candidate in candidates]
    shapes = [candidate.rows for candidate in candidates]
    if len(keys) != len(set(keys)):
        raise GlyphError("ключі кандидатів мають бути унікальними")
    if any(not key.startswith("u0417-") for key in keys):
        raise GlyphError("усі варіанти мають позначати українську велику U+0417")
    if len(shapes) != len(set(shapes)):
        raise GlyphError("кожен варіант повинен мати власну матрицю")
    for candidate in candidates:
        validate(candidate.rows)
    # Негативні випадки перевіряють реальний валідатор.
    invalid_matrices = (
        ("." * SIZE,) * (SIZE - 1),
        ("." * (SIZE - 1) + "x",) * SIZE,
        ("." * SIZE,) * SIZE,
        tuple("#" + "." * (SIZE - 1) if y == 1 else "." * (SIZE - 1) + "#" if y == 20 else "." * SIZE for y in range(SIZE)),
    )
    for bad in invalid_matrices:
        try:
            validate(bad)
        except GlyphError:
            continue
        raise GlyphError("валідатор прийняв некоректну матрицю")


def _png_chunk(kind: bytes, payload: bytes) -> bytes:
    body = kind + payload
    return (
        struct.pack(">I", len(payload))
        + body
        + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)
    )


_LABELS = {
    "A": ("010", "101", "111", "101", "101"),
    "B": ("110", "101", "110", "101", "110"),
    "C": ("011", "100", "100", "100", "011"),
}


def render_png(path: Path) -> None:
    """Створює контактний аркуш із піксельною сіткою без зовнішніх бібліотек."""
    candidates = build_candidates()
    scale = PANEL_SCALE
    gap = PANEL_GAP
    panel = SIZE * scale
    width = len(candidates) * panel + (len(candidates) + 1) * gap
    height = LABEL_HEIGHT + panel + 2 * gap
    background = (236, 236, 236)
    pixels = [[background for _ in range(width)] for _ in range(height)]

    for index, candidate in enumerate(candidates):
        ox = gap + index * (panel + gap)
        oy = gap + LABEL_HEIGHT
        label = "ABC"[index]
        for ly, label_row in enumerate(_LABELS[label]):
            for lx, bit in enumerate(label_row):
                if bit == "1":
                    for dy in range(1):
                        for dx in range(1):
                            pixels[gap + 1 + ly][ox + lx * 2 + dx] = (20, 20, 20)

        for y, row in enumerate(candidate.rows):
            for x, cell in enumerate(row):
                color = (18, 18, 18) if cell == "#" else (252, 252, 252)
                for dy in range(scale):
                    py = oy + y * scale + dy
                    for dx in range(scale):
                        px = ox + x * scale + dx
                        pixels[py][px] = color

        # Ледь помітна сітка допомагає бачити точну геометрію 32×32.
        for grid_y in range(SIZE + 1):
            py = oy + grid_y * scale
            if py >= height:
                continue
            for x in range(panel):
                px = ox + x
                if pixels[py][px] == (252, 252, 252):
                    pixels[py][px] = (210, 210, 210)
        for grid_x in range(SIZE + 1):
            px = ox + grid_x * scale
            if px >= width:
                continue
            for y in range(panel):
                py = oy + y
                if pixels[py][px] == (252, 252, 252):
                    pixels[py][px] = (210, 210, 210)

    raw = b"".join(
        b"\x00" + bytes(channel for pixel in row for channel in pixel)
        for row in pixels
    )
    png = (
        b"\x89PNG\r\n\x1a\n"
        + _png_chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
        + _png_chunk(b"IDAT", zlib.compress(raw, 9))
        + _png_chunk(b"IEND", b"")
    )
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Ескізи української великої «З» 32×32")
    parser.add_argument("--check", action="store_true", help="перевірити всі три матриці")
    parser.add_argument("--png", type=Path, help="зберегти контактний аркуш PNG")
    args = parser.parse_args(argv)

    try:
        check()
        for candidate in build_candidates():
            print(
                f"OK {candidate.key}: 32×32; "
                f"чорних пікселів={ink_count(candidate.rows)}; "
                f"компонент={component_count(candidate.rows)}"
            )
            print(f"  {candidate.name}: {candidate.idea}")
        if args.png:
            render_png(args.png)
            print(f"PNG: {args.png}")
        if not args.check and not args.png:
            parser.print_help()
    except (GlyphError, OSError) as error:
        print(f"ПОМИЛКА: {error}")
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
