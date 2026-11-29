# SPDX-License-Identifier: LicenseRef-Volnist
"""The declared capabilities must match what the source actually does."""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "tools" / "pascal" / "wasi-capabilities.json"
SOURCES = ROOT / "tools" / "pascal"

READ_MARKERS = ("FileExists", "LoadFromFile", "DirectoryExists", "FindFirst")
SPAWN_MARKERS = ("TProcess", "ExecuteProcess")


class ManifestTests(unittest.TestCase):
    def setUp(self) -> None:
        self.data = json.loads(MANIFEST.read_text(encoding="utf-8"))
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


class SourceAgreementTests(unittest.TestCase):
    """Each claim must survive being checked against the .pas file it describes."""

    def setUp(self) -> None:
        self.modules = json.loads(MANIFEST.read_text(encoding="utf-8"))["modules"]

    def source(self, name: str) -> str:
        return (SOURCES / (name.replace("-", "_") + ".pas")).read_text(encoding="utf-8")

    def test_a_module_declared_file_reading_really_reads_files(self) -> None:
        for name, spec in self.modules.items():
            with self.subTest(module=name):
                text = self.source(name)
                actually = any(marker in text for marker in READ_MARKERS)
                self.assertEqual(
                    actually, spec["reads_files"],
                    f"{name}: declared reads_files={spec['reads_files']}, source says {actually}",
                )

    def test_a_module_that_spawns_is_marked_blocked(self) -> None:
        """WASI has no process spawn; a frontend that runs others cannot ship as-is."""
        for name, spec in self.modules.items():
            with self.subTest(module=name):
                spawns = any(marker in self.source(name) for marker in SPAWN_MARKERS)
                self.assertEqual(
                    spawns, spec.get("blocked", False),
                    f"{name}: spawns={spawns} but blocked={spec.get('blocked', False)}",
                )

    def test_only_the_blocked_module_may_be_blocked(self) -> None:
        blocked = [name for name, spec in self.modules.items() if spec.get("blocked")]
        self.assertEqual(blocked, ["wsm-install"])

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
        data = json.loads(MANIFEST.read_text(encoding="utf-8"))
        conformance = data["profile_conformance"]
        self.assertEqual(conformance["verdict"], "not-a-witness")
        self.assertIn("wsm-wasi-minimal-profile-v1", conformance["profile"])
        self.assertIn("path_*", conformance["why"])
        self.assertIn("open_question", conformance)

    def test_the_manifest_really_does_exceed_the_profile(self) -> None:
        """If the imports ever fit inside the profile, the verdict is stale."""
        profile_allowed = {"fd_read", "fd_write", "proc_exit"}
        data = json.loads(MANIFEST.read_text(encoding="utf-8"))
        declared = {
            name.split(".", 1)[1]
            for name in data["common_imports"] + data["file_imports"]
        }
        self.assertTrue(
            declared - profile_allowed,
            "the manifest now fits the profile; update profile_conformance instead of "
            "keeping a stale 'not-a-witness' verdict",
        )

    def test_the_first_witness_candidate_is_named_with_its_blocker(self) -> None:
        """The ecosystem names wsm-partition as the first FPC module to submit.

        It declares argv imports, and the witness tier defers them, so it cannot
        pass the profile as written. Saying so is the point of the block.
        """
        data = json.loads(MANIFEST.read_text(encoding="utf-8"))
        candidate = data["witness_candidates"]["wsm-partition"]
        self.assertEqual(candidate["verdict_today"], "refused-by-witness")
        self.assertIn("args_get", candidate["today"])
        self.assertIn("fd_read", candidate["change_to_conform"])
        self.assertIn("declared-from-source", candidate["evidence"])

    def test_every_witness_candidate_really_needs_a_change(self) -> None:
        """A candidate that already conformed would not be a candidate."""
        data = json.loads(MANIFEST.read_text(encoding="utf-8"))
        witness = {"fd_read", "fd_write", "proc_exit"}
        for name, candidate in data["witness_candidates"].items():
            if name.startswith("_"):
                continue
            with self.subTest(candidate=name):
                declared = {item.strip() for item in candidate["today"].split(",")}
                self.assertTrue(
                    declared - witness,
                    f"{name} already conforms; remove it from witness_candidates",
                )



"""The per-module tier verdicts must be re-derivable from the .pas sources.

Why this block exists: the first manifest described six modules in one sentence
each and nobody could check it. A verdict ("witness", "collector", "blocked") is
a claim about imports, and imports are a claim about calls. So every claim here
is re-derived mechanically from the source text and compared with the
declaration: argv usage, file-opening calls, directory enumeration, process
spawning, environment reads, clock and randomness. A verdict that no longer
follows from the calls is a failure, not a stale comment.

What this block cannot check is stated rather than hidden: no compiler and no
`ppcrosswasm32` exist here, so the RTL-to-import mapping is a reading of the FPC
units, not a measurement of a built module. See `no_wasi_equivalent` in the
manifest for the calls that have no preview1 import at all.
"""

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


