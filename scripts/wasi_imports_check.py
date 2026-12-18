# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Check a Preview 1 Core Module's function imports against declared capabilities.

This is a deliberately narrow admission pre-check, not a complete WebAssembly
validator, a Component Model parser, a runtime grant controller, or a Wasmtime
host. It validates module framing and fully parses the Import Section so that
malformed/trailing bytes cannot be mistaken for an empty or smaller import set.
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path


def read_source_text(path):
    """Текст джерела в KOI8-U або UTF-8 (вказівка власника: усе дерево KOI8-U)."""
    from pathlib import Path as _P
    data = _P(str(path)).read_bytes()
    for encoding in ("utf-8", "koi8-u"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise ValueError(f"{path}: текст не є ні UTF-8, ні KOI8-U")

MAGIC = b"\x00asm"
CORE_MODULE_VERSION = b"\x01\x00\x00\x00"
IMPORT_SECTION_ID = 2

# Core Module section order. DataCount (12) precedes Code (10) and Data (11).
SECTION_ORDER = {1: 1, 2: 2, 3: 3, 4: 4, 5: 5, 6: 6, 7: 7, 8: 8, 9: 9, 12: 10, 10: 11, 11: 12}


class ParseError(ValueError):
    """The module is malformed or outside this checker's declared scope."""


class Reader:
    """A bounded byte reader; every read is confined to one section payload."""

    def __init__(self, data: bytes, offset: int, end: int):
        if offset < 0 or end < offset or end > len(data):
            raise ParseError("invalid section bounds")
        self.data = data
        self.offset = offset
        self.end = end

    @property
    def remaining(self) -> int:
        return self.end - self.offset

    def read_byte(self, what: str = "byte") -> int:
        if self.offset >= self.end:
            raise ParseError(f"unexpected end of section while reading {what}")
        value = self.data[self.offset]
        self.offset += 1
        return value

    def read_bytes(self, count: int, what: str = "bytes") -> bytes:
        if count < 0 or count > self.remaining:
            raise ParseError(f"{what} run past the end of the section")
        start = self.offset
        self.offset += count
        return self.data[start:self.offset]

    def read_u32(self, what: str = "u32") -> int:
        """Read a WebAssembly u32 LEB128 (at most five bytes, no overflow).

        Padded encodings are valid within the specification's width bound, so
        this intentionally does not require the shortest possible encoding.
        """
        result = 0
        for index in range(5):
            byte = self.read_byte(what)
            payload = byte & 0x7F
            if index == 4 and payload > 0x0F:
                raise ParseError(f"u32 LEB128 overflow while reading {what}")
            result |= payload << (7 * index)
            if byte & 0x80 == 0:
                return result
            if index == 4:
                raise ParseError(f"u32 LEB128 exceeds five bytes while reading {what}")
        raise ParseError(f"invalid u32 LEB128 while reading {what}")

    def read_name(self, what: str) -> str:
        length = self.read_u32(f"{what} length")
        raw = self.read_bytes(length, what)
        try:
            return raw.decode("utf-8", "strict")
        except UnicodeDecodeError as exc:
            raise ParseError(f"invalid UTF-8 in {what}") from exc


def _read_limits(reader: Reader, what: str) -> None:
    # This P1 checker targets wasm32 MVP limits. Shared/memory64 flags are
    # intentionally outside the declared profile and therefore fail closed.
    flags = reader.read_u32(f"{what} flags")
    if flags not in (0, 1):
        raise ParseError(f"unsupported {what} limits flags: {flags:#x}")
    minimum = reader.read_u32(f"{what} minimum")
    if flags & 1:
        maximum = reader.read_u32(f"{what} maximum")
        if maximum < minimum:
            raise ParseError(f"{what} maximum is smaller than minimum")


def _read_import_descriptor(reader: Reader, kind: int, module: str, field: str) -> None:
    """Consume a descriptor completely before refusing non-function imports."""
    label = f"{module}.{field} descriptor"
    if kind == 0x00:  # function type index
        reader.read_u32(f"{label} type index")
        return
    if kind == 0x01:  # table type
        element_type = reader.read_byte(f"{label} element type")
        if element_type not in (0x70, 0x6F):  # funcref, externref
            raise ParseError(f"unsupported table element type {element_type:#x} in {label}")
        _read_limits(reader, f"{label} table")
        return
    if kind == 0x02:  # memory type
        _read_limits(reader, f"{label} memory")
        return
    if kind == 0x03:  # global type
        value_type = reader.read_byte(f"{label} value type")
        if value_type not in (0x7F, 0x7E, 0x7D, 0x7C, 0x7B, 0x70, 0x6F):
            raise ParseError(f"unsupported global value type {value_type:#x} in {label}")
        mutability = reader.read_byte(f"{label} mutability")
        if mutability not in (0, 1):
            raise ParseError(f"invalid global mutability {mutability} in {label}")
        return
    raise ParseError(f"unsupported import kind {kind:#04x} for {module}.{field}")


def _parse_import_section(data: bytes, start: int, end: int) -> list[str]:
    reader = Reader(data, start, end)
    count = reader.read_u32("import vector count")
    # Every entry requires at least two one-byte empty names and one kind byte.
    # Refuse impossible counts before looping over attacker-controlled input.
    if count > reader.remaining // 3:
        raise ParseError("import vector count exceeds the remaining section payload")

    found: list[str] = []
    non_function_imports: list[str] = []
    for index in range(count):
        module = reader.read_name(f"import {index} module name")
        field = reader.read_name(f"import {index} field name")
        kind = reader.read_byte(f"import {index} kind")
        _read_import_descriptor(reader, kind, module, field)
        if kind != 0x00:
            non_function_imports.append(f"{module}.{field} (kind={kind})")
        else:
            found.append(f"{module}.{field}")

    if reader.offset != end:
        raise ParseError("Import Section has trailing or unconsumed bytes")
    if non_function_imports:
        raise ParseError(
            "non-function imports are not allowed by this P1 profile: "
            + ", ".join(non_function_imports)
        )
    return found


def imports_of(data: bytes) -> list[str]:
    """Return every permitted function import as its exact module.field pair."""
    if len(data) < 8 or data[:4] != MAGIC:
        raise ParseError("not a WebAssembly module: bad or truncated magic")
    if data[4:8] != CORE_MODULE_VERSION:
        raise ParseError("not a WebAssembly Core Module version 1 (Component Model is unsupported)")

    offset = 8
    last_order = 0
    seen_sections: set[int] = set()
    imports: list[str] = []

    while offset < len(data):
        section_id = data[offset]
        offset += 1
        if section_id > 12:
            raise ParseError(f"unknown Core Module section id {section_id}")

        # The section-size LEB is bounded by the module, not by an untrusted
        # section-local Reader. A temporary Reader gives it the same u32 rules.
        size_reader = Reader(data, offset, len(data))
        size = size_reader.read_u32("section size")
        payload_start = size_reader.offset
        section_end = payload_start + size
        if section_end > len(data):
            raise ParseError("section runs past the end of the module")

        if section_id != 0:
            if section_id in seen_sections:
                raise ParseError(f"duplicate Core Module section id {section_id}")
            order = SECTION_ORDER[section_id]
            if order < last_order:
                raise ParseError(f"Core Module section id {section_id} is out of order")
            seen_sections.add(section_id)
            last_order = order

        if section_id == IMPORT_SECTION_ID:
            imports = _parse_import_section(data, payload_start, section_end)

        offset = section_end

    return imports


def compare(
    declared: set[str],
    observed: set[str],
    *,
    exact: bool = False,
) -> dict[str, object]:
    """Compare what the module imports with what we said it would.

    `exact` matters. When the declaration is a bucket ("whatever a file-reading
    module needs") a missing import is not a defect: a code path may not be
    compiled in. But when the declaration is the *specific* set for one module,
    a missing import means the module is not the module we described - and a
    module that imports nothing at all would otherwise pass, which is the exact
    hole this tool exists to close.
    """
    unexpected = sorted(observed - declared)
    missing = sorted(declared - observed)
    failed = bool(unexpected) or (exact and bool(missing))
    return {
        "ok": not failed,
        "unexpected": unexpected,
        "declared_but_absent": missing,
        "exact": exact,
        "note": (
            "exact=True: a declared import that is absent fails the check. "
            "exact=False: it is reported only."
        ),
    }


def declared_imports(manifest: dict, module: str) -> set[str]:
    """What the manifest says this module imports in its WASI build.

    The per-module `imports` list is the authoritative answer: `uses` and
    `imports` describe the WASI build, so the module already carries the exact
    set the check has to compare against. Recomputing it here from `reads_files`
    plus the file-level buckets was a second, coarser model - and once a module
    branches on `WSM_WASI` the two disagree: `wsm-classify` opens no file in the
    WASI build but reads stdin, which `reads_files` cannot express.

    The bucket fallback is kept for a manifest written before per-module
    `imports` existed, so an older declaration is still checked rather than
    silently skipped.
    """
    spec = manifest["modules"][module]
    if not isinstance(spec, dict):
        raise TypeError(f"manifest module {module!r} must be an object")

    explicit = spec.get("imports")
    if explicit is not None:
        if not isinstance(explicit, list) or any(not isinstance(item, str) for item in explicit):
            raise TypeError(f"manifest modules.{module}.imports must be an array of strings")
        if explicit:
            return set(explicit)

    common = manifest.get("common_imports")
    files = manifest.get("file_imports", [])
    if not isinstance(common, list) or any(not isinstance(item, str) for item in common):
        raise TypeError("manifest common_imports must be an array of strings")
    if not isinstance(files, list) or any(not isinstance(item, str) for item in files):
        raise TypeError("manifest file_imports must be an array of strings")

    reads_files = spec.get("reads_files", False)
    if not isinstance(reads_files, bool):
        raise TypeError(f"manifest modules.{module}.reads_files must be boolean")
    names = set(common)
    if reads_files:
        names.update(files)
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
    parser.add_argument(
        "--exact",
        action="store_true",
        help="fail when a declared import is absent (use for a single module's own list)",
    )
    args = parser.parse_args(argv)

    try:
        manifest = json.loads(read_source_text(args.manifest))
    except (OSError, json.JSONDecodeError) as exc:
        print(f"wasi-imports-check: cannot read manifest {args.manifest}: {exc}", file=sys.stderr)
        return 2
    if not isinstance(manifest, dict) or not isinstance(manifest.get("modules"), dict):
        print("wasi-imports-check: malformed manifest structure", file=sys.stderr)
        return 2
    if args.name not in manifest["modules"]:
        print(f"wasi-imports-check: {args.name} is not declared in the manifest", file=sys.stderr)
        return 2

    try:
        observed = set(imports_of(args.module.read_bytes()))
        declared = declared_imports(manifest, args.name)
    except (OSError, ParseError, KeyError, TypeError) as exc:
        print(f"wasi-imports-check: cannot audit {args.module}: {exc}", file=sys.stderr)
        return 3

    result = compare(declared, observed, exact=args.exact)
    print(json.dumps({"module": args.name, "observed": sorted(observed), **result}, indent=2))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
