# SPDX-License-Identifier: LicenseRef-Volnist
"""The import check must fail on an undeclared import, and on an unreadable module."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from wasi_imports_check import (  # noqa: E402
    ParseError,
    compare,
    declared_imports,
    imports_of,
    main,
)

MANIFEST = ROOT / "tools" / "pascal" / "wasi-capabilities.json"


def uleb(value: int) -> bytes:
    out = bytearray()
    while True:
        byte = value & 0x7F
        value >>= 7
        if value:
            out.append(byte | 0x80)
        else:
            out.append(byte)
            return bytes(out)


def name(text: str) -> bytes:
    raw = text.encode()
    return uleb(len(raw)) + raw


def module_with_imports(*pairs: tuple[str, str]) -> bytes:
    body = uleb(len(pairs))
    for mod, field in pairs:
        body += name(mod) + name(field) + b"\x00" + uleb(0)
    return b"\x00asm\x01\x00\x00\x00" + bytes([2]) + uleb(len(body)) + body


class ParserTests(unittest.TestCase):
    def test_a_module_with_no_imports_yields_none(self) -> None:
        self.assertEqual(imports_of(b"\x00asm\x01\x00\x00\x00"), [])

    def test_imports_are_reported_as_module_dot_field(self) -> None:
        data = module_with_imports(
            ("wasi_snapshot_preview1", "fd_write"),
            ("wasi_snapshot_preview1", "proc_exit"),
        )
        self.assertEqual(
            imports_of(data),
            ["wasi_snapshot_preview1.fd_write", "wasi_snapshot_preview1.proc_exit"],
        )

    def test_a_bad_magic_is_a_parse_error(self) -> None:
        """'we read nothing' must never look like 'there is nothing'."""
        with self.assertRaises(ParseError):
            imports_of(b"not wasm at all")

    def test_a_truncated_module_is_a_parse_error(self) -> None:
        with self.assertRaises(ParseError):
            imports_of(b"\x00asm\x01\x00\x00\x00" + bytes([2]) + uleb(200) + b"\x00")


class CompareTests(unittest.TestCase):
    def test_an_undeclared_import_fails(self) -> None:
        result = compare({"a.x"}, {"a.x", "a.y"})
        self.assertFalse(result["ok"])
        self.assertEqual(result["unexpected"], ["a.y"])

    def test_a_declared_but_absent_import_is_not_a_failure(self) -> None:
        """A declaration may be wider than one build if a path is not compiled in."""
        result = compare({"a.x", "a.y"}, {"a.x"})
        self.assertTrue(result["ok"])
        self.assertEqual(result["declared_but_absent"], ["a.y"])


class ManifestTests(unittest.TestCase):
    def setUp(self) -> None:
        self.manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))

    def test_a_file_reading_module_gets_the_file_imports(self) -> None:
        declared = declared_imports(self.manifest, "wsm-hwcheck")
        self.assertIn("wasi_snapshot_preview1.path_open", declared)

    def test_a_pure_module_does_not(self) -> None:
        declared = declared_imports(self.manifest, "wsm-partition")
        self.assertNotIn("wasi_snapshot_preview1.path_open", declared)

    def test_an_undeclared_module_is_rejected_by_the_cli(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            module = Path(tmp) / "m.wasm"
            module.write_bytes(b"\x00asm\x01\x00\x00\x00")
            code = main(["--module", str(module), "--name", "no-such-module",
                         "--manifest", str(MANIFEST)])
        self.assertEqual(code, 2)


if __name__ == "__main__":
    unittest.main()
