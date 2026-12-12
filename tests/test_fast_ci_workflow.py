# SPDX-License-Identifier: LicenseRef-Volnist
"""Regression tests for the fast CI workflow's fail-closed checks and no-concurrency policy."""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = ROOT / ".github" / "workflows" / "fast-ci.yml"
PYTHON_TARGETS = (
    "installer",
    "scripts",
    "tests",
    "tools",
    "wsm_hwcheck",
    "wsm_install",
    "wsm_perf",
    "wsm_apply_runner.py",
)


def workflow_document() -> dict:
    return yaml.load(WORKFLOW.read_text(encoding="utf-8"), Loader=yaml.BaseLoader)


def step_script(document: dict, name: str) -> str:
    steps = document["jobs"]["fast"]["steps"]
    for step in steps:
        if step.get("name") == name:
            return str(step.get("run", ""))
    raise AssertionError(f"workflow step not found: {name}")


def has_shared_concurrency(document: dict) -> bool:
    if document.get("concurrency"):
        return True
    jobs = document.get("jobs") or {}
    return any(bool(job.get("concurrency")) for job in jobs.values())


def compile_command() -> list[str]:
    return [sys.executable, "-m", "compileall", "-q", *PYTHON_TARGETS]


def populate_clean_python_roots(root: Path) -> None:
    for target in PYTHON_TARGETS:
        path = root / target
        if target.endswith(".py"):
            path.write_text("VALUE = 1\n", encoding="utf-8")
        else:
            path.mkdir()
            (path / "valid.py").write_text("VALUE = 1\n", encoding="utf-8")


def scheme_module_scan_script() -> str:
    return step_script(workflow_document(), "Кожен .scm під wsm/ має define-module")


def run_scheme_module_scan(root: Path, path_prefix: Path | None = None) -> subprocess.CompletedProcess[str]:
    environment = None
    if path_prefix is not None:
        environment = os.environ.copy()
        environment["PATH"] = str(path_prefix) + os.pathsep + environment.get("PATH", "")
    return subprocess.run(
        ["bash", "-e", "-u", "-o", "pipefail", "-c", scheme_module_scan_script()],
        cwd=root,
        env=environment,
        capture_output=True,
        text=True,
        check=False,
    )


