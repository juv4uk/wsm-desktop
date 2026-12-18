# Докази для проф╕лю зал╕за

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Формат:** `wsm-profile-evidence/2` та
  [`schemas/profile-evidence.schema.json`](../schemas/profile-evidence.schema.json).
- **Поточний reader:** [`tools/pascal/wsm_profile.pas`](../tools/pascal/wsm_profile.pas).
- **Статус:** часткове читання; повний schema/digest/provenance validator не реал╕зований.
- **Реальн╕ прийнят╕ проф╕л╕:** в╕дсутн╕.

## Призначення контракту

Пакет доказ╕в ма╓ в╕др╕зняти ╕нвентаризац╕ю в╕д перев╕рено╖ функц╕ональност╕.
Hardware report опису╓ те, що було пом╕чено; в╕н сам по соб╕ не доводить,
що Wi-Fi, GPU, звук, suspend/resume або конкретний firmware path працю╓.

У повному формат╕ передбачен╕ точний source report, digest `profile.scm`,
функц╕ональн╕ logs, обмеження, неперев╕рен╕ властивост╕ та безпечн╕ relative
paths до артефакт╕в. Кожне твердження про функц╕ю повинно мати власний
evidence artifact; ╕нвентаризац╕я не може виступати функц╕ональним тестом.

## Реальний стан FPC reader

`wsm_profile.pas` чита╓ обмежену частину `wsm-profile-evidence/2`:
перев╕ря╓ п╕дтримувану верс╕ю, м╕н╕мальн╕ обов'язков╕ поля, безпечн╕ relative
paths ╕ наявн╕сть referenced artifacts у дозволеному root. SHA-256 перев╕рка
делегована окремому кроку; сам reader не доводить digest, provenance,
авторство, п╕дпис або функц╕ональн╕сть обладнання.

Це не повний JSON Schema validator. Не оголошувати bundle прийнятим ╕ не
п╕двищувати capability до `certified` на п╕дстав╕ лише усп╕шного читання FPC.
Поки нема╓ повного validator та hardware acceptance, нев╕доме лиша╓ться
`NOT_VERIFIED`.

## Проф╕л╕

`profiles/hardware/` м╕стить шаблони, але не ма╓ прийнятого проф╕лю H170 чи
╕ншого обладнання. Не створювати `evidence.json` ╕з synthetic даних, Windows/WSL
╕нвентаризац╕╖ або припущень про драйвер. Перед будь-яким новим проф╕лем
потр╕бен зв╕т з native Linux та окрем╕ функц╕ональн╕ logs.

Стар╕ Python-команди `scripts/draft_profile_evidence.py`,
`scripts/check_profile_evidence.py`, модуль `wsm_install/profile.py` ╕
паритетн╕ тести видален╕. Генератора та повного validator у поточн╕й FPC-л╕н╕╖
поки нема╓; не в╕дновлювати стар╕ скрипти як прихований runtime.

## Межа дов╕ри

SHA-256 п╕дтверджу╓ зб╕г байт╕в лише п╕сля фактичного обчислення digest; в╕н
не п╕дтверджу╓ автора, review, походження commit або п╕дпис. `profile.scm`
╓ виконуваним Scheme-кодом, тому ц╕л╕сн╕сть не ╓ дозволом на виконання.
