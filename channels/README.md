# Канали WSM

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

## Free

../channels.lock.scm — окремий release lock тільки з офіційним GNU Guix.
Він фіксує точний commit та introduction. Структурна перевірка:

```sh
python3 scripts/check_channels.py --policy free --lock channels.lock.scm
guix time-machine -C channels.lock.scm -- describe -f channels
```

Перша команда перевіряє Scheme-структуру й allowlist. Друга виконує
channel authentication у Guix. PASS лише структурної перевірки не доводить
криптографічну автентифікацію.

## Власні FPC-пакети каналу

channels/wsm.scm додає цей репозиторій як Guix channel. Серед його модулів є
wsm/packages/fpc-tools.scm з рецептами нативних Pascal-інструментів. Це не
Python installer runtime; основний шлях інсталятора — FPC/Вишня.

Канал WSM ще не автентифікований: у .guix-channel немає introduction.
Команда з --disable-authentication може бути корисна лише для локального
дослідження і не використовується у release workflow:

```sh
guix time-machine -C channels/wsm.scm -- describe
guix time-machine -C channels/wsm.scm --disable-authentication -- describe
```

## Compatibility

compatibility.lock.scm — окремий pin Guix + Nonguix для system-level recipe
systems/compatibility.scm. Це не live ISO, не інсталятор і не частина Free.

```sh
python3 scripts/check_channels.py --policy compatibility --lock channels/compatibility.lock.scm
guix time-machine -C channels/compatibility.lock.scm -- describe -f channels
guix time-machine -C channels/compatibility.lock.scm -- system build systems/compatibility.scm --dry-run
```

Структурна перевірка підтверджує лише точні назви каналів, repository URLs,
commit pins та canonical introduction metadata. Підпис commit перевіряє
Guix channel authentication. Evaluation доводить лише обчислюваність recipe;
вона не доводить побудову ISO або функціональність NVIDIA на фізичному GPU.

## Рухомі визначення

- free.scm — рухома база Free для розробки, не release lock.
- compatibility.scm — явне додавання Nonguix, не release lock.
- channels.lock.scm і compatibility.lock.scm — окремі pinned inputs.
- Жоден файл не змінює глобальну конфігурацію Guix хоста.
