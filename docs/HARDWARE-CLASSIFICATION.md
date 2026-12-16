# Класифікація апаратних доказів

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Активний код:** [`tools/pascal/wsm_classify.pas`](../tools/pascal/wsm_classify.pas).
- **Самотест:** `make -C tools/pascal wsm-classify-selftest`.
- **Політика сумісності:** [HARDWARE-COMPATIBILITY-VERDICTS.md](HARDWARE-COMPATIBILITY-VERDICTS.md),
  матриця сценаріїв — [INSTALL-CAPABILITY-MATRIX.md](INSTALL-CAPABILITY-MATRIX.md).

## Призначення

FPC класифікатор створює діагностичне зведення для нормалізованих hardware facts.
Результат не є рішенням про встановлення, не підтверджує роботу пристрою в runtime
і не надає право виконати операції з диском. Політика сценарію та рівень впливу
мають оцінюватися окремо.

## Межі доказів

Відсутність device record не доводить відсутність пристрою, несумісність або
повне coverage сканування. Binding драйвера не дорівнює функціональному тесту;
наявність пакета/модуля не доводить, що драйвер реально працює. GPU rendering,
display mode, suspend/resume, audio, network і storage — різні capabilities.

`wsm-profile-evidence/2` не дає поточному класифікатору права видавати
`certified`: повний schema/digest/provenance gate не завершений. FPC profile
reader має обмежений семантичний scope; SHA-256 перевірка делегована.
Будь-яка непідтверджена capability залишається `NOT_VERIFIED`.

## Використання

Legacy CLI `python -m wsm_install`, `wsm_install/classification.py` та старі
Python policy tests видалені. Активне джерело — Pascal; його компіляцію і
selftest виконує FPC workflow. Не створюйте Python wrapper чи дубль класифікатора.

Класифікатор не читає sysfs напряму, не встановлює драйвери, не змінює firmware,
не вибирає target disk і не викликає backend mutation. Його вихід — спостереження,
а не stop/warn/proceed дозвіл.

## Наступні докази

Для підвищення статусу потрібні узгоджений report contract, device-scoped
capability evidence, перевірка походження та digest артефактів, а також
функціональні тести на відповідному обладнанні. Синтетичний тест або source-level
assertion не замінюють native Linux report і фізичний acceptance.
