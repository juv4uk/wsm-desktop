# -*- coding: koi8-u -*-
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Знімок сцени 'Вишні' на хості: python -X utf8 ui/tools/shot.py dash|icons|settings.

Збирає tools/shot.pas, малює сцену у PBM і перетворює на PNG (збільшення вдвічі).
Друкує шлях до PNG. Це перегляд малювання, а не перевірка образу.
"""
import struct
import subprocess
import sys
import zlib
from pathlib import Path

UI = Path(__file__).resolve().parent.parent
OUT = UI / 'build' / 'shot'


def main():
    scene = sys.argv[1] if len(sys.argv) > 1 else 'dash'
    OUT.mkdir(parents=True, exist_ok=True)
    exe = OUT / 'shot.exe'
    c = subprocess.run(['fpc', '-Sd', '-Fu' + str(UI / 'src'), '-FU' + str(OUT), '-o' + str(exe),
                        str(UI / 'tools' / 'shot.pas')], capture_output=True, text=True)
    if c.returncode != 0:
        print('\n'.join(l for l in c.stdout.splitlines() if 'Error' in l or 'Fatal' in l))
        sys.exit(1)
    pbm = OUT / (scene + '.pbm')
    r = subprocess.run([str(exe), scene, str(pbm)], capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stdout + r.stderr)
        sys.exit(1)
    data = pbm.read_bytes()
    parts = data.split(b'\n', 2)
    w, h = map(int, parts[1].split())
    raw = parts[2]
    rb = (w + 7) // 8
    s = 2
    rows = b''
    for y in range(h):
        line = raw[y * rb:(y + 1) * rb]
        row = bytearray()
        for x in range(w):
            bit = (line[x >> 3] >> (7 - (x & 7))) & 1
            row += bytes([0 if bit else 255]) * s
        rows += (b'\x00' + bytes(row)) * s

    def chunk(t, d):
        cc = struct.pack('>I', len(d)) + t + d
        return cc + struct.pack('>I', zlib.crc32(t + d) & 0xffffffff)

    png = OUT / (scene + '.png')
    png.write_bytes(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w * s, h * s, 8, 0, 0, 0, 0)) +
                    chunk(b'IDAT', zlib.compress(rows)) + chunk(b'IEND', b''))
    print(png)


main()
