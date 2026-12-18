# Проф╕л╕ зал╕за

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Цей каталог м╕стить шаблони та **лише прийнят╕ апаратн╕ проф╕л╕**. Дов╕дков╕
спостереження й неперев╕рен╕ конф╕гурац╕╖ збер╕гаються в `docs/hardware/`.

Майбутн╕й profile directory:

```text
profiles/hardware/<vendor>/<model>/
  profile.scm
  evidence.json
  artifacts/
```

- `profile.scm` - конф╕гурац╕я-кандидат для конкретно╖ машини.
- `evidence.json` - верс╕йований bundle з native hardware report та окремими
  функц╕ональними доказами.
- `artifacts/` - точн╕ raw reports ╕ logs, на як╕ посила╓ться bundle.

Не створюйте проф╕ль на п╕дстав╕ Windows/WSL ╕нвентаризац╕╖, synthetic test або
припущення про driver. В╕дсутн╕сть проф╕лю - чесний стан до отримання native
Linux report та функц╕ональних тест╕в. H170 спостереження власника описан╕ в
[окрем╕й дов╕дц╕](../../docs/hardware/OWNER-HARDWARE-REFERENCE.md), не в цьому
каталоз╕.

## Формат та поточне обмеження

Формат описаний у [HARDWARE-PROFILE-EVIDENCE.md](../../docs/HARDWARE-PROFILE-EVIDENCE.md)
╕ schema `wsm-profile-evidence/2`. Поточний FPC reader
(`tools/pascal/wsm_profile.pas`) перев╕ря╓ лише частину семантики й наявн╕сть
посилань. В╕н не реал╕зу╓ повну JSON Schema перев╕рку та не обчислю╓ SHA-256
для referenced artifacts. Повний validator ╕ генератор ще не реал╕зован╕.

Не створюйте чернетки, як╕ виглядають як прийнятий evidence. Не використовуйте
видален╕ Python-команди `scripts/check_profile_evidence.py` або
`scripts/draft_profile_evidence.py`; ╖хнього зам╕нника поки нема╓.

## Межа доказ╕в

Порожн╕й каталог проф╕л╕в не означа╓ п╕дтримку чи несум╕сн╕сть конкретно╖
машини. Будь-який нев╕домий статус залиша╓ться `NOT_VERIFIED`, доки не
з'являться первинн╕ дан╕, перев╕рен╕ функц╕ональн╕ артефакти та повна перев╕рка
╖хньо╖ ц╕л╕сност╕ й походження.
