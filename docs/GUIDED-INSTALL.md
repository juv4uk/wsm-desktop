# Покроковий preview в консол╕

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / LEGACY - стан 2026-12-17.** Цей документ опису╓ попередню Guix System/Linux-libre, Python та/або Calamares/CLI/TUI л╕н╕ю. Ц╕ backend-и, runtime й frontend-и не ╓ активним продуктом, build path, package manager або required CI. Увесь текст нижче, включно з╕ статусами, командами, тестами й вимогами, збережено для ╕стор╕╖ та provenance; в╕н не ╓ чинною специф╕кац╕╓ю й не повинен виконуватися чи в╕дновлюватися.
>
> **Актуальна межа:** user-facing ╕нсталятор - в╕кна FPC "Вишн╕"; нин╕ це read-only preview без повного production lifecycle та без destructive APPLY на ф╕зичн╕ диски. Див. [INSTALLER-UI.md](INSTALLER-UI.md) та наступн╕ кроки [#1651-#1655](https://github.com/juv4uk/wsm-desktop/issues/1651). Не плутати ц╕ ╕сторичн╕ вимоги з чинною реал╕зац╕╓ю.


- Арх╕вний статус: **Python guided CLI preview; user-facing frontend видалено**
- ╤сторичне джерело (вилучено 2026-12-16): `wsm_install/guided.py`.
- Тести: `tests/test_guided.py`

## Що робить пот╕к

Консольний ╕нтерфейс показу╓ доступн╕ ц╕л╕, дозволя╓ вибрати диск ╕ firmware
та п╕дтвердити шлях **лише для побудови preview**. П╕сля цього показу╓ план ╕
завершу╓ться пов╕домленням, що WSM не встановлено.

```sh
wsm-install --preflight --dry-run --report hw.json --backend guix --guided
```

П╕дтверджений шлях не ╓ дозволом на запис ╕ не може вв╕мкнути APPLY. У потоц╕
нема╓ install callback, запуску `mkfs`, `mount` або Guix deployment.

## Збережен╕ принципи

- Диск обира╓ людина; автоматичного вибору нема╓.
- Enter або неправильна в╕дпов╕дь зупиня╓ пот╕к.
- Вв╕д/вив╕д ╕н'╓ктован╕ для тестування без терм╕нала чи диска.
- Hardware note ╓ посиланням на спостереження, а не вердиктом сум╕сност╕.

## Меж╕

Preview не доводить доступн╕сть ╕нструмент╕в у live image, сум╕сн╕сть обладнання,
реальне розбиття чи встановлення. APPLY може повернутися лише п╕сля окремого
reviewed design з target-bound typed plan, digest-bound consent, повторною
перев╕ркою block-device identity, postconditions ╕ destructive QEMU acceptance.
