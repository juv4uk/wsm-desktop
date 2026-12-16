# Докази для профілю обладнання

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **Статус:** JSON Schema і native FPC semantic reader існують. Генератор
> профільних bundle та повний digest verification у FPC ще не реалізовані.

## Формат

- Схема: schemas/profile-evidence.schema.json
- Версія: wsm-profile-evidence/2
- Native reader: tools/pascal/wsm_profile.pas
- Build: make -C tools/pascal wsm-profile
- Contract guard: make check-fpc-profile

FPC reader перевіряє рівно підтримуваний schema version, безпечність
відносних шляхів, дублікати artifact paths, принаймні один verified function
зі status=pass та існування оголошених файлів у native build.

## Межі перевірки

- SHA-256 артефактів не перевіряється цим reader-ом; output явно повідомляє
  digest_verification=delegated.
- WASI build не має доступу до дерева bundle і повідомляє
  artifact_existence=not-checked.
- Reader не генерує bundle, не доводить, що профіль збігається з конкретним
  ПК, і не надає дозволу на встановлення.

Валідна структура — це не hardware certification. Для кожної машини потрібні
окремі функціональні результати, джерело звіту, відбитки реальних артефактів
та явно перелічені known limitations і not_assessed.

## Правила довіри

unknown не дорівнює false; відсутність failure не є pass. Профіль без
позитивного функціонального доказу лишається гіпотезою. Будь-яке майбутнє
використання bundle для destructive installation потребує незалежної
перевірки цілі, provenance та окремої згоди користувача.

Пов'язані контракти: [апаратні verdicts](HARDWARE-COMPATIBILITY-VERDICTS.md),
[свіжість звіту](INSTALLER-REPORT-FRESHNESS.md),
[послідовність інсталятора](INSTALL-SEQUENCE.md).