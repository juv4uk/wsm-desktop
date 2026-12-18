# Середовище розробки

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / LEGACY - стан 2026-12-17.** Цей пос╕бник м╕стить процедури bring-up попередньо╖ Guix System/Linux-libre л╕н╕╖: Guix evaluation/build, канали, live ISO та legacy Python/QEMU helpers. Вони не ╓ поточним середовищем розробки, active build path або required CI; наведен╕ команди не виконувати як ╕нструкц╕╖ для розробки "Вишн╕".
>
> **Активна система:** FPC 3.3.1 + власне UEFI-ядро/UI + Bazar + WASM/WASI. Канон╕чний build entrypoint: [FPC-ONLY-BUILD.md](FPC-ONLY-BUILD.md), `make fpc-system`. Для ╕нсталятора використовуйте [INSTALLER-UI.md](INSTALLER-UI.md); в╕н опису╓ лише preview, не production APPLY.

## Загальн╕ вимоги

У попередн╕й Guix-л╕н╕╖ повн╕ build/boot експерименти потребували Guix, Linux environment та QEMU. Це не ╓ вимогою для активного FPC+Bazar шляху; його зб╕рку описано в `FPC-ONLY-BUILD.md`. Документац╕ю можна перев╕ряти на будь-як╕й систем╕.

Не використовуйте ф╕зичний диск ╕з ц╕нними даними для експеримент╕в з ╕нсталятором.

## Аудити

- [Статичний аудит репозитор╕ю в╕д 2026-12-16](audit/2026-12-16-static-audit.md) - scope, п╕дтверджен╕ ризики та меж╕ перев╕рки.

## Перев╕рка репозитор╕ю

З кореня репозитор╕ю:

    make check

Команда запуска╓ автоматичн╕ Python-перев╕рки, перев╕рку документац╕╖, схем, installer contracts та структурних channel locks. Вона не збира╓ Guix System, ISO й не запуска╓ QEMU guest.

**Потр╕бен `fpc`.** Дв╕ п╕дц╕л╕ - `check-ui-m0` ╕ `check-ui-font` - збирають самотести ядра UI справжн╕м Free Pascal. Без комп╕лятора `make check` пада╓ з `fpc: No such file or directory` (код 127) ще до того, як д╕йде до решти перев╕рок. Це не очевидно з назви ц╕л╕, ╕ саме так рел╕зний прог╕н втрачав час.

## Кирилиця в самотестах: локальний прог╕н може брехати

Якщо в середовищ╕ `DefaultSystemCodePage = 0`, кириличн╕ л╕терали
перетворюються на `?` **при комп╕ляц╕╖**, ще до будь-якого пор╕вняння.
Тест, який пор╕вню╓ рядок ╕з модуля з л╕тералом, тод╕ пада╓ на р╕вних
даних - ╕ вигляда╓ як дефект лог╕ки, хоч його нема╓.

Перев╕рити просто: надрукувати байти.

```pascal
for I := 1 to Length(S) do Write(Ord(S[I]), ' ');
```

Якщо зам╕сть `208 178 209` ви бачите `63` - це `?`, ╕ справа не в код╕.

**`Format` тут н╕ до чого.** Я спершу вир╕шив, що винн╕ `Format` +
кирилиця - перев╕рив: `vy_actions_system_selftest` ма╓ саме такий
`Format('Перев╕рок: %d, провал╕в: %d')` ╕ працю╓. Тож проблема не в
`Format`, а в розб╕жност╕ кодових стор╕нок м╕ж модулем ╕ тестом.

**Висновок:** локальний червоний тест ╕з кирилицею - не доказ дефекту.
Доказ - зелений CI, де кодова стор╕нка виставлена.

## Пов╕льн╕ acceptance - лише вручну

Звичайний `make check` ╕ hosted CI не встановлюють QEMU/Guix та не запускають гостьов╕ системи. Коли потр╕бна runtime-перев╕рка, запускайте ╖╖ явно:

    make qemu-acceptance-manual
    make check-guix-eval

Для перев╕рки конкретного ISO використовуйте `python scripts/qemu_boot_smoke.py --iso /absolute/path/to/image.iso`. Детал╕ й меж╕ доказ╕в - у [ручних QEMU runtime-перев╕рках](testing/QEMU-GUEST-CI.md).

## Арх╕вний Guix bring-up (не використовувати для active build)

Перев╕рте доступн╕сть Guix:

    guix --version
    guix describe

Якщо в PATH одночасно ╓ Nix та системний Guix (WSL з обома менеджерами),
`guix` може вказувати на Nix-проф╕ль. Для перев╕рок WSM завжди
викликайте системний б╕нарник явно:

    /usr/local/bin/guix --version

Це не зм╕ню╓ Nix ╕ не перемика╓ його проф╕л╕.

Поточний м╕н╕мальний приклад можна спробувати побудувати:

    make check-system

Або без Make:

    guix system build systems/minimal.scm

Для побудови VM wrapper:

    make vm-system

Команда guix system vm буду╓ VM-образ/запускний скрипт в╕дпов╕дно до параметр╕в Guix. Вона не встановлю╓ систему на ф╕зичний диск.