def source_lines(module: str) -> list[str]:
    return (SOURCES / (module.replace("-", "_") + ".pas")).read_text(encoding="utf-8").splitlines()


def stdout_lines(lines: list[str]) -> list[int]:
    hits = []
    for number, line in enumerate(lines, 1):
        calls = [match.group(1).lstrip() for match in WRITE_CALL.finditer(line)]
        if any(not call.startswith("StdErr") for call in calls):
            hits.append(number)
    return hits


def derive_uses(module: str) -> dict[str, bool]:
    """Which capabilities the source text shows, call by call."""
    lines = source_lines(module)
    uses = {}
    for capability in CAPABILITIES:
        if capability == "stdout":
            uses[capability] = bool(stdout_lines(lines))
        else:
            pattern = CAPABILITY_MARKERS[capability]
            uses[capability] = any(re.search(pattern, line) for line in lines)
    return uses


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
        return now is None and without_argv == "collector"
    if verdict == "blocked":
        return now is None and without_argv is None
    return False


class PerModuleVerdictTests(unittest.TestCase):
    """Six readers, six verdicts, each one re-derived from its own file."""

    def setUp(self) -> None:
        self.data = json.loads(MANIFEST.read_text(encoding="utf-8"))
        self.modules = self.data["modules"]

    def test_every_module_carries_a_tier_verdict(self) -> None:
        for name, spec in self.modules.items():
            with self.subTest(module=name):
                self.assertIn("tier_verdict", spec)
                self.assertIn(spec["tier_verdict"], VERDICTS)
                self.assertIn("evidence", spec)
                self.assertIn(".pas:", spec["evidence"],
                              f"{name}: evidence names no file:line")

    def test_the_declared_uses_match_the_source(self) -> None:
        """The whole block rests on this: one boolean per capability, re-derived."""
        for name, spec in self.modules.items():
            derived = derive_uses(name)
            declared = spec["uses"]
            with self.subTest(module=name):
                self.assertEqual(set(declared), set(CAPABILITIES))
                for capability in CAPABILITIES:
                    self.assertEqual(
                        declared[capability], derived[capability],
                        f"{name}: declares uses.{capability}={declared[capability]} "
                        f"but the source says {derived[capability]}",
                    )

    def test_argv_usage_is_declared(self) -> None:
        """A reader that touches ParamCount/ParamStr imports args_*, so say so."""
        for name, spec in self.modules.items():
            lines = source_lines(name)
            argv = [n for n, line in enumerate(lines, 1)
                    if re.search(CAPABILITY_MARKERS["argv"], line)]
            with self.subTest(module=name):
                self.assertEqual(bool(argv), spec["uses"]["argv"])
                if argv:
                    self.assertIn("wasi_snapshot_preview1.args_get", spec["imports"],
                                  f"{name}: reads argv at line {argv[0]} but declares no args_get")
                    self.assertIn("wasi_snapshot_preview1.args_sizes_get", spec["imports"])

    def test_file_opening_calls_are_declared(self) -> None:
        """An open is path_open + fd_read + fd_close; a stat is path_filestat_get."""
        for name, spec in self.modules.items():
            lines = source_lines(name)
            opens = [n for n, line in enumerate(lines, 1)
                     if re.search(CAPABILITY_MARKERS["files"], line)]
            stats = [n for n, line in enumerate(lines, 1)
                     if re.search(CAPABILITY_MARKERS["stat"], line)]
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
            lines = source_lines(name)
            enumerated = [n for n, line in enumerate(lines, 1)
                          if re.search(CAPABILITY_MARKERS["readdir"], line)]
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
            lines = source_lines(name)
            spawns = [n for n, line in enumerate(lines, 1)
                      if re.search(CAPABILITY_MARKERS["process_spawn"], line)]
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
            lines = source_lines(name)
            for capability in ("environment", "clock", "random"):
                found = [n for n, line in enumerate(lines, 1)
                         if re.search(CAPABILITY_MARKERS[capability], line)]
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
                declared = {item.split(".", 1)[1] for item in spec["imports"]}
                self.assertEqual(declared, derive_imports(spec["uses"]),
                                 f"{name}: imports do not follow from uses")
                self.assertTrue(all(item.startswith("wasi_snapshot_preview1.")
                                    for item in spec["imports"]))

    def test_the_tier_verdict_follows_from_the_source(self) -> None:
        """The verdict is the conclusion; the imports are the premise."""
        for name, spec in self.modules.items():
            derived_uses = derive_uses(name)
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
                imports = derive_imports(derive_uses(name))
                self.assertIsNone(
                    tier_reached(imports - {"args_get", "args_sizes_get"},
                                 derive_uses(name)["process_spawn"]),
                    f"{name}: declared blocked, but a tier admits it",
                )

    def test_a_collector_module_names_its_imports_and_its_blocker(self) -> None:
        for name, spec in self.modules.items():
            if spec["tier_verdict"] != "collector":
                continue
            with self.subTest(module=name):
                needed = {item.split(".", 1)[1] for item in spec.get("collector_imports", [])}
                blocker = {item.split(".", 1)[1] for item in spec.get("blocked_by", [])}
                self.assertTrue(needed, f"{name}: collector without collector_imports")
                self.assertTrue(needed <= COLLECTOR_ALLOWED,
                                f"{name}: asks the collector for {sorted(needed - COLLECTOR_ALLOWED)}")
                self.assertTrue(blocker, f"{name}: collector without a named blocker")
                self.assertTrue(blocker <= COLLECTOR_PROHIBITED,
                                f"{name}: {sorted(blocker - COLLECTOR_PROHIBITED)} is not "
                                "prohibited by the collector")
                derived = derive_imports(derive_uses(name))
                self.assertTrue(blocker <= derived,
                                f"{name}: names {sorted(blocker - derived)} as blocking, "
                                "but the source does not use it")
                self.assertTrue(needed <= derived,
                                f"{name}: asks for {sorted(needed - derived)} that the source "
                                "does not use")

    def test_a_witness_after_change_names_the_change(self) -> None:
        for name, spec in self.modules.items():
            if spec["tier_verdict"] != "witness-after-change":
                continue
            with self.subTest(module=name):
                change = spec.get("change", "")
                self.assertTrue(change.strip(), f"{name}: no change named")
                self.assertIn(".pas:", change, f"{name}: change cites no file:line")

    def test_every_evidence_line_exists_and_supports_its_capability(self) -> None:
        """A citation that does not point at the call is worse than no citation."""
        for name, spec in self.modules.items():
            for capability, references in spec["evidence_lines"].items():
                with self.subTest(module=name, capability=capability):
                    self.assertIn(capability, CAPABILITIES)
                    self.assertTrue(references, f"{name}: {capability} cited by nothing")
                    for reference in references:
                        match = REFERENCE.fullmatch(reference)
                        self.assertIsNotNone(match, f"{name}: '{reference}' is not file:line")
                        path = SOURCES / match.group(1)
                        self.assertTrue(path.exists(), f"{name}: {reference} names no file")
                        lines = path.read_text(encoding="utf-8").splitlines()
                        number = int(match.group(2))
                        self.assertLessEqual(number, len(lines),
                                             f"{name}: {reference} is past the end of the file")
                        line = lines[number - 1]
                        if capability == "stdout":
                            self.assertIn(number, stdout_lines(lines),
                                          f"{name}: {reference} is not a stdout write")
                        else:
                            self.assertRegex(line, CAPABILITY_MARKERS[capability],
                                             f"{name}: {reference} does not show {capability}")

    def test_every_capability_the_source_has_is_evidenced(self) -> None:
        for name, spec in self.modules.items():
            for capability, present in spec["uses"].items():
                if not present:
                    continue
                with self.subTest(module=name, capability=capability):
                    self.assertIn(capability, spec["evidence_lines"],
                                  f"{name}: claims {capability} with no cited line")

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
    def test_the_planner_drops_argv_in_the_wasi_build(self) -> None:
        """`args_get` is deferred by the witness tier, so the branch must not compile.

        Keeping the argv path — even unreachable — keeps the import in the module.
        The guard is an explicit define, not the compiler's own, so the native build
        is unaffected and the difference is visible in the source.
        """
        source = (ROOT / "tools" / "pascal" / "wsm_partition.pas").read_text(encoding="utf-8")
        self.assertIn("{$ifdef WSM_WASI}", source)
        self.assertIn("{$endif}", source)

        guarded = 0
        depth = 0
        for line in source.splitlines():
            if "{$ifdef WSM_WASI}" in line:
                depth += 1
                guarded += 1
                continue
            if "{$endif}" in line and depth:
                depth -= 1
                continue
            if depth and ("ParamCount" in line or "ParamStr" in line):
                continue
            if "ParamCount" in line or "ParamStr" in line:
                self.fail(f"argv used outside the WASI guard: {line.strip()}")
        self.assertGreaterEqual(guarded, 2)


if __name__ == "__main__":
    unittest.main()
