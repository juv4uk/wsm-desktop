# Профілі заліза

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Цей каталог містить шаблони та **лише прийняті апаратні профілі**. Довідкові
спостереження й неперевірені конфігурації зберігаються в `docs/hardware/`.

Майбутній profile directory:

```text
profiles/hardware/<vendor>/<model>/
  profile.scm
  evidence.json
  artifacts/
```

- `profile.scm` — конфігурація-кандидат для конкретної машини.
- `evidence.json` — версійований bundle з native hardware report та окремими
  функціональними доказами.
- `artifacts/` — точні raw reports і logs, на які посилається bundle.

Не створюйте профіль на підставі Windows/WSL інвентаризації, synthetic test або
припущення про driver. Відсутність профілю — чесний стан до отримання native
Linux report та функціональних тестів. H170 спостереження власника описані в
[окремій довідці](../../docs/hardware/OWNER-HARDWARE-REFERENCE.md), не в цьому
каталозі.

## Формат та поточне обмеження

Формат описаний у [HARDWARE-PROFILE-EVIDENCE.md](../../docs/HARDWARE-PROFILE-EVIDENCE.md)
і schema `wsm-profile-evidence/2`. Поточний FPC reader
(`tools/pascal/wsm_profile.pas`) перевіряє лише частину семантики й наявність
посилань. Він не реалізує повну JSON Schema перевірку та не обчислює SHA-256
для referenced artifacts. Повний validator і генератор ще не реалізовані.

Не створюйте чернетки, які виглядають як прийнятий evidence. Не використовуйте
видалені Python-команди `scripts/check_profile_evidence.py` або
`scripts/draft_profile_evidence.py`; їхнього замінника поки немає.

## Межа доказів

Порожній каталог профілів не означає підтримку чи несумісність конкретної
машини. Будь-який невідомий статус залишається `NOT_VERIFIED`, доки не
з'являться первинні дані, перевірені функціональні артефакти та повна перевірка
їхньої цілісності й походження.
