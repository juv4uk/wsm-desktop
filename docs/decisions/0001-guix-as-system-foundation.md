# ADR 0001: GNU Guix System як системна основа

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **HISTORICAL / SUPERSEDED FOR ACTIVE ARCHITECTURE (2026-12-17).** This ADR records the accepted foundation of the former Guix System line. It remains valid as historical decision/provenance; it does not define the current FPC kernel + Vyshnia UI + Bazar architecture described in [ADR 0032](0032-fpc-kernel.md). The historical status below is not rewritten.


- Статус: прийнято
- Дата: 2026-11-25

## Контекст

WSM Desktop потрібна система, яку можна декларативно описувати, переглядати, відтворювати та оновлювати. Створення власного пакетного менеджера та init system не є метою першого етапу.

## Рішення

Використовувати GNU Guix System як базову операційну систему та пакетне середовище.

WSM підтримує власні конфігурації, модулі, пакети та інструменти інтеграції, але не створює форк Guix без окремої технічної необхідності.

## Наслідки

- Ми залежимо від архітектури Guix та його каналів.
- Потрібно вивчити Scheme-конфігурацію operating-system.
- Релізні збірки повинні фіксувати точні ревізії каналів.
- Відмінності WSM мають бути зосереджені на досвіді користувача, інтеграції та профілях.
