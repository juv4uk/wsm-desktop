# Класиф╕кац╕я апаратних доказ╕в

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- **Активний код:** [`tools/pascal/wsm_classify.pas`](../tools/pascal/wsm_classify.pas).
- **Самотест:** `make -C tools/pascal wsm-classify-selftest`.
- **Пол╕тика сум╕сност╕:** [HARDWARE-COMPATIBILITY-VERDICTS.md](HARDWARE-COMPATIBILITY-VERDICTS.md),
  матриця сценар╕╖в - [INSTALL-CAPABILITY-MATRIX.md](INSTALL-CAPABILITY-MATRIX.md).

## Призначення

FPC класиф╕катор створю╓ д╕агностичне зведення для нормал╕зованих hardware facts.
Результат не ╓ р╕шенням про встановлення, не п╕дтверджу╓ роботу пристрою в runtime
╕ не нада╓ право виконати операц╕╖ з диском. Пол╕тика сценар╕ю та р╕вень впливу
мають оц╕нюватися окремо.

## Меж╕ доказ╕в

В╕дсутн╕сть device record не доводить в╕дсутн╕сть пристрою, несум╕сн╕сть або
повне coverage сканування. Binding драйвера не дор╕вню╓ функц╕ональному тесту;
наявн╕сть пакета/модуля не доводить, що драйвер реально працю╓. GPU rendering,
display mode, suspend/resume, audio, network ╕ storage - р╕зн╕ capabilities.

`wsm-profile-evidence/2` не да╓ поточному класиф╕катору права видавати
`certified`: повний schema/digest/provenance gate не завершений. FPC profile
reader ма╓ обмежений семантичний scope; SHA-256 перев╕рка делегована.
Будь-яка неп╕дтверджена capability залиша╓ться `NOT_VERIFIED`.

## Використання

Legacy CLI `python -m wsm_install`, `wsm_install/classification.py` та стар╕
Python policy tests видален╕. Активне джерело - Pascal; його комп╕ляц╕ю ╕
selftest викону╓ FPC workflow. Не створюйте Python wrapper чи дубль класиф╕катора.

Класиф╕катор не чита╓ sysfs напряму, не встановлю╓ драйвери, не зм╕ню╓ firmware,
не вибира╓ target disk ╕ не виклика╓ backend mutation. Його вих╕д - спостереження,
а не stop/warn/proceed дозв╕л.

## Наступн╕ докази

Для п╕двищення статусу потр╕бн╕ узгоджений report contract, device-scoped
capability evidence, перев╕рка походження та digest артефакт╕в, а також
функц╕ональн╕ тести на в╕дпов╕дному обладнанн╕. Синтетичний тест або source-level
assertion не зам╕нюють native Linux report ╕ ф╕зичний acceptance.
