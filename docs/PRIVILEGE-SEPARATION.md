# Межі привілеїв інсталятора

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Поточний статус:** preview-only. Python frontend/backend, Calamares і
> privileged Python agent вилучені; FPC APPLY не реалізовано.

## Наявні компоненти

- ui/src/vy_install.pas — модель стану та правила доступності команд.
- ui/src/vy_install_dlg.pas і ui/src/vy_install_shell.pas — системний UI.
- tools/pascal/wsm_preflight.pas — перевірка передумов.
- tools/pascal/wsm_partition.pas — план розмітки без запису.
- tools/pascal/wsm_install.pas — показ послідовності та плану.

Ці компоненти не запускають форматування, mount, bootloader installation або
будь-які інші destructive команди. Жоден UI-крок не є підтвердженням APPLY.

## Умови реалізації APPLY

Окремий reviewed change має довести:

1. стабільну ідентичність цільового block device та повторну перевірку перед
   кожною destructive boundary;
2. immutable typed plan, прив'язаний до digest-bound consent;
3. одну реалізацію writer-а для partitioning, filesystem, bootloader і
   system activation;
4. перевірювані postconditions, append-only journal і чесний recovery report;
5. destructive acceptance на одноразових QEMU-дисках, включно з перериванням
   на кожній destructive boundary.

До виконання цих умов установка на фізичний диск не підтримується.