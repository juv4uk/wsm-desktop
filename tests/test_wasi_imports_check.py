# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Regression tests for fail-closed Preview 1 import parsing."""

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


def name(raw: str | bytes) -> bytes:
    payload = raw.encode("utf-8") if isinstance(raw, str) else raw
    return uleb(len(payload)) + payload


def function_import(module: str = "wasi_snapshot_preview1", field: str = "fd_write") -> bytes:
    return name(module) + name(field) + b"\x00" + uleb(0)


def section(section_id: int, payload: bytes) -> bytes:
    return bytes([section_id]) + uleb(len(payload)) + payload


def module_with_sections(*sections: bytes) -> bytes:
    return b"\x00asm\x01\x00\x00\x00" + b"".join(sections)


def import_section(entries: list[bytes], trailing: bytes = b"") -> bytes:
    payload = uleb(len(entries)) + b"".join(entries) + trailing
    return section(2, payload)


class ParserTests(unittest.TestCase):
    def test_module_with_no_import_section_yields_empty_list(self) -> None:
        self.assertEqual(imports_of(b"\x00asm\x01\x00\x00\x00"), [])

    def test_valid_empty_import_vector_yields_empty_list(self) -> None:
        self.assertEqual(imports_of(module_with_sections(import_section([]))), [])

    def test_function_imports_preserve_full_namespace(self) -> None:
        data = module_with_sections(
            import_section([
                function_import("wasi_snapshot_preview1", "fd_write"),
                function_import("env", "fd_write"),
            ])
        )
        self.assertEqual(
            imports_of(data),
            ["wasi_snapshot_preview1.fd_write", "env.fd_write"],
        )

    def test_hidden_entry_after_zero_count_is_rejected(self) -> None:
        with self.assertRaisesRegex(ParseError, "trailing or unconsumed"):
            imports_of(module_with_sections(import_section([], trailing=function_import())))

    def test_trailing_byte_after_valid_import_is_rejected(self) -> None:
        with self.assertRaisesRegex(ParseError, "trailing or unconsumed"):
            imports_of(module_with_sections(import_section([function_import()], trailing=b"\x00")))

    def test_duplicate_import_section_is_rejected(self) -> None:
        with self.assertRaisesRegex(ParseError, "duplicate Core Module section"):
            imports_of(module_with_sections(import_section([]), import_section([])))

    def test_duplicate_and_out_of_order_non_custom_sections_are_rejected(self) -> None:
        with self.assertRaisesRegex(ParseError, "duplicate Core Module section"):
            imports_of(module_with_sections(section(1, b""), section(1, b"")))
        with self.assertRaisesRegex(ParseError, "out of order"):
            imports_of(module_with_sections(section(3, b""), section(1, b"")))

    def test_custom_sections_may_repeat_between_standard_sections(self) -> None:
        self.assertEqual(
            imports_of(module_with_sections(section(0, b"x"), import_section([]), section(0, b"y"))),
            [],
        )

    def test_component_model_header_is_not_accepted_as_core_module(self) -> None:
        with self.assertRaisesRegex(ParseError, "Component Model is unsupported"):
            imports_of(b"\x00asm\x0d\x00\x01\x00")

    def test_bad_magic_and_truncated_header_are_rejected(self) -> None:
        for data in (b"not wasm at all", b"\x00asm\x01"):
            with self.subTest(data=data), self.assertRaises(ParseError):
                imports_of(data)

    def test_section_length_cannot_run_past_module(self) -> None:
        with self.assertRaisesRegex(ParseError, "past the end"):
            imports_of(b"\x00asm\x01\x00\x00\x00\x02\x40\x00")

    def test_u32_accepts_padded_encoding_within_specified_width(self) -> None:
        # WebAssembly permits padded encodings within ceil(32/7) bytes.
        payload = b"\x81\x00" + function_import()  # vector count 1, padded to two bytes
        data = module_with_sections(section(2, payload))
        self.assertEqual(imports_of(data), ["wasi_snapshot_preview1.fd_write"])

    def test_u32_overflow_in_fifth_byte_is_rejected(self) -> None:
        bad = b"\xff\xff\xff\xff\x10"
        with self.assertRaisesRegex(ParseError, "overflow"):
            imports_of(module_with_sections(section(2, bad)))

    def test_u32_continuation_past_five_bytes_is_rejected(self) -> None:
        bad = b"\x80\x80\x80\x80\x80\x00"
        with self.assertRaisesRegex(ParseError, "exceeds five bytes"):
            imports_of(module_with_sections(section(2, bad)))

    def test_invalid_utf8_import_name_is_rejected(self) -> None:
        bad_entry = name("wasi_snapshot_preview1") + name(b"\xff") + b"\x00\x00"
        with self.assertRaisesRegex(ParseError, "invalid UTF-8"):
            imports_of(module_with_sections(import_section([bad_entry])))

    def test_truncated_function_descriptor_is_rejected(self) -> None:
        entry = name("wasi_snapshot_preview1") + name("fd_write") + b"\x00"
        with self.assertRaisesRegex(ParseError, "type index"):
            imports_of(module_with_sections(import_section([entry])))

    def test_truncated_table_descriptor_is_rejected(self) -> None:
        entry = name("env") + name("table") + b"\x01\x70\x01\x00"
        with self.assertRaisesRegex(ParseError, "maximum"):
            imports_of(module_with_sections(import_section([entry])))

    def test_truncated_memory_descriptor_is_rejected(self) -> None:
        entry = name("env") + name("memory") + b"\x02\x00"
        with self.assertRaisesRegex(ParseError, "minimum"):
            imports_of(module_with_sections(import_section([entry])))

    def test_truncated_global_descriptor_is_rejected(self) -> None:
        entry = name("env") + name("global") + b"\x03\x7f"
        with self.assertRaisesRegex(ParseError, "mutability"):
            imports_of(module_with_sections(import_section([entry])))

    def test_well_formed_non_function_import_is_rejected(self) -> None:
        entry = name("wasi_snapshot_preview1") + name("fd_write") + b"\x02\x00\x01"
        with self.assertRaisesRegex(ParseError, "non-function imports are not allowed"):
            imports_of(module_with_sections(import_section([entry])))

    def test_invalid_limits_flags_and_reversed_bounds_are_rejected(self) -> None:
        bad_flags = name("env") + name("memory") + b"\x02\x02\x00\x00"
        with self.assertRaisesRegex(ParseError, "limits flags"):
            imports_of(module_with_sections(import_section([bad_flags])))
        bad_bounds = name("env") + name("memory") + b"\x02\x01\x02\x01"
        with self.assertRaisesRegex(ParseError, "maximum is smaller"):
            imports_of(module_with_sections(import_section([bad_bounds])))

    def test_impossible_import_count_is_rejected_before_iteration(self) -> None:
        payload = uleb(1000)
        with self.assertRaisesRegex(ParseError, "count exceeds"):
            imports_of(module_with_sections(section(2, payload)))


