# SPDX-License-Identifier: LicenseRef-Volnist
"""Behavioral tests for the read-only KDE session diagnostics."""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "scripts"))

from diagnose_kde_session import collect_report, _panel_layout, _proc_processes  # noqa: E402


class KdeSessionDiagnosticsTests(unittest.TestCase):
    def test_panel_layout_detects_panel_and_task_manager(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "plasma-org.kde.plasma.desktop-appletsrc"
            path.write_text(
                "[Containments][1]\nplugin=org.kde.panel\n"
                "[Containments][1][Applets][7]\nplugin=org.kde.plasma.taskmanager\n",
                encoding="utf-8",
            )
            report = _panel_layout(path)
        self.assertTrue(report["config_exists"])
        self.assertEqual(report["panel_containments"], 1)
        self.assertEqual(len(report["task_manager_applets"]), 1)

    def test_panel_layout_does_not_treat_unrelated_widget_as_task_manager(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "appletsrc"
            path.write_text(
                "[Containments][1]\nplugin=org.kde.panel\n"
                "[Containments][1][Applets][7]\nplugin=org.kde.plasma.digitalclock\n",
                encoding="utf-8",
            )
            report = _panel_layout(path)
        self.assertEqual(report["panel_containments"], 1)
        self.assertEqual(report["task_manager_applets"], [])

    def test_missing_layout_is_reported_without_creating_it(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            path = Path(temporary) / "missing-appletsrc"
            report = _panel_layout(path)
            self.assertFalse(path.exists())
        self.assertFalse(report["config_exists"])

    def test_proc_scan_finds_only_relevant_kde_processes(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            for pid, name in (("10", "plasmashell"), ("11", "kwin_wayland"), ("12", "bash")):
                process = root / pid
                process.mkdir()
                (process / "comm").write_text(name, encoding="utf-8")
                (process / "cmdline").write_bytes((name + "\0--test\0").encode())
            result = _proc_processes(root)
        self.assertEqual([item["pid"] for item in result["plasmashell"]], [10])
        self.assertEqual([item["pid"] for item in result["kwin_wayland"]], [11])
        self.assertEqual(result["kwin_x11"], [])

    def test_report_is_read_only_and_separates_session_signals(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            home = Path(temporary)
            config = home / ".config"
            config.mkdir()
            (config / "kwinrc").write_text(
                "[org.kde.kdecoration2]\nlibrary=org.kde.kwin.aurorae\n"
                "ButtonsOnRight=IAX\n",
                encoding="utf-8",
            )
            env = {
                "XDG_CONFIG_HOME": str(config),
                "XDG_CURRENT_DESKTOP": "KDE",
                "XDG_SESSION_TYPE": "wayland",
                "XDG_DATA_DIRS": "",
                "WAYLAND_DISPLAY": "wayland-0",
            }
            with patch("diagnose_kde_session._version", return_value=None), patch(
                "diagnose_kde_session._proc_processes",
                return_value={"plasmashell": [], "kwin_wayland": [], "kwin_x11": []},
            ):
                report = collect_report(home=home, environ=env, proc_root=home / "proc")
            self.assertFalse((config / "plasma-org.kde.plasma.desktop-appletsrc").exists())
        self.assertEqual(report["schema"], "wsm-kde-session-diagnostics/1")
        self.assertEqual(report["session"]["session_type"], "wayland")
        self.assertEqual(report["window_decorations"]["buttons_on_right"], "IAX")
        self.assertTrue(any("KWin process not found" in hint for hint in report["hints"]))
        self.assertTrue(any("plasmashell process not found" in hint for hint in report["hints"]))


if __name__ == "__main__":
    unittest.main()
