#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-Volnist
"""Read-only diagnostics for KDE Plasma session, KWin decorations and panel tasks.

This tool never changes KDE configuration, restarts services, or invokes a
privileged command. Its output separates process/session failures from missing
user configuration so that a desktop defect is not "fixed" by guessing.
"""

from __future__ import annotations

import argparse
import configparser
import json
import os
import re
from pathlib import Path
import subprocess
from typing import Any


TASK_MANAGER_IDS = {
    "org.kde.plasma.taskmanager",
    "org.kde.plasma.icontasks",
}
PANEL_PLUGIN_ID = "org.kde.panel"
DECORATION_GROUP = "org.kde.kdecoration2"


def _read_ini(path: Path) -> configparser.ConfigParser:
    parser = configparser.ConfigParser(interpolation=None, strict=False)
    parser.optionxform = str
    try:
        parser.read(path, encoding="utf-8")
    except (OSError, UnicodeError, configparser.Error):
        pass
    return parser


def _proc_processes(proc_root: Path = Path("/proc")) -> dict[str, list[dict[str, Any]]]:
    """Return matching KDE processes using procfs only."""
    found: dict[str, list[dict[str, Any]]] = {
        "plasmashell": [],
        "kwin_wayland": [],
        "kwin_x11": [],
    }
    try:
        entries = list(proc_root.iterdir())
    except OSError:
        return found

    for entry in entries:
        if not entry.name.isdigit():
            continue
        try:
            name = (entry / "comm").read_text(encoding="utf-8").strip()
            raw = (entry / "cmdline").read_bytes()
        except OSError:
            continue
        if name not in found:
            continue
        argv = [part.decode("utf-8", "replace") for part in raw.split(b"\0") if part]
        found[name].append({"pid": int(entry.name), "argv": argv[:8]})
    for processes in found.values():
        processes.sort(key=lambda item: item["pid"])
    return found


def _find_default_panel_template(data_dirs: str) -> list[str]:
    matches: list[str] = []
    for directory in data_dirs.split(os.pathsep):
        if not directory:
            continue
        root = Path(directory) / "plasma" / "layout-templates" / "org.kde.plasma.desktop.defaultPanel"
        if (root / "metadata.json").is_file() or (root / "contents" / "layout.js").is_file():
            matches.append(str(root))
    return matches


def _panel_layout(path: Path) -> dict[str, Any]:
    """Inspect the Plasma applet layout without interpreting or executing it."""
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeError):
        return {
            "config_exists": False,
            "panel_containments": 0,
            "task_manager_applets": [],
            "applets": [],
        }

    section = ""
    applets: list[dict[str, str]] = []
    panel_containments: set[str] = set()
    containment_re = re.compile(r"^\[Containments\]\[(\d+)\](?:\[(.*)\])?$")
    applet_re = re.compile(r"^\[Containments\]\[(\d+)\]\[Applets\]\[(\d+)\]$")
    current_applet: dict[str, str] | None = None
    current_containment: str | None = None

    for raw_line in lines:
        line = raw_line.strip()
        if not line or line.startswith(("#", ";")):
            continue
        if line.startswith("[") and line.endswith("]"):
            section = line[1:-1]
            match = applet_re.match(line)
            if match:
                current_applet = {"containment_id": match.group(1), "applet_id": match.group(2)}
                applets.append(current_applet)
                current_containment = None
            else:
                current_applet = None
                match = containment_re.match(line)
                if match:
                    current_containment = match.group(1)
                else:
                    current_containment = None
            continue
        if "=" not in line:
            continue
        key, value = (part.strip() for part in line.split("=", 1))
        if current_applet is not None and key == "plugin":
            current_applet["plugin"] = value
        elif current_containment is not None and key == "plugin" and value == PANEL_PLUGIN_ID:
            panel_containments.add(current_containment)

    task_managers = [
        applet for applet in applets if applet.get("plugin") in TASK_MANAGER_IDS
    ]
    return {
        "config_exists": True,
        "panel_containments": len(panel_containments),
        "task_manager_applets": task_managers,
        "applets": applets,
    }


