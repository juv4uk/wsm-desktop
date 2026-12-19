# План: перев╕рювана virtualization provenance для performance baseline

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Дата: 2026-11-26
- Канон╕чна задача: [#151 - вим╕рюваний baseline продуктивност╕](https://github.com/juv4uk/wsm-desktop/issues/151)
- Базовий `main`: `d70ff575bb1aa6eac7c3c68bac180fb7bedeb22b`

## Мета

Не дозволяти операторському значенню `--mode` видавати QEMU/VM вим╕рювання за ф╕зичний baseline. Повторно використовувати read-only `wsm_hwcheck.collector.collect_report()`, а не створювати другий detector.

## Кроки

1. Додати до performance environment поля `detected_virtualization`, `mode_evidence` та джерело detector-а. В╕дсутн╕ або невизначен╕ дан╕ залишаються `unknown`; в╕дсутн╕сть позитивного hypervisor evidence не доводить bare metal.
2. Визначити `physical` як `mismatch` за будь-якого позитивного virtualization evidence. Для запиту `qemu` приймати лише виявлен╕ `qemu` або `kvm`; VMware, Hyper-V, Xen та ╕нш╕ в╕ртуальн╕ платформи - `mismatch`.
3. Збер╕гати р╕зницю м╕ж виявленим `qemu` та `kvm`, щоб не зм╕шувати ╖х у пор╕вняннях; не виводити TCG/KVM acceleration там, де collector цього не доводить.
4. Додати повед╕нков╕ fixture-тести до ╕снуючого collector ╕ performance harness. Не запускати справжн╕ workload-и у звичайних unit-тестах.
5. Оновити укра╖нську документац╕ю, CLI help та критер╕╖ ╕нтерпретац╕╖ baseline.
6. Перев╕рити exact-head CI; зливати т╕льки п╕сля завершення вс╕х required checks на останньому SHA. Жодних зм╕н BIOS, governor, power limit або ф╕зичних диск╕в.

## Перев╕рки

- `python3 -m unittest tests.test_perf_baseline`
- `python3 -m unittest tests.test_hwcheck`
- `make check`
- GitHub required checks на точному HEAD PR.

Локальний запуск команд у цьому середовищ╕ може бути недоступним через мережеве обмеження; у такому раз╕ це явно в╕докремлю╓ться в╕д CI evidence.
