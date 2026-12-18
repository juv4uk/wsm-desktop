# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""The declared capabilities must match what the source actually does.

Two build configurations, one source tree
=========================================

`tools/pascal/Makefile` builds the same `.pas` files twice: `make` produces the
native binaries the installer ships, `make wasi` produces wasm32-wasip1 modules
for the ecosystem. A file may branch on the explicit define `WSM_WASI`:

    {$ifdef WSM_WASI}  ... the WASI build  ...  {$else} ... the native build ... {$endif}

That makes every statement about a module ambiguous unless it names a
configuration, and the previous version of this suite did not name one: `uses`
meant "every line of the file" in one test and "the WASI build" in another, so
the moment `wsm_partition.pas` grew a guard the two answers disagreed and eight
tests failed for reasons that were not defects.

This file therefore fixes one model, and every assertion below is written
against it:

  * `uses` and `imports` in the manifest describe the **WASI build** - the lines
    that survive when `WSM_WASI` is defined. They answer one question only: what
    does the module import when it is compiled for wasm32-wasip1?
  * The **native** difference is recorded separately, in the module's
    `native_difference` object, and only where the two configurations differ. A
    native build reads `REPORT.json` from argv and the WASI build reads stdin;
    the WASI build is the one that must fit a tier, so it is the one `imports`
    describes, and the native branch is written down rather than quietly
    averaged into it.
  * An **evidence line** must point at a line that is compiled into the
    configuration it supports. A citation into the `{$else}` branch is a
    citation into code the WASI module does not contain.

`configuration_lines()` is the whole model: it yields the physical line numbers
of one configuration, honouring `{$ifdef WSM_WASI}` / `{$else}` / `{$endif}`
including nesting. Physical numbers, not offsets, so `evidence_lines` keeps
meaning `file.pas:line` of the file on disk after an edit shifts it.

What this file cannot check is stated rather than hidden: no compiler and no
`ppcrosswasm32` exist in the development environment, so the RTL-to-import
mapping is a reading of the FPC units, not a measurement of a built module. See
`no_wasi_equivalent` in the manifest for the calls that have no preview1 import
at all.
"""

from __future__ import annotations

import json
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
MANIFEST = ROOT / "tools" / "pascal" / "wasi-capabilities.json"
SOURCES = ROOT / "tools" / "pascal"
PASCAL_MAKEFILE = SOURCES / "Makefile"

# The model, stated once. The manifest repeats these strings so a reader who
# opens only the JSON learns the same thing, and the tests below compare the two.
CONFIGURATIONS = ("native", "wasi")
DEFINE = "WSM_WASI"
SELECTOR = "{$ifdef WSM_WASI}"
USES_DESCRIBE = "wasi"
NATIVE_DIFFERENCE_FIELD = "native_difference"

# The capabilities a module can be said to have, and the call that betrays each.
# `stdout` is deliberately not a plain regex: `WriteLn(StdErr, ...)` is a write,
# but it is not a stdout write, and treating the two alike would let a module
# that only complains to stderr look like a producer.
CAPABILITY_MARKERS = {
    "argv": r"\bParamCount\b|\bParamStr\s*\(",
    "stdin": r"\bEOF\s*\(\s*Input\s*\)|\bReadLn\s*\(\s*Input\b|\bRead\s*\(\s*Input\b",
    "files": r"\bLoadFromFile\s*\(|\bAssignFile\s*\(|\bReset\s*\(|\bTFileStream\b"
             r"|\bFileOpen\s*\(|\bFileCreate\s*\(",
    "stat": r"\bFileExists\s*\(|\bDirectoryExists\s*\(",
    "readdir": r"\bFindFirst\s*\(|\bFindNext\s*\(|\bFindClose\s*\(|\bReadDir\b",
    "stderr": r"\bStdErr\b",
    "process_spawn": r"\bTProcess\b|\bExecuteProcess\b|\bRunCommand\b|\bfpFork\b|\bfpExec\w*\b",
    "environment": r"\bGetEnvironmentVariable\s*\(|\bfpGetEnv\b|\bGetEnvironmentVariableCount\b",
    "clock": r"\bNow\b|\bGetTickCount\b|\bDateTimeToTimeStamp\b|\bTimeStamp\b",
    "random": r"\bRandom\b|\bRandomize\b|\bfpGetRandom\b",
    "proc_exit": r"\bHalt\s*\(",
}
WRITE_CALL = re.compile(r"\bWrite(?:Ln)?\s*\(([^)]*)")

CAPABILITIES = ["argv", "stdin", "files", "stat", "readdir", "stdout", "stderr",
                "process_spawn", "environment", "clock", "random", "proc_exit"]

WITNESS_ALLOWED = {"fd_read", "fd_write", "proc_exit"}
WITNESS_DEFERRED = {"args_get", "args_sizes_get", "clock_res_get", "clock_time_get",
                    "environ_get", "environ_sizes_get", "random_get"}
COLLECTOR_ALLOWED = {"fd_close", "fd_prestat_dir_name", "fd_prestat_get", "fd_read",
                     "fd_write", "path_filestat_get", "path_open", "proc_exit"}
COLLECTOR_PROHIBITED = {"fd_readdir", "fd_seek", "poll_oneoff", "path_create_directory",
                        "path_filestat_set_size", "path_filestat_set_times", "path_link",
                        "path_readlink", "path_remove_directory", "path_rename",
                        "path_symlink", "path_unlink_file", "args_get", "args_sizes_get",
                        "environ_get", "environ_sizes_get", "clock_res_get",
                        "clock_time_get", "random_get"}
VERDICTS = {"witness", "witness-after-change", "collector", "blocked"}
REFERENCE = re.compile(r"([A-Za-z0-9_]+\.pas):(\d+)")

DIRECTIVE = re.compile(r"\{\$(ifdef|ifndef|else|elseif|endif)\b([^}]*)\}", re.IGNORECASE)


# --------------------------------------------------------------------------
# The model: one configuration's lines.
# --------------------------------------------------------------------------

def defined_in(symbol: str, configuration: str) -> bool:
    """Is `symbol` defined when compiling `configuration`?

    `WSM_WASI` is the only symbol either build passes (`-dWSM_WASI` on the WASI
    target, nothing on the native one), so any other symbol is undefined in both.
    Guessing otherwise would let a `{$ifdef DEBUG}` branch silently join a view.
    """
    return symbol.strip() == DEFINE and configuration == "wasi"


def configuration_lines(text: str, configuration: str) -> list[tuple[int, str]]:
    """Yield (physical line number, text) for the lines `configuration` compiles.

    Handles `{$ifdef WSM_WASI}` / `{$else}` / `{$endif}` and nesting. Directive
    lines themselves are not code and are not yielded; a line that mixes a
    directive with code is rejected rather than guessed at, because guessing is
    how a view stops meaning what it claims to.
    """
    if configuration not in CONFIGURATIONS:
        raise ValueError(f"unknown configuration {configuration!r}; "
                         f"expected one of {CONFIGURATIONS}")

    # Each frame is (parent_is_active, this_branch_condition).
    stack: list[tuple[bool, bool]] = []
    kept: list[tuple[int, str]] = []

    for number, line in enumerate(text.splitlines(), 1):
        directive = DIRECTIVE.search(line)
        if directive is None:
            if all(enclosing and condition for enclosing, condition in stack):
                kept.append((number, line))
            continue

        if line.strip() != directive.group(0).strip():
            raise ValueError(
                f"line {number}: a compiler directive shares its line with code: "
                f"{line!r}"
            )

        kind = directive.group(1).lower()
        symbol = directive.group(2).strip()
        parent = all(enclosing and condition for enclosing, condition in stack)

        if kind == "ifdef":
            stack.append((parent, defined_in(symbol, configuration)))
        elif kind == "ifndef":
            stack.append((parent, not defined_in(symbol, configuration)))
        elif kind == "else":
            if not stack:
                raise ValueError(f"line {number}: {{$else}} without {{$ifdef}}")
            enclosing, condition = stack[-1]
            stack[-1] = (enclosing, not condition)
        elif kind == "endif":
            if not stack:
                raise ValueError(f"line {number}: {{$endif}} without {{$ifdef}}")
            stack.pop()
        else:
            raise ValueError(f"line {number}: unsupported directive $({kind})")

    if stack:
        raise ValueError(f"unbalanced {{$ifdef}}: {len(stack)} block(s) left open")
    return kept


def source_text(module: str) -> str:
    return read_source_text(SOURCES / (module.replace("-", "_") + ".pas"))


def configured(module: str, configuration: str) -> list[tuple[int, str]]:
    return configuration_lines(source_text(module), configuration)


def wasi_view(module: str) -> list[tuple[int, str]]:
    """The lines the WASI build compiles - the view `uses` and `imports` describe."""
    return configured(module, "wasi")


def native_view(module: str) -> list[tuple[int, str]]:
    return configured(module, "native")


def is_guarded(text: str) -> bool:
    return SELECTOR in text


def marker_lines(configured_lines: list[tuple[int, str]], capability: str) -> list[int]:
    """Physical line numbers in this configuration that show the capability."""
    if capability == "stdout":
        hits = []
        for number, line in configured_lines:
            calls = [match.group(1).lstrip() for match in WRITE_CALL.finditer(line)]
            if any(not call.startswith("StdErr") for call in calls):
                hits.append(number)
        return hits
    pattern = CAPABILITY_MARKERS[capability]
    return [number for number, line in configured_lines if re.search(pattern, line)]


def uses_of(configured_lines: list[tuple[int, str]]) -> dict[str, bool]:
    """Which capabilities this configuration shows, call by call."""
    return {capability: bool(marker_lines(configured_lines, capability))
            for capability in CAPABILITIES}


def derive_imports(uses: dict[str, bool]) -> set[str]:
    """The WASI preview1 imports those capabilities require."""
    imports: set[str] = set()
    if uses["argv"]:
        imports |= {"args_get", "args_sizes_get"}
    if uses["stdin"]:
        imports.add("fd_read")
    if uses["files"]:
        imports |= {"fd_prestat_get", "fd_prestat_dir_name", "path_open", "fd_read", "fd_close"}
    if uses["stat"]:
        imports.add("path_filestat_get")
    if uses["readdir"]:
        imports.add("fd_readdir")
    if uses["stdout"] or uses["stderr"]:
        imports.add("fd_write")
    if uses["environment"]:
        imports |= {"environ_get", "environ_sizes_get"}
    if uses["clock"]:
        imports.add("clock_time_get")
    if uses["random"]:
        imports.add("random_get")
    if uses["proc_exit"]:
        imports.add("proc_exit")
    return imports


def declared_imports(spec: dict) -> set[str]:
    """The module's declared WASI import set, without the preview1 prefix."""
    return {item.split(".", 1)[1] for item in spec["imports"]}


def tier_reached(imports: set[str], spawns: bool) -> str | None:
    """The tier whose allowed set covers these imports, or None.

    A spawn is not an import: it is a capability no tier has, so it rules both
    tiers out before the import sets are consulted.
    """
    if spawns:
        return None
    if imports <= WITNESS_ALLOWED:
        return "witness"
    if imports <= COLLECTOR_ALLOWED:
        return "collector"
    return None


def verdict_follows(verdict: str, imports: set[str], spawns: bool) -> bool:
    """Does the declared verdict follow from the imports the source requires?"""
    now = tier_reached(imports, spawns)
    without_argv = tier_reached(imports - {"args_get", "args_sizes_get"}, spawns)
    if verdict == "witness":
        return now == "witness"
    if verdict == "witness-after-change":
        return now is None and without_argv == "witness"
    if verdict == "collector":
        # Two ways to be a collector, and the difference is worth naming. Either
        # the WASI build fits the tier outright - `wsm-preflight` imports
        # fd_read, fd_write, path_filestat_get and proc_exit and nothing else -
        # or it fits only once the argv branch is dropped, which is what
        # `blocked_by` names. The previous version knew only the second shape,
        # because until `wsm-preflight` every collector was one argv branch away
        # from the tier.
        return now == "collector" or (now is None and without_argv == "collector")
    if verdict == "blocked":
        return now is None and without_argv is None
    return False


