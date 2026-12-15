# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Generate the original 32x32 one-bit WSM system icon atlas."""
from __future__ import annotations
import argparse
import math
import re
import struct
import sys
import zlib
from pathlib import Path

N = 32
ROOT = Path(__file__).resolve().parent.parent
OUTPUT = ROOT / "src" / "vy_system_icons_data.inc"


class Canvas:
    def __init__(self):
        self.pixels = [[' ' for _ in range(N)] for _ in range(N)]

    def put(self, x, y, value='#'):
        if 0 <= x < N and 0 <= y < N:
            self.pixels[y][x] = value

    def line(self, x0, y0, x1, y1, value='#'):
        dx, sx = abs(x1-x0), 1 if x0 < x1 else -1
        dy, sy = -abs(y1-y0), 1 if y0 < y1 else -1
        error = dx + dy
        while True:
            self.put(x0, y0, value)
            if x0 == x1 and y0 == y1:
                break
            twice = 2 * error
            if twice >= dy:
                error += dy
                x0 += sx
            if twice <= dx:
                error += dx
                y0 += sy

    def polyline(self, points, value='#', close=False):
        for a, b in zip(points, points[1:]):
            self.line(*a, *b, value)
        if close and len(points) > 2:
            self.line(*points[-1], *points[0], value)

    def rect(self, x0, y0, x1, y1, value='#'):
        self.line(x0, y0, x1, y0, value)
        self.line(x1, y0, x1, y1, value)
        self.line(x1, y1, x0, y1, value)
        self.line(x0, y1, x0, y0, value)

    def circle(self, cx, cy, radius, value='#'):
        x, y, d = radius, 0, 1 - radius
        while x >= y:
            for px, py in ((cx+x, cy+y), (cx+y, cy+x), (cx-y, cy+x), (cx-x, cy+y),
                           (cx-x, cy-y), (cx-y, cy-x), (cx+y, cy-x), (cx+x, cy-y)):
                self.put(px, py, value)
            y += 1
            if d <= 0:
                d += 2*y + 1
            else:
                x -= 1
                d += 2*(y-x) + 1

    def disk(self, cx, cy, radius, value='#'):
        for y in range(cy-radius, cy+radius+1):
            for x in range(cx-radius, cx+radius+1):
                if (x-cx)**2 + (y-cy)**2 <= radius**2:
                    self.put(x, y, value)

    def arc(self, cx, cy, radius, start, end, value='#'):
        step = 3 if end >= start else -3
        angles = list(range(start, end, step)) + [end]
        points = []
        for angle in angles:
            a = math.radians(angle)
            points.append((round(cx + radius*math.cos(a)), round(cy + radius*math.sin(a))))
        self.polyline(points, value)

    def render(self):
        rows = [''.join(row) for row in self.pixels]
        if any(len(row) != N for row in rows):
            raise AssertionError('wrong row width')
        return rows


def home():
    c = Canvas(); c.polyline([(4,15),(16,4),(28,15)])
    c.line(8,13,8,27); c.line(24,13,24,27); c.line(8,27,24,27)
    c.rect(13,19,19,27); c.line(4,15,7,15); c.line(25,15,28,15)
    return c


def folder():
    c = Canvas(); c.polyline([(3,10),(12,10),(15,13),(29,13),(27,26),(5,26),(3,10)])
    c.line(3,10,3,7); c.line(3,7,13,7); c.line(13,7,16,10); c.line(16,10,28,10)
    c.line(5,17,27,17)
    return c


def document():
    c = Canvas(); c.polyline([(7,3),(20,3),(26,9),(26,29),(7,29),(7,3)])
    c.line(20,3,20,9); c.line(20,9,26,9)
    for y, end in ((15,21),(19,23),(23,21)):
        c.line(11,y,end,y)
    return c


def image_icon():
    c = Canvas(); c.rect(3,5,28,27); c.circle(21,12,3)
    c.polyline([(5,24),(12,16),(16,21),(20,17),(27,25)])
    return c


