# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The published hardware-report schemas and historical fixtures stay valid."""

from __future__ import annotations

import copy
import json
import unittest
from pathlib import Path

from jsonschema import Draft202012Validator, FormatChecker

ROOT = Path(__file__).resolve().parents[1]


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
SCHEMA_PATH = ROOT / "schemas" / "hardware-report.schema.json"
FROZEN_SCHEMA_PATH = ROOT / "schemas" / "hardware-report-1.0.0.schema.json"
FIXTURE_DIR = ROOT / "tests" / "fixtures" / "hardware"


def schema_for(report: dict) -> dict:
    version = report.get("schema_version")
    if version == "1.0.0":
        path = FROZEN_SCHEMA_PATH
    elif version == "1.1.0":
        path = SCHEMA_PATH
    else:
        raise ValueError(f"unsupported hardware-report schema version: {version!r}")
    return json.loads(read_source_text(path))


def validator_for(report: dict) -> Draft202012Validator:
    return Draft202012Validator(schema_for(report), format_checker=FormatChecker())


class HardwareReportSchemaTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.schema = json.loads(read_source_text(SCHEMA_PATH))
        cls.validator = Draft202012Validator(cls.schema, format_checker=FormatChecker())

    def test_schema_is_valid_draft_2020_12(self) -> None:
        Draft202012Validator.check_schema(self.schema)

    def test_all_synthetic_fixtures_validate_against_their_frozen_schema(self) -> None:
        fixtures = sorted(FIXTURE_DIR.glob("*.json"))
        self.assertGreaterEqual(len(fixtures), 3)
        for fixture_path in fixtures:
            with self.subTest(fixture=fixture_path.name):
                report = json.loads(read_source_text(fixture_path))
                errors = sorted(
                    validator_for(report).iter_errors(report),
                    key=lambda error: list(error.absolute_path),
                )
                self.assertEqual(
                    errors, [],
                    "\n".join(
                        f"{list(error.absolute_path)}: {error.message}" for error in errors
                    ),
                )

    def test_sensitive_identifiers_are_rejected(self) -> None:
        report = json.loads(
            read_source_text(FIXTURE_DIR / "desktop-observed.json")
        )
        unsafe = copy.deepcopy(report)
        unsafe["devices"][0]["identity"]["serial_number"] = "DO-NOT-STORE"
        self.assertFalse(validator_for(report).is_valid(unsafe))

    def test_network_requests_are_forbidden_in_v1(self) -> None:
        report = json.loads(
            read_source_text(FIXTURE_DIR / "desktop-observed.json")
        )
        unsafe = copy.deepcopy(report)
        unsafe["privacy"]["network_upload_performed"] = True
        self.assertFalse(validator_for(report).is_valid(unsafe))
        lookup = copy.deepcopy(report)
        lookup["privacy"]["network_requests_performed"] = True
        self.assertFalse(validator_for(report).is_valid(lookup))

    def test_unknown_is_not_misrepresented_as_failure(self) -> None:
        report = json.loads(
            read_source_text(FIXTURE_DIR / "unknown-incomplete.json")
        )
        device = report["devices"][0]
        self.assertEqual(device["discovery_status"], "unknown")
        self.assertEqual(device["driver"]["status"], "unknown")
        self.assertEqual(device["functional_tests"][0]["status"], "not-run")

    def test_current_schema_pins_its_own_version(self) -> None:
        self.assertEqual(self.schema["properties"]["schema_version"]["const"], "1.1.0")
        frozen = json.loads(read_source_text(FROZEN_SCHEMA_PATH))
        self.assertEqual(frozen["properties"]["schema_version"]["const"], "1.0.0")

    def test_unsupported_versions_are_not_silently_mapped(self) -> None:
        for version in ("9.9.9", "1.0", "", None):
            with self.subTest(version=version):
                with self.assertRaises(ValueError):
                    schema_for({"schema_version": version})


if __name__ == "__main__":
    unittest.main()
