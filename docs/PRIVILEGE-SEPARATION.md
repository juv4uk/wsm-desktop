# Розд╕лення прив╕ле╖в

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В - legacy installer contract (2026-12-16).** Python-модул╕ `wsm_install/`, runtime launchers ╕ стар╕ frontend-и вилучен╕. Текст нижче збер╕га╓ ╕сторичн╕ вимоги, але не опису╓ активний код. Поточний FPC/UI стан: [INSTALLER-UI.md](INSTALLER-UI.md). Не в╕дновлювати стар╕ шляхи або команди.


- Статус: **preview-only; жоден installer frontend не викону╓ дисков╕ команди**
- Код: `wsm_install/executor.py`, `wsm_install/cli.py`, `wsm_install/guided.py`, `wsm_install/tui.py`, `wsm_install/agent.py` та Calamares module
- Тести: `tests/test_executor.py`, `tests/test_cli_install.py`, `tests/test_guided.py`, `tests/test_tui.py`, `tests/test_agent.py`

## Пол╕тика

CLI, Guided, TUI, Calamares ╕ privileged agent працюють у режим╕ preview-only.
Будь-який запит APPLY в╕дхиля╓ться до виклику зовн╕шнього виконавця:

- `wsm-install --execute` в╕дхиля╓ться ще до обробки зв╕ту та вибору frontend;
- Guided ╕ TUI показують план, але не викликають install callback;
- Calamares вимага╓ буквальне `wsmDryRun=True`, а preview поверта╓ non-success результат, щоб його не можна було сплутати з встановленням;
- privileged agent вимага╓ `--dry-run`; без цього поверта╓ `agent.apply-disabled`;
- executor ма╓ preview-only API: `dry_run` повинен бути саме `True`, ╕накше поверта╓ться `execute.apply-disabled`.

## Перев╕рки плану

Executor перев╕ря╓:

1. whole-device target за allow-listed формою `/dev/...`;
2. що кожне явне посилання `/dev/...` в argv, включно з аргументами на кшталт `--device=/dev/sda1`, належить саме target-диску або його partition;
3. типи крок╕в, непорожн╕й argv, контрольн╕ символи, purpose та destructive flag.

Partition naming розр╕зня╓ться для SATA/SCSI (`/dev/sda1`) та NVMe/MMC (`/dev/nvme0n1p1`). Нев╕дпов╕дн╕сть завершу╓ться `execute.device-mismatch`; preview ╕ншого диска не форму╓ться.

Allowlist у privileged agent ╓ лише обмеженням для плану, який показують. Вона **не дозволя╓ виконувати** `partprobe`, `mkfs`, `mount` чи ╕нш╕ команди.

## Recovery

`wsm-install-agent --recover --plan PATH` чита╓ журнал ╕ форму╓ зв╕т; не зм╕ню╓ диски. `--recover` без `--plan` завершу╓ться контрольованим exit code 2. Це важливо: в╕дсутн╓ джерело recovery даних не повинно породжувати traceback або фальшивий зв╕т.

## Умови повернення APPLY

Реальний APPLY може повернутися лише окремим reviewed change, який доводить:

- стаб╕льну identity block device ╕ повторну перев╕рку перед кожною destructive boundary;
- незм╕нний typed plan ╕з digest-bound consent;
- зв╕рку кожного target path з immutable plan;
- обмежений та перев╕рений наб╕р виконуваних ╕нструмент╕в;
- перев╕рюван╕ postconditions ╕ контрольоване в╕дновлення п╕сля переривання;
- destructive acceptance у disposable QEMU-дисках, включно з перериванням на кожн╕й destructive boundary.

Цей PR не викону╓ жодних операц╕й форматування, монтування, bootloader install або запису на реальн╕ диски.
