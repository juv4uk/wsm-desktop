# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Repository documentation checks."""

import subprocess
import sys
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def read_text(path: Path) -> str:
    """Чита╓ текст документа в KOI8-U або UTF-8.

    Документи Вишн╕ переходять на KOI8-U (#2506), ╕ перев╕рка не ма╓
    вгадувати кодування через локаль чи тихо падати: пробу╓мо р╕вно два
    в╕дом╕ кодування, а на всьому ╕ншому - явна в╕дмова.
    """
    data = path.read_bytes()
    for encoding in ("utf-8", "koi8-u"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise ValueError(f"{path}: текст не ╓ н╕ UTF-8, н╕ KOI8-U")
sys.path.insert(0, str(ROOT / "scripts"))

import check_docs  # noqa: E402


class DocumentationTests(unittest.TestCase):
    def test_internal_markdown_links(self) -> None:
        result = subprocess.run(
            [sys.executable, str(ROOT / "scripts" / "check_docs.py")],
            cwd=ROOT,
            check=False,
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


class CanonicalDocumentationLanguageGateTests(unittest.TestCase):
    """A document under docs/ is Ukrainian, or it is a *.en.md translation."""

    def test_ukrainian_document_is_dominant(self) -> None:
        text = (
            "Це укра╖нський текст ╕з техн╕чними терм╕нами: sysfs, EDID, guix graph. "
            "В╕н м╕стить багато латинських сл╕в, але все одно ╓ укра╖нським."
        )
        self.assertTrue(check_docs.is_ukrainian_dominant(text))

    def test_english_document_is_not_dominant(self) -> None:
        text = (
            "This document is written in English and mentions sysfs, EDID and guix "
            "graph, with almost no Cyrillic at all."
        )
        self.assertFalse(check_docs.is_ukrainian_dominant(text))

    def test_symbol_only_document_is_not_judged(self) -> None:
        self.assertTrue(check_docs.is_ukrainian_dominant("|---|---|\n| 1 | 2 |\n"))

    def test_every_canonical_document_passes_the_rule(self) -> None:
        self.assertEqual(check_docs.check_docs_language(), [])


class LicenseTranslationMappingTests(unittest.TestCase):
    """Канон╕чний текст л╕ценз╕╖ лежить у LICENSE без розширення, ╕ в╕н ма╓ лишатися там."""

    def test_license_explainer_maps_to_extensionless_license(self) -> None:
        self.assertEqual(check_docs.canonical_of(ROOT / "LICENSE.uk.md"), ROOT / "LICENSE")
        self.assertEqual(check_docs.canonical_of(ROOT / "LICENSE.en.md"), ROOT / "LICENSE")

    def test_other_translations_still_map_to_md(self) -> None:
        self.assertEqual(
            check_docs.canonical_of(ROOT / "docs" / "X.uk.md"), ROOT / "docs" / "X.md"
        )
        self.assertIsNone(check_docs.canonical_of(ROOT / "README.md"))

    def test_canonical_license_file_exists(self) -> None:
        self.assertTrue((ROOT / "LICENSE").is_file())


class InstallerDocumentationPolicyTests(unittest.TestCase):
    def test_installer_doc_requires_three_selectable_frontends(self) -> None:
        document = read_text(ROOT / "docs" / "INSTALLER.md")
        self.assertIn("wsm-install-live", document)
        self.assertIn("Консольний CLI", document)
        self.assertIn("Псевдограф╕чний TUI", document)
        self.assertIn("Граф╕чний Calamares", document)
        self.assertIn("WSM Installer Selector", document)
        self.assertIn("Основний ун╕версальний Live Installer", document)
        self.assertIn("Ц╕льовий workflow граф╕чного Calamares", document)
        self.assertIn("У поточних RC APPLY вимкнено", document)
        self.assertNotIn("Calamares - deprioritized/reference-only", document)


class DocumentationEntryPointLanguageTests(unittest.TestCase):
    def test_ukrainian_detection(self) -> None:
        self.assertTrue(
            check_docs.is_ukrainian(
                "Внесок у WSM Desktop. Дяку╓мо за ╕нтерес до про╓кту; "
                "найц╕нн╕ший внесок зараз - перев╕рюван╕ техн╕чн╕ досл╕дження."
            )
        )
        self.assertFalse(check_docs.is_ukrainian("Contributing to WSM Desktop"))

    def test_ukrainian_detection_rejects_a_mixed_heading(self) -> None:
        # A short heading dominated by a proper name is not a Ukrainian document.
        # Pinning the boundary keeps a future relaxation visible as a decision.
        self.assertFalse(check_docs.is_ukrainian("Внесок у WSM Desktop"))

    def test_ukrainian_detection_tolerates_technical_terms(self) -> None:
        body = "Документац╕я ведеться укра╖нською; терм╕ни Guix, Nix ╕ Calamares не переклада╓мо. " * 10
        self.assertTrue(check_docs.is_ukrainian(body))

    def test_english_text_with_a_ukrainian_fragment_is_not_ukrainian(self) -> None:
        english = (
            "This is the English documentation for setup, contribution, and security. " * 4
            + "Укра╖нська"
        )
        self.assertFalse(check_docs.is_ukrainian(english))

    def test_canonical_entry_points_are_dominantly_ukrainian(self) -> None:
        for relative in check_docs.ENTRY_POINT_DOCUMENTS:
            with self.subTest(path=relative):
                content = read_text(ROOT / relative)
                self.assertTrue(check_docs.is_ukrainian(content))

    def test_translation_counterpart(self) -> None:
        self.assertEqual(
            check_docs.canonical_of(Path("docs/ETHICS.en.md")),
            Path("docs/ETHICS.md"),
        )
        self.assertEqual(
            check_docs.canonical_of(Path("CONTRIBUTING.en.md")),
            Path("CONTRIBUTING.md"),
        )
        self.assertIsNone(check_docs.canonical_of(Path("CONTRIBUTING.md")))


if __name__ == "__main__":
    unittest.main()
