# ADR 0002: Calamares як граф╕чний ╕нсталятор

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **ARCHIVE / SUPERSEDED (2026-12-17).** The Calamares proposal is not an active frontend or alternative installer. The owner decided that Calamares is not needed; the current user-facing path is the FPC Vyshnia UI preview. Keep this ADR only as historical rationale; do not restore its Python/Qt/Guix path.


- Статус: **скасовано** (р╕шення власника 2026-12-15: Calamares не потр╕бен; ран╕ше ~в╕дкладено~) - напрямок переглянуто в [ADR 0006](0006-hardware-first-installer-frontend.md);
  формально не скасовано, р╕шення за [#10](https://github.com/juv4uk/wsm-desktop/issues/10)
- Дата: 2026-11-25
- Оновлено: 2026-11-26 - статус зм╕нено з ~прийнято~ на ~в╕дкладено~, бо ADR 0006
  пропону╓ ╕ншу форму frontend-у, а два документи не можуть описувати р╕зн╕
  р╕шення як чинн╕ одночасно

## Контекст

Користувачам потр╕бен граф╕чний ╕нсталятор. Власний ╕нсталятор з нуля в╕двол╕катиме ресурси в╕д ╕нтеграц╕╖ системи та зб╕льшить к╕льк╕сть коду, який ма╓ працювати з правами адм╕н╕стратора.

## Р╕шення

Використовувати Calamares як UI та workflow engine. Для ╕нтеграц╕╖ з Guix створити власний WSM deployment adapter.

## Обмеження

Calamares не ма╓ вважатися готовим Guix backend. Сум╕сн╕сть generic users, bootloader та filesystem modules повинна бути п╕дтверджена окремо.

Для початково╖ схеми Guix System ма╓ бути ╓диним власником bootloader installation. Подв╕йне встановлення завантажувача через Calamares ╕ Guix заборонене.

## Перегляд р╕шення

П╕сля M2, якщо Calamares або його залежност╕ неможливо над╕йно з╕брати в Guix live environment, р╕шення сл╕д переглянути на основ╕ конкретних даних, а не припущень.
