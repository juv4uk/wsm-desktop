# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Lightweight source-tree contract for WSM's future Guix channel.

This is not Guix authentication or a proof of the effective Free dependency
closure. The repository currently keeps all WSM Scheme modules free of imports
from known nonfree namespaces as a conservative source-tree policy. The actual
channel remains the official Guix channel until the owner signs its introduction.
"""

from __future__ import annotations

import re
import sys
import tempfile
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
WSM = ROOT / "wsm"
CHANNELS = ROOT / "channels"
sys.path.insert(0, str(ROOT / "scripts"))

from check_scheme_module_coverage import mask_scheme_non_code  # noqa: E402

DEFINE_MODULE = re.compile(r"\(define-module\s+\(([^)]+)\)")
NONFREE_MODULE = re.compile(
    r"\((?:nonguix|nongnu|linux-nonfree)(?:\s|\))|\bnvidia-driver\b",
    re.IGNORECASE,
)
INTRODUCTION_FORM = re.compile(r"\(introduction\b")


def scheme_forms(code: str, operator: str) -> list[str]:
    """Return balanced forms named by operator from already-masked Scheme code."""
    marker = re.compile(rf"\({re.escape(operator)}(?=\s|\))")
    forms: list[str] = []
    for match in marker.finditer(code):
        depth = 0
        for index in range(match.start(), len(code)):
            if code[index] == "(":
                depth += 1
            elif code[index] == ")":
                depth -= 1
                if depth == 0:
                    forms.append(code[match.start():index + 1])
                    break
    return forms


def introductions_missing_fingerprint(source: str) -> list[str]:
    """List each individual introduction form that omits its own fingerprint."""
    code = mask_scheme_non_code(source)
    missing: list[str] = []
    for index, form in enumerate(scheme_forms(code, "introduction")):
        if not re.search(r"\(\s*openpgp-fingerprint\b", form):
            missing.append(f"introduction[{index}]")
    return missing

def modules_under(root: Path) -> dict[Path, list[str]]:
    """Return declared module names, masking comments/strings first.

    Duplicate names are an error, not a last-writer-wins dictionary update.
    The shared lexical masker is maintained by the module-coverage checker.
    """
    found: dict[Path, list[str]] = {}
    owners: dict[tuple[str, ...], Path] = {}
    for path in sorted(root.rglob("*.scm")):
        code = mask_scheme_non_code(read_source_text(path))
        match = DEFINE_MODULE.search(code)
        if match is None:
            continue
        name = tuple(match.group(1).split())
        previous = owners.get(name)
        if previous is not None:
            raise ValueError(
                f"duplicate Scheme module {name!r}: {previous} and {path}"
            )
        owners[name] = path
        found[path] = list(name)
    return found


def nonfree_module_imports(root: Path) -> dict[str, str]:
    """Find known nonfree module identifiers in executable Scheme source."""
    offenders: dict[str, str] = {}
    for path in sorted(root.rglob("*.scm")):
        code = mask_scheme_non_code(read_source_text(path))
        if NONFREE_MODULE.search(code):
            offenders[path.relative_to(root).as_posix()] = NONFREE_MODULE.pattern
    return offenders


class ChannelContractTests(unittest.TestCase):
    def test_every_wsm_module_is_in_the_wsm_namespace(self) -> None:
        outside = {
            path.relative_to(ROOT).as_posix(): name
            for path, name in modules_under(WSM).items()
            if not name or name[0] != "wsm"
        }
        self.assertEqual(outside, {}, f"modules outside the (wsm ...) namespace: {outside}")

    def test_wsm_source_tree_has_no_known_nonfree_module_imports(self) -> None:
        """A conservative repository-wide source policy, not a Free closure proof."""
        offenders = nonfree_module_imports(WSM)
        self.assertEqual(
            offenders,
            {},
            "known nonfree module imports in WSM Scheme source: " + ", ".join(offenders),
        )

    def test_each_declared_introduction_names_its_own_fingerprint(self) -> None:
        """A syntactic field in one form cannot bless another introduction."""
        missing: dict[str, list[str]] = {}
        for path in sorted(CHANNELS.glob("*.scm")):
            absent = introductions_missing_fingerprint(read_source_text(path))
            if absent:
                missing[path.relative_to(ROOT).as_posix()] = absent
        self.assertEqual(
            missing,
            {},
            f"introduction forms missing their own openpgp-fingerprint: {missing}",
        )

    def test_two_introductions_do_not_share_one_fingerprint_match(self) -> None:
        source = '''
        (channel (introduction
          (make-channel-introduction "first"
            (openpgp-fingerprint "FIRST"))))
        (channel (introduction
          (make-channel-introduction "second")))
        '''
        self.assertEqual(
            introductions_missing_fingerprint(source),
            ["introduction[1]"],
        )

    def test_the_channel_documentation_states_the_trust_model(self) -> None:
        text = read_source_text(CHANNELS / "README.md")
        for phrase in ("introduction", "автентиф", "lock"):
            with self.subTest(phrase=phrase):
                self.assertIn(phrase, text.lower())

    def test_the_scan_finds_real_modules(self) -> None:
        """If lexical masking breaks, tests must not pass vacuously."""
        self.assertGreaterEqual(len(modules_under(WSM)), 2)

    def test_comments_and_strings_cannot_fake_a_module_declaration(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "fake.scm").write_text(
                '; (define-module (wsm fake line))\n'
                '#| (define-module (wsm fake block)) |#\n'
                '(display "(define-module (wsm fake string))")\n',
                encoding="utf-8",
            )
            self.assertEqual(modules_under(root), {})

    def test_comments_and_strings_cannot_fake_a_nonfree_import(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            fake = root / "fake.scm"
            fake.write_text(
                '; (use-modules (nonguix packages nvidia))\n'
                '#| (use-modules (nongnu packages linux)) |#\n'
                '(display "(nvidia-driver)")\n',
                encoding="utf-8",
            )
            self.assertEqual(nonfree_module_imports(root), {})
            fake.write_text(
                '(use-modules (nonguix packages nvidia))\n',
                encoding="utf-8",
            )
            self.assertEqual(len(nonfree_module_imports(root)), 1)

    def test_duplicate_module_declarations_are_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            (root / "one.scm").write_text("(define-module (wsm duplicate))\n")
            (root / "two.scm").write_text("(define-module (wsm duplicate))\n")
            with self.assertRaisesRegex(ValueError, "duplicate Scheme module"):
                modules_under(root)


if __name__ == "__main__":
    unittest.main()
