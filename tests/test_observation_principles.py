# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Every native verdict distinguishes an unknown result from a failure."""

from __future__ import annotations

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
VERDICT_SOURCES = (
    "tools/pascal/wsm_preflight.pas",
    "tools/pascal/wsm_profile.pas",
    "tools/pascal/wsm_classify.pas",
)
THIRD_STATE = ("not-run", "not-assessed", "unknown", "unverified")


class ThirdStateTests(unittest.TestCase):
    def test_native_verdict_sources_keep_a_third_state(self) -> None:
        for relative in VERDICT_SOURCES:
            source = (ROOT / relative).read_text(encoding="utf-8", errors="surrogateescape").lower()
            with self.subTest(source=relative):
                self.assertTrue(
                    any(state in source for state in THIRD_STATE),
                    f"{relative} collapses missing evidence into a binary verdict",
                )

    def test_preflight_distinguishes_not_run_from_pass(self) -> None:
        source = (ROOT / "tools/pascal/wsm_preflight.pas").read_text(encoding="utf-8", errors="surrogateescape")
        self.assertIn("'not-run'", source)
        self.assertIn("AnyNotRun", source)
        self.assertIn("Overall := 'incomplete'", source)

    def test_profile_reader_does_not_upgrade_unknown_bundle_versions(self) -> None:
        source = (ROOT / "tools/pascal/wsm_profile.pas").read_text(encoding="utf-8", errors="surrogateescape")
        self.assertIn("unknown bundle version", source.lower())
        self.assertIn("not-assessed", source)


class HardwareUnknownTests(unittest.TestCase):
    def test_historical_hardware_schema_keeps_unknown_discovery(self) -> None:
        schema = json.loads(
            (ROOT / "schemas" / "hardware-report.schema.json").read_text(encoding="utf-8", errors="surrogateescape")
        )
        text = json.dumps(schema)
        self.assertIn("unknown", text)
        self.assertIn("not-run", text)

    def test_profile_evidence_schema_requires_not_assessed(self) -> None:
        schema = json.loads(
            (ROOT / "schemas" / "profile-evidence.schema.json").read_text(encoding="utf-8", errors="surrogateescape")
        )
        self.assertIn("not_assessed", schema["required"])
        self.assertGreaterEqual(schema["properties"]["not_assessed"]["minItems"], 1)


class DocumentationTests(unittest.TestCase):
    def test_principles_are_documented_and_attributed(self) -> None:
        text = (ROOT / "docs" / "OBSERVATION-PRINCIPLES.md").read_text(encoding="utf-8", errors="surrogateescape")
        self.assertIn("ecosystem-observer", text)
        self.assertIn("unknown ≠ false", text)
        self.assertIn("Спостереження ≠ судження", text)


if __name__ == "__main__":
    unittest.main()
