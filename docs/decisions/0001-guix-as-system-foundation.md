# ADR 0001: GNU Guix System як системна основа

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **HISTORICAL / SUPERSEDED FOR ACTIVE ARCHITECTURE (2026-12-17).** This ADR records the accepted foundation of the former Guix System line. It remains valid as historical decision/provenance; it does not define the current FPC kernel + Vyshnia UI + Bazar architecture described in [ADR 0032](0032-fpc-kernel.md). The historical status below is not rewritten.


- Статус: прийнято
- Дата: 2026-11-25

## Контекст

WSM Desktop потр╕бна система, яку можна декларативно описувати, переглядати, в╕дтворювати та оновлювати. Створення власного пакетного менеджера та init system не ╓ метою першого етапу.

## Р╕шення

Використовувати GNU Guix System як базову операц╕йну систему та пакетне середовище.

WSM п╕дтриму╓ власн╕ конф╕гурац╕╖, модул╕, пакети та ╕нструменти ╕нтеграц╕╖, але не створю╓ форк Guix без окремо╖ техн╕чно╖ необх╕дност╕.

## Насл╕дки

- Ми залежимо в╕д арх╕тектури Guix та його канал╕в.
- Потр╕бно вивчити Scheme-конф╕гурац╕ю operating-system.
- Рел╕зн╕ зб╕рки повинн╕ ф╕ксувати точн╕ рев╕з╕╖ канал╕в.
- В╕дм╕нност╕ WSM мають бути зосереджен╕ на досв╕д╕ користувача, ╕нтеграц╕╖ та проф╕лях.
