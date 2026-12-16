# Перевірка середовища перед встановленням

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХІВ — legacy installer contract (2026-12-16).** Старий Python preflight і модулі wsm_install/ видалено. Цей файл зберігає лише походження вимог; він не є інструкцією запуску.

Активна FPC/UI межа описана в [INSTALLER-UI.md](INSTALLER-UI.md). Поточний
tools/pascal/wsm_preflight.pas має обмежені read-only checks та native
selftest:

```sh
make -C tools/pascal wsm-preflight-selftest
```

Самотест не доводить готовність до фізичного встановлення. Destructive APPLY,
монтування ESP, форматування, bootloader writes та recovery journal відсутні.
Невідомі факти мають залишатися NOT_VERIFIED; старі Python-команди не відновлюються.