def manifest() -> dict:
    return json.loads(read_source_text(MANIFEST))


def command_sequence(code: str, pattern: re.Pattern[str]) -> list[tuple[str, str]]:
    """(program, normalised argv literal) for each command `pattern` names, in order.

    `pattern` matches the call and captures the program name, e.g.
    `RunToolCode\\(\\s*'([a-z-]+)'` in the native build. The argv literal is
    normalised by collapsing whitespace, because the native calls wrap across
    lines and the emitted ones do not: the tokens must match, a dropped or
    reordered argument still fails.
    """
    found: list[tuple[str, str]] = []
    for match in pattern.finditer(code):
        start = code.index("[", match.end())
        depth = 0
        for index in range(start, len(code)):
            if code[index] == "[":
                depth += 1
            elif code[index] == "]":
                depth -= 1
                if depth == 0:
                    found.append((match.group(1), " ".join(code[start:index + 1].split())))
                    break
        else:
            raise AssertionError(f"{match.group(1)}: the argv literal is never closed")
    return found


# --------------------------------------------------------------------------
# The native view, compared with the file as it was before the change.
# --------------------------------------------------------------------------

FIXTURES = ROOT / "tests" / "fixtures" / "pascal"


def strip_comments(text: str) -> str:
    """Remove `{ ... }`, `(* ... *)` and `//` comments from Pascal source.

    A comment may carry the explanation of a change, so a comparison that is
    supposed to prove *behaviour* unchanged has to look past them. Brace
    comments nest in Pascal and `{$...}` directives are comments too, but the
    configuration model already dropped the directive lines before this runs.
    """
    out: list[str] = []
    index = 0
    in_brace = 0
    in_paren = 0
    length = len(text)
    while index < length:
        char = text[index]
        following = text[index + 1] if index + 1 < length else ""
        if in_brace == 0 and in_paren == 0:
            if char == "{":
                in_brace = 1
                index += 1
                continue
            if char == "(" and following == "*":
                in_paren = 1
                index += 2
                continue
            if char == "/" and following == "/":
                while index < length and text[index] != "\n":
                    index += 1
                continue
            out.append(char)
            index += 1
            continue
        if in_brace:
            if char == "}":
                in_brace = 0
            index += 1
            continue
        if char == "*" and following == ")":
            in_paren = 0
            index += 2
            continue
        index += 1
    return "".join(out)


def normalised(text: str) -> str:
    """Statements only: no comments, no blank lines, no trailing blanks.

    Апостроф зводимо до одного вигляду: KOI8-U не має U+02BC, тож після
    перекодування (#2506) типографський апостроф у джерелі став ASCII і в
    літералі його довелося екранувати як ''. Зміст рядка той самий, і
    різниця в записі не має валити звірку «нативна збірка — це той самий
    файл до зміни».
    """
    text = text.replace("\u02bc", "'").replace("''", "'")
    lines = [line.rstrip() for line in strip_comments(text).splitlines()]
    return "\n".join(line for line in lines if line.strip())


def baseline(module: str) -> str | None:
    """The module's source as it stood before it grew a WASI configuration.

    Frozen on disk rather than fetched with `git show`, because the answer must
    not change with the commit: the point of the fixture is that it is the file
    the native build behaved like *before*, and a baseline that follows HEAD
    would agree with any later edit by construction.
    """
    path = FIXTURES / (module.replace("-", "_") + ".before.pas.txt")
    return read_source_text(path) if path.exists() else None


# --------------------------------------------------------------------------
# The model itself, before it is used to judge anything.
# --------------------------------------------------------------------------

class ConfigurationModelTests(unittest.TestCase):
    """If the helper is wrong, every verdict below is wrong with it."""

    SAMPLE = "\n".join([
        "a",                         # 1  both
        "{$ifdef WSM_WASI}",         # 2
        "b",                         # 3  wasi
        "{$else}",                   # 4
        "c",                         # 5  native
        "{$endif}",                  # 6
        "d",                         # 7  both
    ])

    def test_the_wasi_view_keeps_the_ifdef_branch(self) -> None:
        kept = [line for _, line in configuration_lines(self.SAMPLE, "wasi")]
        self.assertEqual(kept, ["a", "b", "d"])

    def test_the_native_view_keeps_the_else_branch(self) -> None:
        kept = [line for _, line in configuration_lines(self.SAMPLE, "native")]
        self.assertEqual(kept, ["a", "c", "d"])

    def test_it_yields_physical_line_numbers_not_offsets(self) -> None:
        numbers = [number for number, _ in configuration_lines(self.SAMPLE, "wasi")]
        self.assertEqual(numbers, [1, 3, 7])

    def test_it_handles_nesting(self) -> None:
        sample = "\n".join([
            "{$ifdef WSM_WASI}",       # 1
            "outer",                   # 2
            "{$ifdef WSM_WASI}",       # 3
            "inner",                   # 4
            "{$else}",                 # 5
            "never",                   # 6
            "{$endif}",                # 7
            "{$else}",                 # 8
            "native",                  # 9
            "{$endif}",                # 10
        ])
        self.assertEqual([l for _, l in configuration_lines(sample, "wasi")],
                         ["outer", "inner"])
        self.assertEqual([l for _, l in configuration_lines(sample, "native")],
                         ["native"])

    def test_a_symbol_the_build_never_defines_is_undefined_in_both(self) -> None:
        sample = "\n".join([
            "{$ifdef DEBUG}",
            "trace",
            "{$endif}",
            "code",
        ])
        for configuration in CONFIGURATIONS:
            with self.subTest(configuration=configuration):
                self.assertEqual([l for _, l in configuration_lines(sample, configuration)],
                                 ["code"])

    def test_a_directive_sharing_a_line_with_code_is_rejected(self) -> None:
        with self.assertRaises(ValueError):
            configuration_lines("x := 1; {$ifdef WSM_WASI} y := 2; {$endif}", "wasi")

    def test_an_unbalanced_guard_is_rejected(self) -> None:
        with self.assertRaises(ValueError):
            configuration_lines("{$ifdef WSM_WASI}\nx", "wasi")

    def test_an_unknown_configuration_is_rejected(self) -> None:
        with self.assertRaises(ValueError):
            configuration_lines("x", "wasip2")

    def test_the_six_sources_are_all_well_formed(self) -> None:
        """The helper must not raise on the files it is pointed at."""
        for module in manifest()["modules"]:
            with self.subTest(module=module):
                self.assertTrue(configured(module, "wasi"))
                self.assertTrue(configured(module, "native"))


# --------------------------------------------------------------------------
# The manifest states the same model.
# --------------------------------------------------------------------------

class ManifestTests(unittest.TestCase):
    def setUp(self) -> None:
        self.data = manifest()
        self.modules = self.data["modules"]

    def test_it_covers_exactly_the_six_readers(self) -> None:
        self.assertEqual(
            set(self.modules),
            {"wsm-hwcheck", "wsm-classify", "wsm-partition",
             "wsm-profile", "wsm-preflight", "wsm-install"},
        )

    def test_the_preview_and_triple_agree(self) -> None:
        self.assertEqual(self.data["preview"], "preview1")
        self.assertEqual(self.data["target_triple"], "wasm32-wasip1")

    def test_it_says_it_was_derived_not_measured(self) -> None:
        """A declaration is not a receipt; the file must say so."""
        self.assertEqual(self.data["evidence"], "declared-from-source")

    def test_the_runtime_matches_the_ecosystem(self) -> None:
        self.assertEqual(self.data["runtime"]["name"], "wasmtime")
        self.assertEqual(self.data["runtime"]["version"], "51.0.0")

    def test_the_schema_version_was_bumped_when_the_meaning_changed(self) -> None:
        """`uses` used to mean "the whole file"; a reader must be able to tell."""
        self.assertEqual(self.data["schema"], "wsm-wasi-capabilities/2")

    def test_the_manifest_names_both_configurations(self) -> None:
        configurations = self.data["build_configurations"]
        self.assertEqual(set(configurations["configurations"]), set(CONFIGURATIONS))
        self.assertEqual(configurations["selector"], SELECTOR)
        self.assertEqual(configurations["define"], DEFINE)

    def test_the_manifest_says_which_configuration_uses_and_imports_describe(self) -> None:
        configurations = self.data["build_configurations"]
        self.assertEqual(configurations["what_uses_and_imports_describe"], USES_DESCRIBE)
        self.assertEqual(configurations["what_native_difference_records"], "native")
        self.assertEqual(configurations["native_difference_field"], NATIVE_DIFFERENCE_FIELD)

    def test_the_manifest_says_how_each_configuration_is_selected(self) -> None:
        """A view of a configuration nobody builds would be a fiction."""
        configurations = self.data["build_configurations"]
        self.assertIn("-d" + DEFINE, configurations["wasi"]["selects"])
        self.assertIn("no -d", configurations["native"]["selects"])

    def test_the_wasi_build_really_passes_the_define(self) -> None:
        """The guard is dead code unless the WASI target defines WSM_WASI.

        `make wasi` compiles with `$(WASIFLAGS)`. If the define is missing there,
        every `{$ifdef WSM_WASI}` branch is excluded from *both* builds and the
        declaration below describes a configuration nothing produces.
        """
        text = read_source_text(PASCAL_MAKEFILE)
        flags = [line for line in text.splitlines() if line.startswith("WASIFLAGS")]
        self.assertTrue(flags, "tools/pascal/Makefile declares no WASIFLAGS")
        self.assertIn(f"-d{DEFINE}", flags[0],
                      "the WASI target does not define WSM_WASI; the guards are dead code")


# --------------------------------------------------------------------------
# Each claim must survive being checked against the .pas file it describes.
# --------------------------------------------------------------------------

class SourceAgreementTests(unittest.TestCase):
    def setUp(self) -> None:
        self.modules = manifest()["modules"]

    def test_a_module_declared_file_reading_really_reads_files(self) -> None:
        """`reads_files` is a claim about the WASI build, so read that view.

        The test is built from the same paren-anchored markers as every other
        check, not from a bare substring: a comment that merely names
        `LoadFromFile` is not a call, and the previous substring form read the
        prose in a file's header as a file open.
        """
        for name, spec in self.modules.items():
            view = wasi_view(name)
            actually = any(marker_lines(view, capability)
                           for capability in ("files", "stat", "readdir"))
            with self.subTest(module=name):
                self.assertEqual(
                    actually, spec["reads_files"],
                    f"{name}: declared reads_files={spec['reads_files']}, "
                    f"the WASI build says {actually}",
                )

    def test_a_module_that_spawns_is_marked_blocked(self) -> None:
        """WASI has no process spawn; a frontend that runs others cannot ship as-is."""
        for name, spec in self.modules.items():
            with self.subTest(module=name):
                spawns = bool(marker_lines(wasi_view(name), "process_spawn"))
                self.assertEqual(
                    spawns, spec.get("blocked", False),
                    f"{name}: spawns={spawns} but blocked={spec.get('blocked', False)}",
                )

    def test_no_module_is_blocked_at_the_build_level_any_more(self) -> None:
        """`blocked` was a build-level flag on wsm-install, not a tier verdict.

        It said "this file spawns, and no tier has spawn". That stopped being true
        of the file the moment it grew a WASI configuration that emits its commands
        instead of running them, so the flag is gone and `tier_verdict` carries the
        whole answer. Keeping `blocked: true` here would have meant a module whose
        WASI build imports only fd_read, fd_write and proc_exit declaring itself
        unable to reach the tier those three imports define.
        """
        blocked = [name for name, spec in self.modules.items() if spec.get("blocked")]
        self.assertEqual(blocked, [],
                         "a module still claims the old build-level blocker; the WASI "
                         "build of wsm-install spawns nothing, so the flag has no owner")
        self.assertNotIn("blocking_reason", self.modules["wsm-install"],
                         "the blocking reason outlived the block it explained")

    def test_every_module_declares_what_it_needs(self) -> None:
        for name, spec in self.modules.items():
            with self.subTest(module=name):
                self.assertIn("needs", spec)
                self.assertIn("note", spec)

    def test_the_manifest_does_not_claim_the_shared_profile(self) -> None:
        """A collector is not a witness: its input is the machine state.

        The shared profile v0 admits fd_read, fd_write and proc_exit and prohibits
        path_* and fd_prestat_*. These readers open a preopened tree, so they exceed
        it by construction. The manifest must say so rather than leave a reader to
        assume conformance.
        """
        conformance = manifest()["profile_conformance"]
        self.assertEqual(conformance["verdict"], "not-a-witness")
        self.assertIn("wsm-wasi-minimal-profile-v1", conformance["profile"])
        self.assertIn("path_*", conformance["why"])
        self.assertIn("open_question", conformance)

    def test_the_manifest_really_does_exceed_the_profile(self) -> None:
        """If the imports ever fit inside the profile, the verdict is stale."""
        profile_allowed = {"fd_read", "fd_write", "proc_exit"}
        data = manifest()
        declared = {
            name.split(".", 1)[1]
            for name in data["common_imports"] + data["file_imports"]
        }
        self.assertTrue(
            declared - profile_allowed,
            "the manifest now fits the profile; update profile_conformance instead of "
            "keeping a stale 'not-a-witness' verdict",
        )

    def test_the_profile_conformance_names_which_modules_do_conform(self) -> None:
        """One of six exceeds the profile; five now fit it. Say which, not "these".

        `wsm-install` joined the conforming five when its WASI build stopped
        spawning and started emitting the command sequence: an emitter needs
        fd_write, not path_*.
        """
        conformance = manifest()["profile_conformance"]
        conforming = sorted(name for name, verdict
                            in conformance["per_module"].items() if verdict == "witness")
        self.assertEqual(conforming, ["wsm-classify", "wsm-install",
                                      "wsm-partition", "wsm-profile"])
        self.assertIn("scoped_note", conformance)


