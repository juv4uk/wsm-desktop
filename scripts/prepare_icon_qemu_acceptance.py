#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Prepare and verify a disposable QCOW2 image for WSM icon QEMU acceptance.

This tool never starts QEMU and never writes to the source image. It creates a
byte-for-byte copy, records hashes and build metadata, then can verify later
that the source image remained unchanged after manual QEMU sessions.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import shutil
import sys
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

SCHEMA = "wsm-icon-qemu-acceptance/v1"
QCOW2_MAGIC = b"QFI\\xfb"
CHUNK_SIZE = 1024 * 1024
REPO_ROOT = Path(__file__).resolve().parents[1]


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")


def sha256_file(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        while chunk := stream.read(CHUNK_SIZE):
            digest.update(chunk)
    return digest.hexdigest()


def validate_qcow2(path: Path, label: str) -> None:
    """Reject files that only imitate QCOW2 by their filename extension."""
    if path.suffix.lower() != ".qcow2":
        raise ValueError(f"{label}: очікується файл .qcow2, отримано: {path.name}")
    with path.open("rb") as stream:
        if stream.read(len(QCOW2_MAGIC)) != QCOW2_MAGIC:
            raise ValueError(f"{label}: файл не має сигнатури QCOW2 (QFI\\xfb)")


def read_build_info(image: Path) -> dict[str, str]:
    info_path = image.with_suffix(".info")
    if not info_path.is_file():
        return {}
    metadata: dict[str, str] = {}
    for line in info_path.read_text(encoding="utf-8").splitlines():
        key, separator, value = line.partition(":")
        if separator and key.strip() in {"коміт", "дерево", "джерело"}:
            metadata[key.strip()] = value.strip()
    return metadata


def powershell_quote(value: str | Path) -> str:
    return "'" + str(value).replace("'", "''") + "'"


def atomic_write_json(path: Path, data: dict[str, Any]) -> None:
    temporary: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(
            "w",
            encoding="utf-8",
            newline="\n",
            prefix=".icon-acceptance-",
            suffix=".tmp",
            dir=path.parent,
            delete=False,
        ) as stream:
            temporary = Path(stream.name)
            json.dump(data, stream, ensure_ascii=False, indent=2)
            stream.write("\n")
            stream.flush()
            os.fsync(stream.fileno())
        os.replace(temporary, path)
    finally:
        if temporary is not None and temporary.exists():
            temporary.unlink()


def prepare(image_arg: str | Path, output_dir_arg: str | Path | None = None) -> Path:
    source_input = Path(image_arg).expanduser()
    if source_input.is_symlink():
        raise ValueError("джерело QCOW2 не може бути символічним посиланням")
    source = source_input.resolve(strict=True)
    if not source.is_file():
        raise ValueError(f"джерело не є звичайним файлом: {source}")
    if source.suffix.lower() != ".qcow2":
        raise ValueError(f"очікується файл .qcow2, отримано: {source.name}")
    if source.stat().st_size == 0:
        raise ValueError("образ QCOW2 порожній")
    validate_qcow2(source, "джерело")

    source_size = source.stat().st_size
    source_sha_before = sha256_file(source)

    if output_dir_arg is None:
        stamp = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
        output_dir = source.parent / f"icon-acceptance-{stamp}"
    else:
        output_dir = Path(output_dir_arg).expanduser().absolute()

    if output_dir.exists():
        raise FileExistsError(f"каталог уже існує; нічого не перезаписую: {output_dir}")
    output_dir.mkdir(parents=True, exist_ok=False)

    disposable = output_dir / source.name
    partial = output_dir / f".{source.name}.partial"
    manifest_path = output_dir / "evidence.json"

    try:
        shutil.copy2(source, partial)
        copied_sha = sha256_file(partial)
        source_sha_after_copy = sha256_file(source)

        if source_sha_after_copy != source_sha_before:
            raise RuntimeError("джерело змінилося під час копіювання; копію не прийнято")
        if copied_sha != source_sha_before:
            raise RuntimeError("SHA-256 копії не збігається з оригіналом; копію не прийнято")

        partial.replace(disposable)

        runner = REPO_ROOT / "ui" / "run-qemu.ps1"
        command = (
            f"powershell.exe -NoProfile -File {powershell_quote(runner)} "
            f"-Image {powershell_quote(disposable)} -Persist"
        )
        manifest: dict[str, Any] = {
            "schema": SCHEMA,
            "created_at_utc": utc_now(),
            "source": {
                "path": str(source),
                "filename": source.name,
                "size_bytes": source_size,
                "sha256_initial": source_sha_before,
                "build_info": read_build_info(source),
            },
            "disposable": {
                "path": str(disposable.resolve()),
                "filename": disposable.name,
                "size_bytes_initial": disposable.stat().st_size,
                "sha256_initial": copied_sha,
            },
            "qemu": {
                "runner": str(runner),
                "arguments": ["-Image", str(disposable.resolve()), "-Persist"],
                "command_windows": command,
                "note": "Запускається лише одноразова копія; оригінальний образ не передавати QEMU.",
            },
            "acceptance": {
                "flat_mode": {"status": "NOT_CAPTURED", "screenshot": None},
                "mixed_dither_mode": {"status": "NOT_CAPTURED", "screenshot": None},
                "mixed_mode_after_restart": {"status": "NOT_CAPTURED", "screenshot": None},
            },
            "verification": {
                "verified_at_utc": None,
                "source_sha256_after_qemu": None,
                "disposable_sha256_after_qemu": None,
                "source_unchanged": None,
            },
        }
        atomic_write_json(manifest_path, manifest)
    except Exception:
        if partial.exists():
            partial.unlink()
        if disposable.exists():
            disposable.unlink()
        raise

    return manifest_path


def verify(manifest_arg: str | Path) -> tuple[bool, str, str, Path]:
    manifest_input = Path(manifest_arg).expanduser()
    if manifest_input.is_symlink():
        raise ValueError("маніфест не може бути символічним посиланням")
    manifest_path = manifest_input.resolve(strict=True)
    data = json.loads(manifest_path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or data.get("schema") != SCHEMA:
        raise ValueError(f"невідома схема маніфесту; очікується {SCHEMA}")

    try:
        source_value = data["source"]["path"]
        disposable_value = data["disposable"]["path"]
        expected_source_sha = data["source"]["sha256_initial"]
        if not isinstance(source_value, str) or not isinstance(disposable_value, str):
            raise ValueError("шляхи source/disposable мають бути рядками")
        source_input = Path(source_value)
        disposable_input = Path(disposable_value)
    except (KeyError, TypeError) as exc:
        raise ValueError("маніфест не містить коректні source/disposable/hash") from exc

    if source_input.is_symlink() or disposable_input.is_symlink():
        raise ValueError("шляхи source/disposable не можуть бути символічними посиланнями")
    source = source_input.resolve(strict=True)
    disposable = disposable_input.resolve(strict=True)
    if source == disposable:
        raise ValueError("оригінал і одноразова копія вказують на той самий файл")
    if manifest_path in {source, disposable}:
        raise ValueError("маніфест не може бути одночасно файлом образу")
    if not source.is_file() or not disposable.is_file():
        raise ValueError("source і disposable мають бути звичайними файлами")
    validate_qcow2(source, "оригінал")
    validate_qcow2(disposable, "одноразова копія")
    if not isinstance(expected_source_sha, str) or not re.fullmatch(r"[0-9a-f]{64}", expected_source_sha):
        raise ValueError("початковий SHA-256 оригіналу в маніфесті некоректний")

    source_sha = sha256_file(source)
    disposable_sha = sha256_file(disposable)
    unchanged = source_sha == expected_source_sha

    data["verification"] = {
        "verified_at_utc": utc_now(),
        "source_sha256_after_qemu": source_sha,
        "disposable_sha256_after_qemu": disposable_sha,
        "source_unchanged": unchanged,
    }
    atomic_write_json(manifest_path, data)
    return unchanged, source_sha, disposable_sha, manifest_path


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description="Безпечна копія QCOW2 та SHA-256 доказ для QEMU-приймання значків."
    )
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--image", help="вихідний образ .qcow2; цей файл не змінюється")
    mode.add_argument("--verify", metavar="EVIDENCE_JSON", help="перевірити оригінал після QEMU")
    parser.add_argument(
        "--output-dir",
        help="новий каталог для копії та evidence.json; наявний каталог не перезаписується",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if args.verify and args.output_dir:
        parser.error("--output-dir можна використовувати лише разом із --image")

    try:
        if args.image:
            manifest = prepare(args.image, args.output_dir)
            data = json.loads(manifest.read_text(encoding="utf-8"))
            print("DISPOSABLE_QCOW2_READY")
            print(f"Копія: {data['disposable']['path']}")
            print(f"SHA-256: {data['disposable']['sha256_initial']}")
            print(f"Оригінал: {data['source']['path']}")
            print(f"Маніфест: {manifest}")
            print("QEMU-команда (працює лише з копією):")
            print(data["qemu"]["command_windows"])
            print("Після QEMU перевірте оригінал:")
            print(f'python scripts/prepare_icon_qemu_acceptance.py --verify "{manifest}"')
            return 0

        unchanged, source_sha, disposable_sha, manifest = verify(args.verify)
        print(f"Маніфест оновлено: {manifest}")
        print(f"SHA-256 оригіналу після QEMU: {source_sha}")
        print(f"SHA-256 одноразової копії після QEMU: {disposable_sha}")
        if unchanged:
            print("SOURCE_UNCHANGED: оригінальний образ не змінено")
            return 0
        print(
            "SOURCE_CHANGED: SHA-256 оригіналу не збігається з початковим; "
            "приймання заблоковано",
            file=sys.stderr,
        )
        return 2
    except (OSError, ValueError, RuntimeError, TypeError, json.JSONDecodeError) as exc:
        print(f"ПОМИЛКА: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
