# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The H170 Free kernel overlay must remain a one-patch upstream derivative."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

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
SCHEME = ROOT / "wsm" / "packages" / "linux-libre.scm"
PATCH = ROOT / "wsm" / "packages" / "patches" / "linux-libre-h170-nouveau-atomic.patch"
MATRIX = ROOT / "docs" / "hardware" / "H170-FIRMWARE-MATRIX.md"


class H170LinuxLibreOverlayTests(unittest.TestCase):
    def test_patch_hunk_line_counts_match_the_unified_diff(self) -> None:
        patch = read_source_text(PATCH).splitlines()
        hunk_re = re.compile(r"^@@ -(?:[0-9]+)(?:,([0-9]+))? \+(?:[0-9]+)(?:,([0-9]+))? @@")
        hunks = [index for index, line in enumerate(patch) if hunk_re.match(line)]
        self.assertTrue(hunks, "the upstream patch must contain unified-diff hunks")
        for position, start in enumerate(hunks):
            match = hunk_re.match(patch[start])
            assert match is not None
            expected_old = int(match.group(1) or "1")
            expected_new = int(match.group(2) or "1")
            end = hunks[position + 1] if position + 1 < len(hunks) else len(patch)
            old_count = 0
            new_count = 0
            for line in patch[start + 1:end]:
                if line == "-- ":
                    break
                if line.startswith(" "):
                    old_count += 1
                    new_count += 1
                elif line.startswith("-"):
                    old_count += 1
                elif line.startswith("+"):
                    new_count += 1
                elif line.startswith("\\"):
                    continue
                else:
                    break
            self.assertEqual(old_count, expected_old, f"old hunk count mismatch at line {start + 1}")
            self.assertEqual(new_count, expected_new, f"new hunk count mismatch at line {start + 1}")

    def test_patch_is_the_upstream_gp107_atomic_modesetting_fix(self) -> None:
        patch = read_source_text(PATCH)
        self.assertIn(
            "From ed7fb901fce31588bd12ab95adc36ebcb51bc8ea ",
            patch,
        )
        self.assertEqual(patch.count("diff --git "), 1)
        self.assertIn("nouveau_mode_config_funcs_atomic", patch)
        self.assertIn("drm_atomic_helper_commit", patch)
        self.assertIn("drm_atomic_helper_check", patch)
        self.assertIn("drm_drv_uses_atomic_modeset(dev)", patch)

    def test_package_inherits_upstream_recipe_and_appends_existing_patches(self) -> None:
        scheme = read_source_text(SCHEME)
        self.assertIn("(inherit linux-libre)", scheme)
        self.assertIn("(inherit (package-source linux-libre))", scheme)
        self.assertIn("(origin-patches (package-source linux-libre))", scheme)
        self.assertIn("(append (origin-patches", scheme)
        self.assertIn('(local-file "patches/linux-libre-h170-nouveau-atomic.patch"', scheme)
        self.assertNotIn("search-path %load-path", scheme)
        self.assertIn('(name "linux-libre-h170")', scheme)

    def test_overlay_does_not_add_proprietary_driver_or_firmware_packages(self) -> None:
        scheme = read_source_text(SCHEME)
        code = "\n".join(line.split(";;", 1)[0] for line in scheme.splitlines()).lower()
        self.assertNotIn("nonguix", code)
        self.assertNotIn("nvidia-firmware", code)
        self.assertNotIn("firmware-nvidia", code)
        self.assertNotIn("nvidia-kernel", code)

    def test_legacy_guix_h170_distribution_workflow_is_retired(self) -> None:
        workflow = ROOT / ".github" / "workflows" / "h170-gp107-release.yml"
        self.assertFalse(workflow.exists(), "the Guix-based H170 publisher must remain retired")

        active_fpc = read_source_text(ROOT / ".github" / "workflows" / "fpc-build.yml")
        self.assertNotIn("guix archive --export", active_fpc)
        self.assertNotIn("guix time-machine", active_fpc)

    def test_documentation_keeps_runtime_and_compute_claims_unproven(self) -> None:
        text = read_source_text(MATRIX).lower()
        self.assertIn("linux-libre-h170", text)
        self.assertIn("не доводить", text)
        self.assertIn("fecs", text)

    def test_the_package_describes_itself_rather_than_inheriting_upstream_text(self) -> None:
        """`guix show linux-libre-h170` must not read as plain upstream linux-libre."""
        scheme = read_source_text(SCHEME)
        self.assertIn("(synopsis ", scheme)
        self.assertIn("(description", scheme)
        self.assertIn("H170 candidate", scheme)
        self.assertIn("ed7fb901fce3", scheme)

    def test_the_description_does_not_claim_what_the_patch_cannot_do(self) -> None:
        scheme = read_source_text(SCHEME)
        # The description is wrapped across lines in the source, so compare it as
        # text rather than as lines.
        flat = " ".join(scheme.split())
        self.assertIn("FECS/GPCCS", flat)
        self.assertIn("not a statement that the kernel boots", flat)


if __name__ == "__main__":
    unittest.main()
