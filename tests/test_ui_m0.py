# SPDX-License-Identifier: LicenseRef-Volnist
"""M0 і M1 єдиної UI-системи (#948): кадровий буфер 1 біт, вікна, еталонні кадри.

Тест збирає `ui/src/vyshnia_m0.lpr` справжнім Free Pascal і порівнює побайтово
кадри з еталонами в `ui/expected/`. Еталони `empty` і `rect` додатково відтворені
тут незалежно, на Python, за описом формату, а не за кодом Pascal: так еталон не
може збігатися з програмою лише тому, що його з неї отримали.

Якщо FPC немає, перевірка збирання пропускається (skip) і це видно у виводі.
"""

from __future__ import annotations

import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
UI = ROOT / "ui"
SCENES = ("empty", "rect", "desktop")
W, H = 120, 80
GRAY25 = (0x88, 0x22, 0x88, 0x22, 0x88, 0x22, 0x88, 0x22)


def find_fpc() -> str | None:
    env = os.environ.get("FPC")
    if env and shutil.which(env):
        return shutil.which(env)
    return shutil.which("fpc")


def pbm(width: int, height: int, rows: list[list[int]]) -> bytes:
    """PBM P4 за описом формату: старший біт байта = лівий піксель, 1 = чорний."""
    stride = (width + 7) // 8
    out = bytearray(f"P4\n{width} {height}\n".encode())
    for row in rows:
        line = bytearray(stride)
        for x, v in enumerate(row):
            if v:
                line[x >> 3] |= 0x80 >> (x & 7)
        out += line
    return bytes(out)


def reference_empty() -> bytes:
    return pbm(W, H, [[0] * W for _ in range(H)])


def reference_rect() -> bytes:
    grid = [[0] * W for _ in range(H)]
    for y in range(16, 64):
        for x in range(20, 100):
            grid[y][x] = (GRAY25[y & 7] >> (7 - (x & 7))) & 1
    for x in range(20, 100):
        grid[16][x] = grid[63][x] = 1
    for y in range(16, 64):
        grid[y][20] = grid[y][99] = 1
    return pbm(W, H, grid)


