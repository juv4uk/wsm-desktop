<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

# Життєвий цикл інсталятора «Вишня» (FPC)

Цей guide стосується активної реалізації FPC у `tools/pascal/` та віконного
frontend у `ui/src/vy_install*.pas`. Старі `wsm_install/`, `wsm_hwcheck/`,
`wsm_perf/`, Python runner, shell launchers і Guix `wsm-tools` package
видалені. Не відновлюйте їх і не створюйте паралельний installer runtime.

## Архітектурна межа

- **Системні програми:** Free Pascal.
- **Пакування/завдання:** Bazar; не Guix package job.
- **UI:** вікна «Вишні», не Calamares, Qt frontend чи terminal TUI.
- **Hardware report:** `tools/pascal/wsm_hwcheck.pas`, read-only.
- **Preflight/classification/partition/profile:** відповідні FPC units у
  `tools/pascal/`.
- **UI integration:** `ui/src/vy_install*.pas`.

Repository maintenance scripts/tests можуть залишатися Python, але це не
продуктовий runtime і не дозволяє додавати Python installer modules.

## Поточний рівень реалізації

Наявність Pascal source або selftest не означає повний installation lifecycle.
Поточні FPC components мають обмежений preview/read-only scope:

1. **PREFLIGHT** — збирає перевірки середовища без writer дій.
2. **PLAN** — формує дані про layout/target; команди не запускаються.
3. **REVIEW** — UI може показати доступні факти й причини відмови.
4. **AUTHORIZE** — повний target-bound plan digest consent gate ще не прийнятий.
5. **APPLY** — вимкнений; жодного destructive executor не існує.
6. **VERIFY/RECOVERY** — немає повного postcondition verifier та persistent recovery journal.

Невідомі факти лишаються `NOT_VERIFIED`. Не повідомляйте успіх, якщо виконано
лише source selftest, FPC compile, JSON preview або Guix evaluation.

## Жорсткі правила безпеки

- Не відкривати й не змінювати фізичний block device в selftest.
- Не виконувати `sgdisk`, `mkfs`, `mount`, bootloader writers чи disk cleanup
  з UI або CLI.
- Не генерувати shell-команди конкатенацією рядків.
- Не трактувати serial/device path як стабільну identity.
- Не оголошувати profile `certified` без native Linux report, device-scoped
  functional evidence, повної перевірки schema/digest/provenance та review.
- SHA-256 лише підтверджує байти після фактичного обчислення; сам hash не доводить
  автора, review або підпис.
- Для майбутніх writer змін спершу окремий ADR, потім disposable QEMU acceptance
  з raw logs і exact source/build SHA. Фізичне обладнання — лише за окремим
  явним рішенням власника.

## Перевірки

```sh
make -C ui
make -C tools/pascal wsm-hwcheck-selftest
make -C tools/pascal wsm-preflight-selftest
make -C tools/pascal wsm-classify-selftest
make -C tools/pascal wsm-partition-selftest
```

Повну компіляцію всіх Pascal programs запускає workflow **Free Pascal build**.
Bazar package workflows залишаються окремою системою. Не додавайте Python jobs,
Guix jobs або shell wrappers для старого installer runtime.