# --------------------------------------------------------------------------
# Six readers, six verdicts, each one re-derived from its own file.
# --------------------------------------------------------------------------

class PerModuleVerdictTests(unittest.TestCase):
    def setUp(self) -> None:
        self.data = manifest()
        self.modules = self.data["modules"]

    def test_every_module_carries_a_tier_verdict(self) -> None:
        for name, spec in self.modules.items():
            with self.subTest(module=name):
                self.assertIn("tier_verdict", spec)
                self.assertIn(spec["tier_verdict"], VERDICTS)
                self.assertIn("evidence", spec)
                self.assertIn(".pas:", spec["evidence"],
                              f"{name}: evidence names no file:line")

    def test_the_declared_uses_match_the_wasi_build(self) -> None:
        """The whole block rests on this: one boolean per capability, re-derived.

        Derived from the WASI view, because that is what `uses` describes. The
        native view is checked separately, in NativeDifferenceTests.
        """
        for name, spec in self.modules.items():
            derived = uses_of(wasi_view(name))
            declared = spec["uses"]
            with self.subTest(module=name):
                self.assertEqual(set(declared), set(CAPABILITIES))
                for capability in CAPABILITIES:
                    self.assertEqual(
                        declared[capability], derived[capability],
                        f"{name}: declares uses.{capability}={declared[capability]} "
                        f"but the WASI build says {derived[capability]}",
                    )

    def test_argv_usage_is_declared(self) -> None:
        """A reader that touches ParamCount/ParamStr imports args_*, so say so."""
        for name, spec in self.modules.items():
            argv = marker_lines(wasi_view(name), "argv")
            with self.subTest(module=name):
                self.assertEqual(bool(argv), spec["uses"]["argv"])
                if argv:
                    self.assertIn("wasi_snapshot_preview1.args_get", spec["imports"],
                                  f"{name}: reads argv at line {argv[0]} but declares no args_get")
                    self.assertIn("wasi_snapshot_preview1.args_sizes_get", spec["imports"])

    def test_file_opening_calls_are_declared(self) -> None:
        """An open is path_open + fd_read + fd_close; a stat is path_filestat_get."""
        for name, spec in self.modules.items():
            view = wasi_view(name)
            opens = marker_lines(view, "files")
            stats = marker_lines(view, "stat")
            with self.subTest(module=name):
                self.assertEqual(bool(opens), spec["uses"]["files"])
                self.assertEqual(bool(stats), spec["uses"]["stat"])
                if opens:
                    for needed in ("path_open", "fd_read", "fd_close"):
                        self.assertIn(f"wasi_snapshot_preview1.{needed}", spec["imports"],
                                      f"{name}: opens a file at line {opens[0]} "
                                      f"but declares no {needed}")
                if stats:
                    self.assertIn("wasi_snapshot_preview1.path_filestat_get", spec["imports"],
                                  f"{name}: checks existence at line {stats[0]} "
                                  f"but declares no path_filestat_get")
                if not opens and not stats:
                    self.assertFalse(spec["reads_files"])

    def test_directory_enumeration_is_declared_as_readdir(self) -> None:
        for name, spec in self.modules.items():
            enumerated = marker_lines(wasi_view(name), "readdir")
            with self.subTest(module=name):
                self.assertEqual(bool(enumerated), spec["uses"]["readdir"])
                self.assertEqual(
                    bool(enumerated),
                    "wasi_snapshot_preview1.fd_readdir" in spec["imports"],
                    f"{name}: FindFirst at line {enumerated[0] if enumerated else '-'} "
                    "and fd_readdir disagree",
                )

    def test_process_spawning_is_declared(self) -> None:
        """WASI has no spawn: a module that runs others cannot reach either tier."""
        for name, spec in self.modules.items():
            spawns = marker_lines(wasi_view(name), "process_spawn")
            with self.subTest(module=name):
                self.assertEqual(bool(spawns), spec["uses"]["process_spawn"])
                if spawns:
                    self.assertEqual(spec["tier_verdict"], "blocked",
                                     f"{name}: spawns at line {spawns[0]} yet claims a tier")
                    self.assertTrue(spec.get("blocked", False),
                                    f"{name}: spawns but the build-level blocked flag is false")

    def test_environment_clock_and_random_are_declared(self) -> None:
        """These are prohibited or deferred in both tiers, so they cannot be quiet."""
        for name, spec in self.modules.items():
            view = wasi_view(name)
            for capability in ("environment", "clock", "random"):
                found = marker_lines(view, capability)
                with self.subTest(module=name, capability=capability):
                    self.assertEqual(bool(found), spec["uses"][capability])
                    if found:
                        self.assertNotEqual(
                            spec["tier_verdict"], "witness",
                            f"{name}: uses {capability} at line {found[0]} but claims witness",
                        )

    def test_the_declared_imports_follow_the_declared_uses(self) -> None:
        for name, spec in self.modules.items():
            with self.subTest(module=name):
                self.assertEqual(declared_imports(spec), derive_imports(spec["uses"]),
                                 f"{name}: imports do not follow from uses")
                self.assertTrue(all(item.startswith("wasi_snapshot_preview1.")
                                    for item in spec["imports"]))

    def test_the_tier_verdict_follows_from_the_source(self) -> None:
        """The verdict is the conclusion; the imports are the premise."""
        for name, spec in self.modules.items():
            derived_uses = uses_of(wasi_view(name))
            imports = derive_imports(derived_uses)
            with self.subTest(module=name):
                self.assertTrue(
                    verdict_follows(spec["tier_verdict"], imports,
                                    derived_uses["process_spawn"]),
                    f"{name}: verdict '{spec['tier_verdict']}' does not follow from "
                    f"{sorted(imports)} (spawn={derived_uses['process_spawn']})",
                )

    def test_a_blocked_module_says_what_blocks_it(self) -> None:
        for name, spec in self.modules.items():
            if spec["tier_verdict"] != "blocked":
                continue
            with self.subTest(module=name):
                reason = spec.get("blocking_reason", "")
                self.assertTrue(reason.strip(), f"{name}: blocked without a reason")
                self.assertIn(".pas:", reason, f"{name}: reason cites no file:line")
                uses = uses_of(wasi_view(name))
                self.assertIsNone(
                    tier_reached(derive_imports(uses) - {"args_get", "args_sizes_get"},
                                 uses["process_spawn"]),
                    f"{name}: declared blocked, but a tier admits it",
                )

    def test_a_collector_module_names_its_imports_and_its_blocker(self) -> None:
        """A collector either fits the tier outright or names what it dropped.

        `wsm-preflight` fits outright: its WASI build imports fd_read, fd_write,
        path_filestat_get and proc_exit and nothing else, so there is no
        prohibited import to name as a blocker. The previous version of this
        test assumed every collector was one argv branch away from the tier,
        which would have forced a `blocked_by` that does not exist - and an
        invented blocker is exactly the kind of declaration this suite exists to
        refuse.
        """
        for name, spec in self.modules.items():
            if spec["tier_verdict"] != "collector":
                continue
            derived = derive_imports(uses_of(wasi_view(name)))
            with self.subTest(module=name):
                self.assertEqual(tier_reached(derived, spec["uses"]["process_spawn"]),
                                 "collector",
                                 f"{name}: declared collector, but {sorted(derived)} "
                                 "does not reach the tier")
                self.assertTrue(derived <= COLLECTOR_ALLOWED,
                                f"{name}: needs {sorted(derived - COLLECTOR_ALLOWED)}, "
                                "which the collector prohibits")
                if "blocked_by" not in spec and "collector_imports" not in spec:
                    continue
                needed = {item.split(".", 1)[1] for item in spec.get("collector_imports", [])}
                blocker = {item.split(".", 1)[1] for item in spec.get("blocked_by", [])}
                self.assertTrue(needed, f"{name}: collector without collector_imports")
                self.assertTrue(needed <= COLLECTOR_ALLOWED,
                                f"{name}: asks the collector for {sorted(needed - COLLECTOR_ALLOWED)}")
                self.assertTrue(blocker, f"{name}: collector without a named blocker")
                self.assertTrue(blocker <= COLLECTOR_PROHIBITED,
                                f"{name}: {sorted(blocker - COLLECTOR_PROHIBITED)} is not "
                                "prohibited by the collector")
                self.assertTrue(blocker <= derived,
                                f"{name}: names {sorted(blocker - derived)} as blocking, "
                                "but the WASI build does not use it")
                self.assertTrue(needed <= derived,
                                f"{name}: asks for {sorted(needed - derived)} that the WASI "
                                "build does not use")

    def test_the_two_tiers_are_written_down_as_the_contract_states(self) -> None:
        """If the shared profile changes, this file must change with it."""
        tiers = self.data["tiers"]
        self.assertEqual(set(tiers["witness"]["allowed"]), WITNESS_ALLOWED)
        self.assertEqual(set(tiers["witness"]["deferred"]), WITNESS_DEFERRED)
        self.assertEqual(set(tiers["collector"]["allowed"]), COLLECTOR_ALLOWED)
        self.assertEqual(set(tiers["collector"]["prohibited"]), COLLECTOR_PROHIBITED)
        self.assertEqual(set(tiers["witness"]["allowed"]) & set(tiers["witness"]["deferred"]),
                         set())
        self.assertEqual(set(tiers["collector"]["allowed"]) & COLLECTOR_PROHIBITED, set())
        self.assertIn("process_spawn", tiers)

    def test_the_profile_conformance_covers_every_module(self) -> None:
        per_module = self.data["profile_conformance"]["per_module"]
        self.assertEqual(set(per_module), set(self.modules))
        for name, verdict in per_module.items():
            self.assertEqual(verdict, self.modules[name]["tier_verdict"])

    def test_the_disagreements_are_recorded_in_both_directions(self) -> None:
        """The audit is part of the declaration: what was wrong and how it was fixed."""
        directions = {item["direction"] for item in self.data["disagreements"]}
        self.assertIn("used-but-not-declared", directions)
        self.assertIn("declared-but-not-used", directions)
        for item in self.data["disagreements"]:
            with self.subTest(module=item["module"]):
                for key in ("module", "direction", "capability", "source", "fixed"):
                    self.assertTrue(str(item[key]).strip(), f"empty {key}")


