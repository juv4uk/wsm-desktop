# TUI installer — legacy frontend знято з підтримки

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Старий Python TUI wsm_install/tui.py і його тести видалені 2026-12-16.
Підтримуваного CLI/TUI installer selector більше немає; Calamares також
вилучений.

tools/pascal/wsm_tui_fv.pas збережений як окремий Free Vision/FPC експеримент.
Він не є production installer entry point і не має права виконувати
destructive операції. Основний UI-напрям — системний модуль Вишні:
[INSTALLER-UI.md](INSTALLER-UI.md).

APPLY не реалізовано; цей документ більше не описує доступний режим
встановлення.