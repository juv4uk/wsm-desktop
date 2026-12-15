#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Headless QEMU acceptance for the live WSM desktop icon-style setting.

Build a disposable QCOW2 overlay, exercise the real desk dialog through QMP,
capture the flat/mixed/rebooted framebuffer, and verify every 32x32 icon
against the source pixel arrays. No host disks, network, display server, or
guest-agent package are required.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import zlib
from dataclasses import dataclass
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
SCREEN_W = 960
SCREEN_H = 540
POINTER_MAX = 32767
ICON_MATCH_MIN = 0.985
BOOT_TIMEOUT_SECONDS = 300
ICON_PRESS_X = 80
ICON_PRESS_Y = 470


@dataclass(frozen=True)
class PPM:
    width: int
    height: int
    pixels: bytes


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def parse_ppm(path: Path) -> PPM:
    data = path.read_bytes()
    position = 0

    def token() -> bytes:
        nonlocal position
        while position < len(data):
            byte = data[position]
            if byte in b" \t\r\n":
                position += 1
                continue
            if byte == ord("#"):
                while position < len(data) and data[position] not in (10, 13):
                    position += 1
                continue
            break
        start = position
        while position < len(data) and data[position] not in b" \t\r\n#":
            position += 1
        if position == start:
            raise ValueError("truncated PPM header")
        return data[start:position]

    magic = token()
    if magic != b"P6":
        raise ValueError(f"{path}: expected binary PPM (P6), got {magic!r}")
    width = int(token())
    height = int(token())
    maximum = int(token())
    if width < 1 or height < 1 or maximum != 255:
        raise ValueError(f"{path}: unsupported PPM geometry/range {width}x{height}/{maximum}")

    # The final header token is followed by one whitespace separator. QEMU's
    # screendump writes a newline here; do not strip arbitrary bytes from pixels.
    if position >= len(data) or data[position] not in b" \t\r\n":
        raise ValueError(f"{path}: PPM header has no pixel separator")
    if data[position:position + 2] == b"\r\n":
        position += 2
    else:
        position += 1

    pixels = data[position:]
    expected = width * height * 3
    if len(pixels) != expected:
        raise ValueError(f"{path}: expected {expected} RGB bytes, found {len(pixels)}")
    return PPM(width, height, pixels)


def ppm_to_png(ppm: PPM, destination: Path) -> None:
    stride = ppm.width * 3
    raw = b"".join(
        b"\x00" + ppm.pixels[y * stride:(y + 1) * stride]
        for y in range(ppm.height)
    )

    def chunk(kind: bytes, payload: bytes) -> bytes:
        body = kind + payload
        return (
            len(payload).to_bytes(4, "big")
            + body
            + (zlib.crc32(body) & 0xFFFFFFFF).to_bytes(4, "big")
        )

    header = (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ppm.width.to_bytes(4, "big")
                + ppm.height.to_bytes(4, "big")
                + bytes((8, 2, 0, 0, 0)))
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )
    destination.write_bytes(header)


def _pascal_constant(source: str, name: str) -> int:
    match = re.search(
        rf"^\s*{re.escape(name)}\s*=\s*(\d+)\s*;",
        source,
        flags=re.MULTILINE,
    )
    if not match:
        raise ValueError(f"cannot find Pascal constant {name}")
    return int(match.group(1))


