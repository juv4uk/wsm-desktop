# SPDX-License-Identifier: LicenseRef-Volnist
"""Окремий привілейований APPLY для підготовки диска.

Це НЕ продовження `wsm_install.executor`: той лишається preview-only і не має
отримувати прапорець «дозволити запис». Тут зібрані вже наявні в репозиторії
частини — ідентичність диска, консенсус на крок, закритий набір команд, журнал
і постумови, — але в аранжуванні, яке справді виконує підготовчі кроки.
Те, що виконується, навмисно звужено:

* тільки кроки з плану `wsm-install-plan/1` (GPT, файлові системи, монтування);
* тільки абсолютні шляхи зі затвердженого набору інструментів;
* тільки після окремого файлу згоди, де `approved: true` поставила людина;
* тільки після повторної перевірки того самого диска безпосередньо перед
  кожним руйнівним кроком;
* ніколи не виконується `guix system init` — це окремий handoff, який друкується
  у звіті й лишається за межею цього зрізу.

Жоден виклик цієї функції не торкається реального диска в тестах: спостерігачі
і runner передаються ззовні.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import subprocess
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Callable, Sequence

from wsm_install.admission import covers_target_device
from wsm_install.disk_identity import (
    DiskIdentity,
    IdentityError,
    require_same_device,
    require_unchanged,
)
from wsm_install.executor import ExecutorError, admissible_executable, validate_step_plan
from wsm_install.install_steps import Step
from wsm_install.journal import Journal
from wsm_install.plan import canonical_json
from wsm_install.plan_digest import PlanDigestError, plan_digest, step_digest
from wsm_install.verify import verify_step

PLAN_SCHEMA = "wsm-install-plan/1"
CONSENT_SCHEMA = "wsm-install-consent/1"
RUN_TIMEOUT_SECONDS = 600

Runner = Callable[[Sequence[str]], int]


class ApplyError(Exception):
    """Відмова зі стабільним кодом, як і в решті інсталятора."""

    def __init__(self, code: str, message: str) -> None:
        super().__init__(f"{code}: {message}")
        self.code = code
        self.message = message


@dataclass(frozen=True)
class ApplyResult:
    status: str
    disk: str
    steps_sha256: str
    executed: int
    verifications: tuple[dict[str, str], ...]
    handoff: tuple[str, ...]
    journal: str

    def as_dict(self) -> dict[str, Any]:
        return {
            "status": self.status,
            "mode": "apply-prepare-only",
            "disk": self.disk,
            "steps_sha256": self.steps_sha256,
            "executed": self.executed,
            "verifications": list(self.verifications),
            "handoff_not_run": list(self.handoff),
            "journal": self.journal,
            "disk_access_performed": True,
            "mutations_authorized": True,
        }


def _read_json(path: Path, code: str) -> tuple[Any, bytes]:
    try:
        raw = path.read_bytes()
    except OSError as exc:
        raise ApplyError(code, f"cannot read {path}: {exc}") from exc
    try:
        return json.loads(raw.decode("utf-8")), raw
    except (UnicodeDecodeError, json.JSONDecodeError) as exc:
        raise ApplyError(code, f"{path} is not valid UTF-8 JSON: {exc}") from exc


def _identity_dict(identity: DiskIdentity) -> dict[str, Any]:
    return {
        "path": identity.path,
        "major_minor": identity.major_minor,
        "size_bytes": identity.size_bytes,
        "removable": identity.removable,
        "partitions": list(identity.partitions),
    }


def _digest_of(value: Any) -> str:
    return hashlib.sha256(canonical_json(value).encode("utf-8")).hexdigest()


def load_plan(path: Path) -> tuple[dict[str, Any], list[Step], DiskIdentity]:
    """Прочитати план і перевірити його погодженість, нічого не виконуючи."""
    document, _ = _read_json(path, "apply.plan-read")
    if not isinstance(document, dict):
        raise ApplyError("apply.plan-type", "plan must be a JSON object")
    if document.get("schema") != PLAN_SCHEMA:
        raise ApplyError("apply.plan-schema", f"unexpected plan schema {document.get('schema')!r}")

    disk = document.get("disk")
    raw_steps = document.get("steps")
    identity = document.get("identity")
    handoff = document.get("handoff")
    if not isinstance(disk, str) or not disk:
        raise ApplyError("apply.plan-disk", "plan has no target disk")
    if not isinstance(raw_steps, list) or not raw_steps:
        raise ApplyError("apply.plan-steps", "plan has no steps")
    if not isinstance(identity, dict):
        raise ApplyError(
            "apply.plan-identity",
            "plan has no captured disk identity; a user-supplied size is not identity",
        )
    if not isinstance(handoff, list) or not all(isinstance(item, str) for item in handoff):
        raise ApplyError("apply.plan-handoff", "plan has no handoff command list")

    steps: list[Step] = []
    for index, item in enumerate(raw_steps, start=1):
        if not isinstance(item, dict):
            raise ApplyError("apply.plan-step-type", f"step {index} is not an object")
        command = item.get("command")
        purpose = item.get("purpose")
        destructive = item.get("destructive")
        if (
            not isinstance(command, list)
            or not command
            or not all(isinstance(argument, str) for argument in command)
            or not isinstance(purpose, str)
            or not purpose.strip()
            or not isinstance(destructive, bool)
        ):
            raise ApplyError("apply.plan-step", f"step {index} is malformed")
        steps.append(Step(command=list(command), purpose=purpose, destructive=destructive))

    try:
        validate_step_plan(disk, steps)
    except ExecutorError as exc:
        raise ApplyError(exc.code, exc.message) from exc
    for index, step in enumerate(steps, start=1):
        allowed, reason = admissible_executable(step)
        if not allowed:
            raise ApplyError(
                "apply.inadmissible",
                f"step {index}: {reason}",
            )

    try:
        expected_disk = identity.get("path")
        if expected_disk != disk:
            raise IdentityError(
                "identity.plan-mismatch",
                f"plan identity names {expected_disk!r}, not {disk!r}",
            )
        target = DiskIdentity(
            path=disk,
            major_minor=identity["major_minor"],
            size_bytes=identity["size_bytes"],
            removable=identity["removable"],
            partitions=tuple(identity["partitions"]),
        )
    except (KeyError, TypeError, ValueError) as exc:
        raise ApplyError("apply.plan-identity", f"plan identity is malformed: {exc}") from exc
    except IdentityError as exc:
        raise ApplyError(exc.code, exc.message) from exc

    try:
        digest = plan_digest(disk, steps)
    except PlanDigestError as exc:
        raise ApplyError(exc.code, exc.message) from exc
    declared = document.get("steps_sha256")
    if declared != digest:
        raise ApplyError(
            "apply.plan-stale",
            f"plan digest changed: declared {declared!r}, computed {digest}",
        )
    return document, steps, target


def consent_template(plan: dict[str, Any], steps: Sequence[Step]) -> dict[str, Any]:
    """Створити шаблон згоди без жодного схвалення."""
    disk = plan["disk"]
    try:
        digest = plan_digest(disk, steps)
    except PlanDigestError as exc:
        raise ApplyError(exc.code, exc.message) from exc
    approvals = []
    for index, step in enumerate(steps, start=1):
        if not step.destructive:
            continue
        approvals.append({"index": index, "step_digest": step_digest(disk, step, index)})
    return {
        "schema": CONSENT_SCHEMA,
        "approved": False,
        "disk": disk,
        "steps_sha256": digest,
        "identity_sha256": _digest_of(plan["identity"]),
        "approvals": approvals,
    }


def load_consent(
    path: Path,
    plan: dict[str, Any],
    steps: Sequence[Step],
) -> dict[str, Any]:
    """Перевірити, що людина схвалила саме цей план, саме цей диск і ці кроки."""
    document, _ = _read_json(path, "apply.consent-read")
    if not isinstance(document, dict):
        raise ApplyError("apply.consent-type", "consent must be a JSON object")
    if document.get("schema") != CONSENT_SCHEMA:
        raise ApplyError(
            "apply.consent-schema", f"unexpected consent schema {document.get('schema')!r}"
        )
    if document.get("approved") is not True:
        raise ApplyError(
            "consent.not-approved",
            "consent exists but is not explicitly approved; set approved to true",
        )

    template = consent_template(plan, steps)
    for field in ("disk", "steps_sha256", "identity_sha256"):
        if document.get(field) != template[field]:
            raise ApplyError(
                "consent.stale",
                f"consent field {field} does not match this plan",
            )

    approvals = document.get("approvals")
    if not isinstance(approvals, list):
        raise ApplyError("consent.approvals", "consent has no approvals list")
    granted = {}
    for item in approvals:
        if not isinstance(item, dict):
            raise ApplyError("consent.approval", "an approval is not an object")
        index = item.get("index")
        digest = item.get("step_digest")
        if not isinstance(index, int) or index < 1 or not isinstance(digest, str):
            raise ApplyError("consent.approval", "an approval has an invalid index or digest")
        granted[index] = digest

    expected = {item["index"]: item["step_digest"] for item in template["approvals"]}
    if set(granted) != set(expected):
        raise ApplyError(
            "consent.coverage",
            "consent must name exactly the destructive steps of this plan",
        )
    for index, digest in expected.items():
        if granted[index] != digest:
            raise ApplyError(
                "consent.mismatch",
                f"step {index}: approval names a different command or position",
            )
    return document


def default_runner(command: Sequence[str]) -> int:
    """Виконати один дозволений argv без shell і без успадкованого оточення."""
    try:
        completed = subprocess.run(
            list(command),
            shell=False,
            cwd="/",
            env={},
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=RUN_TIMEOUT_SECONDS,
            check=False,
        )
    except FileNotFoundError as exc:
        raise ApplyError("apply.tool-missing", f"{command[0]} does not exist: {exc}") from exc
    except subprocess.TimeoutExpired as exc:
        raise ApplyError("apply.step-timeout", f"{command[0]} exceeded the time limit") from exc
    return completed.returncode


def apply_plan(
    plan_path: Path,
    consent_path: Path,
    *,
    disk_observer: Any,
    state_observer: Any,
    journal_path: Path,
    runner: Runner | None = None,
    out: Callable[[str], None] | None = None,
) -> ApplyResult:
    """Застосувати підготовчі кроки або відмовитися, нічого не припускаючи."""
    plan, steps, identity = load_plan(Path(plan_path))
    load_consent(Path(consent_path), plan, steps)
    run = runner or default_runner
    emit = out or (lambda line: print(line, file=sys.stderr))
    journal = Journal(Path(journal_path))

    try:
        require_unchanged(identity, disk_observer)
        digest = plan_digest(plan["disk"], steps)
    except IdentityError as exc:
        raise ApplyError(exc.code, exc.message) from exc
    except PlanDigestError as exc:
        raise ApplyError(exc.code, exc.message) from exc

    journal.start_plan(digest, plan["disk"])
    for index, step in enumerate(steps, start=1):
        # Повторна ідентичність безпосередньо перед дією: між кроками диск міг
        # змінитися, і попередня перевірка вже нічого не доводить.
        try:
            require_same_device(identity, disk_observer)
        except IdentityError as exc:
            journal.aborted(f"{exc.code}: {exc.message}")
            raise ApplyError(exc.code, exc.message) from exc
        try:
            single = step_digest(plan["disk"], step, index)
        except PlanDigestError as exc:
            journal.aborted(f"{exc.code}: {exc.message}")
            raise ApplyError(exc.code, exc.message) from exc

        journal.starting(index, len(steps), step.command, step.purpose, single)
        emit(f"[{index}/{len(steps)}] {os.path.basename(step.command[0])} — {step.purpose}")
        try:
            returncode = run(step.command)
        except ApplyError as exc:
            journal.finished(index, "failed", f"{exc.code}: {exc.message}")
            journal.aborted(f"{exc.code}: {exc.message}")
            raise
        if returncode != 0:
            detail = f"command exited with {returncode}"
            journal.finished(index, "failed", detail)
            journal.aborted(f"step {index} failed: {detail}")
            raise ApplyError("apply.step-failed", f"step {index}: {detail}")
        journal.finished(index, "done", "command exited with 0")

    # Постумови перевіряються після всього ланцюга: mkfs не має власного
    # зчитуваного стану до монтування, а /proc/mounts дає чесний тип вже після
    # останнього mount. Невідоме лишається невідомим, а не «успіхом».
    observed = [verify_step(step, state_observer) for step in steps]
    verifications: list[dict[str, str]] = [
        {
            "index": str(index),
            "status": verification.status,
            "detail": verification.detail,
        }
        for index, verification in enumerate(observed, start=1)
    ]

    # Допущення безстанових кроків рахуємо після того, як усі постумови вже
    # зібрані. Попередній погляд у майбутнє бачив порожній список і відкидав
    # partprobe/udevadm навіть тоді, коли пізніші кроки довели стан диска.
    problems: list[str] = []
    for position, (step, verification) in enumerate(zip(steps, observed)):
        item = verifications[position]
        if verification.status == "verified":
            continue
        if verification.status == "unverified" and (
            os.path.basename(step.command[0]) in {"partprobe", "udevadm"}
        ):
            covering = next(
                (
                    index
                    for index in range(position + 1, len(steps))
                    if verifications[index]["status"] == "verified"
                    and covers_target_device(steps[index], plan["disk"])
                ),
                None,
            )
            if covering is not None:
                item["status"] = "admitted-covered"
                item["detail"] = (
                    f"{verification.detail}; covered by step {covering + 1}"
                )
                continue
        problems.append(
            f"{position + 1}: {verification.status}: {verification.detail}"
        )

    if problems:
        reason = "; ".join(problems)
        journal.aborted(reason)
        raise ApplyError("apply.postcondition", reason)

    return ApplyResult(
        status="applied",
        disk=plan["disk"],
        steps_sha256=digest,
        executed=len(steps),
        verifications=tuple(verifications),
        handoff=tuple(plan["handoff"]),
        journal=str(Path(journal_path)),
    )


def main(argv: Sequence[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="wsm-apply",
        description=(
            "Застосувати лише підготовчі кроки плану WSM; guix system init не виконується."
        ),
    )
    parser.add_argument("--plan", required=True, help="plan JSON from wsm-install --write-plan")
    parser.add_argument("--consent", help="explicit per-step approval JSON")
    parser.add_argument(
        "--write-consent-template", action="store_true",
        help="write an unapproved consent template and exit",
    )
    parser.add_argument("--output", help="destination for --write-consent-template")
    parser.add_argument(
        "--journal", default="/var/log/wsm-install-apply.jsonl",
        help="append-only recovery journal",
    )
    args = parser.parse_args(argv)

    try:
        if args.write_consent_template:
            if not args.output:
                raise ApplyError("apply.output", "--write-consent-template needs --output")
            destination = Path(args.output)
            if destination.is_symlink() or (destination.exists() and not destination.is_file()):
                raise ApplyError("apply.output", "consent output must be a regular file")
            plan, steps, _identity = load_plan(Path(args.plan))
            template = json.dumps(
                consent_template(plan, steps), ensure_ascii=False, indent=2, sort_keys=True
            ) + "\n"
            destination.write_text(template, encoding="utf-8")
            print(f"wsm-apply: unapproved consent template written to {destination}", file=sys.stderr)
            return 0

        if not args.consent:
            raise ApplyError("apply.consent", "--consent is required to apply a plan")

        from wsm_install.observers import LiveFilesystemObserver, SysfsDiskObserver

        result = apply_plan(
            Path(args.plan),
            Path(args.consent),
            disk_observer=SysfsDiskObserver(),
            state_observer=LiveFilesystemObserver(),
            journal_path=Path(args.journal),
        )
        print(json.dumps(result.as_dict(), ensure_ascii=False, indent=2, sort_keys=True))
        return 0
    except ApplyError as exc:
        print(f"wsm-apply: {exc.code}: {exc.message}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
