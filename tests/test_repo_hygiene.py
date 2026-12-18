# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Repository hygiene rules learned from Omarchy, enforced at real boundaries.

Static source checks protect narrow policies; runtime behavior belongs in
focused tests or an explicitly launched acceptance run that executes it. A filename appearing in a
test is not evidence that the script works.
"""

from __future__ import annotations

import ast
import json
import re
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "scripts"
sys.path.insert(0, str(ROOT))
PYTHON_SECURITY_DIRS = ("scripts",)

PIPE_TO_SHELL = re.compile(
    r"\b(?:curl|wget)\b[^|\n]*\|\s*(?:sudo\s+)?(?:bash|sh)\b",
    re.IGNORECASE,
)


def find_pipe_to_shell(source: str) -> list[str]:
    """Find download-to-shell pipes, including shell backslash-newline joins."""
    normalized = re.sub(r"\\\r?\n[ \t]*", " ", source)
    return [match.group(0) for match in PIPE_TO_SHELL.finditer(normalized)]


def _resolved_call_name(
    node: ast.AST,
    module_aliases: dict[str, str],
    direct_imports: dict[str, str],
) -> str | None:
    if isinstance(node, ast.Name):
        return direct_imports.get(node.id, module_aliases.get(node.id, node.id))
    if isinstance(node, ast.Attribute):
        parent = _resolved_call_name(node.value, module_aliases, direct_imports)
        return f"{parent}.{node.attr}" if parent else None
    return None


def find_unsafe_shell_calls(source: str) -> list[str]:
    """Find Python APIs that hand command text to a shell, resolving import aliases."""
    tree = ast.parse(source)
    module_aliases: dict[str, str] = {}
    direct_imports: dict[str, str] = {}

    for node in ast.walk(tree):
        if isinstance(node, ast.Import):
            for alias in node.names:
                if alias.name in {"os", "subprocess", "asyncio"}:
                    module_aliases[alias.asname or alias.name] = alias.name
        elif isinstance(node, ast.ImportFrom) and node.module in {
            "os", "subprocess", "asyncio"
        }:
            for alias in node.names:
                direct_imports[alias.asname or alias.name] = (
                    f"{node.module}.{alias.name}"
                )

    always_shell = {
        "os.system",
        "os.popen",
        "subprocess.getoutput",
        "subprocess.getstatusoutput",
        "asyncio.create_subprocess_shell",
    }
    shell_keyword_apis = {
        "subprocess.run",
        "subprocess.Popen",
        "subprocess.call",
        "subprocess.check_call",
        "subprocess.check_output",
    }

    offenders: list[str] = []
    for node in ast.walk(tree):
        if not isinstance(node, ast.Call):
            continue
        name = _resolved_call_name(node.func, module_aliases, direct_imports)
        if name in always_shell:
            offenders.append(f"line {node.lineno}: {name}")
            continue
        if name in shell_keyword_apis and any(
            keyword.arg == "shell"
            and isinstance(keyword.value, ast.Constant)
            and keyword.value.value is True
            for keyword in node.keywords
        ):
            offenders.append(f"line {node.lineno}: {name}(shell=True)")
    return offenders


def documentation_files() -> list[Path]:
    return [
        path for path in ROOT.rglob("*.md")
        if ".git" not in path.parts and "skills" not in path.parts
    ]


def read_repo_text(path: Path) -> str:
    """Читає текст, не прив'язуючись до кодування файла.

    Вказівка власника переводить джерела на байти KOI8-U, тож частина файлів
    уже не є UTF-8. Перевірка не має падати на декодуванні: спершу UTF-8,
    далі KOI8-U, і лише тоді заміна байтів. Твердження нижче від цього не
    слабшають — вони працюють із тим самим текстом.
    """
    raw = path.read_bytes()
    for encoding in ("utf-8", "koi8-u"):
        try:
            return raw.decode(encoding)
        except UnicodeDecodeError:
            continue
    return raw.decode("utf-8", errors="replace")

class DownloadExecutionPolicyTests(unittest.TestCase):
    def test_documentation_never_pipes_a_download_into_a_shell(self) -> None:
        offenders: list[str] = []
        for path in documentation_files():
            matches = find_pipe_to_shell(
                path.read_text(encoding="utf-8", errors="replace")
            )
            offenders.extend(
                f"{path.relative_to(ROOT)}: {match}" for match in matches
            )
        self.assertEqual(offenders, [], "pipe-to-shell found: " + "; ".join(offenders))

    def test_project_scripts_never_pipe_a_download_into_a_shell(self) -> None:
        offenders: list[str] = []
        for path in SCRIPTS.rglob("*"):
            if not path.is_file():
                continue
            matches = find_pipe_to_shell(
                path.read_text(encoding="utf-8", errors="replace")
            )
            offenders.extend(
                f"{path.relative_to(ROOT)}: {match}" for match in matches
            )
        self.assertEqual(offenders, [], "pipe-to-shell found: " + "; ".join(offenders))

    def test_multiline_download_pipe_to_shell_is_detected(self) -> None:
        source = (
            "curl --fail --location https://example.invalid/install.sh \\\n"
            "  | sudo bash"
        )
        self.assertEqual(len(find_pipe_to_shell(source)), 1)

    def test_download_to_file_can_be_inspected_before_execution(self) -> None:
        source = (
            "curl --fail --location --output install.sh https://example.invalid/install.sh\n"
            "sha256sum install.sh\n"
            "sed -n '1,120p' install.sh\n"
            "bash install.sh"
        )
        self.assertEqual(find_pipe_to_shell(source), [])


class ShellInvocationPolicyTests(unittest.TestCase):
    def test_project_modules_do_not_use_shell_interpreting_apis(self) -> None:
        offenders: list[str] = []
        for directory in PYTHON_SECURITY_DIRS:
            for path in sorted((ROOT / directory).rglob("*.py")):
                source = path.read_text(encoding="utf-8", errors="replace")
                offenders.extend(
                    f"{path.relative_to(ROOT)}: {item}"
                    for item in find_unsafe_shell_calls(source)
                )
        self.assertEqual(
            offenders, [], "shell interpretation found: " + "; ".join(offenders)
        )

    def test_ast_guard_detects_module_alias_and_shell_keyword(self) -> None:
        source = (
            "import subprocess as sp\n"
            "sp.run(['echo', 'hi'], shell=True)\n"
            "import os as operating_system\n"
            "operating_system.system('id')\n"
        )
        found = find_unsafe_shell_calls(source)
        self.assertEqual(len(found), 2)
        self.assertTrue(any("subprocess.run(shell=True)" in item for item in found))
        self.assertTrue(any("os.system" in item for item in found))

    def test_ast_guard_detects_direct_import_aliases(self) -> None:
        source = (
            "from os import popen as open_pipe\n"
            "from asyncio import create_subprocess_shell as launch_shell\n"
            "open_pipe('id')\n"
            "launch_shell('echo hello')\n"
        )
        found = find_unsafe_shell_calls(source)
        self.assertEqual(len(found), 2)
        self.assertTrue(any("os.popen" in item for item in found))
        self.assertTrue(any("asyncio.create_subprocess_shell" in item for item in found))

    def test_ast_guard_ignores_comments_and_string_literals(self) -> None:
        source = (
            "# subprocess.run(command, shell=True) is forbidden\n"
            "example = \"os.system('not executed')\"\n"
            "subprocess.run(['echo', 'safe'], check=True)\n"
        )
        self.assertEqual(find_unsafe_shell_calls(source), [])


class ShellSyntaxTests(unittest.TestCase):
    def test_every_shell_script_parses(self) -> None:
        """Syntax validation is useful but does not claim runtime correctness."""
        for path in sorted(SCRIPTS.rglob("*.sh")):
            with self.subTest(script=path.relative_to(ROOT)):
                completed = subprocess.run(
                    ["bash", "-n", str(path)],
                    capture_output=True,
                    text=True,
                    check=False,
                )
                self.assertEqual(completed.returncode, 0, completed.stderr)


class DecisionStatusTests(unittest.TestCase):
    """Two ADRs must not both claim to be the accepted answer."""

    def test_only_one_installer_adr_claims_to_be_accepted(self) -> None:
        accepted = []
        for path in sorted((ROOT / "docs" / "decisions").glob("*.md")):
            text = read_repo_text(path)
            if "instal" not in text.lower()[:400]:
                continue
            head = text[:600].lower()
            if "статус: прийнято" in head or "status: accepted" in head:
                accepted.append(path.name)
        self.assertLessEqual(
            len(accepted), 1,
            f"more than one installer decision claims acceptance: {accepted}",
        )

    def test_adr_0008_is_archived_and_not_an_active_frontend(self) -> None:
        text = (ROOT / "docs" / "decisions" / "0008-calamares-backend-module.md").read_text(encoding="utf-8")
        self.assertIn("superseded", text.lower())
        self.assertIn("ADR 0017", text)
        self.assertIn("FPC", text)


class VersionedArtifactTests(unittest.TestCase):
    def test_every_schema_pins_its_own_version(self) -> None:
        schemas = sorted((ROOT / "schemas").glob("*.json"))
        self.assertTrue(schemas, "no schemas found")
        for path in schemas:
            with self.subTest(schema=path.name):
                document = json.loads(path.read_text(encoding="utf-8"))
                properties = document.get("properties", {})
                pinned = any(
                    "const" in properties.get(field, {})
                    for field in ("schema", "schema_version")
                )
                self.assertTrue(
                    pinned,
                    f"{path.name} does not pin schema or schema_version with a const",
                )

    def test_native_hardware_report_publishes_its_declared_schema_scope(self) -> None:
        source = read_repo_text(ROOT / "tools" / "pascal" / "wsm_hwcheck.pas")
        self.assertIn("SchemaVersion = '1.0.0'", source)
        self.assertIn('"functional_tests":[]', source)
        self.assertIn('"scope":"unprivileged-read-only"', source)
        self.assertIn("PCI identity only; USB, CPU and memory are not collected here", source)



if __name__ == "__main__":
    unittest.main()
