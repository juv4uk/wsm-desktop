# Докази для профілю заліза

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Формат:** `wsm-profile-evidence/2` та
  [`schemas/profile-evidence.schema.json`](../schemas/profile-evidence.schema.json).
- **Поточний reader:** [`tools/pascal/wsm_profile.pas`](../tools/pascal/wsm_profile.pas).
- **Статус:** часткове читання; повний schema/digest/provenance validator не реалізований.
- **Реальні прийняті профілі:** відсутні.

## Призначення контракту

Пакет доказів має відрізняти інвентаризацію від перевіреної функціональності.
Hardware report описує те, що було помічено; він сам по собі не доводить,
що Wi-Fi, GPU, звук, suspend/resume або конкретний firmware path працює.

У повному форматі передбачені точний source report, digest `profile.scm`,
функціональні logs, обмеження, неперевірені властивості та безпечні relative
paths до артефактів. Кожне твердження про функцію повинно мати власний
evidence artifact; інвентаризація не може виступати функціональним тестом.

## Реальний стан FPC reader

`wsm_profile.pas` читає обмежену частину `wsm-profile-evidence/2`:
перевіряє підтримувану версію, мінімальні обов'язкові поля, безпечні relative
paths і наявність referenced artifacts у дозволеному root. SHA-256 перевірка
делегована окремому кроку; сам reader не доводить digest, provenance,
авторство, підпис або функціональність обладнання.

Це не повний JSON Schema validator. Не оголошувати bundle прийнятим і не
підвищувати capability до `certified` на підставі лише успішного читання FPC.
Поки немає повного validator та hardware acceptance, невідоме лишається
`NOT_VERIFIED`.

## Профілі

`profiles/hardware/` містить шаблони, але не має прийнятого профілю H170 чи
іншого обладнання. Не створювати `evidence.json` із synthetic даних, Windows/WSL
інвентаризації або припущень про драйвер. Перед будь-яким новим профілем
потрібен звіт з native Linux та окремі функціональні logs.

Старі Python-команди `scripts/draft_profile_evidence.py`,
`scripts/check_profile_evidence.py`, модуль `wsm_install/profile.py` і
паритетні тести видалені. Генератора та повного validator у поточній FPC-лінії
поки немає; не відновлювати старі скрипти як прихований runtime.

## Межа довіри

SHA-256 підтверджує збіг байтів лише після фактичного обчислення digest; він
не підтверджує автора, review, походження commit або підпис. `profile.scm`
є виконуваним Scheme-кодом, тому цілісність не є дозволом на виконання.
