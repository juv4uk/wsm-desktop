<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

# Стандарт кодування WSM: Unicode

Документ-власник: [AGENTS.md](../../AGENTS.md). Вказівка власника, 24.12.2026:
система повністю на Unicode.

- Увесь текст системи, джерела, документи й тести — Unicode у UTF-8.
- Усередині програм літера — кодова точка, а не байт.
- Кожне Pascal-джерело має `{$CODEPAGE UTF8}`.
- Однобайтових таблиць і «островів» не додавати.
- Машинні назви (шляхи, прапорці, ключі протоколів, маркери CI) — ASCII.

Перевірки: `make check-utf8-sources`, `make check-encoding-tree`
(див. [tools/encoding/README.md](../../tools/encoding/README.md)).

Документи про KOI8-U у цій теці та ADR 0047 — історія, вони більше не чинні.
