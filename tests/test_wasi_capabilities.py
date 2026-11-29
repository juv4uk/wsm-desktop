# SPDX-License-Identifier: LicenseRef-Volnist
"""The declared capabilities must match what the source actually does."""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "tools" / "pascal" / "wasi-capabilities.json"
SOURCES = ROOT / "tools" / "pascal"

READ_MARKERS = ("FileExists", "LoadFromFile", "DirectoryExists", "FindFirst")
SPAWN_MARKERS = ("TProcess", "ExecuteProcess")


class ManifestTests(unittest.TestCase):
    def setUp(self) -> None:
        self.data = json.loads(MANIFEST.read_text(encoding="utf-8"))
        self.modules = self.data["modules"]

    def test_it_covers_exactly_the_six_readers(self) -> None:
        self.assertEqual(
            set(self.modules),
            {"wsm-hwcheck", "wsm-classify", "wsm-partition",
             "wsm-profile", "wsm-preflight", "wsm-install"},
        )

    def test_the_preview_and_triple_agree(self) -> None:
        self.assertEqual(self.data["preview"], "preview1")
        self.assertEqual(self.data["target_triple"], "wasm32-wasip1")

    def test_it_says_it_was_derived_not_measured(self) -> None:
        """A declaration is not a receipt; the file must say so."""
        self.assertEqual(self.data["evidence"], "declared-from-source")

    def test_the_runtime_matches_the_ecosystem(self) -> None:
        self.assertEqual(self.data["runtime"]["name"], "wasmtime")
        self.assertEqual(self.data["runtime"]["version"], "51.0.0")


class SourceAgreementTests(unittest.TestCase):
    """Each claim must survive being checked against the .pas file it describes."""

    def setUp(self) -> None:
        self.modules = json.loads(MANIFEST.read_text(encoding="utf-8"))["modules"]

    def source(self, name: str) -> str:
        return (SOURCES / (name.replace("-", "_") + ".pas")).read_text(encoding="utf-8")

    def test_a_module_declared_file_reading_really_reads_files(self) -> None:
        for name, spec in self.modules.items():
            with self.subTest(module=name):
                text = self.source(name)
                actually = any(marker in text for marker in READ_MARKERS)
                self.assertEqual(
                    actually, spec["reads_files"],
                    f"{name}: declared reads_files={spec['reads_files']}, source says {actually}",
                )

    def test_a_module_that_spawns_is_marked_blocked(self) -> None:
        """WASI has no process spawn; a frontend that runs others cannot ship as-is."""
        for name, spec in self.modules.items():
            with self.subTest(module=name):
                spawns = any(marker in self.source(name) for marker in SPAWN_MARKERS)
                self.assertEqual(
                    spawns, spec.get("blocked", False),
                    f"{name}: spawns={spawns} but blocked={spec.get('blocked', False)}",
                )

    def test_only_the_blocked_module_may_be_blocked(self) -> None:
        blocked = [name for name, spec in self.modules.items() if spec.get("blocked")]
        self.assertEqual(blocked, ["wsm-install"])

    def test_every_module_declares_what_it_needs(self) -> None:
        for name, spec in self.modules.items():
            with self.subTest(module=name):
                self.assertIn("needs", spec)
                self.assertIn("note", spec)


if __name__ == "__main__":
    unittest.main()
