# Проф╕л╕ WSM: матриця й власн╕сть

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХ╤В / LEGACY - стан 2026-12-17.** Цей документ опису╓ попередню Guix System/Linux-libre, KDE та проф╕льну/рел╕зну модель. Вона не ╓ активним backend, package manager, runtime або required CI. Команди, проф╕л╕, lock-файли й acceptance-критер╕╖ нижче збережен╕ як ╕стор╕я та provenance; не використовувати ╖х як чинн╕ ╕нструкц╕╖ й не в╕дновлювати старий шлях.
>
> Активна арх╕тектура: FPC UEFI kernel + UI "Вишня" + Bazar + WASM/WASI. Чинний installer UI нараз╕ да╓ лише read-only preview; production install lifecycle та physical APPLY не п╕дтверджен╕. Див. [ARCHITECTURE.md](ARCHITECTURE.md), [FPC-ONLY-BUILD.md](FPC-ONLY-BUILD.md), [INSTALLER-UI.md](INSTALLER-UI.md) ╕ [ROADMAP.md](ROADMAP.md).

- Арх╕вний статус: **Guix-oriented profile proposal - не ╓ активною FPC/Bazar матрицею**
- Задача: [#149](https://github.com/juv4uk/wsm-desktop/issues/149), батьк╕вська [#147](https://github.com/juv4uk/wsm-desktop/issues/147)
- Машиночитна матриця: [`systems/profiles.json`](../systems/profiles.json)
- Перев╕рка: `tests/test_profiles.py`

## Нав╕що матриця, а не чотири `.scm`

Clear Linux продавав bundles як спос╕б з╕брати систему п╕д сценар╕й. WSM не ма╓
другого пакетного менеджера (ADR 0004), тому bundles стають **проф╕лями
конф╕гурац╕╖**: списком компонент╕в плюс правилами, що з чим можна по╓днувати.

Спочатку - контракт, пот╕м Scheme. ╤накше чотири файли розповзуться, ╕ н╕хто не
зможе в╕дпов╕сти, чи `desktop` тягне за собою `developer`.

## Матриця

| Проф╕ль | Л╕ценз╕я | Що дода╓ | Власник |
| --- | --- | --- | --- |
| `desktop` | free | KDE Plasma, SDDM, NetworkManager, звук, шрифти з кирилицею | система |
| `developer` | free | комп╕лятори, gdb, strace, git, python, guix | користувач (manifest) |
| `creator` | free | GIMP, Inkscape, Blender, ffmpeg, OBS | користувач (manifest) |
| `compatibility` | **nonfree** | NVIDIA driver, linux-firmware - кожен компонент окремо | явна опц╕я |

Повн╕ списки - у `systems/profiles.json`. Там же `hardware` для кожного проф╕лю:
`creator` без перев╕реного GPU-прискорення лиша╓ться на software rendering, ╕ це
ма╓ бути сказано, а не виявлено п╕сля встановлення.

## Власн╕сть: система проти користувача

Це головне р╕шення, а не деталь.

- **Системн╕ пакети** ставить `operating-system`. Вони в базовому образ╕, вони
  зб╕льшують його closure, ╕ користувач не може прибрати ╖х без ново╖ декларац╕╖.
- **Користувацьк╕** живуть у manifest-╕ користувача. Вони не входять в образ ╕ не
  зб╕льшують його.

Тому `developer` ╕ `creator` - це **не** системн╕ пакети. ╤накше будь-який образ
╕з ними тягнув би комп╕лятори й Blender для вс╕х. `desktop` - навпаки, системний:
без KDE нема╓ що завантажувати.

## Що перев╕ря╓ться автоматично

`tests/test_profiles.py` трима╓ чотири ╕нвар╕анти:

1. кожен проф╕ль ма╓ `summary`, `extends`, `license`, `hardware`;
2. `extends` вказу╓ на ╕снуючий проф╕ль;
3. жоден компонент не оголошено у двох проф╕лях - ╕накше "Desktop не тягне
   Developer" ста╓ неперев╕рним;
4. **`desktop` не перетина╓ться з `developer` ╕ `creator`**, а `compatibility` не
   перетина╓ться з жодним в╕льним проф╕лем.

Плюс перев╕рка, що шрифти з матриц╕ справд╕ ╓ в `systems/desktop.scm` - щоб
документ ╕ конф╕гурац╕я не роз╕йшлися.

## Compatibility: як саме п╕дключа╓ться NVIDIA

Проф╕ль реал╕зовано окремим файлом `systems/compatibility.scm`, а не прапорцем у
`desktop.scm`: у Free-проф╕лю не ма╓ бути жодного шляху, який тягне Nonguix.

Механ╕ка (Nonguix, `nonguix-transformation-nvidia`):

```scheme
(nonguix-transformation-nvidia
 #:driver nvda-580
 #:configure-xorg? sddm-service-type)
```

Три реч╕, як╕ тут важлив╕ й не ╓ очевидними:

1. **`#:configure-xorg?` прийма╓ тип служби дисплейного менеджера.** Без цього
   Xorg не д╕зна╓ться про модуль `nvidia`, ╕ граф╕чна сес╕я не старту╓.
2. **SDDM, а не GDM.** У Nonguix прямо сказано: GDM ╕з пропр╕╓тарним драйвером
   ма╓ в╕дом╕ проблеми - не запускаються Wayland-сес╕╖, бува╓ чорний екран на
   switchable graphics. `desktop.scm` уже прибира╓ GDM, тож конфл╕кту нема╓.
3. **`modprobe.blacklist=nouveau`.** ╤накше в╕льний драйвер ╕ пропр╕╓тарний
   борються за ту саму карту.

### Як╕ карти покрива╓ `nvda-580`

За таблицею п╕дтримки Nonguix г╕лка `nvda-580` покрива╓ в╕д Pascal (GeForce 10)
до Blackwell. Для Pascal це **остання** г╕лка, яка взагал╕ п╕дтриму╓ ц╕ карти
пропр╕╓тарним шляхом; `nvda-620` ╕ нов╕ш╕ ╖х уже не п╕дтримують.

Open-source kernel module в╕д NVIDIA п╕дтриму╓ться лише з Turing ╕ ╓
обов'язковим для Blackwell - тобто для Pascal в╕н не вар╕ант.

### Чого цей проф╕ль не об╕ця╓

- **Не об╕ця╓ "як Clear Linux".** Той вигравав бенчмарки власним конве╓ром
  комп╕лятор╕в; WSM не ма╓ н╕ build farm, н╕ команди комп╕лятор╕в, ╕ не робитиме
  таких заяв.
- **Не вир╕шу╓ право на розповсюдження.** Nonguix завантажу╓ б╕нарники з NVIDIA -
  це не те саме, що право покласти ╖х в ISO. Перед публ╕кац╕╓ю образу кожен
  nonfree компонент перев╕ря╓ться окремо ([ETHICS.md](ETHICS.md)).
- **Не входить у live-образ.** Live лиша╓ться в╕льним; Compatibility - св╕домо
  окрема зб╕рка.

## Що робить систему придатною для роботи

Р╕зниця м╕ж "завантажилось" ╕ "нею можна користуватись" - це к╕лька служб, яких
у проф╕л╕ не було.

| Що | Як | Чому саме так |
| --- | --- | --- |
| Звук | PipeWire у home-конф╕гу | запис екрана й Bluetooth у Plasma 6 живуть у PipeWire |
| Друк | `cups-service-type`, веб-╕нтерфейс ув╕мкнений | конф╕ги Guix read-only: `cupsctl WebInterface=yes` н╕чого не зм╕нить, тож без веб-╕нтерфейсу мережевий принтер не додати |
| Пап╕р | A4 типово | рег╕он про╓кту |
| Група `lp` | у `supplementary-groups` користувача | без не╖ CUPS не друку╓, ╕ причина неочевидна |
| Bluetooth | `auto-enable? #t` | людину з бездротовою мишею не вряту╓ "безпечн╕ше" вимкнене рад╕о |

### Про Bluetooth: р╕шення зм╕нено

Ран╕ше стояло `auto-enable? #f` з аргументом "рад╕о, якого н╕хто не просив".
Аргумент не витримав зустр╕ч╕ з реальн╕стю: якщо контролер вимкнений,
Bluetooth-мишу чи клав╕атуру **нема як п╕дключити** - а п╕дключити мишу без
миш╕ окрема задача. Це р╕вно той випадок, коли "безпечн╕ше" означа╓
"непрацездатне".

## Звук: PipeWire, ╕ чому не ╕накше

`systems/home.scm` - користувацьке середовище. Звук у Guix - це **per-user**
служба: PipeWire старту╓ в сеанс╕, там же живе WirePlumber. Системна служба тут
дала б два стеки, як╕ борються за один пристр╕й.

Чому PipeWire, а не PulseAudio:

- аплет гучност╕ й розд╕л "Звук" у Plasma 6 розмовляють PulseAudio-протоколом -
  ╖м байдуже, хто його обслугову╓, ╕ `pipewire-pulse` обслугову╓;
- **запис екрана** в KWin бере звук ╕з PipeWire-джерел, яких у старого демона
  нема╓;
- Bluetooth-ауд╕о живе в WirePlumber, ╕ два стеки починають битися за пристр╕й.

`enable-pulseaudio?` лиша╓ться `#t`: без емуляц╕╖ половина програм не побачить
сервера взагал╕.

### Ризик, який треба перев╕рити зб╕ркою

Якщо `%desktop-services` у заф╕ксован╕й рев╕з╕╖ Guix усе ще тягне системний
`pulseaudio-service-type`, його треба прибрати - ╕накше два демони д╕лять один
пристр╕й. Я **не** додав `(delete pulseaudio-service-type)` навмання: якщо тако╖
служби в набор╕ нема╓, `modify-services` пада╓ на етап╕ обчислення. Це виявить
перша зб╕рка, ╕ тод╕ правка буде точною.

## Два образи, не один з опц╕ями

Compatibility - окрема opt-in **системна конф╕гурац╕я** для оц╕нювання
Nonguix/NVIDIA. Вона не ╓ live ISO ╕ не входить до нового FPC kernel image:
новий шлях завантаження описано в ADR 0032 та реал╕зовано в `kernel/`.

| Конф╕гурац╕я | Канали | Що опису╓ |
| --- | --- | --- |
| Free | лише оф╕ц╕йний Guix | в╕льний системний проф╕ль |
| Compatibility | Guix + явно названий Nonguix | окремий кандидат NVIDIA, який ще потребу╓ перев╕рок |

Кожна системна конф╕гурац╕я ма╓ **св╕й** lock-файл ╕ перев╕ря╓ться за сво╓ю пол╕тикою:

```sh
python3 scripts/check_channels.py --policy free --lock channels.lock.scm
python3 scripts/check_channels.py --policy compatibility --lock channels/compatibility.lock.scm
```

Пол╕тика `free` дозволя╓ лише оф╕ц╕йний Guix. Пол╕тика `compatibility`
дозволя╓ Nonguix - але **не** дозволя╓ без╕менний канал, г╕лку зам╕сть ком╕та,
`http://`, нев╕домий хост або канал без introduction.

Р╕зниця принципова: продукт може м╕стити пропр╕╓тарний драйвер, але не може
м╕стити **нев╕домо що**. Структурний checker доводить лише, що lock ма╓ точну
назву каналу, allow-listed repository URL, pinned commit та canonical
introduction. В╕н **не перев╕ря╓ криптограф╕чний п╕дпис конкретного commit**.
Це окремо робить GNU Guix channel authentication ╕з ув╕мкненою автентиф╕кац╕╓ю.
Lock уже присутн╕й у `channels/compatibility.lock.scm`, але сам факт його
наявност╕ або structural PASS не доводить GPG/channel authentication. Для
окремо╖ Guix-конф╕гурац╕╖ оц╕ню╓ться `systems/compatibility.scm`; це не ╓
доказом побудови нового FPC kernel image.

### Що це означа╓ для lock-файл╕в

- `channels.lock.scm` - в╕льний образ, уже ╓.
- `channels/compatibility.lock.scm` - окремий pin Guix + Nonguix для
  Compatibility. Структурний checker зв╕ря╓ URL, commit та introduction, але
  не викону╓ GPG/channel authentication. До release PASS потр╕бна окрема
  перев╕рка через `guix time-machine -C channels/compatibility.lock.scm -- describe -f channels`
  та evaluation `systems/compatibility.scm` у Guix gate.

## Що лиша╓ться нев╕домим

- **Наявн╕сть пакет╕в у заф╕ксован╕й рев╕з╕╖ каналу не перев╕рена.** Це вимага╓
  authenticated `channels.lock.scm` ([#39](https://github.com/juv4uk/wsm-desktop/issues/39)) ╕ робочого Guix. Матриця опису╓ нам╕р, не факт.
- **Footprint не вим╕ряний.** Closure `desktop` нев╕домий, бо не було зб╕рки.
  Числа з'являться п╕сля першого `guix system build`.
- **`compatibility` не ма╓ жодного перев╕реного компонента.** Л╕ценз╕╖ назван╕
  загально; для кожного файлу firmware право на розповсюдження перев╕ря╓ться
  окремо ([ETHICS.md](ETHICS.md)).

Тому статус - `proposal`. Проф╕ль, який неможливо з╕брати на заф╕ксован╕й рев╕з╕╖,
не вважа╓ться ╕снуючим.

Склад ╕ призначення desktop-проф╕лю детальн╕ше описано в [DESKTOP-PROFILE.md](DESKTOP-PROFILE.md).
