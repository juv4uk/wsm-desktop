# SPDX-License-Identifier: LicenseRef-Volnist
"""Cuirass definitions must match pinned Guix and fail closed pre-Phase-B."""

from __future__ import annotations

import re
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

import check_scheme_syntax as checker  # noqa: E402

SPECS = ROOT / "ci" / "cuirass" / "specs.scm"
IMAGES = ROOT / "ci" / "cuirass" / "images.scm"
SERVICE = ROOT / "ci" / "cuirass" / "service.scm"
DOC = ROOT / "docs" / "CUIRASS.md"
WORKFLOW = ROOT / ".github" / "workflows" / "guix-profile-evaluation.yml"


def code_only(text: str) -> str:
    """Remove Scheme line comments before checking executable policy."""
    return "\n".join(line.split(";", 1)[0] for line in text.splitlines())


class CuirassTests(unittest.TestCase):
    def test_scheme_files_pass_the_shared_syntax_checker(self) -> None:
        for path in (SPECS, IMAGES, SERVICE):
            checker.scan(path, path.read_text(encoding="utf-8"))

    def test_specification_is_one_custom_iso_job(self) -> None:
        code = code_only(SPECS.read_text(encoding="utf-8"))
        self.assertIn("(use-modules (cuirass specification)", code)
        self.assertIn("(guix channels)", code)
        self.assertIn("(build '(custom (ci cuirass images)))", code)
        self.assertNotIn("(build '(channels wsm))", code)
        self.assertNotIn("wsm-tools", code)
        self.assertEqual(code.count("(specification"), 1)

    def test_service_captures_cuirass_and_guix_module_extensions(self) -> None:
        code = code_only(SERVICE.read_text(encoding="utf-8"))
        self.assertIn("(gnu packages ci)", code)
        self.assertIn("(gnu packages package-management)", code)
        self.assertIn("(with-extensions (list cuirass guix)", code)
        self.assertIn("#~(load #$%wsm-cuirass-specs-file)", code)

    def test_specs_fail_closed_before_channel_phase_b(self) -> None:
        text = SPECS.read_text(encoding="utf-8")
        code = code_only(text)
        self.assertIn("NOT_REGISTERABLE", text)
        self.assertIn("OWNER_SIGNED_WSM_COMMIT_REQUIRED", code)
        self.assertNotIn('(branch "main")', code)
        self.assertNotIn("--disable-authentication", code)

    def test_official_guix_channel_is_pinned_and_introduced(self) -> None:
        text = SPECS.read_text(encoding="utf-8")
        lock = (ROOT / "channels.lock.scm").read_text(encoding="utf-8")
        match = re.search(r'\(commit "([0-9a-f]{40})"\)', lock)
        self.assertIsNotNone(match)
        self.assertIn(f'"{match.group(1)}"', text)
        self.assertIn("make-channel-introduction", text)

    def test_custom_module_path_and_selector_match(self) -> None:
        spec = code_only(SPECS.read_text(encoding="utf-8"))
        module = code_only(IMAGES.read_text(encoding="utf-8"))
        self.assertIn("(define-module (ci cuirass images)", module)
        self.assertIn("(build '(custom (ci cuirass images)))", spec)

    def test_custom_job_uses_pinned_iso_job_api(self) -> None:
        code = code_only(IMAGES.read_text(encoding="utf-8"))
        self.assertIn("(gnu ci)", code)
        self.assertIn("(gnu system image)", code)
        self.assertIn("(arguments->systems arguments)", code)
        self.assertIn("(image-with-os iso9660-image os)", code)
        self.assertIn("(image->job store image", code)
        self.assertIn('#:name "wsm-live-minimal-image"', code)
        self.assertNotIn("efi-disk-image", code)
        self.assertNotIn("system-image", code)
        self.assertNotIn("derivation->job", code)

    def test_image_job_is_limited_to_the_declared_release_architecture(self) -> None:
        code = code_only(IMAGES.read_text(encoding="utf-8"))
        self.assertIn('(define %wsm-image-system "x86_64-linux")', code)

    def test_profile_is_loaded_from_the_checked_out_channel(self) -> None:
        code = code_only(IMAGES.read_text(encoding="utf-8"))
        self.assertIn('search-path %load-path "systems/live-minimal.scm"', code)
        self.assertIn("(primitive-load profile)", code)

    def test_host_service_uses_pinned_api_and_store_input(self) -> None:
        code = code_only(SERVICE.read_text(encoding="utf-8"))
        self.assertIn("(gnu services cuirass)", code)
        self.assertNotIn("(gnu services ci)", code)
        self.assertIn('(local-file "ci/cuirass/specs.scm"', code)
        self.assertIn("#~(load #$%wsm-cuirass-specs-file)", code)
        self.assertIn('(host "localhost")', code)
        self.assertIn("(port 8081)", code)
        self.assertNotIn("use-substitutes?", code)

    def test_guix_workflow_runs_for_cuirass_changes(self) -> None:
        text = WORKFLOW.read_text(encoding="utf-8")
        for path in (
            '"ci/cuirass/**/*.scm"',
            '"tests/test_cuirass_specs.py"',
            '"docs/CUIRASS.md"',
        ):
            self.assertIn(path, text)

    def test_document_preserves_historical_build_and_publication_boundaries(self) -> None:
        text = DOC.read_text(encoding="utf-8")
        lowered = text.lower()
        self.assertIn("not_registerable", lowered)
        self.assertIn("385.0 mib", lowered)
        self.assertIn("j31f07cbvycl9a4byfz9mp2d52vhk8rm", lowered)
        self.assertIn("guix publish", lowered)
        self.assertIn("не завантажує образ", lowered)
        self.assertIn("не перевіряє інсталятор", lowered)


if __name__ == "__main__":
    unittest.main()