def _version(command: str) -> str | None:
    try:
        result = subprocess.run(
            [command, "--version"],
            check=False,
            capture_output=True,
            text=True,
            timeout=3,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    output = (result.stdout or result.stderr).strip().splitlines()
    return output[0][:240] if output else None


def collect_report(home: Path | None = None, environ: dict[str, str] | None = None,
                   proc_root: Path = Path("/proc")) -> dict[str, Any]:
    env = os.environ if environ is None else environ
    home_path = Path.home() if home is None else home
    config_dir = Path(env.get("XDG_CONFIG_HOME", str(home_path / ".config")))
    kwinrc = config_dir / "kwinrc"
    appletsrc = config_dir / "plasma-org.kde.plasma.desktop-appletsrc"
    kwin = _read_ini(kwinrc)
    decoration = dict(kwin[DECORATION_GROUP]) if kwin.has_section(DECORATION_GROUP) else {}
    processes = _proc_processes(proc_root)
    data_dirs = env.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share")
    panel = _panel_layout(appletsrc)
    panel["default_panel_templates"] = _find_default_panel_template(data_dirs)

    hints: list[str] = []
    if not processes["kwin_wayland"] and not processes["kwin_x11"]:
        hints.append("KWin process not found: window decorations and window management are not running in this session.")
    if not processes["plasmashell"]:
        hints.append("plasmashell process not found: the Plasma panel and its task manager cannot be displayed.")
    if processes["plasmashell"] and panel["config_exists"] and not panel["task_manager_applets"]:
        hints.append("No task-manager applet is recorded in the user's Plasma layout; inspect the default-panel template and user layout.")
    if panel["task_manager_applets"] and panel["panel_containments"] == 0:
        hints.append("A task-manager applet exists, but no panel containment was detected in the saved layout.")
    if decoration.get("NoPlugin", "").lower() in {"true", "1", "yes"}:
        hints.append("KWin decoration NoPlugin is enabled in kwinrc.")
    if decoration.get("library") and "breeze" not in decoration.get("library", "").lower():
        hints.append("The configured KWin decoration plugin is not recognizably Breeze; verify that the selected plugin is installed.")
    if not hints:
        hints.append("No obvious process/configuration failure detected; inspect the live session and KWin/Plasma logs.")

    return {
        "schema": "wsm-kde-session-diagnostics/1",
        "session": {
            "desktop": env.get("XDG_CURRENT_DESKTOP"),
            "session_desktop": env.get("XDG_SESSION_DESKTOP"),
            "session_type": env.get("XDG_SESSION_TYPE"),
            "wayland_display_set": bool(env.get("WAYLAND_DISPLAY")),
            "display_set": bool(env.get("DISPLAY")),
        },
        "versions": {
            "plasmashell": _version("plasmashell"),
            "kwin_wayland": _version("kwin_wayland"),
            "kwin_x11": _version("kwin_x11"),
        },
        "processes": processes,
        "window_decorations": {
            "config_path": str(kwinrc),
            "config_exists": kwinrc.is_file(),
            "plugin": decoration.get("library"),
            "theme": decoration.get("theme"),
            "buttons_on_left": decoration.get("ButtonsOnLeft"),
            "buttons_on_right": decoration.get("ButtonsOnRight"),
            "no_plugin": decoration.get("NoPlugin"),
            "expected_button_codes": {"minimize": "I", "maximize": "A", "close": "X"},
        },
        "panel": {
            "config_path": str(appletsrc),
            **panel,
        },
        "hints": hints,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--home", type=Path, help="inspect this HOME instead of the current user's HOME")
    parser.add_argument("--json", action="store_true", help="emit the full JSON report (default)")
    args = parser.parse_args()
    print(json.dumps(collect_report(home=args.home), ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
