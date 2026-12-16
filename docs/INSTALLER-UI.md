# Нативний UI інсталятора у Вишні

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Статус:** FPC UI model та системні компоненти мають self-tests; інтеграція
  production host lifecycle ще не закрита.
- **Рішення:** [ADR 0017](decisions/0017-installer-as-system-module.md) має
  статус proposed; це не свідчить про готовий інсталятор.

## Архітектура

Інтерфейс є системним модулем Вишні, а не окремим GUI-процесом. FPC-код
використовує системні вікна, діалоги, меню та чергу app-команд.

| Модуль | Роль |
| --- | --- |
| ui/src/vy_install.pas | чиста модель стану, переходів і доступності команд |
| ui/src/vy_install_dlg.pas | побудова діалогу для поточного кроку |
| ui/src/vy_install_shell.pas | приєднання діалогу та команд до системного host-а |
| ui/src/vy_install_hw.pas | нормалізований hardware snapshot/provider contract |
| ui/src/vy_install_view.pas | тестове evidence view і fingerprint кадру |
| ui/src/vy_install_app.pas | host entry point для тестової/системної оболонки |
| ui/src/vy_hw_sysfs.pas | read-only host adapter для системних фактів |
| ui/src/vy_hw_report.pas | читання hardware report |
| ui/src/wsm_install_steps.pas | модель кроків і команд; без виконання команд |

Старий Python backend wsm_install/, CLI/TUI та Calamares вилучені. Жоден
Python-процес не є прихованим виконавцем UI. FPC UI отримує нормалізовані
значення через host/provider; сам UI не є валідатором усіх полів evidence bundle.

## Потік UI

    Обладнання → Профіль → Ціль → Розмітка (перегляд)
               → Згода (перегляд) → Підсумок

Модель працює з `TInstallerEvidence`: наявністю/свіжістю звіту, станом
профілю, identity цілі, доступністю preview-плану та коротким описом доказів.
Відсутні дані залишаються відсутніми; UI показує причину блокування замість
того, щоб виводити успіх із тиші.

Команди `Back`, `Next`, `Cancel`, `Preview`, `Journal` — це семантичні дії
модуля. `Preview` і `Journal` є запитами до host-а; наявність кнопки не
створює journal writer і не означає, що backend recovery вже існує.

## Межа безпеки

APPLY не реалізовано. Модель має PreviewOnly=true; вона не форматує диск,
не монтує файлові системи, не запускає shell, не встановлює bootloader та
не викликає guix system init. Planner повертає дані для перегляду, а не
виконуваний дозвіл.

FPC `wsm-profile` виконує обмежені семантичні перевірки bundle, але прямо
делегує SHA-256 digest verification. UI-модель не підміняє цей валідатор.
Freshness gate отримує прапорець від host-а і не є самостійним verifier-ом.

## Перевірки

- `ui/src/vy_install_selftest.lpr` — model, dialog, view і shell self-tests.
- `ui/tests/vy_install_hw_selftest.lpr` — synthetic hardware/evidence cases.
- `ui/tests/wsm_install_steps_selftest.lpr` — кроки й доступні команди.
- `.github/workflows/ui-core.yml` — pinned FPC 3.3.1 build та runtime tests.

Зелені self-tests доводять властивості цих модулів, але не доводять production
lifecycle, фізичне встановлення, destructive safety чи bootable ISO.

## Наступні умови

Потрібно закрити системний lifecycle host-а, затвердити ownership/provider
межі, підключити незалежний verifier evidence/freshness, а потім окремим
reviewed change додати destructive executor та QEMU acceptance. До того
інсталятор залишається preview-only.