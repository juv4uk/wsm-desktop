# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The retired Python product runtime must not return beside the FPC system."""

from __future__ import annotations

import unittest
from pathlib import Path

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

    def test_bazar_package_is_the_fpc_package_definition(self) -> None:
        package = ROOT / "wsm" / "packages" / "fpc-tools.scm"
        self.assertTrue(package.is_file())
        text = package.read_text(encoding="utf-8")
        self.assertIn("fpc-tools", text)
        self.assertNotIn("python-build-system", text)

if __name__ == "__main__":
    unittest.main()
