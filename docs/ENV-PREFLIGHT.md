# Перев╕рка середовища перед встановленням

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В - legacy installer contract (2026-12-16).** Старий Python preflight ╕ модул╕ wsm_install/ видалено. Цей файл збер╕га╓ лише походження вимог; в╕н не ╓ ╕нструкц╕╓ю запуску.

Активна FPC/UI межа описана в [INSTALLER-UI.md](INSTALLER-UI.md). Поточний
tools/pascal/wsm_preflight.pas ма╓ обмежен╕ read-only checks та native
selftest:

```sh
make -C tools/pascal wsm-preflight-selftest
```

Самотест не доводить готовн╕сть до ф╕зичного встановлення. Destructive APPLY,
монтування ESP, форматування, bootloader writes та recovery journal в╕дсутн╕.
Нев╕дом╕ факти мають залишатися NOT_VERIFIED; стар╕ Python-команди не в╕дновлюються.