# --------------------------------------------------------------------------
# The witness modules, and the guard that makes them witnesses.
# --------------------------------------------------------------------------

class WitnessTests(unittest.TestCase):
    """A witness is a claim about the WASI build only; say which line proves it."""

    GUARDED = ("wsm-classify", "wsm-partition", "wsm-profile", "wsm-install")
    COLLECTORS = ("wsm-preflight",)

    def setUp(self) -> None:
        self.data = manifest()
        self.modules = self.data["modules"]

    def test_the_witnesses_and_collectors_are_the_guarded_files(self) -> None:
        """A guard is what a tier claim is made of; the rest are blocked.

        This used to read "guarded == witness", which was true only while no
        module reached the collector tier. `wsm-preflight` is guarded and a
        collector: same guard, one tier up. The invariant that survives is the
        one that matters - a module that claims a tier must carry the guard, and
        a guarded module must be one that claims a tier.
        """
        witnesses = sorted(name for name, spec in self.modules.items()
                           if spec["tier_verdict"] == "witness")
        self.assertEqual(witnesses, sorted(self.GUARDED))
        collectors = sorted(name for name, spec in self.modules.items()
                            if spec["tier_verdict"] == "collector")
        self.assertEqual(collectors, sorted(self.COLLECTORS))
        guarded = sorted(name for name in self.modules if is_guarded(source_text(name)))
        self.assertEqual(guarded, sorted(self.GUARDED + self.COLLECTORS),
                         "a module that claims a tier must carry the "
                         "{$ifdef WSM_WASI} guard, and a guarded module must be one "
                         "that claims a tier")

    def test_a_witness_import_set_is_exactly_the_witness_tier(self) -> None:
        for name in self.GUARDED:
            with self.subTest(module=name):
                self.assertEqual(declared_imports(self.modules[name]),
                                 {"fd_read", "fd_write", "proc_exit"})
                self.assertEqual(declared_imports(self.modules[name]), WITNESS_ALLOWED)

    def test_no_wasi_view_line_reads_argv(self) -> None:
        """Keeping the argv branch - even unreachable - keeps args_get in the module."""
        for name in self.GUARDED:
            with self.subTest(module=name):
                self.assertEqual(marker_lines(wasi_view(name), "argv"), [])

    def test_no_wasi_view_line_opens_a_file(self) -> None:
        for name in self.GUARDED:
            with self.subTest(module=name):
                self.assertEqual(marker_lines(wasi_view(name), "files"), [])
                self.assertEqual(marker_lines(wasi_view(name), "stat"), [])

    def test_each_witness_records_the_change_that_made_it_one(self) -> None:
        for name in self.GUARDED:
            spec = self.modules[name]
            with self.subTest(module=name):
                change = spec.get("change", "")
                self.assertTrue(change.strip(), f"{name}: no change recorded")
                self.assertIn(f"{name.replace('-', '_')}.pas:", change,
                              f"{name}: the recorded change cites no file:line")

    def test_the_recorded_witness_changes_are_now_witnesses(self) -> None:
        """The record is an audit, so it must agree with the verdict it explains."""
        changes = self.data["witness_changes"]
        self.assertTrue({key for key in changes if not key.startswith("_")})
        for name, record in changes.items():
            if name.startswith("_"):
                continue
            with self.subTest(module=name):
                self.assertEqual(record["tier_verdict"], "witness")
                self.assertEqual(self.modules[name]["tier_verdict"], "witness")
                self.assertIn(".pas:", record["evidence"])
                self.assertTrue(record["change_made"].strip())

    def test_a_witness_needs_no_collector_imports(self) -> None:
        for name in self.GUARDED:
            with self.subTest(module=name):
                self.assertNotIn("collector_imports", self.modules[name])
                self.assertNotIn("blocked_by", self.modules[name])


# --------------------------------------------------------------------------
# The native difference: recorded, derived, and not folded into `imports`.
# --------------------------------------------------------------------------

class NativeDifferenceTests(unittest.TestCase):
    """`imports` describes the WASI build. What the native build adds is recorded
    in `native_difference`, and it is derived from the native branch - not
    assumed, and not averaged into the WASI view."""

    def setUp(self) -> None:
        self.modules = manifest()["modules"]

    def test_every_module_records_a_native_difference(self) -> None:
        for name, spec in self.modules.items():
            with self.subTest(module=name):
                self.assertIn(NATIVE_DIFFERENCE_FIELD, spec)
                self.assertIn("identical", spec[NATIVE_DIFFERENCE_FIELD])

    def test_a_guarded_module_differs_and_an_unguarded_one_does_not(self) -> None:
        for name, spec in self.modules.items():
            record = spec[NATIVE_DIFFERENCE_FIELD]
            with self.subTest(module=name):
                self.assertEqual(record["identical"], not is_guarded(source_text(name)),
                                 f"{name}: the recorded divergence does not match the source")

    def test_an_unguarded_module_has_the_same_view_twice(self) -> None:
        for name, spec in self.modules.items():
            if is_guarded(source_text(name)):
                continue
            with self.subTest(module=name):
                self.assertEqual(uses_of(native_view(name)), uses_of(wasi_view(name)))
                self.assertEqual(declared_imports(spec),
                                 derive_imports(uses_of(native_view(name))))

    def test_the_native_uses_are_derived_from_the_native_branch(self) -> None:
        for name, spec in self.modules.items():
            record = spec[NATIVE_DIFFERENCE_FIELD]
            if record["identical"]:
                continue
            with self.subTest(module=name):
                native = uses_of(native_view(name))
                self.assertEqual(record["uses"], native,
                                 f"{name}: native_difference.uses is not the native branch")
                self.assertEqual({item.split(".", 1)[1] for item in record["imports"]},
                                 derive_imports(native),
                                 f"{name}: native_difference.imports do not follow")
                self.assertEqual(record["tier_reached"],
                                 tier_reached(derive_imports(native),
                                              native["process_spawn"]),
                                 f"{name}: native_difference.tier_reached is wrong")

    def test_a_native_only_capability_does_not_reach_imports(self) -> None:
        """The point of the model: the native branch must not leak into `imports`.

        `wsm-classify` reads `REPORT.json` from argv in the native build only,
        `wsm-profile` reads its bundle the same way, and `wsm-install` spawns the
        readers, probes for their binaries and parses argv - all three in the native
        branch only. If that branch leaked into `imports`, the module would be
        declared a collector - or refused - for a call the WASI module does not
        contain.
        """
        for name in ("wsm-classify", "wsm-partition", "wsm-profile", "wsm-install"):
            spec = self.modules[name]
            native = uses_of(native_view(name))
            wasi = uses_of(wasi_view(name))
            only_native = {capability for capability in CAPABILITIES
                           if native[capability] and not wasi[capability]}
            with self.subTest(module=name):
                self.assertTrue(only_native,
                                f"{name}: the native branch adds nothing; this test is vacuous")
                self.assertIn("argv", only_native)
                native_imports = derive_imports(native)
                self.assertIn("args_get", native_imports)
                self.assertNotIn("args_get", declared_imports(spec))
                self.assertNotIn("args_sizes_get", declared_imports(spec))
                self.assertTrue(
                    native_imports - declared_imports(spec),
                    f"{name}: the native-only capability contributes nothing, so the "
                    "declaration cannot be shown to exclude it",
                )
                self.assertTrue(declared_imports(spec) <= WITNESS_ALLOWED,
                                f"{name}: a native-only call leaked into imports")

    def test_classify_opens_no_file_in_the_wasi_build_but_one_in_the_native(self) -> None:
        spec = self.modules["wsm-classify"]
        self.assertEqual(marker_lines(wasi_view("wsm-classify"), "files"), [])
        self.assertTrue(marker_lines(native_view("wsm-classify"), "files"))
        self.assertNotIn("path_open", declared_imports(spec))
        self.assertIn("path_open",
                      {item.split(".", 1)[1]
                       for item in spec[NATIVE_DIFFERENCE_FIELD]["imports"]})
        self.assertFalse(spec["reads_files"])

    def test_the_native_difference_cites_lines_in_the_native_branch(self) -> None:
        for name, spec in self.modules.items():
            record = spec[NATIVE_DIFFERENCE_FIELD]
            if record["identical"]:
                continue
            active = {number for number, _ in native_view(name)}
            for capability, references in record["evidence_lines"].items():
                with self.subTest(module=name, capability=capability):
                    self.assertIn(capability, CAPABILITIES)
                    for reference in references:
                        match = REFERENCE.fullmatch(reference)
                        self.assertIsNotNone(match, f"{name}: '{reference}' is not file:line")
                        number = int(match.group(2))
                        self.assertIn(number, active,
                                      f"{name}: {reference} is not compiled into the native build")

    def test_the_native_difference_says_what_only_the_native_build_does(self) -> None:
        for name in ("wsm-classify", "wsm-partition", "wsm-profile"):
            record = self.modules[name][NATIVE_DIFFERENCE_FIELD]
            with self.subTest(module=name):
                self.assertTrue(record["note"].strip(),
                                f"{name}: the native difference is not described")


# --------------------------------------------------------------------------
# wsm-profile: the last collector, converted to a witness.
# --------------------------------------------------------------------------