def audio():
    c = Canvas()
    for x,h in ((5,5),(9,10),(13,17),(17,23),(21,15),(25,8)):
        c.line(x,16-h//2,x,16+h//2)
    c.line(3,16,5,16); c.line(27,16,29,16)
    return c


def video():
    c = Canvas(); c.rect(3,7,28,25); c.polyline([(12,11),(22,16),(12,21)],close=True)
    c.line(7,4,24,4); c.line(7,4,7,7); c.line(24,4,24,7)
    return c


def archive():
    c = Canvas(); c.rect(4,8,27,26); c.line(4,13,27,13); c.line(13,8,13,13)
    c.line(18,8,18,13); c.rect(13,14,18,20); c.line(15,17,16,17); c.line(8,23,23,23)
    return c


def trash():
    c = Canvas(); c.line(6,8,26,8); c.line(11,5,21,5); c.line(13,5,13,8); c.line(19,5,19,8)
    c.polyline([(8,10),(10,28),(22,28),(24,10)])
    for x in (13,16,19): c.line(x,13,x,25)
    return c


def display():
    c = Canvas(); c.rect(3,4,28,22); c.line(16,22,16,27); c.line(10,27,22,27)
    c.line(12,25,20,25); c.line(7,8,24,8)
    return c


def network():
    c = Canvas(); c.line(8,16,23,8); c.line(8,16,23,24); c.line(23,8,23,24)
    c.circle(7,16,4); c.circle(24,7,4); c.circle(24,25,4)
    return c


def wifi():
    c = Canvas(); c.arc(16,25,14,205,335); c.arc(16,25,10,210,330); c.arc(16,25,6,220,320)
    c.disk(16,25,2)
    return c


def bluetooth():
    c = Canvas(); c.line(15,3,15,29); c.polyline([(15,3),(24,11),(15,18),(24,25),(15,29)])
    c.line(7,10,24,25); c.line(7,22,24,7)
    return c


def battery():
    c = Canvas(); c.rect(3,9,27,24); c.line(28,14,28,19); c.rect(7,13,11,20)
    c.rect(14,13,18,20); c.line(21,13,21,20)
    return c


def storage():
    c = Canvas(); c.rect(4,7,27,26); c.line(4,13,27,13); c.line(4,20,27,20)
    c.disk(8,23,1); c.disk(8,16,1); c.line(14,23,23,23); c.line(14,16,23,16)
    return c


def usb():
    c = Canvas(); c.line(16,28,16,5); c.line(16,13,8,8); c.line(8,8,8,4)
    c.line(16,18,24,13); c.line(24,13,24,9); c.line(16,23,10,27)
    c.circle(8,3,2); c.rect(22,6,26,10); c.line(8,27,8,30); c.line(6,30,10,30)
    c.polyline([(13,6),(16,3),(19,6)])
    return c


def speaker():
    c = Canvas(); c.polyline([(4,12),(10,12),(18,6),(18,26),(10,20),(4,20),(4,12)])
    c.arc(17,16,7,-55,55); c.arc(17,16,12,-55,55)
    return c


def microphone():
    c = Canvas(); c.arc(16,12,7,180,360); c.line(9,12,9,17); c.line(23,12,23,17)
    c.arc(16,17,7,0,180); c.line(16,24,16,28); c.line(11,28,21,28)
    c.line(12,9,12,16); c.line(16,7,16,17); c.line(20,9,20,16)
    return c


def power():
    c = Canvas(); c.arc(16,17,11,315,585); c.line(16,3,16,17)
    return c


def lock():
    c = Canvas(); c.arc(16,13,8,180,360); c.line(8,13,8,17); c.line(24,13,24,17)
    c.rect(5,16,27,29); c.circle(16,21,2); c.line(16,23,16,26)
    return c


def search():
    c = Canvas(); c.circle(13,13,8); c.line(19,19,28,28)
    return c


def help_icon():
    c = Canvas(); c.circle(16,16,13); c.arc(15,12,5,195,345); c.line(20,13,16,18); c.line(16,18,16,21)
    c.disk(16,25,1)
    return c


def info():
    c = Canvas(); c.circle(16,16,13); c.disk(16,9,1); c.line(16,14,16,23); c.line(14,23,18,23)
    return c


def warning():
    c = Canvas(); c.polyline([(16,3),(29,27),(3,27),(16,3)])
    c.line(16,11,16,19); c.disk(16,23,1)
    return c


def error():
    c = Canvas(); c.circle(16,16,13); c.line(10,10,22,22); c.line(22,10,10,22)
    return c


def check():
    c = Canvas(); c.circle(16,16,13); c.polyline([(8,16),(14,22),(25,10)])
    return c


def close():
    c = Canvas(); c.line(7,7,25,25); c.line(25,7,7,25)
    return c


def refresh():
    c = Canvas(); c.arc(16,16,11,45,305); c.polyline([(24,5),(27,5),(27,12)])
    c.arc(16,16,11,225,485); c.polyline([(8,27),(5,27),(5,20)])
    return c


def back():
    c = Canvas(); c.line(27,16,5,16); c.polyline([(14,7),(5,16),(14,25)])
    return c


def forward():
    c = Canvas(); c.line(5,16,27,16); c.polyline([(18,7),(27,16),(18,25)])
    return c


def user():
    c = Canvas(); c.circle(16,10,6); c.arc(16,31,13,205,335); c.line(4,26,4,30); c.line(28,26,28,30)
    return c


def printer():
    c = Canvas(); c.rect(7,3,24,12); c.rect(3,11,28,25); c.rect(7,20,24,29)
    c.line(10,24,21,24); c.line(10,27,20,27); c.disk(24,15,1)
    return c


def camera():
    c = Canvas(); c.polyline([(4,10),(10,10),(13,6),(21,6),(24,10),(28,10),(28,26),(4,26),(4,10)])
    c.circle(16,18,6); c.circle(16,18,3); c.disk(24,13,1)
    return c


ICONS = [
    ('Домівка', home), ('Тека', folder), ('Документ', document), ('Зображення', image_icon),
    ('Аудіо', audio), ('Відео', video), ('Архів', archive), ('Кошик', trash),
    ('Екран', display), ('Мережа', network), ('Wi-Fi', wifi), ('Bluetooth', bluetooth),
    ('Батарея', battery), ('Накопичувач', storage), ('USB', usb), ('Гучномовець', speaker),
    ('Мікрофон', microphone), ('Живлення', power), ('Замок', lock), ('Пошук', search),
    ('Допомога', help_icon), ('Інформація', info), ('Увага', warning), ('Помилка', error),
    ('Підтвердження', check), ('Закрити', close), ('Оновити', refresh), ('Назад', back),
    ('Уперед', forward), ('Користувач', user), ('Принтер', printer), ('Камера', camera),
]


def build_icons():
    items = [(name, draw().render()) for name, draw in ICONS]
    for name, rows in items:
        if len(rows) != N or any(len(row) != N for row in rows):
            raise ValueError(f'{name}: очікується {N}×{N}')
        if not any('#' in row for row in rows):
            raise ValueError(f'{name}: порожній знак')
        if any(ch not in '#. ' for row in rows for ch in row):
            raise ValueError(f'{name}: недопустимий піксель')
    if len({name for name, _ in items}) != len(items):
        raise ValueError('назви значків мають бути унікальними')
    return items


def render_source(items):
    out = ["{ Згенеровано ui/tools/gen_system_icons.py. Не редагувати вручну. }", 'const',
           f'  SystemIconArt: array[0..{len(items)-1}, 0..{N-1}] of LongWord = (']
    for index, (name, rows) in enumerate(items):
        out.append(f'    ( {{ {name} }}')
        for row_base in range(0, N, 8):
            masks = [
                sum(1 << (N-1-x) for x, char in enumerate(rows[row_index]) if char == '#')
                for row_index in range(row_base, min(row_base + 8, N))
            ]
            values = ', '.join('$%08X' % mask for mask in masks)
            out.append('      ' + values + (',' if row_base + 8 < N else ''))
        out.append('    )' + (',' if index < len(items)-1 else ''))
    out.append('  );')
    return '\n'.join(out) + '\n'


def extract_masks(source):
    """Read generated one-bit rows independent of comments and wrapping."""
    return [int(value, 16) for value in re.findall(r"\$([0-9A-Fa-f]{8})", source)]


def write_preview(path, items):
    columns, scale, margin = 8, 5, 2
    row_count = (len(items) + columns - 1) // columns
    width = columns * (N + margin) * scale
    height = row_count * (N + margin) * scale
    pixels = [[232] * width for _ in range(height)]
    for index, (_, art) in enumerate(items):
        ox = (index % columns) * (N + margin) * scale + margin * scale
        oy = (index // columns) * (N + margin) * scale + margin * scale
        for y, row in enumerate(art):
            for x, char in enumerate(row):
                if char == ' ':
                    continue
                value = 20 if char == '#' else 255
                for dy in range(scale):
                    for dx in range(scale):
                        pixels[oy+y*scale+dy][ox+x*scale+dx] = value
    raw = b''.join(b'\x00' + bytes(row) for row in pixels)

    def chunk(kind, payload):
        data = struct.pack('>I', len(payload)) + kind + payload
        return data + struct.pack('>I', zlib.crc32(kind + payload) & 0xFFFFFFFF)

    png = (b'\x89PNG\r\n\x1a\n'
           + chunk(b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 0, 0, 0, 0))
           + chunk(b'IDAT', zlib.compress(raw)) + chunk(b'IEND', b''))
    path.write_bytes(png)


def main(argv=None):
    parser = argparse.ArgumentParser(description='Generate or verify WSM 32x32 system icons.')
    parser.add_argument('--check', action='store_true', help='verify generated Pascal data without writing')
    parser.add_argument('--png', metavar='PATH', help='write a PNG atlas preview')
    args = parser.parse_args(argv)
    items = build_icons()
    generated = render_source(items)
    if args.check:
        try:
            current = OUTPUT.read_text(encoding='utf-8')
        except OSError as error:
            print(f'Не вдалося прочитати {OUTPUT}: {error}', file=sys.stderr)
            return 1
        if extract_masks(current) != extract_masks(generated):
            print(f'{OUTPUT} застарів; запустіть python3 -X utf8 ui/tools/gen_system_icons.py', file=sys.stderr)
            return 1
        print(f'OK: {OUTPUT} відповідає ui/tools/gen_system_icons.py')
    else:
        OUTPUT.write_text(generated, encoding='utf-8')
        print(f'Створено {OUTPUT}')
    if args.png:
        write_preview(Path(args.png), items)
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
