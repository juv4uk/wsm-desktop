# Послідовність встановлення

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Поточний статус:** FPC-модель послідовності та планувальники — preview-only.
> Реального виконання встановлення немає.

## Що є

- ui/src/wsm_install_steps.pas — модель кроків та доступних команд у Вишні.
- ui/tests/wsm_install_steps_selftest.lpr — самотест моделі.
- tools/pascal/wsm_partition.pas — read-only план розмітки.
- tools/pascal/wsm_install.pas — послідовний preview перевірок і плану.

## Що не виконується

Код не форматує розділи, не монтує ціль, не копіює root tree, не встановлює
bootloader і не запускає guix system init. Сформований план — це дані для
перегляду, не список команд, який можна передати shell.

Перш ніж додавати destructive кроки, потрібні typed plan, явна згода,
повторна ідентифікація цільового диска безпосередньо перед записом, один
виконавець для кожної операції та QEMU acceptance з одноразовим qcow2-диском.

## Самотест

```sh
fpc -Mobjfpc -Sh -O2 -FUui/build -Fuui/src -oui/build/install-steps-selftest ui/tests/wsm_install_steps_selftest.lpr
ui/build/install-steps-selftest --selftest
```