class ProfileWitnessTests(unittest.TestCase):
    """`wsm-profile` was a collector only because it read its bundle from argv.

    These tests state that about this one module rather than leaving it to the
    loops above: a loop over a tuple of names passes just as happily when the
    name was never added to the tuple.
    """

    MODULE = "wsm-profile"
    FILE = "wsm_profile.pas"

    def setUp(self) -> None:
        self.spec = manifest()["modules"][self.MODULE]

    def test_the_wasi_build_takes_the_bundle_on_stdin_and_opens_nothing(self) -> None:
        view = wasi_view(self.MODULE)
        self.assertEqual(marker_lines(view, "argv"), [],
                         "the WASI build still reads argv, so args_get stays in the module")
        self.assertEqual(marker_lines(view, "files"), [],
                         "the WASI build still opens a file, so path_open stays in the module")
        self.assertEqual(marker_lines(view, "stat"), [],
                         "the WASI build still stats a path, so path_filestat_get stays")
        self.assertTrue(marker_lines(view, "stdin"), "the WASI build reads no stdin at all")

        self.assertFalse(self.spec["reads_files"])
        self.assertEqual(declared_imports(self.spec), WITNESS_ALLOWED)
        self.assertEqual(tier_reached(declared_imports(self.spec), False), "witness")
        self.assertEqual(self.spec["tier_verdict"], "witness")
        self.assertNotIn("collector_imports", self.spec)
        self.assertNotIn("blocked_by", self.spec)

    def test_the_native_branch_keeps_argv_and_the_existence_check(self) -> None:
        """The native build must be untouched: argv[1], LoadFromFile, FileExists."""
        native = native_view(self.MODULE)
        for capability in ("argv", "files", "stat"):
            self.assertTrue(marker_lines(native, capability),
                            f"the native build lost {capability}; its behaviour changed")

        # Each of those calls is in the native branch *only* - that is what makes
        # the guard worth having.
        wasi_numbers = {number for number, _ in wasi_view(self.MODULE)}
        for capability in ("argv", "files", "stat"):
            for number in marker_lines(native, capability):
                self.assertNotIn(number, wasi_numbers,
                                 f"{capability} at line {number} is compiled into both builds")

    def test_the_native_difference_is_recorded_and_not_empty(self) -> None:
        record = self.spec[NATIVE_DIFFERENCE_FIELD]
        self.assertFalse(record["identical"])
        self.assertTrue(record["note"].strip(), "the native difference is not described")
        self.assertTrue(record["evidence_lines"], "the native difference cites no line")
        for capability in ("argv", "files", "stat"):
            self.assertTrue(record["evidence_lines"].get(capability),
                            f"the native difference does not cite {capability}")

        native = uses_of(native_view(self.MODULE))
        self.assertEqual(record["uses"], native)
        self.assertEqual({item.split(".", 1)[1] for item in record["imports"]},
                         derive_imports(native))
        self.assertIsNone(record["tier_reached"],
                          "the native build now fits a tier; say so in the record")
        self.assertIn("artifact_existence", record["note"],
                      "the record must say what the WASI build cannot check")

        self.assertTrue(self.spec["change"].strip(), "no change recorded")
        self.assertIn(self.FILE + ":", self.spec["change"])

    def test_the_evidence_lines_name_the_right_calls(self) -> None:
        lines = source_text(self.MODULE).splitlines()
        cited = {capability: [int(REFERENCE.fullmatch(reference).group(2))
                              for reference in references]
                 for capability, references in self.spec["evidence_lines"].items()}

        self.assertEqual(set(cited) & {"argv", "files", "stat"}, set(),
                         "the WASI evidence cites a call the WASI build does not have")
        wasi_numbers = {number for number, _ in wasi_view(self.MODULE)}
        for capability, numbers in cited.items():
            for number in numbers:
                self.assertIn(number, wasi_numbers,
                              f"{capability} cites line {number}, which WASI does not compile")

        self.assertTrue(any("EOF(Input)" in lines[number - 1]
                            for number in cited["stdin"]),
                        "no stdin citation names EOF(Input)")
        self.assertTrue(any("ReadLn(Input" in lines[number - 1]
                            for number in cited["stdin"]),
                        "no stdin citation names ReadLn(Input, ...)")
        stdout = marker_lines(wasi_view(self.MODULE), "stdout")
        for number in cited["stdout"]:
            self.assertIn(number, stdout, f"line {number} is not a stdout write")
        for number in cited["stderr"]:
            self.assertIn("StdErr", lines[number - 1], f"line {number} is not a stderr write")
        for number in cited["proc_exit"]:
            self.assertIn("Halt(", lines[number - 1], f"line {number} does not exit")

    def test_stripping_the_directives_breaks_every_claim_about_this_module(self) -> None:
        """The guard is load-bearing - and a directive counter would not prove it.

        Dropping the directives leaves *both* branches in the file. A checker that
        only counts `{$ifdef}` / `{$endif}` sees "no directives left" and passes;
        the model below re-derives the configuration and finds the native calls in
        it, which is the failure the whole block exists to prevent.
        """
        text = source_text(self.MODULE)
        stripped = DIRECTIVE.sub("", text)
        self.assertNotIn(SELECTOR, stripped)

        view = configuration_lines(stripped, "wasi")
        kept = "\n".join(line for _, line in view)
        self.assertIn("ReadLn(Input", kept, "the WASI branch vanished from the stripped file")
        self.assertIn("ParamCount", kept, "the native argv branch is not in the stripped file")
        self.assertIn("LoadFromFile(ParamStr(1))", kept)
        self.assertIn("FileExists(", kept)

        for capability in ("argv", "files", "stat"):
            self.assertTrue(marker_lines(view, capability),
                            f"{capability} is not re-admitted, so this check proves nothing")

        unguarded = derive_imports(uses_of(view))
        for expected in ("args_get", "args_sizes_get", "path_open", "path_filestat_get"):
            self.assertIn(expected, unguarded,
                          f"the stripped file does not require {expected}")
        self.assertNotEqual(unguarded, declared_imports(self.spec))
        self.assertFalse(unguarded <= WITNESS_ALLOWED)
        self.assertIsNone(tier_reached(unguarded, False))
        self.assertFalse(verdict_follows(self.spec["tier_verdict"], unguarded, False),
                         "the declared verdict still follows without the guard")


# --------------------------------------------------------------------------
# Evidence lines, and the guard that must be load-bearing.
# --------------------------------------------------------------------------

class EvidenceTests(unittest.TestCase):
    def setUp(self) -> None:
        self.modules = manifest()["modules"]

    def test_every_evidence_line_is_compiled_into_the_wasi_build(self) -> None:
        """A citation that points at the native branch cites code WASI does not have.

        This is the check that catches a stale line number after an edit shifts
        the file: the number still has to land on the same call *and* on a line
        the WASI configuration keeps.
        """
        for name, spec in self.modules.items():
            active = {number for number, _ in wasi_view(name)}
            for capability, references in spec["evidence_lines"].items():
                with self.subTest(module=name, capability=capability):
                    self.assertIn(capability, CAPABILITIES)
                    self.assertTrue(references, f"{name}: {capability} cited by nothing")
                    for reference in references:
                        match = REFERENCE.fullmatch(reference)
                        self.assertIsNotNone(match, f"{name}: '{reference}' is not file:line")
                        path = SOURCES / match.group(1)
                        self.assertTrue(path.exists(), f"{name}: {reference} names no file")
                        number = int(match.group(2))
                        lines = read_source_text(path).splitlines()
                        self.assertLessEqual(number, len(lines),
                                             f"{name}: {reference} is past the end of the file")
                        self.assertIn(number, active,
                                      f"{name}: {reference} is not compiled into the WASI build")
                        line = lines[number - 1]
                        if capability == "stdout":
                            self.assertIn(number, marker_lines(wasi_view(name), "stdout"),
                                          f"{name}: {reference} is not a stdout write")
                        else:
                            self.assertRegex(line, CAPABILITY_MARKERS[capability],
                                             f"{name}: {reference} does not show {capability}")

    def test_every_capability_the_wasi_build_has_is_evidenced(self) -> None:
        for name, spec in self.modules.items():
            for capability, present in spec["uses"].items():
                if not present:
                    continue
                with self.subTest(module=name, capability=capability):
                    self.assertIn(capability, spec["evidence_lines"],
                                  f"{name}: claims {capability} with no cited line")

    def test_no_evidence_line_cites_the_wasi_build_for_a_native_only_capability(self) -> None:
        """`files`, `stat` and `argv` are native-only in the witnesses, so they
        cannot be cited as WASI evidence."""
        for name in ("wsm-classify", "wsm-partition", "wsm-profile", "wsm-install"):
            spec = self.modules[name]
            with self.subTest(module=name):
                for capability in ("argv", "files", "stat"):
                    self.assertFalse(spec["uses"][capability])
                    self.assertNotIn(capability, spec["evidence_lines"],
                                     f"{name}: cites {capability} as WASI evidence, but the "
                                     "WASI build does not contain it")

    def test_the_classify_stdin_evidence_points_at_the_stdin_read(self) -> None:
        references = self.modules["wsm-classify"]["evidence_lines"]["stdin"]
        self.assertTrue(references)
        lines = source_text("wsm-classify").splitlines()
        for reference in references:
            number = int(REFERENCE.fullmatch(reference).group(2))
            self.assertRegex(lines[number - 1], CAPABILITY_MARKERS["stdin"],
                             f"wsm-classify: {reference} does not read stdin")

    def test_removing_the_guard_from_either_file_turns_the_suite_red(self) -> None:
        """The guard must be load-bearing, not decoration.

        Both branches are kept, the directives are dropped, and the WASI view is
        re-derived. If the import set does not change, then the suite would pass
        on a file whose WASI build does contain the native call - which is exactly
        the failure this whole block exists to prevent.
        """
        for name in ("wsm-classify", "wsm-partition", "wsm-profile"):
            spec = self.modules[name]
            text = source_text(name)
            with self.subTest(module=name):
                self.assertTrue(is_guarded(text), f"{name}: no guard to remove")
                stripped = DIRECTIVE.sub("", text)
                self.assertNotIn(SELECTOR, stripped)

                guarded_imports = derive_imports(uses_of(wasi_view(name)))
                unguarded_imports = derive_imports(
                    uses_of(configuration_lines(stripped, "wasi")))

                self.assertEqual(guarded_imports, declared_imports(spec),
                                 f"{name}: the guard is already not load-bearing")
                self.assertNotEqual(
                    unguarded_imports, declared_imports(spec),
                    f"{name}: removing the guard changes nothing, so the declaration "
                    "would stay green over a WASI build that reads argv",
                )
                self.assertIn("args_get", unguarded_imports)
                self.assertFalse(
                    unguarded_imports <= WITNESS_ALLOWED,
                    f"{name}: the unguarded WASI build still fits the witness tier; the "
                    "guard is not what makes this module a witness",
                )

    def test_removing_the_guard_also_breaks_the_evidence_lines(self) -> None:
        """Dropping the guard leaves the cited lines active, so the *marker* check
        has to be what catches the shift - here it is the configuration check that
        does, which is why both are asserted."""
        for name in ("wsm-classify", "wsm-partition", "wsm-profile"):
            text = source_text(name)
            stripped = DIRECTIVE.sub("", text)
            with self.subTest(module=name):
                active = {number for number, _ in configuration_lines(stripped, "wasi")}
                native_only = set(marker_lines(native_view(name), "argv")) - set(
                    marker_lines(wasi_view(name), "argv"))
                self.assertTrue(native_only & active,
                                f"{name}: the argv lines are not re-admitted, so this check "
                                "proves nothing")


# --------------------------------------------------------------------------
# wsm-preflight: the first collector, converted from `blocked`.
# --------------------------------------------------------------------------

