# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Малює іконки 32x32 столу «Вишні» (ADR 0024) і пише src/vy_icons_data.inc.

Власний малюнок: прості форми (прямокутники, лінії, коло), без копій чужих іконок.
'#' чорний піксель, '.' білий, ' ' прозорий. Запуск: python -X utf8 ui/tools/gen_icons.py
Два набори: плоский (IconArt) і з дизерингом (IconArtDither): світло згори-ліворуч, напівтони матрицею Байєра 8x8.
--check перевіряє, що vy_icons_data.inc відповідає цьому джерелу, не перезаписуючи його.
--png ШЛЯХ зберігає попередній перегляд усіх іконок обох наборів.
"""
import argparse
import math
import sys
from pathlib import Path

N = 32


class Canvas:
    def __init__(self):
        self.fill = [[False] * N for _ in range(N)]
        self.ink = [[False] * N for _ in range(N)]     # деталі всередині, чорні
        self.hole = [[False] * N for _ in range(N)]    # білі деталі всередині

    def rect(self, x0, y0, x1, y1):                     # заливка форми, включно
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.fill[y][x] = True

    def disk(self, cx, cy, r):
        for y in range(N):
            for x in range(N):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                    self.fill[y][x] = True

    def line(self, x0, y0, x1, y1, target=None):
        t = target if target is not None else self.ink
        steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for i in range(steps + 1):
            x = round(x0 + (x1 - x0) * i / steps)
            y = round(y0 + (y1 - y0) * i / steps)
            if 0 <= x < N and 0 <= y < N:
                t[y][x] = True

    def hline(self, x0, x1, y):
        self.line(x0, y, x1, y)

    def vline(self, x, y0, y1):
        self.line(x, y0, x, y1)

    def box(self, x0, y0, x1, y1, target=None):
        self.line(x0, y0, x1, y0, target); self.line(x0, y1, x1, y1, target)
        self.line(x0, y0, x0, y1, target); self.line(x1, y0, x1, y1, target)

    def ink_rect(self, x0, y0, x1, y1):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                self.ink[y][x] = True

    def render(self):
        rows = []
        for y in range(N):
            row = ''
            for x in range(N):
                if not self.fill[y][x]:
                    row += '#' if self.ink[y][x] else ' '   # деталі поза формою (паросток, зірки)
                    continue
                edge = False
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if not (0 <= nx < N and 0 <= ny < N) or not self.fill[ny][nx]:
                        edge = True
                if self.hole[y][x]:
                    row += '.'
                elif edge or self.ink[y][x]:
                    row += '#'
                else:
                    row += '.'
            rows.append(row)
        return rows


def commander():
    c = Canvas()
    c.rect(2, 4, 29, 27)                  # вікно
    c.ink_rect(3, 5, 28, 8)               # смуга заголовка
    for x in range(5, 27, 3):
        c.hole[6][x] = True               # крапки на смузі
    c.vline(15, 9, 26)                    # поділ між панелями
    c.vline(16, 9, 26)
    for i, y in enumerate(range(11, 25, 3)):
        c.hline(5, 12 - (i % 2) * 3, y)   # рядки лівої панелі
        c.hline(19, 27 - (i % 3) * 2, y)  # рядки правої
    c.ink_rect(4, 11, 6, 13)              # курсор-рядок лівої панелі
    return c


def settings():
    c = Canvas()
    cx = cy = 15.5
    for y in range(N):
        for x in range(N):
            dx, dy = x - cx, y - cy
            r = math.hypot(dx, dy)
            th = math.atan2(dy, dx)
            R = 10.5 + (3.0 if math.sin(8 * th) > 0 else 0.0)
            if r <= R:
                c.fill[y][x] = True
            if r <= 4.2:
                c.fill[y][x] = False        # отвір
    return c


def taskmgr():
    c = Canvas()
    c.rect(2, 3, 29, 28)
    c.ink_rect(3, 4, 28, 7)
    c.hline(5, 26, 25)                     # основа графіка
    heights = [6, 11, 8, 14, 10, 16]
    for i, h in enumerate(heights):
        x = 5 + i * 4
        c.ink_rect(x, 24 - h, x + 2, 24)
    for x in range(5, 27, 2):
        c.hole[5][x] = True
    return c


def seed():
    c = Canvas()
    cx, cy = 15.5, 20.0
    a = math.radians(-20)
    for y in range(N):
        for x in range(N):
            dx, dy = x - cx, y - cy
            u = dx * math.cos(a) + dy * math.sin(a)      # вздовж зерна
            v = -dx * math.sin(a) + dy * math.cos(a)
            if (u / 11.0) ** 2 + (v / 6.2) ** 2 <= 1.0:
                c.fill[y][x] = True
    c.line(8, 22, 23, 17)                  # борозенка зерна
    c.line(15, 17, 15, 7)                  # паросток
    c.line(15, 7, 11, 5); c.line(15, 7, 19, 5)
    c.line(11, 5, 11, 7); c.line(19, 5, 19, 7)
    for (x, y) in ((4, 5), (27, 8), (27, 28), (4, 27)):
        c.line(x - 1, y, x + 1, y); c.line(x, y - 1, x, y + 1)   # зірочки
    return c


def cherry():
    """Вишня: дві ягоди, спільне стебло, листок (айдентика WSM)."""
    c = Canvas()
    # ягоди — більші за перший варіант, щоб контур давав достатньо «чорнила»
    for (cx, cy, r) in ((10.0, 20.0, 6.6), (21.0, 23.0, 6.0)):
        for y in range(N):
            for x in range(N):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                    c.fill[y][x] = True
    # стебла до спільної точки
    c.line(10, 13, 16, 6)
    c.line(21, 17, 16, 6)
    c.line(16, 6, 16, 3)
    # листок — двома дугами, щоб контур був щільніший
    c.line(16, 7, 20, 4)
    c.line(20, 4, 25, 6)
    c.line(25, 6, 26, 10)
    c.line(26, 10, 22, 11)
    c.line(22, 11, 17, 9)
    c.line(17, 9, 16, 7)
    c.line(18, 7, 22, 8)
    return c


def dash():
    c = Canvas()
    c.rect(2, 3, 29, 28)                   # вікно щитка
    c.ink_rect(3, 4, 28, 7)
    for x in range(5, 27, 2):
        c.hole[5][x] = True
    cx, cy, r = 15.5, 24.0, 12.0           # циферблат: верхнє півколо
    for i in range(0, 181, 6):
        a = math.radians(180 - i)
        x = round(cx + r * math.cos(a)); y = round(cy - r * math.sin(a))
        if 0 <= x < N and 0 <= y < N and y >= 9:
            c.ink[y][x] = True
    for i in range(0, 181, 45):            # поділки
        a = math.radians(180 - i)
        c.line(round(cx + (r - 3) * math.cos(a)), round(cy - (r - 3) * math.sin(a)),
               round(cx + r * math.cos(a)), round(cy - r * math.sin(a)))
    c.line(15, 24, 21, 14)                 # стрілка
    c.ink_rect(14, 23, 17, 25)             # вісь
    c.hline(4, 27, 26)                     # нижня лінія
    return c


def installer():
    c = Canvas()
    c.rect(2, 20, 29, 28)                  # корпус диска
    c.ink_rect(3, 21, 28, 22)              # смуга
    c.hole[25][6] = True                   # індикатор
    c.hole[25][7] = True
    c.hline(11, 26, 25)                    # щілина
    c.ink_rect(13, 3, 18, 11)              # стебло стрілки вниз
    for i in range(0, 8):                  # наконечник
        c.ink_rect(15 - (7 - i) // 1 if False else 8 + i, 12 + i, 23 - i, 12 + i)
    return c


B8 = [[0, 32, 8, 40, 2, 34, 10, 42], [48, 16, 56, 24, 50, 18, 58, 26], [12, 44, 4, 36, 14, 46, 6, 38],
      [60, 28, 52, 20, 62, 30, 54, 22], [3, 35, 11, 43, 1, 33, 9, 41], [51, 19, 59, 27, 49, 17, 57, 25],
      [15, 47, 7, 39, 13, 45, 5, 37], [63, 31, 55, 23, 61, 29, 53, 21]]


def bayer(x, y):
    return (B8[y % 8][x % 8] + 0.5) / 64.0


def table_shadow(c, out):
    """Тінь на столі: шахівниця праворуч-знизу на 2 пікселі від форми, лише на прозорому."""
    for y in range(N):
        r = list(out[y])
        for x in range(N):
            if out[y][x] == ' ':
                sx, sy = x - 2, y - 2
                if 0 <= sx < N and 0 <= sy < N and c.fill[sy][sx] and (x + y) % 2 == 0:
                    r[x] = '#'
        out[y] = ''.join(r)
    return out


def shade_flat(c, strength=1.0):
    """Прямокутні форми (вікна): темніше до правого-нижнього краю, фаска світла згори-ліворуч."""
    rows = c.render()
    fill = c.fill

    def edge_dist(x, y, dx, dy):
        k = 0
        while 0 <= x < N and 0 <= y < N and fill[y][x]:
            x += dx; y += dy; k += 1
        return k

    out = []
    for y in range(N):
        row = ''
        for x in range(N):
            ch = rows[y][x]
            if ch == '.' and fill[y][x] and not c.hole[y][x]:
                d = max(0, 4 - edge_dist(x, y, 1, 0)) * 0.16 + max(0, 4 - edge_dist(x, y, 0, 1)) * 0.16
                d -= max(0, 3 - edge_dist(x, y, -1, 0)) * 0.05 + max(0, 3 - edge_dist(x, y, 0, -1)) * 0.05
                d += ((x + y) / 62.0) * 0.18
                row += '#' if d * strength > bayer(x, y) else '.'
            else:
                row += ch
        out.append(row)
    return table_shadow(c, out)


def sphere_mask(rows, blobs, bias, shadow_canvas=None, light_spot=0.24):
    """Куляста заливка: blobs це (cx, cy, r); світло згори-ліворуч, блік у світлій точці."""
    out = [list(r) for r in rows]
    for (cx, cy, r) in blobs:
        for y in range(N):
            for x in range(N):
                if rows[y][x] == '.' and (x - cx) ** 2 + (y - cy) ** 2 <= (r + 0.7) ** 2:
                    dx, dy = x - cx, y - cy
                    nl = (-dx - dy) / (1.414 * r)
                    rr = (dx * dx + dy * dy) ** 0.5 / r
                    d = bias - 0.8 * nl + 0.3 * rr
                    if (x - (cx - r * 0.38)) ** 2 + (y - (cy - r * 0.38)) ** 2 <= (r * light_spot) ** 2:
                        d = -1
                    out[y][x] = '#' if d > bayer(x, y) else '.'
    return [''.join(r) for r in out]


def dither_commander():
    return shade_flat(commander())


def dither_settings():
    c = settings()
    return table_shadow(c, sphere_mask(c.render(), [(15.5, 15.5, 14.0)], 0.30))


def dither_taskmgr():
    return shade_flat(taskmgr(), 0.8)


def dither_seed():
    c = seed()
    return table_shadow(c, sphere_mask(c.render(), [(15.5, 20.0, 11.5)], 0.5))


def dither_cherry():
    c = cherry()
    return table_shadow(c, sphere_mask(c.render(), [(10.0, 20.0, 6.6), (21.0, 23.0, 6.0)], 0.55))


def dither_dash():
    return shade_flat(dash(), 0.8)


def dither_installer():
    return shade_flat(installer())


ICONS = [('Командер', commander), ('Налаштування', settings),
         ('Диспетчер', taskmgr), ('Зерно', seed), ('Щиток', dash),
         ('Інсталятор', installer),
         ('Вишня', cherry)]

DITHER = [dither_commander, dither_settings, dither_taskmgr, dither_seed, dither_dash,
          dither_installer, dither_cherry]


OUTPUT_FILE = Path(__file__).resolve().parent.parent / 'src' / 'vy_icons_data.inc'


def render_source():
    """Return the generated Pascal source and both preview image sets."""
    arts = [(name, draw().render()) for name, draw in ICONS]
    darts = [(name, draw()) for (name, _), draw in zip(ICONS, DITHER)]
    out = ["{ Створено ui/tools/gen_icons.py, не правити вручну. '#' чорний, '.' білий, ' ' прозорий. }",
           "const"]
    for name, group in (('IconArt', arts), ('IconArtDither', darts)):
        out.append("  %s: array[0..%d, 0..%d] of string[%d] = (" % (name, len(group) - 1, N - 1, N))
        for index, (icon_name, rows) in enumerate(group):
            out.append("    ( { %s }" % icon_name)
            for row_index, row in enumerate(rows):
                out.append("      '%s'%s" % (row, ',' if row_index < N - 1 else ''))
            out.append("    )%s" % (',' if index < len(group) - 1 else ''))
        out.append("  );")
    return '\n'.join(out) + '\n', arts, darts


def write_preview(path: Path, arts, darts):
    """Write the flat and dithered icon strips as a PNG without third-party packages."""
    import struct
    import zlib

    scale = 4
    width = (N + 2) * len(arts) * scale
    height = (N + 2) * scale * 2
    pixels = [[200] * width for _ in range(height)]
    for index, (_, rows) in enumerate(arts + darts):
        icon_index = index % len(arts)
        origin_y = (index // len(arts)) * (N + 2) * scale
        for y, row in enumerate(rows):
            for x, char in enumerate(row):
                if char == ' ':
                    continue
                value = 0 if char == '#' else 255
                for dy in range(scale):
                    for dx in range(scale):
                        pixels[origin_y + (y + 1) * scale + dy][
                            ((N + 2) * icon_index + x + 1) * scale + dx
                        ] = value
    raw = b''.join(b'\x00' + bytes(row) for row in pixels)

    def chunk(kind, payload):
        data = struct.pack('>I', len(payload)) + kind + payload
        return data + struct.pack('>I', zlib.crc32(kind + payload) & 0xffffffff)

    png = (
        b'\x89PNG\r\n\x1a\n'
        + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 0, 0, 0, 0))
        + chunk(b'IDAT', zlib.compress(raw))
        + chunk(b'IEND', b'')
    )
    path.write_bytes(png)


def main(argv=None):
    parser = argparse.ArgumentParser(description="Generate or verify the desktop icon tables.")
    parser.add_argument(
        "--check",
        action="store_true",
        help="fail when vy_icons_data.inc differs from the generated source; do not write it",
    )
    parser.add_argument(
        "--png",
        metavar="PATH",
        help="write a PNG preview of both icon styles",
    )
    args = parser.parse_args(argv)

    generated, arts, darts = render_source()
    if args.check:
        try:
            current = OUTPUT_FILE.read_text(encoding='utf8')
        except OSError as error:
            print(f"Не вдалося прочитати {OUTPUT_FILE}: {error}", file=sys.stderr)
            return 1
        if current != generated:
            print(
                f"{OUTPUT_FILE} застарів; запустіть python -X utf8 ui/tools/gen_icons.py",
                file=sys.stderr,
            )
            return 1
        print(f"OK: {OUTPUT_FILE} відповідає ui/tools/gen_icons.py")
    else:
        OUTPUT_FILE.write_text(generated, encoding='utf8')
        print(f"Створено {OUTPUT_FILE}")

    if args.png:
        write_preview(Path(args.png), arts, darts)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
