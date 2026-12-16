# Нативний інсталятор Вишні

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Статус:** FPC/Вишня шлях перебуває на стадії preview. Це ще не готовий
> інсталятор операційної системи.

## Межа міграції

Python-інсталятор і Calamares вилучені 2026-12-16. Разом зі старим live
шляхом видалено Python-пакети wsm_install/, wsm_hwcheck/, wsm_perf/, старий
wsm_apply_runner.py, shell-обгортки та systems/live-compat.scm. Їх не
переносимо в новий образ і не підтримуємо паралельний Python backend.

Залишені FPC-компоненти — нативні частини нового шляху, а не доказ того, що
весь процес встановлення вже працює:

| Компонент | Відповідальність |
| --- | --- |
| ui/src/vy_install.pas | модель екрана та перегляд плану |
| ui/src/vy_install_selftest.lpr | самотест моделі інсталятора |
| ui/tests/wsm_install_steps_selftest.lpr | самотест послідовності кроків |
| tools/pascal/wsm_hwcheck.pas | read-only звіт про апаратне забезпечення |
| tools/pascal/wsm_preflight.pas | перевірка передумов |
| tools/pascal/wsm_classify.pas | класифікація спостережень |
| tools/pascal/wsm_partition.pas | план розмітки, без запису на диск |
| tools/pascal/wsm_profile.pas | перевірка набору доказів |
| tools/pascal/wsm_install.pas | запуск перевірок і показ плану |
| kernel/src/wsm.hwreport.pas | власний формат апаратного звіту ядра |

FPC-інструменти мають self-test targets у tools/pascal/Makefile; UI-тести
збираються закріпленим FPC у .github/workflows/ui-core.yml.

## Що наразі не реалізовано

APPLY не реалізовано. Наявність UI, валідатора або планувальника не дає права
заявляти, що систему можна встановити. Немає підтвердженого наскрізного шляху,
який записує таблицю розділів, створює файлові системи, монтує цільову систему,
переносить root tree, налаштовує bootloader та активує встановлену систему.

Повний QEMU acceptance і встановлення на фізичному обладнанні не пройдені.
Hardware report та preflight залишаються read-only; план розмітки — лише дані
для перегляду, не команда на виконання. Жоден крок не позначається як applied.

## Принципи наступного етапу

1. Вишня володіє UI й системним потоком; один FPC-контракт передає типізований
   план наступному системному шару.
2. У кожного запису на диск має бути один явно визначений виконавець. UI,
   валідатор і planner не стають другим writer-ом.
3. Небезпечні операції вмикаються тільки після окремої згоди користувача,
   перевірки ідентичності цільового диска та тестів на одноразовому QEMU-диску.
4. Невідомий стан залишається unknown / NOT_VERIFIED, а не перетворюється
   на успіх за відсутності помилки.

## Суміжні контракти

- [ADR 0017 — інсталятор як системний модуль](decisions/0017-installer-as-system-module.md)
- [UI інсталятора](INSTALLER-UI.md)
- [свіжість hardware report](INSTALLER-REPORT-FRESHNESS.md)
- [QEMU acceptance harness](INSTALLER-QEMU-HARNESS.md)
- [формат hardware report](hardware/REPORT-FORMAT.md)
