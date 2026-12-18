# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The retired Python product runtime must not return beside the FPC system."""

from __future__ import annotations

import unittest
from pathlib import Path
import sys
sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'scripts'))
from check_scheme_syntax import read_source

ROOT = Path(__file__).resolve().parents[1]

LEGACY_PATHS = (
    "wsm_install",
    "wsm_hwcheck",
    "wsm_perf",
    "wsm_apply_runner.py",
    "wsm/packages/wsm.scm",
    "scripts/wsm-apply.sh",
    "scripts/wsm-hwcheck.sh",
    "scripts/wsm-install-live.sh",
    "scripts/wsm-install.sh",
    "scripts/wsm_hardware_check.py",
    "scripts/bench_installer_startup.py",
    "scripts/collect_boot_profile.py",
    "scripts/measure_baseline.py",
    "scripts/check_profile_evidence.py",
    "scripts/draft_profile_evidence.py",
)

FPC_SOURCES = (
    "tools/pascal/wsm_hwcheck.pas",
    "tools/pascal/wsm_classify.pas",
    "tools/pascal/wsm_partition.pas",
    "tools/pascal/wsm_preflight.pas",
    "tools/pascal/wsm_profile.pas",
    "tools/pascal/wsm_install.pas",
)

class RuntimeRetirementTests(unittest.TestCase):
    def test_legacy_product_runtime_is_absent(self) -> None:
        present = [path for path in LEGACY_PATHS if (ROOT / path).exists()]
        self.assertEqual(present, [], f"retired runtime paths returned: {present}")

    def test_fpc_programs_remain_the_native_implementations(self) -> None:
        missing = [path for path in FPC_SOURCES if not (ROOT / path).is_file()]
        self.assertEqual(missing, [], f"FPC source files missing: {missing}")

    def test_make_check_has_no_retired_python_product_targets(self) -> None:
        makefile =read_source( (ROOT / "Makefile"))
        aggregate = next(line for line in makefile.splitlines() if line.startswith("check:"))
        for target in ("check-isa", "check-artifact-versions", "check-profile-evidence"):
            self.assertNotIn(target, aggregate)
        self.assertIn("check-no-legacy-python-runtime", aggregate)

    def test_native_fpc_and_bazar_sources_remain(self) -> None:
        self.assertTrue((ROOT / "tools" / "pascal" / "bazar_manager.pas").is_file())
        makefile =read_source( (ROOT / "tools" / "pascal" / "Makefile"))
        self.assertIn("bazar", makefile)
        package = (ROOT / "wsm" / "packages" / "fpc-read_source(tools.scm"))
        self.assertNotIn("python-build-system", package)

if __name__ == "__main__":
    unittest.main()
