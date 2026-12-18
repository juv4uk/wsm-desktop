<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

# Житт╓вий цикл ╕нсталятора ~Вишня~ (FPC)

Цей guide стосу╓ться активно╖ реал╕зац╕╖ FPC у `tools/pascal/` та в╕конного
frontend у `ui/src/vy_install*.pas`. Стар╕ `wsm_install/`, `wsm_hwcheck/`,
`wsm_perf/`, Python runner, shell launchers ╕ Guix `wsm-tools` package
видален╕. Не в╕дновлюйте ╖х ╕ не створюйте паралельний installer runtime.

## Арх╕тектурна межа

- **Системн╕ програми:** Free Pascal.
- **Пакування/завдання:** Bazar; не Guix package job.
- **UI:** в╕кна ~Вишн╕~, не Calamares, Qt frontend чи terminal TUI.
- **Hardware report:** `tools/pascal/wsm_hwcheck.pas`, read-only.
- **Preflight/classification/partition/profile:** в╕дпов╕дн╕ FPC units у
  `tools/pascal/`.
- **UI integration:** `ui/src/vy_install*.pas`.

Repository maintenance scripts/tests можуть залишатися Python, але це не
продуктовий runtime ╕ не дозволя╓ додавати Python installer modules.

## Поточний р╕вень реал╕зац╕╖

Наявн╕сть Pascal source або selftest не означа╓ повний installation lifecycle.
Поточн╕ FPC components мають обмежений preview/read-only scope:

1. **PREFLIGHT** - збира╓ перев╕рки середовища без writer д╕й.
2. **PLAN** - форму╓ дан╕ про layout/target; команди не запускаються.
3. **REVIEW** - UI може показати доступн╕ факти й причини в╕дмови.
4. **AUTHORIZE** - повний target-bound plan digest consent gate ще не прийнятий.
5. **APPLY** - вимкнений; жодного destructive executor не ╕сну╓.
6. **VERIFY/RECOVERY** - нема╓ повного postcondition verifier та persistent recovery journal.

Нев╕дом╕ факти лишаються `NOT_VERIFIED`. Не пов╕домляйте усп╕х, якщо виконано
лише source selftest, FPC compile, JSON preview або Guix evaluation.

## Жорстк╕ правила безпеки

- Не в╕дкривати й не зм╕нювати ф╕зичний block device в selftest.
- Не виконувати `sgdisk`, `mkfs`, `mount`, bootloader writers чи disk cleanup
  з UI або CLI.
- Не генерувати shell-команди конкатенац╕╓ю рядк╕в.
- Не трактувати serial/device path як стаб╕льну identity.
- Не оголошувати profile `certified` без native Linux report, device-scoped
  functional evidence, повно╖ перев╕рки schema/digest/provenance та review.
- SHA-256 лише п╕дтверджу╓ байти п╕сля фактичного обчислення; сам hash не доводить
  автора, review або п╕дпис.
- Для майбутн╕х writer зм╕н спершу окремий ADR, пот╕м disposable QEMU acceptance
  з raw logs ╕ exact source/build SHA. Ф╕зичне обладнання - лише за окремим
  явним р╕шенням власника.

## Перев╕рки

```sh
make -C ui
make -C tools/pascal wsm-hwcheck-selftest
make -C tools/pascal wsm-preflight-selftest
make -C tools/pascal wsm-classify-selftest
make -C tools/pascal wsm-partition-selftest
```

Повну комп╕ляц╕ю вс╕х Pascal programs запуска╓ workflow **Free Pascal build**.
Bazar package workflows залишаються окремою системою. Не додавайте Python jobs,
Guix jobs або shell wrappers для старого installer runtime.
