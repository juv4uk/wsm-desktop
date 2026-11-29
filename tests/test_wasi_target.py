# SPDX-License-Identifier: LicenseRef-Volnist
"""The WASI target must exist, be opt-in, and use the name upstream actually has."""

from __future__ import annotations

import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MAKE = ROOT / "tools" / "pascal" / "Makefile"
DOC = ROOT / "docs" / "WASI.md"


class TargetTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = MAKE.read_text(encoding="utf-8")

    def test_the_target_is_wasip1_not_wasi(self) -> None:
        """Upstream renamed it in 2025; `-T wasi` fails with 'doesn't support'."""
        self.assertIn("-Twasip1", self.text)
        self.assertNotIn("-Twasi ", self.text)

    def test_the_cross_compiler_is_named(self) -> None:
        self.assertIn("ppcrosswasm32", self.text)

    def test_wasi_is_not_part_of_the_default_build(self) -> None:
        """A host without the cross compiler must still build the installer."""
        line = [l for l in self.text.splitlines() if l.startswith("all:")][0]
        self.assertNotIn("wasi", line.lower())

    def test_the_default_build_still_names_all_six(self) -> None:
        for tool in ("wsm-hwcheck", "wsm-classify", "wsm-partition",
                     "wsm-profile", "wsm-preflight", "wsm-install"):
            self.assertIn(tool, self.text)

    def test_clean_removes_both_outputs(self) -> None:
        clean = [l for l in self.text.splitlines() if "rm -f" in l][0]
        self.assertIn("$(WASITARGETS)", clean)
        self.assertIn("$(TARGETS)", clean)

    def test_make_dry_run_expands_the_five_real_source_files(self) -> None:
        """The WASI target must use underscore-named Pascal sources, not binary names."""
        result = subprocess.run(
            ["make", "--dry-run", "-C", str(MAKE.parent), "wasi"],
            check=False,
            capture_output=True,
            text=True,
            timeout=30,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        commands = [line for line in result.stdout.splitlines() if "ppcrosswasm32" in line]
        self.assertEqual(len(commands), 5, result.stdout)
        for source in (
            "wsm_hwcheck.pas", "wsm_classify.pas", "wsm_partition.pas",
            "wsm_profile.pas", "wsm_preflight.pas",
        ):
            with self.subTest(source=source):
                self.assertTrue(any(source in line for line in commands), result.stdout)
        self.assertNotIn("wsm_install.pas", result.stdout)

    def test_wasi_target_excludes_the_process_spawning_frontend(self) -> None:
        """wsm-install uses TProcess; WASI has no process-spawn capability."""
        self.assertIn("WASI_PROGRAMS = $(filter-out wsm-install,$(TARGETS))", self.text)
        self.assertIn("WASITARGETS = $(WASI_PROGRAMS:%=%.wasm)", self.text)
        self.assertIn("wsm-install", self.text.split("TARGETS =", 1)[1].splitlines()[0])


class DocumentationTests(unittest.TestCase):
    def setUp(self) -> None:
        self.text = DOC.read_text(encoding="utf-8")

    def test_it_states_the_version_requirement(self) -> None:
        self.assertIn("3.3.1", self.text)

    def test_it_states_what_wasi_does_not_solve(self) -> None:
        """sysfs and process spawning are the two real limits."""
        self.assertIn("Читання sysfs", self.text)
        self.assertIn("Запуск інших програм", self.text)

    def test_it_admits_the_build_never_ran(self) -> None:
        self.assertIn("збірка не запускалася", self.text.lower())

    def test_it_names_the_guix_version_blocker(self) -> None:
        """Guix ships 3.2.2, which has no WASI backend at all."""
        self.assertIn("3.2.2", self.text)
        self.assertIn("3.3.1", self.text)

    def test_the_shared_runtime_is_named(self) -> None:
        """The ecosystem settled on Wasmtime 51.0.0; leaving it open blocks the proof."""
        self.assertIn("Wasmtime 51.0.0", self.text)

    def test_naming_the_runtime_does_not_claim_the_proof(self) -> None:
        self.assertIn("доказу ще немає", self.text.lower())

    def test_no_package_with_a_placeholder_hash_is_shipped(self) -> None:
        """A zero hash passes the length check and carries nothing."""
        package = ROOT / "wsm" / "packages" / "fpc-wasi.scm"
        if package.exists():
            self.assertNotIn("0000000000000000", package.read_text(encoding="utf-8"))

    def test_smoke_example_uses_equals_for_option_like_program_arguments(self) -> None:
        """argparse must not mistake a module flag such as --disk for its own option."""
        self.assertIn("--arg=--disk", self.text)
        self.assertNotIn("--arg --disk", self.text)


if __name__ == "__main__":
    unittest.main()
