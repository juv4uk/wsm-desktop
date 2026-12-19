# Модул╕ каналу GNU Guix WSM

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Цей каталог ╓ коренем Scheme namespace `(wsm ...)` для власних Guix-модул╕в.

- Пакети: `wsm/packages/`.
- Системн╕ служби й проф╕льн╕ helpers: `wsm/systems/`.
- "Вишня" (UI-система): `wsm/packages/vyshnia.scm` ╕ `wsm/systems/vyshnia.scm`; `ui/guix/vyshnia-os.scm` лиша╓ться обгорткою.
- Метадан╕ каналу: кореневий `.guix-channel`.
- Арх╕тектура, trust model, pinning та H170 release scope: [docs/GUIX-CHANNEL.md](../docs/GUIX-CHANNEL.md).

Не коп╕ювати пакети GNU Guix або Nonguix лише для створення локального дубл╕ката. Перевага - upstream package definitions; власний модуль доречний лише для WSM-specific ╕нтеграц╕╖ або доведено╖ прогалини.

Кожне package definition мусить мати точний source origin, version, hash, build system, inputs та фактичну license metadata. Не додавати proprietary binaries без окремого правового й етичного review.

Поточний стан: channel skeleton доданий, але криптограф╕чна автентиф╕кац╕я ще не bootstrap-нута. Не називати канал authenticated, доки нема╓ signed introduction commit, `.guix-authorizations`, публ╕чного `.key` на `main` ╕ усп╕шного `guix git authenticate`. Метадан╕ `wsm-tools` тепер вказують на власну л╕ценз╕ю WSM через `(wsm licenses)` (`LicenseRef-VOLNOSTI`, `file://LICENSE`), а не на GPL. Це не ╓ доказом release readiness: окремо потр╕бн╕ зб╕рка, вим╕ряна closure, channel trust, а також owner-approved р╕шення щодо мови реал╕зац╕╖ та проф╕лю розповсюдження.
