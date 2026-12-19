# Виконання крок╕в ╕нсталятора

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В - legacy installer contract (2026-12-16).** Python-модул╕ `wsm_install/`, runtime launchers ╕ стар╕ frontend-и вилучен╕. Текст нижче збер╕га╓ ╕сторичн╕ вимоги, але не опису╓ активний код. Поточний FPC/UI стан: [INSTALLER-UI.md](INSTALLER-UI.md). Не в╕дновлювати стар╕ шляхи або команди.


- Статус: **preview-only; APPLY вимкнено в ус╕х frontend-ах**
- ╤сторичн╕ джерела (вилучено 2026-12-16): `wsm_install/executor.py`, `wsm_install/agent.py`.
- Frontends: CLI, guided, TUI, Calamares
- Тести: `tests/test_executor.py`, `tests/test_agent.py`, `tests/test_cli_install.py`, `tests/test_guided.py`, `tests/test_tui.py`

## ╢дина межа

Сп╕льний `wsm_install.executor.execute()` прийма╓ лише preview-запити:
будь-яке значення `dry_run`, кр╕м буквального `True`, поверта╓
`execute.apply-disabled` до виводу або зовн╕шньо╖ д╕╖. У модул╕ нема╓
`subprocess`, runner-а або verifier-а.

Прив╕лейований `wsm-install-agent` також в╕дмовля╓ на `dry_run=False`
з `agent.apply-disabled`. Allowlist тут використову╓ться для перев╕рки
структури плану, а не як дозв╕л на виконання.

## Статус preview-кроку

Кожен запланований крок поверта╓ться з╕ статусом `not-run` ╕ деталлю
`command not executed`. Це означа╓, що executor перев╕рив ╕ показав нам╕р,
але не запускав команду. `not-run` не ╓ `passed`, `skipped` або доказом
працездатност╕ диска чи усп╕шного виконання операц╕╖. Такий стан збер╕га╓
сп╕льний контракт спостереження WSM: в╕дсутн╕сть виконання не можна
перетворювати на позитивний вердикт.

## Повед╕нка frontend-╕в

| Вх╕д | Дозволено | Заборонено |
| --- | --- | --- |
| CLI `--install` | побудувати й показати план | `--execute`, нав╕ть ╕з правильним шляхом п╕дтвердження |
| CLI `--guided` | вибрати ц╕ль ╕ показати preview | install callback ╕ destructive confirmation |
| CLI `--tui` | нав╕гац╕я, виб╕р ╕ preview | install callback та екран ~Installing~ |
| Calamares `wsm_deploy` | внутр╕шн╕й read-only preview | `None` success для не╕нстальовано╖ системи; missing/false `wsmDryRun` також в╕дхиля╓ться |

Guided/TUI можуть завершити побудову preview з кодом 0, але явно пов╕домляють,
що APPLY вимкнено й WSM **не встановлено**. Calamares required jobmodule завжди
поверта╓ failure tuple, бо усп╕шне завершення цього job означало б, що система
встановлена.

## Що доведено

- Сп╕льний executor в╕дхиля╓ `dry_run=False` до будь-якого output.
- Його API не прийма╓ runner, verifier або окремий acknowledgement рядок.
- Root-агент не ма╓ runner/verifier API та не викону╓ план нав╕ть ╕з root.
- CLI в╕дхиля╓ `--execute` до report loading ╕ вибору frontend-а.
- Guided/TUI приймають лише preview callback.
- Calamares не поверта╓ `None` для preview, в╕дсутнього або false `wsmDryRun`.
- Жоден тест цього набору не запуска╓ `sgdisk`, `mkfs`, `mount` чи Guix deploy.

## Умови для майбутнього APPLY

Реальний виконавець може повернутися лише окремим reviewed PR п╕сля виконання
вс╕х умов:

1. Immutable typed plan ╕з target identity, filesystem, layout, mount facts
   та digest одного snapshot.
2. Повторна перев╕рка block-device type, major/minor, stable identity,
   capacity, sector size, partition table ╕ topology перед кожною destructive
   boundary.
3. Digest-bound consent, яке перев╕ря╓ться перед кожним записом; повторне
   введення `/dev/...` саме по соб╕ не ╓ дозволом.
4. Закрита й перев╕рена Guix package closure для кожного executable.
5. Postconditions п╕сля GPT write, partprobe/udev, mkfs ╕ mount: реальн╕
   partition nodes, type/offset/size, filesystem UUID/type та mountinfo.
6. Recovery journal ╕з перев╕ркою фактичного стану п╕сля переривання; журнал
   не ╓ дозволом повторювати destructive д╕ю.
7. Disposable-QEMU acceptance з п╕дм╕ною target, interruption ╕ доказом,
   що сус╕дн╕й диск не зм╕ню╓ться.

До виконання цих умов п╕дтримуваний шлях зак╕нчу╓ться на preflight, typed plan
╕ preview. Не запускайте код на ф╕зичному диску.
