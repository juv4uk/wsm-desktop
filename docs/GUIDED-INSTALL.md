# Guided installer — знято з підтримки

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Старий Python guided frontend wsm_install/guided.py видалений разом із
Python installer runtime 2026-12-16. Команда wsm-install --guided більше
не є підтримуваною точкою входу; не використовуйте наведені в історичних
issue чи скриптах команди.

Поточний напрям — інтегрований FPC модуль у Вишні. Його стан та межі
описані в [INSTALLER-UI.md](INSTALLER-UI.md). Він працює в режимі preview;
APPLY не реалізовано, тому guided destructive installation не існує.