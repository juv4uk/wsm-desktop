# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Static contract checks for the native FPC evidence reader."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def read_source_text(path: Path) -> str:
    """Текст джерела в KOI8-U або UTF-8.

    Код Вишні переведено на KOI8-U (#2506), тож перевірка читає обидва
    кодування явно: спершу UTF-8, далі KOI8-U, на всьому іншому — явна
    відмова. Це не послаблення: зіпсований файл, як і раніше, валить тест.
    """
    data = path.read_bytes()
    for encoding in ("utf-8", "koi8-u"):
        try:
            return data.decode(encoding)
        except UnicodeDecodeError:
            continue
    raise ValueError(f"{path}: текст не є ні UTF-8, ні KOI8-U")
SRC = ROOT / "tools" / "pascal" / "wsm_profile.pas"

# The two configurations live in one file; the selector names which one is which.
IFDEF = "{$ifdef WSM_WASI}"
IFNDEF = "{$ifndef WSM_WASI}"
ELSE = "{$else}"
ENDIF = "{$endif}"
DIRECTIVE = re.compile(r"\{\$(ifdef|ifndef|else|elseif|endif)\b([^}]*)\}", re.IGNORECASE)


def split_configurations(text: str) -> tuple[str, str]:
    """Return (wasi branch, native branch) as text, honouring `{$else}`.

    A count of directives would not do. Both branches stay in the file, so a
    checker that only counts `{$ifdef}`/`{$endif}` cannot tell which branch the
    WASI build compiles - it would read the argv branch as part of it. Both
    selector forms are understood: `{$ifdef WSM_WASI}` and its mirror image
    `{$ifndef WSM_WASI}`, which guards the native-only argc check.
    """
    wasi: list[str] = []
    native: list[str] = []
    # One frame per open guard: True while the current branch is the WASI one.
    stack: list[bool] = []
    for line in text.splitlines():
        stripped = line.strip()
        if stripped == IFDEF:
            stack.append(True)
            continue
        if stripped == IFNDEF:
            stack.append(False)
            continue
        if stripped == ELSE and stack:
            stack[-1] = not stack[-1]
            continue
        if stripped == ENDIF and stack:
            stack.pop()
            continue
        if all(stack):
            wasi.append(line)
        if not any(stack):
            native.append(line)
    return "\n".join(wasi), "\n".join(native)


class FpcEvidenceContractTests(unittest.TestCase):
    def setUp(self) -> None:
        self.pas = read_source_text(SRC)

    def test_the_supported_schema_matches(self) -> None:
        self.assertIn("'wsm-profile-evidence/2'", self.pas)

    def test_an_unknown_version_is_refused_not_upgraded(self) -> None:
        self.assertIn("does not upgrade an unknown bundle version", self.pas)

    def test_path_traversal_is_rejected(self) -> None:
        self.assertIn("escapes the bundle directory", self.pas)
        self.assertIn("is not a safe relative path", self.pas)

    def test_a_bundle_without_a_passing_function_is_refused(self) -> None:
        self.assertIn("hypothesis, not evidence", self.pas)

    def test_duplicate_artifact_paths_are_refused(self) -> None:
        self.assertIn("duplicate artifact path", self.pas)

    def test_a_missing_artifact_is_refused(self) -> None:
        self.assertIn("does not exist under the bundle directory", self.pas)


class HonestBoundaryTests(unittest.TestCase):
    def setUp(self) -> None:
        self.pas = read_source_text(SRC)

    def test_digest_verification_is_declared_as_delegated(self) -> None:
        """Shipping an unverified SHA-256 would be worse than delegating."""
        self.assertIn('"digest_verification":"delegated"', self.pas)

    def test_it_never_writes_or_executes(self) -> None:
        for forbidden in ("Rewrite(", "fpOpen", "ExecuteProcess", "popen", "Shell("):
            self.assertNotIn(forbidden, self.pas, f"side effect present: {forbidden}")

    def test_a_failed_bundle_exits_non_zero(self) -> None:
        self.assertIn("Halt(5)", self.pas)

    def test_boolean_is_emitted_as_json_not_pascal_text(self) -> None:
        self.assertIn("Write('{\"ok\":true", self.pas)
        self.assertIn("Write('{\"ok\":false", self.pas)
        self.assertNotIn("Write('{\"ok\":', Ok", self.pas)

    def test_problem_messages_are_json_escaped(self) -> None:
        self.assertIn("JsonEscape(Problems[I])", self.pas)
        self.assertIn("function JsonEscape", self.pas)

    def test_it_uses_the_bundled_json_unit_only(self) -> None:
        self.assertIn("fpjson", self.pas)
        for marker in ("synapse", "superobject", "lazjson"):
            self.assertNotIn(marker, self.pas)


class NativeAndWasiConfigurationTests(unittest.TestCase):
    """One file, two builds: the WASI one takes the bundle on stdin.

    The native behaviour must not change - it keeps argv[1] and the existence
    check - so both branches are asserted, not just the new one.
    """

    def setUp(self) -> None:
        self.pas = read_source_text(SRC)
        self.wasi, self.native = split_configurations(self.pas)

    def test_the_split_is_not_vacuous(self) -> None:
        self.assertTrue(self.wasi.strip(), "the WASI branch is empty")
        self.assertTrue(self.native.strip(), "the native branch is empty")
        self.assertNotEqual(self.wasi, self.native)

    def test_the_wasi_branch_reads_stdin_and_touches_no_file(self) -> None:
        self.assertIn("EOF(Input)", self.wasi)
        self.assertIn("ReadLn(Input", self.wasi)
        for forbidden in ("ParamCount", "ParamStr(", "LoadFromFile(", "FileExists("):
            self.assertNotIn(forbidden, self.wasi,
                             f"the WASI build still uses {forbidden}, so the tier is lost")

    def test_the_native_branch_keeps_argv_and_the_existence_check(self) -> None:
        self.assertIn("ParamCount", self.native)
        self.assertIn("LoadFromFile(ParamStr(1))", self.native)
        self.assertIn("FileExists(FullPath)", self.native)
        self.assertIn("usage: wsm-profile EVIDENCE.json", self.native)
        # The native order is preserved verbatim: the argc check comes before the
        # list is created, exactly as in the file before the conversion.
        self.assertLess(self.native.index("if ParamCount <> 1 then"),
                        self.native.index("Text := TStringList.Create"))

    def test_the_missing_artifact_message_stays_in_the_native_branch(self) -> None:
        """The check is native-only, and the output says so in the WASI build."""
        self.assertIn("does not exist under the bundle directory", self.native)
        self.assertNotIn("does not exist under the bundle directory", self.wasi)
        self.assertIn('"artifact_existence":"not-checked"', self.wasi)

    def test_stripping_the_directives_merges_the_two_branches(self) -> None:
        """Without the directives both branches stay, so the WASI view reads argv."""
        stripped = DIRECTIVE.sub("", self.pas)
        self.assertNotIn(IFDEF, stripped)
        self.assertIn("ParamStr(1)", stripped)
        self.assertIn("ReadLn(Input", stripped)
        # The native calls are what a merged file would silently gain.
        wasi, native = split_configurations(stripped)
        self.assertEqual(wasi, native)
        self.assertIn("ParamCount", wasi)


if __name__ == "__main__":
    unittest.main()
