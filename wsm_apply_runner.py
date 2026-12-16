# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Привілейований process runner для окремого `wsm-apply`.

Цей модуль свідомо лежить ПОЗА каталогом `wsm_install`, бо той каталог має
статичну гарантію: у звичайному інсталяторі немає жодного способу запустити
процес. `wsm-install` лише читає звіт і будує план. Тут, у окремому entrypoint,
дозволено викликати строго один дозволений argv без shell і без оточення.
"""

from __future__ import annotations

import subprocess
from typing import Sequence

from wsm_install.apply import ApplyError

RUN_TIMEOUT_SECONDS = 600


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