def load_icon_contract() -> tuple[list[list[str]], list[list[str]], list[bool], list[tuple[int, int]]]:
    include = (ROOT / "ui/src/vy_icons_data.inc").read_text(encoding="utf-8")
    icons_source = (ROOT / "ui/src/vy_icons.pas").read_text(encoding="utf-8")
    wm_source = (ROOT / "ui/src/vy_wm.pas").read_text(encoding="utf-8")

    icon_size = _pascal_constant(icons_source, "IconSize")
    count = _pascal_constant(icons_source, "IconCount")
    menu_h = _pascal_constant(wm_source, "MenuBarH")
    dock_h = _pascal_constant(wm_source, "DockH")
    cell_w = _pascal_constant(wm_source, "IconCellW")
    cell_h = _pascal_constant(wm_source, "IconCellH")

    def read_rows(array_name: str) -> list[list[str]]:
        start = include.find(f"{array_name}: array")
        if start < 0:
            raise ValueError(f"{array_name} is missing from vy_icons_data.inc")
        end = include.find("\n  );", start)
        if end < 0:
            raise ValueError(f"{array_name} has no Pascal array terminator")
        block = include[start:end]
        flat = re.findall(r"'([#. ]+)'", block)
        if len(flat) != count * icon_size:
            raise ValueError(
                f"{array_name}: expected {count * icon_size} rows, found {len(flat)}"
            )
        if any(len(row) != icon_size for row in flat):
            raise ValueError(f"{array_name}: a row is not {icon_size} pixels wide")
        return [flat[i * icon_size:(i + 1) * icon_size] for i in range(count)]

    flat = read_rows("IconArt")
    mixed = read_rows("IconArtDither")
    mask_match = re.search(
        r"IconDitherEnabled:\s*array\[[^\]]+\]\s*of\s+Boolean\s*=\s*\(([^)]+)\)",
        include,
    )
    if not mask_match:
        raise ValueError("IconDitherEnabled mask is missing")
    mask = [value.strip().lower() == "true" for value in mask_match.group(1).split(",")]
    if len(mask) != count:
        raise ValueError(f"IconDitherEnabled: expected {count} entries, found {len(mask)}")

    rows = max(1, (SCREEN_H - dock_h - menu_h - 8) // cell_h)
    icon_positions: list[tuple[int, int]] = []
    for index in range(count):
        cell_x = SCREEN_W - cell_w - 4 - (index // rows) * cell_w
        cell_y = menu_h + 8 + (index % rows) * cell_h
        icon_x = cell_x + (cell_w - icon_size) // 2
        icon_positions.append((icon_x, cell_y))
    return flat, mixed, mask, icon_positions


def _brightness(pixel: bytes) -> int:
    return (int(pixel[0]) + int(pixel[1]) + int(pixel[2])) // 3


def icon_match_scores(
    ppm: PPM,
    patterns: list[list[str]],
    positions: list[tuple[int, int]],
    inverted: bool,
) -> list[float]:
    scores: list[float] = []
    for rows, (origin_x, origin_y) in zip(patterns, positions, strict=True):
        matched = 0
        total = 0
        for y, row in enumerate(rows):
            for x, expected in enumerate(row):
                if expected == " ":
                    continue
                offset = ((origin_y + y) * ppm.width + origin_x + x) * 3
                actual_dark = _brightness(ppm.pixels[offset:offset + 3]) < 128
                expected_dark = expected == "#"
                if inverted:
                    expected_dark = not expected_dark
                matched += actual_dark == expected_dark
                total += 1
        scores.append(matched / total if total else 0.0)
    return scores


def crop_icon(ppm: PPM, position: tuple[int, int], size: int = 32) -> bytes:
    x0, y0 = position
    chunks = []
    for y in range(y0, y0 + size):
        start = (y * ppm.width + x0) * 3
        chunks.append(ppm.pixels[start:start + size * 3])
    return b"".join(chunks)


def validate_icon_set(
    ppm: PPM,
    patterns: list[list[str]],
    positions: list[tuple[int, int]],
    inverted: bool | None = None,
) -> tuple[bool, bool, list[float]]:
    normal = icon_match_scores(ppm, patterns, positions, False)
    inverse = icon_match_scores(ppm, patterns, positions, True)
    if inverted is None:
        normal_min = min(normal)
        inverse_min = min(inverse)
        inverted = inverse_min > normal_min
    scores = inverse if inverted else normal
    return min(scores) >= ICON_MATCH_MIN, inverted, scores


class QMPClient:
    def __init__(self, path: Path, process: subprocess.Popen[bytes]) -> None:
        self.socket = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.socket.settimeout(1.0)
        self.buffer = bytearray()
        self.next_id = 1
        deadline = time.monotonic() + 30
        while True:
            if process.poll() is not None:
                raise RuntimeError("QEMU exited before its QMP socket was ready")
            try:
                self.socket.connect(str(path))
                break
            except (FileNotFoundError, ConnectionRefusedError):
                if time.monotonic() >= deadline:
                    raise TimeoutError(f"QMP socket did not become ready: {path}")
                time.sleep(0.25)

        greeting = self._read_message(time.monotonic() + 10)
        if "QMP" not in greeting:
            raise RuntimeError(f"unexpected QMP greeting: {greeting!r}")
        self.execute("qmp_capabilities", timeout=10)

    def _read_message(self, deadline: float) -> dict[str, Any]:
        while b"\n" not in self.buffer:
            remaining = deadline - time.monotonic()
            if remaining <= 0:
                raise TimeoutError("timed out waiting for QMP response")
            self.socket.settimeout(remaining)
            block = self.socket.recv(4096)
            if not block:
                raise ConnectionError("QMP socket closed")
            self.buffer.extend(block)
        line, _, rest = self.buffer.partition(b"\n")
        self.buffer = bytearray(rest)
        try:
            value = json.loads(line)
        except json.JSONDecodeError as exc:
            raise RuntimeError(f"invalid QMP JSON: {line[:200]!r}") from exc
        if not isinstance(value, dict):
            raise RuntimeError(f"unexpected QMP message: {value!r}")
        return value

    def execute(
        self,
        command: str,
        arguments: dict[str, Any] | None = None,
        timeout: float = 10,
    ) -> Any:
        command_id = self.next_id
        self.next_id += 1
        request: dict[str, Any] = {"execute": command, "id": command_id}
        if arguments is not None:
            request["arguments"] = arguments
        payload = json.dumps(request, separators=(",", ":")).encode("utf-8") + b"\r\n"
        self.socket.sendall(payload)
        deadline = time.monotonic() + timeout
        while True:
            response = self._read_message(deadline)
            if response.get("id") != command_id:
                continue
            if "error" in response:
                raise RuntimeError(f"QMP {command} failed: {response['error']}")
            return response.get("return")

    def hmp(self, command_line: str, timeout: float = 20) -> str:
        result = self.execute(
            "human-monitor-command",
            {"command-line": command_line},
            timeout=timeout,
        )
        return result if isinstance(result, str) else ""

    def pointer_move(self, x: int, y: int) -> None:
        x_value = round(max(0, min(SCREEN_W - 1, x)) * POINTER_MAX / (SCREEN_W - 1))
        y_value = round(max(0, min(SCREEN_H - 1, y)) * POINTER_MAX / (SCREEN_H - 1))
        self.execute("input-send-event", {"events": [
            {"type": "abs", "data": {"axis": "x", "value": x_value}},
            {"type": "abs", "data": {"axis": "y", "value": y_value}},
        ]})

    def button(self, button: str, down: bool) -> None:
        self.execute("input-send-event", {"events": [
            {"type": "btn", "data": {"button": button, "down": down}},
        ]})

    def send_key(self, key: str) -> None:
        self.hmp(f"sendkey {key} 100")
        time.sleep(0.12)

    def screendump(self, path: Path) -> PPM:
        self.hmp(f"screendump {path}", timeout=30)
        deadline = time.monotonic() + 5
        while not path.is_file() and time.monotonic() < deadline:
            time.sleep(0.05)
        if not path.is_file():
            raise RuntimeError(f"QEMU did not create screendump {path}")
        return parse_ppm(path)

    def close(self) -> None:
        try:
            self.socket.close()
        except OSError:
            pass


class QemuInstance:
    def __init__(
        self,
        binary: str,
        overlay: Path,
        work: Path,
        label: str,
        process_log: Path,
    ) -> None:
        self.binary = binary
        self.overlay = overlay
        self.work = work
        self.label = label
        self.qmp_path = work / f"{label}.qmp"
        self.serial_path = work / f"{label}.serial.log"
        self.process_log = process_log
        self.process: subprocess.Popen[bytes] | None = None
        self.qmp: QMPClient | None = None
        self._log_stream: Any = None

    def start(self) -> QMPClient:
        command = [
            self.binary,
            "-accel", "tcg",
            "-machine", "q35",
            "-m", "1024",
            "-smp", "2",
            "-vga", "none",
            "-device", f"VGA,xres={SCREEN_W},yres={SCREEN_H}",
            "-device", "qemu-xhci",
            "-device", "usb-tablet",
            "-drive", f"file={self.overlay},if=virtio,format=qcow2",
            "-display", "none",
            "-serial", f"file:{self.serial_path}",
            "-monitor", "none",
            "-qmp", f"unix:{self.qmp_path},server=on,wait=off",
            "-nic", "none",
            "-no-reboot",
        ]
        self.process_log.write_text("QEMU command:\n" + json.dumps(command, ensure_ascii=False) + "\n",
                                    encoding="utf-8")
        self._log_stream = self.process_log.open("ab")
        self.process = subprocess.Popen(
            command,
            stdin=subprocess.DEVNULL,
            stdout=self._log_stream,
            stderr=subprocess.STDOUT,
        )
        self.qmp = QMPClient(self.qmp_path, self.process)
        return self.qmp

    def stop(self) -> None:
        if self.qmp is not None:
            try:
                self.qmp.execute("system_powerdown", timeout=5)
            except Exception:
                pass
        if self.process is not None and self.process.poll() is None:
            try:
                self.process.wait(timeout=20)
            except subprocess.TimeoutExpired:
                if self.qmp is not None:
                    try:
                        self.qmp.hmp("quit", timeout=3)
                    except Exception:
                        pass
                try:
                    self.process.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    self.process.terminate()
                    try:
                        self.process.wait(timeout=5)
                    except subprocess.TimeoutExpired:
                        self.process.kill()
                        self.process.wait(timeout=5)
        if self.qmp is not None:
            self.qmp.close()
            self.qmp = None
        if self._log_stream is not None:
            self._log_stream.close()
            self._log_stream = None


def wait_for_icons(
    qmp: QMPClient,
    scratch: Path,
    expected: list[list[str]],
    positions: list[tuple[int, int]],
    timeout: int = BOOT_TIMEOUT_SECONDS,
    inverted: bool | None = None,
) -> tuple[PPM, bool, list[float]]:
    deadline = time.monotonic() + timeout
    last_error = ""
    while time.monotonic() < deadline:
        try:
            ppm = qmp.screendump(scratch)
            if ppm.width != SCREEN_W or ppm.height != SCREEN_H:
                raise RuntimeError(
                    f"guest framebuffer is {ppm.width}x{ppm.height}, expected {SCREEN_W}x{SCREEN_H}"
                )
            good, chosen_inversion, scores = validate_icon_set(
                ppm, expected, positions, inverted=inverted
            )
            if good:
                return ppm, chosen_inversion, scores
            last_error = ", ".join(f"{score:.3f}" for score in scores)
        except (OSError, ValueError, RuntimeError) as exc:
            last_error = str(exc)
        time.sleep(3)
    raise TimeoutError(f"desktop icon pattern did not appear within {timeout}s; last result: {last_error}")


def run_desktop_change(qmp: QMPClient) -> None:
    # The right-click context star opens the real "Фон і вигляд" dialog.
    # The showcase windows are in the upper-left; this empty lower-left point
    # avoids them and the right-hand icon column.
    qmp.pointer_move(ICON_PRESS_X, ICON_PRESS_Y)
    time.sleep(0.2)
    qmp.button("right", True)
    time.sleep(0.2)
    qmp.pointer_move(ICON_PRESS_X - 50, ICON_PRESS_Y)
    time.sleep(0.25)
    qmp.button("right", False)
    time.sleep(0.8)

    # WmDeskOpen creates controls in this order: background, view, zoom,
    # icons, destination, Apply, Go, Home, Close. DlgInit focuses the first
    # non-label control, so three Tabs focus the icon-style list.
    for _ in range(3):
        qmp.send_key("tab")
    qmp.send_key("down")
    qmp.send_key("tab")
    qmp.send_key("tab")
    qmp.send_key("ret")
    time.sleep(2)  # allow RunDesktop to SettingsSave the applied preferences
    qmp.send_key("esc")
    time.sleep(1)


def run_image_acceptance(
    image: Path,
    output: Path,
    commit: str,
    qemu: str,
    qemu_img: str,
    timeout: int,
) -> dict[str, Any]:
    output.mkdir(parents=True, exist_ok=True)
    flat, mixed, mask, positions = load_icon_contract()
    before_sha = sha256_file(image)
    qemu_version = subprocess.run(
        [qemu, "--version"], check=True, capture_output=True, text=True
    ).stdout.splitlines()[0]
    image_info = json.loads(subprocess.run(
        [qemu_img, "info", "--output=json", str(image)],
        check=True, capture_output=True, text=True,
    ).stdout)

    with tempfile.TemporaryDirectory(prefix="wsm-qemu-icons-", dir="/tmp") as temp_dir:
        work = Path(temp_dir)
        overlay = work / "icons-disposable.qcow2"
        subprocess.run(
            [qemu_img, "create", "-f", "qcow2", "-F", "qcow2", "-b", str(image), str(overlay)],
            check=True, capture_output=True, text=True,
        )

        first = QemuInstance(qemu, overlay, work, "first", output / "qemu-first.log")
        first_qmp = first.start()
        try:
            flat_ppm, inversion, flat_scores = wait_for_icons(
                first_qmp, work / "boot.ppm", flat, positions, timeout=timeout
            )
            flat_ppm_path = output / "flat.ppm"
            flat_ppm_path.write_bytes((work / "boot.ppm").read_bytes())
            ppm_to_png(flat_ppm, output / "flat.png")

            run_desktop_change(first_qmp)
            mixed_ppm = first_qmp.screendump(work / "mixed.ppm")
            if mixed_ppm.width != SCREEN_W or mixed_ppm.height != SCREEN_H:
                raise RuntimeError("framebuffer geometry changed after applying the desk setting")
            mixed_ok, _, mixed_scores = validate_icon_set(
                mixed_ppm, mixed, positions, inverted=inversion
            )
            if not mixed_ok:
                raise RuntimeError(
                    "the mixed icon policy did not appear after using the Desk dialog; "
                    f"per-icon scores={mixed_scores}"
                )
            ppm_to_png(mixed_ppm, output / "mixed.png")
            (output / "mixed.ppm").write_bytes((work / "mixed.ppm").read_bytes())
        finally:
            first.stop()

        first_pixel_deltas: dict[str, int] = {}
        for index, (flat_rows, enabled) in enumerate(zip(flat, mask, strict=True)):
            first_crop = crop_icon(flat_ppm, positions[index])
            mixed_crop = crop_icon(mixed_ppm, positions[index])
            changed = sum(
                first_crop[offset:offset + 3] != mixed_crop[offset:offset + 3]
                for offset in range(0, len(first_crop), 3)
            )
            first_pixel_deltas[str(index)] = changed
            if enabled and changed == 0:
                raise RuntimeError(f"volumetric icon {index} did not change between styles")
            if not enabled and changed != 0:
                raise RuntimeError(f"flat icon {index} changed by {changed} pixels")

        second = QemuInstance(qemu, overlay, work, "reboot", output / "qemu-reboot.log")
        second_qmp = second.start()
        try:
            persisted_ppm, _, persisted_scores = wait_for_icons(
                second_qmp,
                work / "persisted.ppm",
                mixed,
                positions,
                timeout=timeout,
                inverted=inversion,
            )
            persisted_ppm_path = output / "persisted.ppm"
            persisted_ppm_path.write_bytes((work / "persisted.ppm").read_bytes())
            ppm_to_png(persisted_ppm, output / "persisted.png")
        finally:
            second.stop()

        persistence_deltas: dict[str, int] = {}
        for index in range(len(mask)):
            a = crop_icon(mixed_ppm, positions[index])
            b = crop_icon(persisted_ppm, positions[index])
            changed = sum(
                a[offset:offset + 3] != b[offset:offset + 3]
                for offset in range(0, len(a), 3)
            )
            persistence_deltas[str(index)] = changed
            if changed != 0:
                raise RuntimeError(f"icon {index} did not persist across reboot ({changed} changed pixels)")

        check = subprocess.run(
            [qemu_img, "check", str(overlay)],
            check=True,
            capture_output=True,
            text=True,
        )
        after_sha = sha256_file(image)
        if before_sha != after_sha:
            raise RuntimeError("the source QCOW2 changed; the test must use only its disposable overlay")

        evidence = {
            "mode": "wsm-desktop-qemu-icon-style-acceptance",
            "source_commit": commit,
            "base_image": image.name,
            "base_image_sha256": before_sha,
            "base_image_info": image_info,
            "qemu_version": qemu_version,
            "qemu_acceleration": "tcg",
            "qemu_display": "headless; screenshots captured with QMP screendump",
            "framebuffer": {"width": SCREEN_W, "height": SCREEN_H, "format": "P6 RGB"},
            "icon_order": ["Командер", "Налаштування", "Диспетчер", "Зерно", "Щиток", "Інсталятор", "Вишня"],
            "volume_dither_mask": mask,
            "flat_icon_match_scores": flat_scores,
            "mixed_icon_match_scores": mixed_scores,
            "persisted_icon_match_scores": persisted_scores,
            "flat_to_mixed_changed_pixels": first_pixel_deltas,
            "mixed_to_reboot_changed_pixels": persistence_deltas,
            "checks": {
                "flat_source_patterns_visible": True,
                "mixed_source_patterns_visible": True,
                "only_volumetric_icons_changed": True,
                "mixed_style_survived_guest_reboot": True,
                "base_image_sha256_unchanged": True,
                "disposable_overlay_qcow2_check": check.stdout.strip(),
            },
            "screenshots": {
                "flat": "flat.png",
                "mixed": "mixed.png",
                "persisted_after_reboot": "persisted.png",
            },
            "logs": {
                "first_qemu": "qemu-first.log",
                "first_serial": "first.serial.log",
                "reboot_qemu": "qemu-reboot.log",
                "reboot_serial": "reboot.serial.log",
            },
        }
        # Preserve serial and monitor diagnostics outside the temporary work directory.
        for source, destination in (
            (work / "first.serial.log", output / "first.serial.log"),
            (work / "reboot.serial.log", output / "reboot.serial.log"),
        ):
            if source.exists():
                shutil.copy2(source, destination)
        (output / "evidence.json").write_text(
            json.dumps(evidence, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        return evidence


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Boot a WSM QCOW2 in disposable QEMU, apply the mixed icon style, and prove persistence."
    )
    parser.add_argument("--image", type=Path, required=True, help="source QCOW2 built from the exact main commit")
    parser.add_argument("--output", type=Path, required=True, help="directory for screenshots and evidence")
    parser.add_argument("--commit", default="", help="exact source commit SHA")
    parser.add_argument("--qemu", default=shutil.which("qemu-system-x86_64") or "qemu-system-x86_64")
    parser.add_argument("--qemu-img", default=shutil.which("qemu-img") or "qemu-img")
    parser.add_argument("--timeout-seconds", type=int, default=BOOT_TIMEOUT_SECONDS)
    args = parser.parse_args()

    if not args.image.is_file():
        parser.error(f"QCOW2 image does not exist: {args.image}")
    for executable in (args.qemu, args.qemu_img):
        if shutil.which(executable) is None and not Path(executable).is_file():
            parser.error(f"required executable is missing: {executable}")
    if args.timeout_seconds < 30:
        parser.error("--timeout-seconds must be at least 30")

    commit = args.commit.strip()
    if not commit:
        try:
            commit = subprocess.run(
                ["git", "rev-parse", "HEAD"],
                cwd=ROOT,
                check=True,
                capture_output=True,
                text=True,
            ).stdout.strip()
        except (OSError, subprocess.CalledProcessError):
            commit = "NOT_PROVIDED"

    try:
        evidence = run_image_acceptance(
            args.image.resolve(),
            args.output.resolve(),
            commit,
            args.qemu,
            args.qemu_img,
            args.timeout_seconds,
        )
    except Exception as exc:
        args.output.mkdir(parents=True, exist_ok=True)
        failure = {
            "mode": "wsm-desktop-qemu-icon-style-acceptance",
            "source_commit": commit,
            "error": f"{type(exc).__name__}: {exc}",
        }
        (args.output / "failure.json").write_text(
            json.dumps(failure, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        print(f"QEMU icon acceptance: FAIL: {failure['error']}", file=sys.stderr)
        return 1

    print(json.dumps(evidence["checks"], ensure_ascii=False, indent=2))
    print(f"QEMU icon acceptance: PASS — {args.output / 'evidence.json'}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
