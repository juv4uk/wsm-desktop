# Передавання hardware evidence до інсталяційного preview

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Статус:** нижче описано наявні FPC readers і preview-межу. Повний
> confirmation-ready handoff та destructive backend не реалізовані.

## Наявні модулі

| Модуль | Вхід / результат | Межа |
| --- | --- | --- |
| wsm-hwcheck | read-only факти обладнання → JSON report | не доводить функціональну підтримку пристрою |
| wsm-profile | evidence JSON → semantic verdict | SHA-256 делеговано; WASI не перевіряє існування файлів |
| wsm-classify | report/evidence → консервативні категорії | не створює certified verdict |
| wsm-preflight | факти host-а → criteria JSON | read-only; incomplete не є pass |
| wsm-partition | опис цілі → diagnostic layout plan | не виконує emitted commands |
| wsm-install | послідовність readers → preview JSON | не є APPLY executor-ом |

Джерела: tools/pascal/wsm_hwcheck.pas, wsm_profile.pas, wsm_classify.pas,
wsm_preflight.pas, wsm_partition.pas і wsm_install.pas.

## Поточний handoff

FPC readers мають окремі вхідні контракти. wsm-install координує read-only
перевірки та видає planned/diagnostic result. UI Вишні отримує нормалізовану
структуру TInstallerEvidence і показує стан, причини блокування та план.

Наявність цих модулів не доводить, що UI lifecycle, trust chain, freshness
verifier або target identity verifier завершені як наскрізна система.

## Чого немає

- Немає Python backend чи CLI/Guided/TUI/Calamares фронтендів.
- Немає production writer-а для partition/filesystem/mount/bootloader.
- Немає підтвердження на фізичному диску або повного QEMU installation pass.
- Немає digest-bound confirmation protocol, що дозволяв би APPLY.

APPLY лишається вимкненим. Документи поточного стану:
[UI](INSTALLER-UI.md), [preflight](INSTALLER-PREFLIGHT.md),
[partitioning](PARTITIONING.md), [freshness](INSTALLER-REPORT-FRESHNESS.md).