class UiM0Tests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.tmp = tempfile.TemporaryDirectory()
        cls.addClassCleanup(cls.tmp.cleanup)
        cls.fpc = find_fpc()
        cls.exe = None
        if cls.fpc is None:
            return
        build = Path(cls.tmp.name) / "build"
        build.mkdir()
        exe = build / ("vyshnia-m0.exe" if os.name == "nt" else "vyshnia-m0")
        result = subprocess.run(
            [cls.fpc, "-Mobjfpc", "-Sh", "-O2", "-vewn", f"-FU{build}", f"-o{exe}",
             str(UI / "src" / "vyshnia_m0.lpr")],
            capture_output=True, text=True, cwd=cls.tmp.name,
        )
        if result.returncode != 0:
            raise AssertionError("збирання не вдалося:\n" + result.stdout + result.stderr)
        cls.exe = exe

    def need_exe(self) -> Path:
        if self.exe is None:
            self.skipTest("Free Pascal не знайдено: збирання пропущено")
        return self.exe

    def run_exe(self, *args: str) -> subprocess.CompletedProcess:
        return subprocess.run([str(self.need_exe()), *args], capture_output=True, cwd=self.tmp.name)

    def test_expected_files_are_well_formed(self) -> None:
        for name in SCENES:
            data = (UI / "expected" / f"m0-{name}.pbm").read_bytes()
            header = f"P4\n{W} {H}\n".encode()
            self.assertTrue(data.startswith(header), name)
            self.assertEqual(len(data), len(header) + ((W + 7) // 8) * H, name)

    def test_empty_and_rect_match_independent_reference(self) -> None:
        self.assertEqual((UI / "expected" / "m0-empty.pbm").read_bytes(), reference_empty())
        self.assertEqual((UI / "expected" / "m0-rect.pbm").read_bytes(), reference_rect())

    def test_selftest_passes(self) -> None:
        # VY_QUICK=1 (ui/check-fast.ps1): коротша «мавпа»; повний прогін робить CI
        result = self.run_exe("--selftest-quick" if os.environ.get("VY_QUICK") else "--selftest")
        self.assertEqual(result.returncode, 0, result.stdout.decode("utf-8", "replace"))

    def test_ukrainian_keyboard_field_replay(self) -> None:
        if self.fpc is None:
            self.skipTest("Free Pascal не знайдено: keyboard replay harness не зібрано")

        build = Path(self.tmp.name) / "keyboard-build"
        build.mkdir()
        exe = build / ("keyboard_field_replay_selftest.exe" if os.name == "nt" else "keyboard_field_replay_selftest")
        source = UI / "tests" / "keyboard_field_replay_selftest.lpr"
        result = subprocess.run(
            [self.fpc, "-Mobjfpc", "-Sh", "-O2", "-vewn", f"-FU{build}",
             f"-Fu{UI / 'src'}", f"-o{exe}", str(source)],
            capture_output=True, text=True, cwd=self.tmp.name,
        )
        self.assertEqual(result.returncode, 0, "keyboard harness build failed:\n" + result.stdout + result.stderr)

        run = subprocess.run([str(exe)], capture_output=True, text=True, cwd=self.tmp.name)
        self.assertEqual(run.returncode, 0, run.stdout + run.stderr)
        self.assertIn("all keyboard field replay checks passed", run.stdout)

    def test_scenes_match_committed_frames(self) -> None:
        for name in SCENES:
            out = Path(self.tmp.name) / f"{name}.pbm"
            out.unlink(missing_ok=True)
            result = self.run_exe("--scene", name, "--pbm", str(out))
            self.assertEqual(result.returncode, 0, name)
            self.assertEqual(out.read_bytes(), (UI / "expected" / f"m0-{name}.pbm").read_bytes(), name)

    def test_replay_matches_committed_frame(self) -> None:
        for name in ("m1-drag", "m1-max", "m2-keys", "m3-dock", "m4-showcase", "m5-menu"):
            out = Path(self.tmp.name) / f"{name}.pbm"
            out.unlink(missing_ok=True)
            extra = ("--showcase",) if name in ("m4-showcase", "m5-menu") else ()
            result = self.run_exe("--replay", str(UI / "expected" / f"{name}.replay"), *extra, "--pbm", str(out))
            self.assertEqual(result.returncode, 0, result.stdout.decode("utf-8", "replace"))
            self.assertEqual(out.read_bytes(), (UI / "expected" / f"{name}.pbm").read_bytes(), name)

    def test_replay_changes_the_frame(self) -> None:
        # Сеанси справді щось змінюють: кадри відрізняються від початкового й один від одного.
        start = (UI / "expected" / "m0-desktop.pbm").read_bytes()
        drag = (UI / "expected" / "m1-drag.pbm").read_bytes()
        maxed = (UI / "expected" / "m1-max.pbm").read_bytes()
        self.assertEqual(len(drag), len(start))
        self.assertEqual(len(maxed), len(start))
        self.assertNotEqual(drag, start)
        self.assertNotEqual(maxed, start)
        self.assertNotEqual(maxed, drag)
        keys = (UI / "expected" / "m2-keys.pbm").read_bytes()
        self.assertEqual(len(keys), len(start))
        self.assertNotEqual(keys, start)
        self.assertNotEqual(keys, maxed)
        dock = (UI / "expected" / "m3-dock.pbm").read_bytes()
        self.assertEqual(len(dock), len(start))
        self.assertNotEqual(dock, start)
        self.assertNotEqual(dock, keys)
        showcase = (UI / "expected" / "m4-showcase.pbm").read_bytes()
        self.assertNotEqual(len(showcase), len(start))   # кадр показу 480x270
        menu = (UI / "expected" / "m5-menu.pbm").read_bytes()
        self.assertEqual(len(menu), len(showcase))
        self.assertNotEqual(menu, showcase)   # випадаючий список щось додає до кадру

    def test_cells_match_committed_frame(self) -> None:
        out = Path(self.tmp.name) / "cells.pbm"
        result = self.run_exe("--scene", "cells", "--pbm", str(out))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(out.read_bytes(), (UI / "expected" / "m6-cells.pbm").read_bytes())

    def test_specimen_matches_committed_frame(self) -> None:
        out = Path(self.tmp.name) / "specimen.pbm"
        result = self.run_exe("--scene", "specimen", "--pbm", str(out))
        self.assertEqual(result.returncode, 0)
        self.assertEqual(out.read_bytes(), (UI / "expected" / "m4-specimen.pbm").read_bytes())

    def test_quit_stops_the_replay(self) -> None:
        # «вийти» з вікна «Увага» зупиняє сеанс: далі лежить сміття, яке без виходу дало б помилку
        script = Path(self.tmp.name) / "quit.replay"
        script.write_text("k ctrl+alt+del\nk shift+tab\nk enter\nце не подія\n", encoding="utf-8")
        result = self.run_exe("--replay", str(script), "--showcase", "--pbm", str(Path(self.tmp.name) / "quit.pbm"))
        self.assertEqual(result.returncode, 0, result.stdout.decode("utf-8", "replace"))
        broken = Path(self.tmp.name) / "no-quit.replay"
        broken.write_text("k alt+f4\nце не подія\n", encoding="utf-8")
        result = self.run_exe("--replay", str(broken), "--showcase")
        self.assertEqual(result.returncode, 1)

    def test_replay_rejects_bad_key(self) -> None:
        bad = Path(self.tmp.name) / "bad-key.replay"
        bad.write_text("k ctrl+щ\n", encoding="utf-8")
        result = self.run_exe("--replay", str(bad))
        self.assertEqual(result.returncode, 1)
        self.assertIn("невідома клавіша", result.stdout.decode("utf-8", "replace"))

    def test_journal_needs_a_file(self) -> None:
        self.assertEqual(self.run_exe("--journal").returncode, 2)

    def test_replay_rejects_bad_input(self) -> None:
        bad = Path(self.tmp.name) / "bad.replay"
        bad.write_text("m 1\n", encoding="utf-8")
        self.assertEqual(self.run_exe("--replay", str(bad)).returncode, 1)
        self.assertEqual(self.run_exe("--replay", str(Path(self.tmp.name) / "nope.replay")).returncode, 1)

    def test_existing_output_is_not_overwritten(self) -> None:
        out = Path(self.tmp.name) / "keep.pbm"
        out.write_bytes(b"keep")
        result = self.run_exe("--scene", "empty", "--pbm", str(out))
        self.assertEqual(result.returncode, 1)
        self.assertEqual(out.read_bytes(), b"keep")

    def test_unknown_scene_and_bad_usage_are_refused(self) -> None:
        self.assertEqual(self.run_exe("--scene", "nope").returncode, 2)
        self.assertEqual(self.run_exe("--bogus").returncode, 2)

    def test_terminal_output_is_deterministic(self) -> None:
        first = self.run_exe("--ascii").stdout
        second = self.run_exe("--ascii").stdout
        self.assertEqual(first, second)
        self.assertEqual(len(first.splitlines()), H // 2)


if __name__ == "__main__":
    unittest.main()
