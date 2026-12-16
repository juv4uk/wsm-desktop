#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Convert a hex SHA-256 into the nix-base32 form Guix writes in `origin`.

Why a tool instead of a conversion done once: the digest in a package is the
single value that decides whether the fetch is the bytes we meant. Converting it
by hand is how a package ends up "pinned" to something nobody ever hashed.

Usage:
    hex_to_nix_base32.py acc81b51...b3f6
"""

from __future__ import annotations

import sys

# nix-base32 omits e, o, t, u to avoid accidental words.
ALPHABET = "0123456789abcdfghijklmnpqrsvwxyz"


def to_nix_base32(digest_hex: str) -> str:
    data = bytes.fromhex(digest_hex.strip())
    length = (len(data) * 8 - 1) // 5 + 1
    out: list[str] = []
    for n in range(length - 1, -1, -1):
        bit = n * 5
        index, offset = divmod(bit, 8)
        value = data[index] >> offset
        if index + 1 < len(data):
            value |= data[index + 1] << (8 - offset)
        out.append(ALPHABET[value & 0x1F])
    return "".join(out)


def main(argv: list[str] | None = None) -> int:
    arguments = sys.argv[1:] if argv is None else argv
    if len(arguments) != 1:
        print(__doc__.strip().splitlines()[-1], file=sys.stderr)
        return 2
    try:
        print(to_nix_base32(arguments[0]))
    except ValueError as exc:
        print(f"hex-to-nix-base32: not a hex digest: {exc}", file=sys.stderr)
        return 3
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