## Арх╕в: Guix package manager на наявному GNU/Linux

Коли потр╕бно встановити **лише package manager GNU Guix** на вже наявний
foreign GNU/Linux distribution, використовуйте оф╕ц╕йний upstream
[`guix-install.sh`](https://guix.gnu.org/guix-install.sh), а не окремий
WSM-owned root bootstrap:

```sh
cd /tmp
wget https://guix.gnu.org/guix-install.sh
chmod +x guix-install.sh
less guix-install.sh
sudo ./guix-install.sh
```

Це root-level операц╕я, яка налаштову╓ Guix store та daemon. Застосовуйте ╖╖
лише на систем╕, де Guix ще не встановлено, п╕сля перев╕рки поточного скрипта
та оф╕ц╕йно╖ [Binary Installation документац╕╖](https://guix.gnu.org/manual/en/html_node/Binary-Installation.html).
Не запускайте цей foreign-distro installer поверх наявно╖ Guix installation.

Цей шлях **не встановлю╓ повну Guix System**: для не╖ призначено окремий
[System Installation розд╕л](https://guix.gnu.org/manual/en/html_node/System-Installation.html)
та Guix System installer flow. В╕н також не створю╓ WSM channel
`.guix-authorizations`, introduction commit, keyring чи authenticated consumer.
WSM CI/release workflow налаштову╓ власний одноразовий runner окремо.

## Ф╕ксац╕я канал╕в

Перед в╕дтворюваним експериментом збереж╕ть опис реально використаних канал╕в:

    guix describe -f channels > channels.lock.scm

Перегляньте результат, перев╕рте рев╕з╕╖ та п╕дписи, п╕сля чого додайте snapshot окремим ком╕том. Не вигадуйте commit hashes ╕ не використовуйте рухому г╕лку як рел╕зний lock.

channels/free.scm опису╓ в╕льний наб╕р канал╕в. channels/compatibility.scm дода╓ Nonguix як явну опц╕ю. Сам факт наявност╕ compatibility.scm не означа╓ автоматичного встановлення nonfree kernel чи firmware.

## Безпечн╕ тестов╕ диски

Для ╕нтеграц╕йних тест╕в створюйте окремий одноразовий qcow2 диск у QEMU. Перед запуском перев╕ряйте, що в╕ртуальна машина не ма╓ п╕дключення до реальних диск╕в хоста.

Не виконуйте guix system init з /mnt або ╕ншою ц╕ллю на реальн╕й машин╕, доки не буде завершено code review та ╕нтеграц╕йн╕ тести WSM adapter.


## Hardware report schema tests

Install the pinned development validation dependency and run the full checks:

    python3 -m pip install -r requirements-dev.txt
    make check

The hardware report contract uses JSON Schema Draft 2020-12. The test suite validates the schema, all synthetic fixtures, the local-only privacy invariants, and the rule that unknown observations are not treated as failures.

## Перев╕рка Scheme на раннер╕

╤сторично `systems/*.scm` не виконувались: у середовищ╕ розробки нема╓ Guix. Саме
тому пропущений `(srfi srfi-1)` до╖хав до main - файл чита╓ться очима, а пада╓
на завантаженн╕.

Станом на 2026-12-16 `check-guix-eval` (Makefile:107-113) робить таке:

1. `tests/guix/source-module-evaluation.scm` через `repl` - модул╕ Scheme
   завантажуються;
2. `systems/minimal.scm` - `guix system build --dry-run`;
3. `systems/desktop.scm` - `guix system build --dry-run`;
4. `check-compatibility-eval` - окремий lock ╕ `systems/compatibility.scm`
   через `--dry-run`; це перев╕рка конф╕гурац╕╖, не побудова нового образу;
5. `systems/home.scm` - `guix home build --dry-run`.

**Старий `systems/live-compat.scm` прибрано разом ╕з legacy live-ISO шляхом.**
Новий образ ма╓ власний FPC/UEFI entrypoint у `kernel/`; його зб╕рку
перев╕ряють окрем╕ FPC та kernel workflows.

Файл╕в `systems/live.scm` ╕ `systems/live-minimal.scm` у дерев╕ **нема╓** -
вони згадувалися в давн╕ш╕й верс╕╖ цього документа, ╕ я повторив це без
перев╕рки. Не покладайтеся на ц╕ ╕мена.

``make check-guix-eval` (manual, needs Guix)` закрива╓ це: раннер ставить Guix, авторизу╓
ключ п╕дстановок ╕ викону╓

```sh
guix time-machine -C channels.lock.scm -- system build systems/desktop.scm --dry-run
```

`--dry-run` розв'язу╓ весь граф ╕ **вимага╓ прочитати й обчислити файл**, але не
завантажу╓ жодного пакета. Це ловить в╕дсутн╕ ╕мпорти, нев╕дом╕ поля запис╕в ╕
зламане спадкування за к╕лька хвилин.

`systems/compatibility.scm` навмисно **не** перев╕ря╓ться: в╕н потребу╓ Nonguix,
якого в `channels.lock.scm` нема╓, ╕ додавати нев╕льний канал у CI означало б
зм╕нити пол╕тику про╓кту заради зручност╕ перев╕рки.