class FastCiWorkflowTests(unittest.TestCase):
    def test_python_compile_is_fatal_and_covers_all_owned_python_sources(self) -> None:
        script = step_script(workflow_document(), "Синтаксис Python")
        expected = "python3 -m compileall -q " + " ".join(PYTHON_TARGETS)
        self.assertIn(expected, script)
        self.assertEqual(script.count("python3 -m compileall"), 1)
        self.assertNotIn("|| true", script)
        self.assertNotIn("wsm/", script)

    def test_python_compile_accepts_a_clean_tree(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            populate_clean_python_roots(root)
            result = subprocess.run(
                compile_command(),
                cwd=root,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_python_compile_rejects_invalid_source_in_every_owned_tree(self) -> None:
        for target in PYTHON_TARGETS:
            with self.subTest(target=target), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                populate_clean_python_roots(root)
                target_path = root / target
                invalid = target_path if target.endswith(".py") else target_path / "invalid.py"
                invalid.write_text("def broken(:\n", encoding="utf-8")
                result = subprocess.run(
                    compile_command(),
                    cwd=root,
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertNotEqual(
                    result.returncode,
                    0,
                    f"compileall did not reject invalid Python under {target}",
                )

    def test_conflict_scan_waits_for_grep_and_checks_its_exit_status(self) -> None:
        script = step_script(workflow_document(), "Немає conflict-маркерів")
        self.assertIn("if grep -rnE", script)
        self.assertIn('>"$CONFLICTS"', script.replace(" ", ""))
        self.assertIn("GREP_STATUS=$?", script)
        self.assertIn('[[ "$GREP_STATUS" -ne 1 ]]', script)
        self.assertNotIn("| head", script)

    def test_conflict_scan_detects_large_match_sets(self) -> None:
        script = step_script(workflow_document(), "Немає conflict-маркерів")
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            for index in range(200):
                (root / f"conflict-{index:03}.py").write_text(
                    "<<<<<<< HEAD\n=======\n>>>>>>> incoming\n",
                    encoding="utf-8",
                )
            result = subprocess.run(
                ["bash", "-e", "-u", "-o", "pipefail", "-c", script],
                cwd=root,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("FAIL: знайдено conflict-маркери", result.stdout)

    def test_conflict_scan_accepts_a_clean_temporary_tree(self) -> None:
        script = step_script(workflow_document(), "Немає conflict-маркерів")
        with tempfile.TemporaryDirectory() as directory:
            result = subprocess.run(
                ["bash", "-e", "-u", "-o", "pipefail", "-c", script],
                cwd=directory,
                capture_output=True,
                text=True,
                check=False,
            )
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("OK: conflict-маркерів немає", result.stdout)


    def test_scheme_scan_accepts_a_valid_module(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            modules = root / "wsm"
            modules.mkdir()
            (modules / "example.scm").write_text(
                "(define-module (wsm example))\n",
                encoding="utf-8",
            )
            result = run_scheme_module_scan(root)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("OK: усі wsm/*.scm мають define-module", result.stdout)

    def test_scheme_scan_rejects_a_missing_module_directory(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            result = run_scheme_module_scan(Path(directory))
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("Scheme module tree is missing", result.stdout)

    def test_scheme_scan_rejects_an_empty_module_tree(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "wsm").mkdir()
            result = run_scheme_module_scan(root)
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("No Scheme modules found", result.stdout)

    def test_scheme_scan_rejects_modules_without_define_module(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            modules = root / "wsm"
            modules.mkdir()
            (modules / "broken.scm").write_text("(display 'not-a-module)\n", encoding="utf-8")
            result = run_scheme_module_scan(root)
            self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
            self.assertIn("FAIL: wsm/broken.scm", result.stdout)

    def test_scheme_scan_propagates_find_errors(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            modules = root / "wsm"
            modules.mkdir()
            (modules / "valid.scm").write_text(
                "(define-module (wsm valid))\n",
                encoding="utf-8",
            )
            fake_bin = root / "fake-bin"
            fake_bin.mkdir()
            fake_find = fake_bin / "find"
            fake_find.write_text("#!/bin/sh\nexit 23\n", encoding="utf-8")
            fake_find.chmod(0o755)
            result = run_scheme_module_scan(root, fake_bin)
            self.assertEqual(result.returncode, 23, result.stdout + result.stderr)
            self.assertIn("find exit 23", result.stdout)

    def test_scheme_scan_checks_find_status_and_nonempty_inventory(self) -> None:
        script = scheme_module_scan_script()
        self.assertIn("if find wsm -type f -name '*.scm' -print", script)
        self.assertIn("FIND_STATUS=$?", script)
        self.assertIn('if [[ ! -s "$MODULES" ]]', script)
        self.assertNotIn("< <(find", script)

    def test_fast_ci_has_no_shared_concurrency_group(self) -> None:
        self.assertFalse(has_shared_concurrency(workflow_document()))

    def test_detector_rejects_shared_workflow_group(self) -> None:
        fixture = {
            "concurrency": {"group": "fast-ci-main", "queue": "max", "cancel-in-progress": "false"},
            "jobs": {"fast": {"runs-on": "ubuntu-latest"}},
        }
        self.assertTrue(has_shared_concurrency(fixture))

    def test_detector_rejects_shared_job_group(self) -> None:
        fixture = {
            "jobs": {
                "fast": {
                    "runs-on": "ubuntu-latest",
                    "concurrency": {"group": "fast-ci-main", "queue": "max", "cancel-in-progress": "false"},
                }
            }
        }
        self.assertTrue(has_shared_concurrency(fixture))

    def test_detector_accepts_workflow_without_any_shared_group(self) -> None:
        fixture = {
            "on": {"push": {"branches": ["main"]}},
            "jobs": {"fast": {"runs-on": "ubuntu-latest"}},
        }
        self.assertFalse(has_shared_concurrency(fixture))

    def test_scheme_scan_materializes_inventory_and_checks_find_result(self) -> None:
        script = step_script(
            workflow_document(),
            "Кожен .scm під wsm/ має define-module",
        )
        self.assertIn("test -d wsm", script)
        self.assertIn("find wsm -type f -name '*.scm' -print", script)
        self.assertIn('if [[ ! -s "$MODULES" ]]', script)
        self.assertIn('done <"$MODULES"', script)
        self.assertNotIn("<(find", script)

    def run_scheme_scan(self, root: Path) -> subprocess.CompletedProcess[str]:
        script = step_script(
            workflow_document(),
            "Кожен .scm під wsm/ має define-module",
        )
        return subprocess.run(
            ["bash", "-e", "-u", "-o", "pipefail", "-c", script],
            cwd=root,
            capture_output=True,
            text=True,
            check=False,
        )

    def test_scheme_scan_accepts_a_nonempty_valid_tree(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            modules = root / "wsm" / "packages"
            modules.mkdir(parents=True)
            (modules / "valid.scm").write_text(
                "(define-module (wsm packages valid))\\n",
                encoding="utf-8",
            )
            result = self.run_scheme_scan(root)
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("OK: усі wsm/*.scm мають define-module", result.stdout)

    def test_scheme_scan_rejects_a_missing_wsm_directory(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            result = self.run_scheme_scan(Path(directory))
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("Немає каталогу wsm/", result.stdout)

    def test_scheme_scan_rejects_an_empty_wsm_directory(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            (Path(directory) / "wsm").mkdir()
            result = self.run_scheme_scan(Path(directory))
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("немає жодного .scm модуля", result.stdout)

    def test_scheme_scan_rejects_a_module_without_define_module(self) -> None:
        with tempfile.TemporaryDirectory() as directory:
            modules = Path(directory) / "wsm" / "packages"
            modules.mkdir(parents=True)
            (modules / "invalid.scm").write_text(
                "(display \"not a module\")\\n",
                encoding="utf-8",
            )
            result = self.run_scheme_scan(Path(directory))
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
            self.assertIn("без define-module", result.stdout)


if __name__ == "__main__":
    unittest.main()