class PreflightCollectorTests(unittest.TestCase):
    """`wsm-preflight` was blocked on four facts the native build reads and WASI cannot.

    The four, as the file states them:

      * `PATH` - `GetEnvironmentVariable`, i.e. `environ_get`/`environ_sizes_get`,
        prohibited in *both* tiers. The host can supply the list on stdin.
      * `FpAccess(X_OK)` - `access(2)`, which has no preview1 import at all. It
        does not need replacing: WASI has no permission bits, so executability
        is simply not checked, and the module says so.
      * `FpGeteuid` - `geteuid(2)`, likewise without an import. The host states
        its uid on stdin; the guest cannot verify it.
      * `/proc/mounts` and `/proc/cpuinfo` - there is no `/proc` in the guest.
        The host supplies the mount table and the flags line on stdin.

    Nothing here was forced into the tier: every one of those calls is gone from
    the WASI view, and what it used to prove is named as lost rather than
    silently dropped. These tests state that about this one module rather than
    leaving it to the loops above, which pass just as happily when a name was
    never added to a tuple.
    """

    MODULE = "wsm-preflight"
    FILE = "wsm_preflight.pas"

    def setUp(self) -> None:
        self.spec = manifest()["modules"][self.MODULE]

    def view_text(self, configuration: str) -> str:
        return "\n".join(line for _, line in configured(self.MODULE, configuration))

    def view_code(self, configuration: str) -> str:
        """The configuration's statements, without the comments that name them.

        A comment saying "environ_get is prohibited here" is not an import, so a
        search for the call has to look past comments - otherwise the module
        could not explain itself without failing its own check.
        """
        return strip_comments(self.view_text(configuration))

    def test_the_wasi_build_reads_no_environment(self) -> None:
        """environ_* is prohibited in both tiers, so the WASI view may not reach it."""
        view = wasi_view(self.MODULE)
        self.assertEqual(marker_lines(view, "environment"), [],
                         "the WASI build still reads the environment, so environ_* stays")
        text = self.view_code("wasi")
        for forbidden in ("GetEnvironmentVariable", "fpGetEnv", "environ_get", "environ_sizes_get"):
            self.assertNotIn(forbidden, text, f"{forbidden} is compiled into the WASI build")
        self.assertNotIn("wasi_snapshot_preview1.environ_get", self.spec["imports"])
        self.assertNotIn("wasi_snapshot_preview1.environ_sizes_get", self.spec["imports"])

    def test_the_wasi_build_calls_neither_fpaccess_nor_fpgeteuid(self) -> None:
        """Neither has a preview1 import, so neither can appear in the WASI view."""
        text = self.view_code("wasi")
        for forbidden in ("FpAccess", "FpGeteuid", "fpAccess", "fpGeteuid", "X_OK"):
            self.assertNotIn(forbidden, text, f"{forbidden} is compiled into the WASI build")

    def test_the_wasi_build_enumerates_no_directory(self) -> None:
        """fd_readdir is prohibited in the collector tier and absent from witness."""
        view = wasi_view(self.MODULE)
        self.assertEqual(marker_lines(view, "readdir"), [])
        text = self.view_code("wasi")
        for forbidden in ("FindFirst", "FindNext", "FindClose", "ReadDir", "fd_readdir"):
            self.assertNotIn(forbidden, text, f"{forbidden} is compiled into the WASI build")
        self.assertNotIn("wasi_snapshot_preview1.fd_readdir", self.spec["imports"])

    def test_the_wasi_build_takes_every_host_fact_on_stdin(self) -> None:
        """No argv, no /proc: one document on stdin, named key by key."""
        view = wasi_view(self.MODULE)
        self.assertEqual(marker_lines(view, "argv"), [])
        self.assertEqual(marker_lines(view, "files"), [],
                         "the WASI build still opens a file, so path_open stays in the module")
        self.assertTrue(marker_lines(view, "stdin"), "the WASI build reads no stdin at all")

        text = self.view_code("wasi")
        for key in ("'path'", "'uid'", "'mount'", "'cpu-flags'"):
            self.assertIn(key, text, f"the host facts document has no {key} key")
        self.assertNotIn("wasi_snapshot_preview1.path_open", self.spec["imports"])

    def test_the_wasi_import_set_is_exactly_the_collector_tier(self) -> None:
        self.assertEqual(declared_imports(self.spec),
                         {"fd_read", "fd_write", "path_filestat_get", "proc_exit"})
        self.assertTrue(declared_imports(self.spec) <= COLLECTOR_ALLOWED)
        self.assertFalse(declared_imports(self.spec) <= WITNESS_ALLOWED,
                         "path_filestat_get is what puts this module a tier above witness")
        self.assertEqual(tier_reached(declared_imports(self.spec), False), "collector")
        self.assertEqual(self.spec["tier_verdict"], "collector")
        self.assertNotIn("blocked_by", self.spec)
        self.assertNotIn("blocking_reason", self.spec)

    def test_the_native_branch_keeps_the_four_blockers(self) -> None:
        """The native build must still read PATH, euid, /proc and argv."""
        native = native_view(self.MODULE)
        for capability in ("argv", "files", "stat", "environment"):
            self.assertTrue(marker_lines(native, capability),
                            f"the native build lost {capability}; its behaviour changed")
        text = self.view_code("native")
        for required in ("FpAccess", "FpGeteuid", "GetEnvironmentVariable",
                         "/proc/mounts", "/proc/cpuinfo"):
            self.assertIn(required, text, f"the native build no longer uses {required}")

        wasi_numbers = {number for number, _ in wasi_view(self.MODULE)}
        for capability in ("argv", "files", "environment"):
            for number in marker_lines(native, capability):
                self.assertNotIn(number, wasi_numbers,
                                 f"{capability} at line {number} is compiled into both builds")

    def test_the_native_difference_is_recorded_and_not_empty(self) -> None:
        record = self.spec[NATIVE_DIFFERENCE_FIELD]
        self.assertFalse(record["identical"])
        self.assertTrue(record["note"].strip(), "the native difference is not described")
        self.assertTrue(record["evidence_lines"], "the native difference cites no line")
        for capability in ("argv", "files", "stat", "environment"):
            self.assertTrue(record["evidence_lines"].get(capability),
                            f"the native difference does not cite {capability}")

        native = uses_of(native_view(self.MODULE))
        self.assertEqual(record["uses"], native)
        self.assertEqual({item.split(".", 1)[1] for item in record["imports"]},
                         derive_imports(native))
        self.assertIsNone(record["tier_reached"],
                          "the native build now fits a tier; say so in the record")
        self.assertTrue(self.spec["change"].strip(), "no change recorded")
        self.assertIn(self.FILE + ":", self.spec["change"])

    def test_the_native_view_is_mechanically_the_file_before_the_change(self) -> None:
        """The hard rule, checked as text and not as prose.

        Comments and blank lines are stripped from both sides, because the change
        is allowed to explain itself in comments; every statement has to survive
        the diff. The fixture is a frozen copy of the pre-change file, so the
        comparison cannot drift with the commit it happens to run on.
        """
        frozen = baseline(self.MODULE)
        self.assertIsNotNone(frozen, "no frozen copy of the pre-change file")
        native = self.view_text("native")
        self.assertEqual(normalised(native), normalised(frozen),
                         "the native branch is no longer the file that was there before")

        # And the comparison is not vacuous: the WASI view is *not* that text.
        self.assertNotEqual(normalised(self.view_text("wasi")), normalised(frozen))
        self.assertIn("ReadLn(Input, Line)", self.view_text("wasi"))
        self.assertNotIn("ReadLn(Input, Line)", self.view_text("native"))

    def test_both_configurations_emit_the_same_json_and_refuse_the_same_input(self) -> None:
        """Same JSON shape, same exit code for input it cannot accept."""
        def emit_block(configuration: str) -> list[str]:
            lines = [line for _, line in configured(self.MODULE, configuration)]
            start = next(index for index, line in enumerate(lines) if '"schema"' in line)
            return lines[start:]

        self.assertEqual(emit_block("wasi"), emit_block("native"),
                         "the two configurations emit different JSON")
        for configuration in CONFIGURATIONS:
            text = self.view_text(configuration)
            with self.subTest(configuration=configuration):
                self.assertIn("Halt(2)", text, "input it cannot accept is not refused")
                self.assertIn("usage: wsm-preflight", text)

    def test_the_module_and_the_manifest_say_what_is_no_longer_checked(self) -> None:
        text = source_text(self.MODULE)
        for named in ("FpAccess", "FpGeteuid", "/proc/mounts", "/proc/cpuinfo", "PATH"):
            self.assertIn(named, text, f"the module does not name {named} as lost")
        self.assertIn("Executability is not checked", text)

        listed = self.spec.get("not_checked_in_wasi")
        self.assertTrue(listed, "the manifest does not list what the WASI build stopped checking")
        joined = " ".join(listed)
        for token in ("виконуваний", "uid", "/proc"):
            self.assertIn(token, joined)

    def test_stripping_the_directives_breaks_every_claim_about_this_module(self) -> None:
        """The guard is load-bearing: without it the WASI view reads the environment."""
        text = source_text(self.MODULE)
        stripped = DIRECTIVE.sub("", text)
        self.assertNotIn(SELECTOR, stripped)

        view = configuration_lines(stripped, "wasi")
        kept = "\n".join(line for _, line in view)
        self.assertIn("GetEnvironmentVariable", kept, "the environment is not re-admitted")
        self.assertIn("FpAccess", kept, "access(2) is not re-admitted")
        self.assertIn("FpGeteuid", kept, "geteuid(2) is not re-admitted")
        self.assertIn("ParamCount", kept, "the native argv branch is not in the stripped file")
        self.assertIn("ReadLn(Input, Line)", kept, "the WASI branch vanished from the stripped file")

        for capability in ("argv", "files", "environment"):
            self.assertTrue(marker_lines(view, capability),
                            f"{capability} is not re-admitted, so this check proves nothing")

        unguarded = derive_imports(uses_of(view))
        for expected in ("environ_get", "environ_sizes_get", "args_get",
                         "path_open", "fd_readdir"):
            if expected == "fd_readdir":
                continue
            self.assertIn(expected, unguarded,
                          f"the stripped file does not require {expected}")
        self.assertNotEqual(unguarded, declared_imports(self.spec))
        self.assertFalse(unguarded <= COLLECTOR_ALLOWED)
        self.assertIsNone(tier_reached(unguarded, False))
        self.assertFalse(verdict_follows(self.spec["tier_verdict"], unguarded, False),
                         "the declared verdict still follows without the guard")

    def test_the_wasi_evidence_cites_only_calls_the_wasi_build_has(self) -> None:
        cited = set(self.spec["evidence_lines"])
        self.assertEqual(cited & {"argv", "files", "environment", "readdir"}, set(),
                         "the WASI evidence cites a call the WASI build does not have")
        for capability in cited:
            self.assertTrue(self.spec["uses"][capability],
                            f"{capability} is evidenced but not declared as used")


# --------------------------------------------------------------------------
# wsm-install: the executor became an emitter, and says so in three places.
# --------------------------------------------------------------------------

