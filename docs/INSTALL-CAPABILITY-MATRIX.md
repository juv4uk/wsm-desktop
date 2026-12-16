# Матриця доказів і меж інсталяції

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Статус:** це policy vocabulary для апаратних і програмних доказів, а не
> опис готового інсталятора. Старий Python CLI/Guided/TUI/Calamares stack
> вилучено; нинішній FPC/Vyshnia UI працює лише у preview режимі.

## Правила verdict

| Значення | Значення для рішення |
| --- | --- |
| pass | перевірка виконана й конкретна вимога підтверджена у заявленому scope |
| fail | перевірка виконана й вимога не виконана |
| not-run | перевірку не виконували |
| unknown | потрібних доказів або однозначної інтерпретації немає |
| not-collected | джерело явно не збирало цей клас фактів |

Не робіть висновок «пристрою немає» з відсутнього запису. Відсутній record,
not-collected, not-run і невдалий тест — різні стани. Не зводьте їх до одного
false/true verdict.

## Межі апаратних доказів

- PCI/USB ID, sysfs node або bound driver підтверджують інвентаризацію та
  окремі зв'язки ядра, але не функціональну роботу пристрою.
- Для GPU потрібні окремі display/acceleration tests; для мережі — link,
  association і connectivity; для audio — фактичний capture/playback; для
  suspend — цикл suspend/resume.
- Звіт не повинен збирати серійні номери, MAC, UUID, WWN або інші стабільні
  ідентифікатори, не потрібні для заявленої перевірки.
- Кожний pass має називати метод, версію, джерело та обмеження перевірки.

## Межі програмної готовності

Hardware report не доводить, що package repositories доступні, package
signatures валідні, потрібні пакети побудовані або target rootfs готовий.
Це окремі software preflight факти. Успішний structural/schema check також
не доводить криптографічну автентичність джерела.

## Поточний FPC шлях

- [Hardware report](hardware/HWCHECK.md) — read-only локальна інвентаризація.
- [Profile evidence](HARDWARE-PROFILE-EVIDENCE.md) — обмежена semantic
  перевірка bundle; SHA-256 делеговано.
- [Classification](HARDWARE-CLASSIFICATION.md) — консервативне зведення.
- [Preflight](INSTALLER-PREFLIGHT.md) — criteria pass/fail/not-run.
- [Partition plan](PARTITIONING.md) — лише діагностичні дані, executed=false.
- [Installer UI](INSTALLER-UI.md) — показ стану й причин блокування.

APPLY не реалізовано. Немає підтвердженого наскрізного шляху до форматування,
mount, root-tree deployment, bootloader або завершеного встановлення. Ця
матриця не надає дозволу на destructive дії.