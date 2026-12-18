# Канали WSM

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

## Free

`../channels.lock.scm` - окремий release lock т╕льки з оф╕ц╕йним каналом GNU
Guix. В╕н ф╕ксу╓ точний commit та introduction. Структурна перев╕рка викону╓ться
так:

```sh
python3 scripts/check_channels.py --policy free --lock channels.lock.scm
guix time-machine -C channels.lock.scm -- describe -f channels
```

Перша команда перев╕ря╓ Scheme-структуру й allowlist. Друга - незалежно
викону╓ channel authentication у Guix. PASS лише структурно╖ перев╕рки не
доводить криптограф╕чну автентиф╕кац╕ю.

## Наб╕р канал╕в WSM (не lock)

[`wsm.scm`](wsm.scm) - наб╕р, який робить `(wsm packages wsm)` доступним **як
канал**, а не через `-L "$PWD"`:

```sh
guix time-machine -C channels/wsm.scm -- describe      # в╕дмова: не автентиф╕ковано
guix time-machine -C channels/wsm.scm --disable-authentication -- describe
```

Друга команда працю╓ вже сьогодн╕. Саме тому нею не користуються для рел╕зних
зб╕рок: вона вимика╓ ту саму перев╕рку, яку про╓кт об╕ця╓.

Це **не** lock: `wsm` тут ╕де за г╕лкою `main`, бо канал ще не ма╓
introduction. Рел╕зн╕ зб╕рки й дал╕ використовують `channels.lock.scm` ╕з
точними commit-ами.

## Compatibility

`compatibility.lock.scm` - окремий pin Guix + Nonguix для opt-in системно╖
конф╕гурац╕╖ `systems/compatibility.scm`. Це не live ISO ╕ не частина нового
FPC kernel image з `kernel/`:

```sh
python3 scripts/check_channels.py --policy compatibility --lock channels/compatibility.lock.scm
guix time-machine -C channels/compatibility.lock.scm -- describe -f channels
guix time-machine -C channels/compatibility.lock.scm -- system build systems/compatibility.scm --dry-run
```

Структурний checker п╕дтверджу╓ лише точн╕ назви канал╕в, repository URLs,
commit pins та canonical introduction metadata. В╕н не перев╕ря╓ п╕дпис
конкретного commit. Це робить Guix channel authentication; evaluation
`systems/compatibility.scm` п╕дтверджу╓ лише обчислюван╕сть ц╕╓╖ конф╕гурац╕╖,
не побудову нового FPC-образу й не роботу драйвера на ф╕зичному обладнанн╕.

## Рухом╕ визначення

- `free.scm` - рухома база Free для розробки, не release lock.
- `compatibility.scm` - явне додавання Nonguix, не release lock.
- `../channels.lock.scm` ╕ `compatibility.lock.scm` - окрем╕ pinned inputs
  для двох системних конф╕гурац╕й. Жоден ╕з них не зм╕ню╓ глобальну конф╕гурац╕ю Guix хоста.

