# Планування розмітки диска

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Статус:** native FPC diagnostic planner і self-test існують. Він не
> змінює таблицю розділів і не є виконавцем встановлення.

## Реалізація

- Код: tools/pascal/wsm_partition.pas
- Збірка: make -C tools/pascal wsm-partition
- Самотест: make -C tools/pascal wsm-partition-selftest

Planner перевіряє назву та тип цілі, firmware mode, розмір, running-system
захист і точне текстове підтвердження target. Результат — JSON з планом
розмітки та командами як даними, із executed=false.

## Межа

Planner не запускає sgdisk, mkfs, partprobe, mount або будь-який shell.
Він не записує GPT/MBR, не змінює filesystem і не виконує resize. Наявність
у JSON command vector не означає, що команду безпечно виконати.

APPLY не реалізовано. Перед майбутнім writer-ом потрібні повторна перевірка
device identity, незмінність плану, явна згода, postcondition checks, журнал
і QEMU fault-injection acceptance.