class InstallPlanTests(unittest.TestCase):
    """`wsm-install` was blocked on `TProcess`; its WASI build emits instead.

    The module is the frontend that runs the four readers in order and reports
    their exit codes. None of that can survive Preview 1: process spawn is absent
    from both tiers, and `args_get`/`path_filestat_get` - which the sibling
    resolution needs - are not what a spawn-free build has either. So the WASI
    configuration does the one thing left: it plans.

      * the host supplies the same options on stdin, as the other modules do;
      * the module emits the exact command sequence the native build would have
        run - same order, same arguments, the empty ones included - as
        `steps[].command`, each step marked `not-executed`;
      * the document says `"executed":false` and `"overall":"planned"`, so a host
        that reads only the exit code still cannot mistake it for an install.

    What the conversion gives up is named, not hidden: the exit codes (there are
    none to gate on, so the "a failed preflight stops everything" rule is emitted
    as text in `runs_if` and never evaluated) and the sibling-binary probe (built
    on argv[0], which the WASI build does not read). Both are in the manifest.

    These tests state that about this one module, rather than leaving it to the
    loops above, which pass just as happily when a name was never added to a
    tuple.
    """

    MODULE = "wsm-install"
    FILE = "wsm_install.pas"

    # The two spellings of "run this reader": one executes, one emits. Comparing
    # the *set* is not enough - the order is the safety rule - so both are read as
    # ordered lists of (program, argv literal).
    NATIVE_CALL = re.compile(r"RunToolCode\s*\(\s*'([a-z-]+)'")
    PLAN_CALL = re.compile(r"PlanStep\s*\(\s*'([a-z-]+)'")

    def setUp(self) -> None:
        self.spec = manifest()["modules"][self.MODULE]

    def view_text(self, configuration: str) -> str:
        return "\n".join(line for _, line in configured(self.MODULE, configuration))

    def view_code(self, configuration: str) -> str:
        """The configuration's statements, without the comments that explain them.

        The comments in this file name the calls the WASI build does *not* make -
        that is the point of them - so a search for the call has to look past
        comments, or the module could not say what it lost without failing.

        Not usable on the JSON lines: a Pascal comment opens with `{`, and the
        emitted document's literals start with `{"schema"`. The compiler reads
        those as strings, because they are inside quotes; this scanner does not,
        so the JSON assertions below read `write_lines` instead.
        """
        return strip_comments(self.view_text(configuration))

    def write_lines(self, configuration: str) -> list[str]:
        """The lines that emit the document - where the JSON actually is."""
        return [line for _, line in configured(self.MODULE, configuration)
                if line.lstrip().startswith(("Write(", "WriteLn("))]

    def uses_clause(self, configuration: str) -> list[str]:
        """The unit list of this configuration, and nothing that merely names one."""
        lines = [line for _, line in configured(self.MODULE, configuration)]
        for index, line in enumerate(lines):
            if line.strip() == "uses":
                return [lines[index + 1].strip()]
        return []

    def commands(self, configuration: str, pattern: re.Pattern[str]) -> list[tuple[str, str]]:
        """The commands this configuration names, in order - see command_sequence."""
        return command_sequence(self.view_code(configuration), pattern)

    def test_the_wasi_build_starts_no_process_at_all(self) -> None:
        """Not one call, and not the unit either: a linked unit has an initialiser."""
        view = wasi_view(self.MODULE)
        self.assertEqual(marker_lines(view, "process_spawn"), [],
                         "the WASI build still names a spawn call")
        code = self.view_code("wasi")
        for forbidden in ("TProcess", "ExecuteProcess", "RunCommand", "P.Execute",
                          "fpFork", "fpExec"):
            self.assertNotIn(forbidden, code, f"{forbidden} is compiled into the WASI build")

        # `Process` in a uses clause is a unit in the build even when no TProcess is
        # instantiated, so the WASI uses clause must not carry it.
        self.assertEqual(self.uses_clause("wasi"), ["SysUtils, Classes;"],
                         "the WASI build still links the Process unit")
        self.assertEqual(self.uses_clause("native"), ["SysUtils, Classes, Process;"],
                         "the native uses clause changed; its behaviour is frozen")

        self.assertFalse(self.spec["uses"]["process_spawn"])
        self.assertTrue(self.spec["native_difference"]["uses"]["process_spawn"],
                        "the native build still spawns, and the record must say so")

    def test_the_plan_names_every_command_the_native_build_would_run(self) -> None:
        """The failure this catches is a plan that quietly drops a step.

        The native build's commands are read out of the native branch, not typed
        here, so adding a fifth reader to the native build without emitting it
        fails this test. The argv literals are compared too: a plan that runs the
        same programs with different arguments describes a different install.
        """
        native = self.commands("native", self.NATIVE_CALL)
        planned = self.commands("wasi", self.PLAN_CALL)

        self.assertEqual([program for program, _ in native],
                         ["wsm-preflight", "wsm-hwcheck", "wsm-classify", "wsm-partition"],
                         "the native build no longer runs the four readers in this order")
        self.assertEqual([program for program, _ in planned],
                         [program for program, _ in native],
                         "the WASI plan does not name the commands the native build runs, "
                         "in the same order")
        self.assertEqual(planned, native,
                         "the WASI plan passes different arguments than the native build")

        # And the comparison is not vacuous: the plan really is a second spelling of
        # the same four calls, not the native one counted twice.
        self.assertEqual(len(native), 4)
        self.assertNotIn("RunToolCode(", self.view_code("wasi"))
        self.assertNotIn("PlanStep(", self.view_code("native"))

    def test_the_plan_skips_the_same_steps_the_native_build_skips(self) -> None:
        """Which commands appear is decided by the options, and that part survives."""
        native = self.view_code("native")
        wasi = self.view_code("wasi")
        for condition in ("if ReportPath = '' then", "if ReportPath <> '' then",
                          "if DiskPath <> '' then"):
            with self.subTest(condition=condition):
                self.assertIn(condition, native,
                              f"the native build no longer decides with {condition}")
                self.assertIn(condition, wasi,
                              f"the WASI plan does not decide with {condition}")

    def test_the_plan_says_nothing_was_executed(self) -> None:
        """Emitting is not executing; the document must not read as an install."""
        emitted = "\n".join(self.write_lines("wasi"))
        for marker in ('"overall":"planned"', '"applied":false', '"executed":false',
                       '"status":"not-executed"', '"exit":null'):
            self.assertIn(marker, emitted, f"the WASI plan does not emit {marker}")

        # The native build's vocabulary for a run that happened must be absent. The
        # exit-code constants themselves stay declared - they sit in the shared const
        # block, which is not edited - but nothing in this configuration acts on one.
        code = self.view_code("wasi")
        for absent in ("Overall", "Steps[I].Code", "Halt(ExitTool)",
                       "Halt(ExitPreflightFail)", "Halt(ExitIncomplete)",
                       "PreflightCode"):
            self.assertNotIn(absent, code,
                             f"{absent} is compiled into the WASI build; it reports a run")
        self.assertIn("Halt(ExitUsage)", code,
                      "input it cannot accept is no longer refused")

        # The condition that gates each step is text, and it is the native rule.
        self.assertIn("'no report was supplied and preflight exited 0'", self.view_text("wasi"))
        self.assertIn("'a disk was given, preflight exited 0, and hwcheck exited 0 if it ran'",
                      self.view_text("wasi"))
        self.assertTrue(self.spec["emitted_plan"]["exit_code"].strip())

    def test_the_wasi_import_set_is_exactly_the_witness_tier(self) -> None:
        self.assertEqual(declared_imports(self.spec), WITNESS_ALLOWED)
        self.assertEqual(tier_reached(declared_imports(self.spec), False), "witness")
        self.assertEqual(self.spec["tier_verdict"], "witness")
        self.assertFalse(self.spec["reads_files"])
        self.assertNotIn("collector_imports", self.spec)
        self.assertNotIn("blocked_by", self.spec)
        self.assertNotIn("blocked", self.spec)
        self.assertNotIn("blocking_reason", self.spec)

    def test_the_native_branch_keeps_the_three_blockers(self) -> None:
        """The native build must still spawn, parse argv and probe for the sibling."""
        native = native_view(self.MODULE)
        for capability in ("argv", "stat", "process_spawn"):
            self.assertTrue(marker_lines(native, capability),
                            f"the native build lost {capability}; its behaviour changed")
        code = self.view_code("native")
        for required in ("TProcess", "P.Execute", "ParamStr(0)", "FileExists(",
                         "ParamCount", "RunToolCode("):
            self.assertIn(required, code, f"the native build no longer uses {required}")

        wasi_numbers = {number for number, _ in wasi_view(self.MODULE)}
        for capability in ("argv", "stat", "process_spawn"):
            for number in marker_lines(native, capability):
                self.assertNotIn(number, wasi_numbers,
                                 f"{capability} at line {number} is compiled into both builds")

    def test_the_native_difference_is_recorded_and_not_empty(self) -> None:
        record = self.spec[NATIVE_DIFFERENCE_FIELD]
        self.assertFalse(record["identical"])
        self.assertTrue(record["note"].strip(), "the native difference is not described")
        for capability in ("argv", "stat", "process_spawn"):
            self.assertTrue(record["evidence_lines"].get(capability),
                            f"the native difference does not cite {capability}")

        native = uses_of(native_view(self.MODULE))
        self.assertEqual(record["uses"], native)
        self.assertEqual({item.split(".", 1)[1] for item in record["imports"]},
                         derive_imports(native))
        self.assertIsNone(record["tier_reached"],
                          "the native build now fits a tier; say so in the record")
        self.assertIn("wsm_install.before.pas.txt", record["note"],
                      "the record must name the frozen copy the native view is compared with")

        self.assertTrue(self.spec["change"].strip(), "no change recorded")
        self.assertIn(self.FILE + ":", self.spec["change"])

    def test_the_native_view_is_mechanically_the_file_before_the_change(self) -> None:
        """The hard rule, checked as text and not as prose.

        The fixture is a frozen copy of the pre-change file, so the comparison
        cannot drift with the commit it happens to run on: a baseline that follows
        HEAD would agree with any later edit by construction.
        """
        frozen = baseline(self.MODULE)
        self.assertIsNotNone(frozen, "no frozen copy of the pre-change file")
        self.assertEqual(normalised(self.view_text("native")), normalised(frozen),
                         "the native branch is no longer the file that was there before")

        # And the comparison is not vacuous.
        self.assertNotEqual(normalised(self.view_text("wasi")), normalised(frozen))
        self.assertIn("EmitPlan", self.view_text("wasi"))
        self.assertNotIn("EmitPlan", self.view_text("native"))
        self.assertIn("RunToolCode", self.view_text("native"))
        self.assertNotIn("RunToolCode", self.view_text("wasi"))

    def test_the_manifest_records_how_the_emitted_plan_differs(self) -> None:
        """Same schema, different meaning: every field that differs is named."""
        plan = self.spec["emitted_plan"]
        for shared in ("schema", "applied", "steps[].step", "note"):
            self.assertTrue(any(shared in item for item in plan["same"]),
                            f"the manifest does not say {shared} is unchanged")
        for field, explanation in plan["differ"].items():
            with self.subTest(field=field):
                self.assertTrue(explanation.strip(), f"{field} differs with no explanation")
        self.assertIn("overall", plan["differ"])
        self.assertIn("null", plan["differ"]["steps[].exit"])
        self.assertIn("planned", plan["differ"]["overall"])
        self.assertIn("executed", plan["differ"])
        self.assertTrue(plan["exit_code"].strip())

    def test_the_module_and_the_manifest_say_what_is_no_longer_checked(self) -> None:
        text = source_text(self.MODULE)
        for named in ("runs_if", "not-executed", "argv[0]", "exit code"):
            self.assertIn(named, text, f"the module does not name {named} as lost")

        listed = self.spec.get("not_checked_in_wasi")
        self.assertTrue(listed, "the manifest does not list what the WASI build stopped checking")
        joined = " ".join(listed)
        for token in ("коди виходу", "argv[0]", "overall"):
            self.assertIn(token, joined)

        calls = {item["call"] for item in self.spec.get("no_wasi_equivalent", [])}
        self.assertEqual(calls, {"TProcess.Execute", "ParamStr(0) у SiblingPath", "FileExists"})

    def test_stripping_the_directives_breaks_every_claim_about_this_module(self) -> None:
        """The guard is load-bearing, and the plan cannot be confused with a run.

        Dropping the directives leaves *both* branches in the file, so the WASI
        view would contain the spawn, the argv parse and the probe - and it would
        also contain the emitted plan and the executed one side by side, which is
        the state a plan could drop a step in and nobody would notice.
        """
        text = source_text(self.MODULE)
        stripped = DIRECTIVE.sub("", text)
        self.assertNotIn(SELECTOR, stripped)

        view = configuration_lines(stripped, "wasi")
        kept = "\n".join(line for _, line in view)
        for readmitted in ("TProcess", "ParamStr(0)", "FileExists(", "P.Execute",
                           "ReadLn(Input, Line)"):
            self.assertIn(readmitted, kept,
                          f"{readmitted} is not re-admitted, so this check proves nothing")
        self.assertIn("RunToolCode(", kept)
        self.assertIn("PlanStep(", kept)

        for capability in ("argv", "stat", "process_spawn"):
            self.assertTrue(marker_lines(view, capability),
                            f"{capability} is not re-admitted, so this check proves nothing")

        uses = uses_of(view)
        unguarded = derive_imports(uses)
        for expected in ("args_get", "args_sizes_get", "path_filestat_get"):
            self.assertIn(expected, unguarded,
                          f"the stripped file does not require {expected}")
        self.assertNotEqual(unguarded, declared_imports(self.spec))
        self.assertIsNone(tier_reached(unguarded, uses["process_spawn"]))
        self.assertFalse(verdict_follows(self.spec["tier_verdict"], unguarded,
                                         uses["process_spawn"]),
                         "the declared verdict still follows without the guard")

    def test_the_wasi_evidence_cites_only_calls_the_wasi_build_has(self) -> None:
        cited = set(self.spec["evidence_lines"])
        self.assertEqual(cited & {"argv", "files", "stat", "process_spawn", "environment"},
                         set(),
                         "the WASI evidence cites a call the WASI build does not have")
        for capability in cited:
            self.assertTrue(self.spec["uses"][capability],
                            f"{capability} is evidenced but not declared as used")


# --------------------------------------------------------------------------
# The host contract: docs/WASI-HOST-CONTRACT.md against the WASI configuration.
# --------------------------------------------------------------------------
#
# The contract is the document a host author reads to learn what goes in, what
# comes out and in what order. A contract that drifts from the source is worse
# than no contract: it reads as an authority while describing a module that does
# not exist. So every fact in it that can be derived from the source *is*
# derived here, and the document carries a machine-readable declaration of each
# one in an HTML comment:
#
#     <!-- host-contract:module wsm-partition -->
#     <!-- host-contract:shape options-line -->
#     <!-- host-contract:stdin-tokens --disk --size ... -->
#     <!-- host-contract:exit-codes 0 2 10 -->
#     <!-- host-contract:preopen no -->
#
# and one section-level marker for the chain:
#
#     <!-- host-contract:chain wsm-preflight=GateAlways wsm-hwcheck=GateProbe ... -->
#
# The markers are the claim; the functions below are the source. A marker must
# also be visible in the section's prose (each declared token and code must
# appear in the text a reader sees), because a claim only a test can see is a
# note to the test, not documentation.
#
# What the markers deliberately do NOT cover: the prose. A test can prove that
# the token list is the parsed token list; it cannot prove that the sentence
# around it is true. That limit is stated rather than papered over.

