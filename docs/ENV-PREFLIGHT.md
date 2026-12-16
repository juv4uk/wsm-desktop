# Перевірка середовища перед встановленням

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Поточний статус:** read-only FPC preflight; повний інсталяційний APPLY
> не реалізовано.

## Реалізація

- Код: tools/pascal/wsm_preflight.pas
- Самотест: tools/pascal/Makefile, ціль wsm-preflight-selftest
- Запуск: wsm-preflight

FPC preflight перевіряє доступність інструментів та частину фактів середовища.
Він не є дозволом на форматування, монтування чи запис на диск.

## Межі

Відсутність помилки не доводить, що встановлення завершиться успішно.
До реалізації системного APPLY не існує перевіреного наскрізного процесу,
який створює файлові системи, монтує root tree, встановлює bootloader і
активує нову систему. Невідомі факти мають лишатися unknown/NOT_VERIFIED.

Перевірка:

```sh
make -C tools/pascal wsm-preflight-selftest
```