class CompareTests(unittest.TestCase):
    def test_an_undeclared_full_import_fails(self) -> None:
        result = compare(
            {"wasi_snapshot_preview1.fd_write"},
            {"wasi_snapshot_preview1.fd_write", "env.fd_write"},
        )
        self.assertFalse(result["ok"])
        self.assertEqual(result["unexpected"], ["env.fd_write"])

    def test_a_bucket_declaration_may_be_wider_than_one_build(self) -> None:
        """Not exact: a code path may simply not be compiled in."""
        result = compare({"a.x", "a.y"}, {"a.x"})
        self.assertTrue(result["ok"])
        self.assertEqual(result["declared_but_absent"], ["a.y"])

    def test_an_exact_declaration_fails_when_an_import_is_absent(self) -> None:
        """The hole this tool exists to close: a module importing NOTHING used
        to pass, because only unexpected imports were failed."""
        result = compare({"a.x", "a.y"}, set(), exact=True)
        self.assertFalse(result["ok"])
        self.assertEqual(result["declared_but_absent"], ["a.x", "a.y"])

    def test_a_module_with_no_imports_fails_in_exact_mode(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            stub = Path(tmp) / "stub.wasm"
            stub.write_bytes(b"\x00asm\x01\x00\x00\x00")
            code = main(["--module", str(stub), "--name", "wsm-partition",
                         "--manifest", str(MANIFEST), "--exact"])
        self.assertEqual(code, 1, "an empty module must not pass an exact check")

    def test_every_per_module_make_target_demands_exact_imports(self) -> None:
        """A module-specific declaration is an exact set, not a superset."""
        makefile = (ROOT / "tools" / "pascal" / "Makefile").read_text(encoding="utf-8")
        partition = makefile.split("wasi-imports:", 1)[1].split("wasi-imports-profile:", 1)[0]
        profile = makefile.split("wasi-imports-profile:", 1)[1].split("wasi-imports-preflight:", 1)[0]
        preflight = makefile.split("wasi-imports-preflight:", 1)[1].split("wasi-imports-install:", 1)[0]
        install = makefile.split("wasi-imports-install:", 1)[1].split("wasi-imports-all:", 1)[0]
        for name, section in (("wsm-partition", partition), ("wsm-profile", profile),
                              ("wsm-preflight", preflight), ("wsm-install", install)):
            with self.subTest(module=name):
                self.assertIn("--exact", section)
                self.assertIn(f"--module {name}.wasm", section)
                self.assertIn(f"--name {name}", section)

    def test_the_preflight_target_enforces_a_collector_import_set(self) -> None:
        """`wsm-preflight` is the first module whose exact set is not the witness set.

        The declaration is what makes the conversion checkable: the WASI build may
        not import environ_*, args_* or fd_readdir, and an exact comparison is the
        only one that fails when a module keeps one of them. A collector set that
        nobody compares with a built module would be a comment.
        """
        makefile = (ROOT / "tools" / "pascal" / "Makefile").read_text(encoding="utf-8")
        self.assertIn("wasi-imports-preflight: wsm-preflight.wasm", makefile)
        self.assertIn("wasi-imports-preflight", makefile.split("wasi-imports-all:", 1)[1].splitlines()[0],
                      "the preflight declaration is not part of wasi-imports-all")

        declared = declared_imports(json.loads(MANIFEST.read_text(encoding="utf-8")),
                                    "wsm-preflight")
        self.assertEqual(declared, {
            "wasi_snapshot_preview1.fd_read",
            "wasi_snapshot_preview1.fd_write",
            "wasi_snapshot_preview1.path_filestat_get",
            "wasi_snapshot_preview1.proc_exit",
        })
        for prohibited in ("wasi_snapshot_preview1.environ_get",
                           "wasi_snapshot_preview1.environ_sizes_get",
                           "wasi_snapshot_preview1.args_get",
                           "wasi_snapshot_preview1.args_sizes_get",
                           "wasi_snapshot_preview1.fd_readdir"):
            self.assertNotIn(prohibited, declared)

    def test_the_install_target_enforces_the_witness_import_set(self) -> None:
        """`wsm-install` left the blocked list by emitting instead of spawning.

        The declaration is what makes that checkable: the WASI build may not
        import args_*, path_filestat_get or anything else a spawn-free build has
        no use for, and an exact comparison is the only one that fails when a
        module keeps one of them.
        """
        makefile = (ROOT / "tools" / "pascal" / "Makefile").read_text(encoding="utf-8")
        self.assertIn("wasi-imports-install: wsm-install.wasm", makefile)
        self.assertIn("wasi-imports-install",
                      makefile.split("wasi-imports-all:", 1)[1].splitlines()[0] +
                      makefile.split("wasi-imports-all:", 1)[1].splitlines()[1],
                      "the install declaration is not part of wasi-imports-all")

        declared = declared_imports(json.loads(MANIFEST.read_text(encoding="utf-8")),
                                    "wsm-install")
        self.assertEqual(declared, {
            "wasi_snapshot_preview1.fd_read",
            "wasi_snapshot_preview1.fd_write",
            "wasi_snapshot_preview1.proc_exit",
        })
        for prohibited in ("wasi_snapshot_preview1.args_get",
                           "wasi_snapshot_preview1.args_sizes_get",
                           "wasi_snapshot_preview1.path_filestat_get",
                           "wasi_snapshot_preview1.environ_get"):
            self.assertNotIn(prohibited, declared)

    def test_scheduled_workflow_reports_unratified_profile_mismatches(self) -> None:
        """FPC owns the scheduled audit; mismatches remain evidence until ratification."""
        workflow = (ROOT / ".github" / "workflows" / "fpc-wasi-build.yml").read_text(encoding="utf-8")
        check = workflow.split(
            "- name: Record capability profile comparison (non-blocking until ratification)", 1
        )[1].split("- name: Run a byte-exact witness", 1)[0]
        self.assertIn("build/fpc-tools/wsm-wasi-imports", check)
        self.assertNotIn("python3 scripts/wasi_imports_check.py", check)
        self.assertIn("--exact", check)
        for module in ("wsm_partition", "wsm_classify", "wsm_profile", "wsm_install"):
            self.assertIn(f"audit_imports {module} {module.replace('_', '-')}", check)
        self.assertIn('if [ "$status" -eq 1 ]; then', check)
        self.assertIn("pending (profile mismatch)", check)
        self.assertIn('exit "$status"', check)


class ManifestTests(unittest.TestCase):
    def setUp(self) -> None:
        self.manifest = json.loads(MANIFEST.read_text(encoding="utf-8"))

    def test_a_file_reading_module_gets_the_file_imports(self) -> None:
        declared = declared_imports(self.manifest, "wsm-hwcheck")
        self.assertIn("wasi_snapshot_preview1.path_open", declared)

    def test_a_pure_module_does_not_get_file_imports(self) -> None:
        declared = declared_imports(self.manifest, "wsm-partition")
        self.assertNotIn("wasi_snapshot_preview1.path_open", declared)

    def test_the_declared_imports_are_the_wasi_build_s_own_list(self) -> None:
        """`imports` describes the WASI build, so it is what gets compared.

        Recomputing from `reads_files` was a second model, and it answers a
        different question once a module branches on WSM_WASI: `wsm-classify`
        reads no file in the WASI build yet still needs `fd_read`, and
        `reads_files: false` cannot say that.
        """
        for name, spec in self.manifest["modules"].items():
            with self.subTest(module=name):
                self.assertEqual(declared_imports(self.manifest, name), set(spec["imports"]))

    def test_a_witness_module_declares_only_the_witness_imports(self) -> None:
        for name in ("wsm-classify", "wsm-partition", "wsm-profile"):
            with self.subTest(module=name):
                declared = declared_imports(self.manifest, name)
                self.assertEqual(declared, {
                    "wasi_snapshot_preview1.fd_read",
                    "wasi_snapshot_preview1.fd_write",
                    "wasi_snapshot_preview1.proc_exit",
                })
                self.assertNotIn("wasi_snapshot_preview1.args_get", declared)

    def test_a_manifest_without_explicit_imports_falls_back_to_the_buckets(self) -> None:
        """An older declaration must still be checked, not silently skipped."""
        older = {
            "common_imports": ["wasi_snapshot_preview1.fd_write"],
            "file_imports": ["wasi_snapshot_preview1.path_open"],
            "modules": {"m": {"reads_files": True}},
        }
        self.assertEqual(
            declared_imports(older, "m"),
            {"wasi_snapshot_preview1.fd_write", "wasi_snapshot_preview1.path_open"},
        )

    def test_an_undeclared_module_is_rejected_by_the_cli(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            module = Path(tmp) / "m.wasm"
            module.write_bytes(b"\x00asm\x01\x00\x00\x00")
            code = main([
                "--module", str(module), "--name", "no-such-module",
                "--manifest", str(MANIFEST),
            ])
        self.assertEqual(code, 2)

    def test_malformed_manifest_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            manifest = Path(tmp) / "manifest.json"
            manifest.write_text("[]", encoding="utf-8")
            module = Path(tmp) / "m.wasm"
            module.write_bytes(b"\x00asm\x01\x00\x00\x00")
            code = main([
                "--module", str(module), "--name", "wsm-partition",
                "--manifest", str(manifest),
            ])
        self.assertEqual(code, 2)


if __name__ == "__main__":
    unittest.main()
