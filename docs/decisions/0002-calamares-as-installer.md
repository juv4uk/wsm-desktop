# ADR 0002: Calamares як графічний інсталятор

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **ARCHIVE / SUPERSEDED (2026-12-17).** The Calamares proposal is not an active frontend or alternative installer. The owner decided that Calamares is not needed; the current user-facing path is the FPC Vyshnia UI preview. Keep this ADR only as historical rationale; do not restore its Python/Qt/Guix path.


- Статус: **скасовано** (рішення власника 2026-12-15: Calamares не потрібен; раніше "відкладено") - напрямок переглянуто в [ADR 0006](0006-hardware-first-installer-frontend.md);
  формально не скасовано, рішення за [#10](https://github.com/juv4uk/wsm-desktop/issues/10)
- Дата: 2026-11-25
- Оновлено: 2026-11-26 - статус змінено з "прийнято" на "відкладено", бо ADR 0006
  пропонує іншу форму frontend-у, а два документи не можуть описувати різні
  рішення як чинні одночасно

## Контекст

Користувачам потрібен графічний інсталятор. Власний інсталятор з нуля відволікатиме ресурси від інтеграції системи та збільшить кількість коду, який має працювати з правами адміністратора.

## Рішення

Використовувати Calamares як UI та workflow engine. Для інтеграції з Guix створити власний WSM deployment adapter.

## Обмеження

Calamares не має вважатися готовим Guix backend. Сумісність generic users, bootloader та filesystem modules повинна бути підтверджена окремо.

Для початкової схеми Guix System має бути єдиним власником bootloader installation. Подвійне встановлення завантажувача через Calamares і Guix заборонене.

## Перегляд рішення

Після M2, якщо Calamares або його залежності неможливо надійно зібрати в Guix live environment, рішення слід переглянути на основі конкретних даних, а не припущень.
