# Покроковий preview в консолі

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХІВ / LEGACY - стан 2026-12-17.** Цей документ описує попередню Guix System/Linux-libre, Python та/або Calamares/CLI/TUI лінію. Ці backend-и, runtime й frontend-и не є активним продуктом, build path, package manager або required CI. Увесь текст нижче, включно зі статусами, командами, тестами й вимогами, збережено для історії та provenance; він не є чинною специфікацією й не повинен виконуватися чи відновлюватися.
>
> **Актуальна межа:** user-facing інсталятор - вікна FPC "Вишні"; нині це read-only preview без повного production lifecycle та без destructive APPLY на фізичні диски. Див. [INSTALLER-UI.md](INSTALLER-UI.md) та наступні кроки [#1651-#1655](https://github.com/juv4uk/wsm-desktop/issues/1651). Не плутати ці історичні вимоги з чинною реалізацією.


- Архівний статус: **Python guided CLI preview; user-facing frontend видалено**
- Історичне джерело (вилучено 2026-12-16): `wsm_install/guided.py`.
- Тести: `tests/test_guided.py`

## Що робить потік

Консольний інтерфейс показує доступні цілі, дозволяє вибрати диск і firmware
та підтвердити шлях **лише для побудови preview**. Після цього показує план і
завершується повідомленням, що WSM не встановлено.

```sh
wsm-install --preflight --dry-run --report hw.json --backend guix --guided
```

Підтверджений шлях не є дозволом на запис і не може ввімкнути APPLY. У потоці
немає install callback, запуску `mkfs`, `mount` або Guix deployment.

## Збережені принципи

- Диск обирає людина; автоматичного вибору немає.
- Enter або неправильна відповідь зупиняє потік.
- Ввід/вивід ін'єктовані для тестування без термінала чи диска.
- Hardware note є посиланням на спостереження, а не вердиктом сумісності.

## Межі

Preview не доводить доступність інструментів у live image, сумісність обладнання,
реальне розбиття чи встановлення. APPLY може повернутися лише після окремого
reviewed design з target-bound typed plan, digest-bound consent, повторною
перевіркою block-device identity, postconditions і destructive QEMU acceptance.
