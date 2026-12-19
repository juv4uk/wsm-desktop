# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The old Guix substitute publisher is retired; Bazar owns package validation."""

from pathlib import Path
import unittest


def _wsm_text(path):
    """Читає текст так, як він лежить у дереві: JSON і YAML - UTF-8 (їхні
    специфікації іншого не знають), решта джерел - KOI8-U або UTF-8."""
    path = __import__("pathlib").Path(path)
    raw = path.read_bytes()
    try:
        return raw.decode("utf-8")
    except UnicodeDecodeError:
        return raw.decode("koi8-u")

ROOT = Path(__file__).resolve().parents[1]
LEGACY = ROOT / ".github" / "workflows" / "substitutes.yml"
BAZAR = ROOT / ".github" / "workflows" / "bazar.yml"


class BazarWorkflowRetirementTests(unittest.TestCase):
    def test_guix_substitute_publisher_is_not_active(self) -> None:
        self.assertFalse(LEGACY.exists(), "Guix substitute publisher must be retired")

    def test_bazar_is_the_active_package_verification_job(self) -> None:
        text = _wsm_text(BAZAR)
        self.assertIn("name: Bazar", text)
        self.assertIn("Build and test Bazar with FPC 3.2.2", text)
        self.assertIn("make -C tools/pascal bazar", text)
        self.assertIn("tools/pascal/bazar test", text)
        self.assertIn("make -C tools/pascal bazar-nar-selftest", text)
        self.assertIn("make -C tools/pascal bazar-trust-selftest", text)
        self.assertIn("make -C ui build/packages-selftest", text)

    def test_bazar_does_not_create_guix_store_users_or_daemon(self) -> None:
        text = _wsm_text(BAZAR)
        for forbidden in (
            "guix-daemon",
            "guix publish",
            "guix time-machine",
            "guixbuilder",
            "apt-get install -y guix",
        ):
            self.assertNotIn(forbidden, text)


if __name__ == "__main__":
    unittest.main()
