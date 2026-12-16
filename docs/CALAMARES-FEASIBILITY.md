# Calamares feasibility — історичний документ

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Архівний статус станом на 2026-12-16:** Calamares більше не є частиною
> WSM Desktop installer. Його пакети, deployment module і Python installer
> runtime не постачаються. Цей документ збережено лише як запис попереднього
> дослідження; він не є інструкцією до збірки чи використання.

Рішення змінилося: актуальний системний UI реалізується у Вишні на Free
Pascal. Старий Python/Calamares шлях вилучено, а не підтримується паралельно.

Поточний стан і межі описані в [docs/INSTALLER.md](INSTALLER.md),
[FPC UI contract](INSTALLER-UI.md) та [послідовності](INSTALL-SEQUENCE.md).

APPLY ще не реалізовано. Не використовуйте старі Calamares jobmodule
приклади з цього архівного дослідження для встановлення системи.