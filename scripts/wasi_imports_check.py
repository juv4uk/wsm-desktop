# SPDX-License-Identifier: LicenseRef-Volnist
"""Check a WASI module's real imports against the capabilities we declared.

Why this exists: `tools/pascal/wasi-capabilities.json` says what each reader is
allowed to import. A declaration nobody enforces is a wish. The CML line found
this the hard way in its own tool - `cml-wasm-imports` printed the imports and
exited 0, so a module with nine imports passed a budget of two.

This reads the module's import section and compares. Two rules:

  * an import that is not in the declaration is a defect, named by module and
    field, not summarised as a count;
  * a module that cannot be parsed is a failure, never an empty import list -
    "we read nothing" and "there is nothing" must not look alike.

It parses only the import section: no execution, no wasm runtime, no third-party
dependency. The format is small enough that reading it directly is safer than
trusting a library we would have to pin.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

MAGIC = b"\x00asm"
IMPORT_SECTION_ID = 2


class ParseError(ValueError):
    """A module we cannot read. Never silently treated as 'no imports'."""


def read_uleb(data: bytes, offset: int) -> tuple[int, int]:
    result = 0
    shift = 0
    while True:
        if offset >= len(data):
            raise ParseError("unexpected end of data inside a LEB128 value")
        byte = data[offset]
        offset += 1
        result |= (byte & 0x7F) << shift
        if not byte & 0x80:
            return result, offset
        shift += 7
        if shift > 63:
            raise ParseError("LEB128 value is unreasonably long")


def read_name(data: bytes, offset: int) -> tuple[str, int]:
    length, offset = read_uleb(data, offset)
    end = offset + length
    if end > len(data):
        raise ParseError("name runs past the end of the section")
    return data[offset:end].decode("utf-8", "replace"), end


def imports_of(data: bytes) -> list[str]:
    """Return every import as `module.field`."""
    if not data.startswith(MAGIC):
        raise ParseError("not a WebAssembly module: bad magic")
    if len(data) < 8:
        raise ParseError("module is shorter than its header")

    offset = 8
    while offset < len(data):
        section_id = data[offset]
        offset += 1
        size, offset = read_uleb(data, offset)
        end = offset + size
        if end > len(data):
            raise ParseError("section runs past the end of the module")
        if section_id != IMPORT_SECTION_ID:
            offset = end
            continue

        count, cursor = read_uleb(data, offset)
        found: list[str] = []
        for _ in range(count):
            module, cursor = read_name(data, cursor)
            field, cursor = read_name(data, cursor)
            kind = data[cursor]
            cursor += 1
            if kind == 0x00:                     # function: one type index
                _, cursor = read_uleb(data, cursor)
            elif kind == 0x01:                   # table
                cursor += 1                      # element type
                _, cursor = read_uleb(data, cursor)   # initial
                flags = data[cursor]
                cursor += 1
                if flags & 0x01:
                    _, cursor = read_uleb(data, cursor)
            elif kind == 0x02:                   # memory
                flags = data[cursor]
                cursor += 1
                _, cursor = read_uleb(data, cursor)
                if flags & 0x01:
                    _, cursor = read_uleb(data, cursor)
            elif kind == 0x03:                   # global
                cursor += 2                      # value type + mutability
            else:
                raise ParseError(f"unknown import kind {kind:#04x} for {module}.{field}")
            found.append(f"{module}.{field}")
        return found

    return []


def compare(declared: set[str], observed: set[str]) -> dict[str, object]:
    unexpected = sorted(observed - declared)
    missing = sorted(declared - observed)
    return {
        "ok": not unexpected,
        "unexpected": unexpected,
        "declared_but_absent": missing,
        "note": (
            "declared_but_absent is reported, not failed: a declaration may be "
            "wider than one build if a code path is not compiled in."
        ),
    }


def declared_imports(manifest: dict, module: str) -> set[str]:
    spec = manifest["modules"][module]
    names: set[str] = set(manifest["common_imports"])
    if spec.get("reads_files"):
        names |= set(manifest["file_imports"])
    return names


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(prog="wasi-imports-check", description=__doc__.splitlines()[0])
    parser.add_argument("--module", type=Path, required=True, help="the .wasm file")
    parser.add_argument("--name", required=True, help="the module key in the manifest")
    parser.add_argument(
        "--manifest",
        type=Path,
        default=Path("tools/pascal/wasi-capabilities.json"),
    )
    args = parser.parse_args(argv)

    manifest = json.loads(args.manifest.read_text(encoding="utf-8"))
    if args.name not in manifest["modules"]:
        print(f"wasi-imports-check: {args.name} is not declared in the manifest", file=sys.stderr)
        return 2

    try:
        observed = set(imports_of(args.module.read_bytes()))
    except (OSError, ParseError) as exc:
        # Never an empty list: an unreadable module proves nothing.
        print(f"wasi-imports-check: cannot read {args.module}: {exc}", file=sys.stderr)
        return 3

    result = compare(declared_imports(manifest, args.name), observed)
    print(json.dumps({"module": args.name, "observed": sorted(observed), **result}, indent=2))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