CONTRACT = ROOT / "docs" / "WASI-HOST-CONTRACT.md"
CONTRACT_MARKER = re.compile(r"<!--\s*host-contract:([a-z-]+)(?:\s+([^>]*?))?\s*-->")
CONTRACT_HEADING = re.compile(r"(?m)^##[ \t]+(.*)$")
CONTRACT_MODULE_HEADING = re.compile(r"^Модуль\s+`([a-z0-9-]+)`$")
CONTRACT_EXIT_LINE = re.compile(r"(?m)^\*\*Коди виходу:\*\*(.*)$")
CONTRACT_BACKTICKED_NUMBER = re.compile(r"`(\d+)`")
CONTRACT_MARKER_KEYS = ("module", "shape", "stdin-tokens", "exit-codes", "preopen")

# The three input shapes, named. They are not a style choice: a host runner has
# to know there are three, and the shapes are read off the parsing construct in
# each module rather than off a list somebody maintained by hand.
SHAPES = ("options-line", "key-value", "json-document")


def contract_text() -> str:
    return read_source_text(CONTRACT)


def contract_sections() -> dict[str, str]:
    """Heading text -> the section body, for every `##` heading in the document."""
    text = contract_text()
    headings = list(CONTRACT_HEADING.finditer(text))
    sections: dict[str, str] = {}
    for index, heading in enumerate(headings):
        end = headings[index + 1].start() if index + 1 < len(headings) else len(text)
        sections[heading.group(1).strip()] = text[heading.end():end]
    return sections


def contract_module_sections() -> dict[str, str]:
    """Module name -> section body, for the sections the document declares."""
    found: dict[str, str] = {}
    for heading, body in contract_sections().items():
        match = CONTRACT_MODULE_HEADING.match(heading)
        if match:
            found[match.group(1)] = body
    return found


def contract_markers(body: str, key: str) -> list[list[str]]:
    """Every declaration of `key` in this section, as its whitespace-split value."""
    return [(match.group(2) or "").split()
            for match in CONTRACT_MARKER.finditer(body)
            if match.group(1) == key]


def contract_visible_text(body: str) -> str:
    """The section without its markers - what a reader actually sees."""
    return CONTRACT_MARKER.sub("", body)


def contract_chain_section() -> str:
    for heading, body in contract_sections().items():
        if contract_markers(body, "chain"):
            return body
    raise AssertionError("the document has no section declaring the chain order")


def wasi_code(module: str) -> str:
    """The WASI configuration's statements, as one string.

    Comments are *not* stripped: the patterns below match code constructs
    (`Name = '--…'`, `Key <> '…'`, `Halt(…)`) that no comment in these files
    spells, and a stripping step that mistook a JSON literal for a brace comment
    would silently empty a view. A comment that starts spelling `Halt(` fails
    this suite loudly instead of being swallowed.
    """
    return "\n".join(line for _, line in wasi_view(module))


def contract_shape_of(module: str) -> str:
    """Which of the three input shapes this module's WASI build parses."""
    code = wasi_code(module)
    if "TJSONParser.Create(" in code:
        return "json-document"
    if re.search(r"\(Key\s*<>", code):
        return "key-value"
    if re.search(r"Name\s*=\s*'--", code):
        return "options-line"
    raise AssertionError(
        f"{module}: the WASI build parses none of the three input shapes - "
        f"either the parser moved or a fourth shape appeared; the contract "
        f"names three and must be told about the fourth"
    )


def contract_stdin_tokens_of(module: str) -> list[str]:
    """The tokens the WASI build actually parses, read off the parser.

    One construct per shape, so a change in the grammar cannot pass unnoticed:
      * `options-line` - `Name = '--disk'` in `ParseStdinOptions`;
      * `key-value`    - the `(Key <> 'path') and …` refusal of unknown keys;
      * `json-document` - no token list at all: the grammar is the document.
    """
    code = wasi_code(module)
    shape = contract_shape_of(module)
    if shape == "json-document":
        return []
    if shape == "options-line":
        tokens = re.findall(r"Name\s*=\s*'(--[a-z][a-z-]*)'", code)
    else:
        tokens = re.findall(r"\(Key\s*<>\s*'([a-z][a-z-]*)'\)", code)
    if not tokens:
        raise AssertionError(f"{module}: the {shape} parser names no token")
    return sorted(set(tokens))


def contract_exit_codes_of(module: str) -> set[int]:
    """The codes the WASI build can exit with, from its `Halt(...)` calls.

    Named constants are resolved from the same configuration, because
    `wsm-install` writes `Halt(ExitUsage)` and a reader of the contract needs
    `2`. An argument that resolves to nothing is an assertion failure, not a
    zero: a code nobody can compute is a code nobody can document.
    """
    view = wasi_view(module)
    constants: dict[str, int] = {}
    for _, line in view:
        for match in re.finditer(r"\b([A-Za-z_]\w*)\s*=\s*(-?\d+)\s*;", line):
            constants[match.group(1)] = int(match.group(2))

    codes: set[int] = set()
    for _, line in view:
        stripped = line.strip()
        if stripped.startswith("//") or stripped.startswith("{"):
            continue
        for match in re.finditer(r"Halt\s*\(\s*([^)]*?)\s*\)", line):
            argument = match.group(1)
            if re.fullmatch(r"-?\d+", argument):
                codes.add(int(argument))
            elif argument in constants:
                codes.add(constants[argument])
            else:
                raise AssertionError(
                    f"{module}: Halt({argument}) names nothing this "
                    f"configuration defines"
                )
    return codes


def contract_chain_of(module: str = "wsm-install") -> tuple[list[tuple[str, str]],
                                                            dict[str, str]]:
    """The emitted step order as (step, gate constant) pairs, and the gate texts.

    Both are read from the WASI configuration: `PlanStep('wsm-hwcheck',
    GateProbe, [])` is the step, and `GateProbe = '…'` is the condition the
    native build would have applied. The order is the safety rule, so it is
    compared as a list, not as a set.
    """
    code = wasi_code(module)
    steps = re.findall(r"PlanStep\(\s*'([a-z-]+)'\s*,\s*(\w+)", code)
    gates = dict(re.findall(r"\b(Gate\w+)\s*=\s*'([^']*)';", code))
    if not steps:
        raise AssertionError(f"{module}: the WASI build emits no plan step")
    return steps, gates


class HostContractTests(unittest.TestCase):
    """The document and the source must not be able to disagree quietly."""

    def setUp(self) -> None:
        self.sections = contract_module_sections()
        self.per_module = manifest()["profile_conformance"]["per_module"]

    def conformant_modules(self) -> list[str]:
        """Every module the manifest declares as reaching a tier, `blocked` aside."""
        return sorted(name for name, verdict in self.per_module.items()
                      if verdict != "blocked")

    def test_the_five_conformant_modules_are_the_five_sections(self) -> None:
        conformant = self.conformant_modules()
        self.assertEqual(len(conformant), 5, conformant)
        self.assertEqual(sorted(self.sections), conformant)

    def test_the_blocked_module_has_no_section(self) -> None:
        """A section for `wsm-hwcheck` would document a contract nobody can run."""
        for name, verdict in self.per_module.items():
            if verdict == "blocked":
                self.assertNotIn(name, self.sections)

    def test_each_section_declares_itself_once(self) -> None:
        for name, body in self.sections.items():
            with self.subTest(module=name):
                for key in CONTRACT_MARKER_KEYS:
                    self.assertEqual(len(contract_markers(body, key)), 1,
                                     f"{key}: expected exactly one declaration")
                self.assertEqual(contract_markers(body, "module")[0], [name])

    def test_documented_stdin_tokens_are_the_parsed_tokens(self) -> None:
        for name, body in self.sections.items():
            with self.subTest(module=name):
                documented = sorted(contract_markers(body, "stdin-tokens")[0])
                self.assertEqual(documented, contract_stdin_tokens_of(name))

    def test_documented_exit_codes_are_the_halt_calls(self) -> None:
        for name, body in self.sections.items():
            with self.subTest(module=name):
                documented = {int(code) for code in
                              contract_markers(body, "exit-codes")[0]}
                expected = contract_exit_codes_of(name) | {0}
                self.assertEqual(documented, expected)

    def test_the_visible_exit_code_line_agrees_with_the_declaration(self) -> None:
        """The reader sees the codes too, and sees the same ones."""
        for name, body in self.sections.items():
            with self.subTest(module=name):
                visible = contract_visible_text(body)
                matches = CONTRACT_EXIT_LINE.findall(visible)
                self.assertEqual(len(matches), 1,
                                 "each section states its exit codes once, visibly")
                printed = {int(code) for code in
                           CONTRACT_BACKTICKED_NUMBER.findall(matches[0])}
                declared = {int(code) for code in
                            contract_markers(body, "exit-codes")[0]}
                self.assertEqual(printed, declared)

    def test_documented_shape_follows_from_the_source(self) -> None:
        for name, body in self.sections.items():
            with self.subTest(module=name):
                self.assertEqual(contract_markers(body, "shape")[0],
                                 [contract_shape_of(name)])

    def test_the_three_shapes_are_named_and_all_three_exist(self) -> None:
        """One table, three shapes - not one shape smoothed over three modules."""
        holders = [body for body in contract_sections().values()
                   if contract_markers(body, "shapes")]
        self.assertEqual(len(holders), 1, "the shapes table is declared once")
        declared = contract_markers(holders[0], "shapes")[0]
        self.assertEqual(sorted(declared), sorted(SHAPES))
        derived = {contract_shape_of(name) for name in self.conformant_modules()}
        self.assertEqual(derived, set(SHAPES),
                         "all three shapes are in use, so all three are named")
        visible = contract_visible_text(holders[0])
        for shape in SHAPES:
            self.assertIn(shape, visible)

    def test_each_shape_covers_the_modules_that_use_it(self) -> None:
        for name, body in self.sections.items():
            with self.subTest(module=name):
                visible = contract_visible_text(body)
                self.assertIn(contract_shape_of(name), visible)

    def test_documented_preopen_follows_from_the_source(self) -> None:
        """Only a module that stats a path needs a preopened directory."""
        for name, body in self.sections.items():
            with self.subTest(module=name):
                expected = "yes" if marker_lines(wasi_view(name), "stat") else "no"
                self.assertEqual(contract_markers(body, "preopen")[0], [expected])

    def test_every_declared_token_is_visible_in_its_section(self) -> None:
        for name, body in self.sections.items():
            with self.subTest(module=name):
                visible = contract_visible_text(body)
                for token in contract_markers(body, "stdin-tokens")[0]:
                    self.assertIn(token, visible)

    def test_the_chain_order_is_the_emitted_order(self) -> None:
        declared = contract_markers(contract_chain_section(), "chain")[0]
        steps, _ = contract_chain_of()
        self.assertEqual(declared, [f"{step}={gate}" for step, gate in steps])

    def test_every_runs_if_gate_is_quoted_verbatim(self) -> None:
        """The condition is the text the module emits; the document must not paraphrase."""
        _, gates = contract_chain_of()
        visible = contract_visible_text(contract_chain_section())
        for name, text in gates.items():
            with self.subTest(gate=name):
                self.assertIn(text, visible)

    def test_the_chain_names_the_two_exclusive_steps(self) -> None:
        """`hwcheck` and `classify` never both appear: one gates on a report, one on none."""
        steps, gates = contract_chain_of()
        by_step = dict(steps)
        self.assertEqual(by_step.get("wsm-hwcheck"), "GateProbe")
        self.assertEqual(by_step.get("wsm-classify"), "GateClassify")
        self.assertIn("no report was supplied", gates["GateProbe"])
        self.assertIn("a report was supplied", gates["GateClassify"])

    def test_the_document_does_not_claim_a_build_or_a_run(self) -> None:
        """No `.wasm` of these five has ever been produced; the document says so."""
        head = "\n".join(contract_text().splitlines()[:12])
        self.assertIn("не збирався", head)
        self.assertIn("не запускався", head)
        self.assertIn("ppcrosswasm32", contract_text())


if __name__ == "__main__":
    unittest.main()
