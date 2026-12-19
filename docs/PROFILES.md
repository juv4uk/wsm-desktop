# Профілі WSM: матриця й власність

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> **АРХІВ / LEGACY - стан 2026-12-17.** Цей документ описує попередню Guix System/Linux-libre, KDE та профільну/релізну модель. Вона не є активним backend, package manager, runtime або required CI. Команди, профілі, lock-файли й acceptance-критерії нижче збережені як історія та provenance; не використовувати їх як чинні інструкції й не відновлювати старий шлях.
>
> Активна архітектура: FPC UEFI kernel + UI "Вишня" + Bazar + WASM/WASI. Чинний installer UI наразі дає лише read-only preview; production install lifecycle та physical APPLY не підтверджені. Див. [ARCHITECTURE.md](ARCHITECTURE.md), [FPC-ONLY-BUILD.md](FPC-ONLY-BUILD.md), [INSTALLER-UI.md](INSTALLER-UI.md) і [ROADMAP.md](ROADMAP.md).

- Архівний статус: **Guix-oriented profile proposal - не є активною FPC/Bazar матрицею**
- Задача: [#149](https://github.com/juv4uk/wsm-desktop/issues/149), батьківська [#147](https://github.com/juv4uk/wsm-desktop/issues/147)
- Машиночитна матриця: [`systems/profiles.json`](../systems/profiles.json)
- Перевірка: `tests/test_profiles.py`

## Навіщо матриця, а не чотири `.scm`

Clear Linux продавав bundles як спосіб зібрати систему під сценарій. WSM не має
другого пакетного менеджера (ADR 0004), тому bundles стають **профілями
конфігурації**: списком компонентів плюс правилами, що з чим можна поєднувати.

Спочатку - контракт, потім Scheme. Інакше чотири файли розповзуться, і ніхто не
зможе відповісти, чи `desktop` тягне за собою `developer`.

## Матриця

| Профіль | Ліцензія | Що додає | Власник |
| --- | --- | --- | --- |
| `desktop` | free | KDE Plasma, SDDM, NetworkManager, звук, шрифти з кирилицею | система |
| `developer` | free | компілятори, gdb, strace, git, python, guix | користувач (manifest) |
| `creator` | free | GIMP, Inkscape, Blender, ffmpeg, OBS | користувач (manifest) |
| `compatibility` | **nonfree** | NVIDIA driver, linux-firmware - кожен компонент окремо | явна опція |

Повні списки - у `systems/profiles.json`. Там же `hardware` для кожного профілю:
`creator` без перевіреного GPU-прискорення лишається на software rendering, і це
має бути сказано, а не виявлено після встановлення.

## Власність: система проти користувача

Це головне рішення, а не деталь.

- **Системні пакети** ставить `operating-system`. Вони в базовому образі, вони
  збільшують його closure, і користувач не може прибрати їх без нової декларації.
- **Користувацькі** живуть у manifest-і користувача. Вони не входять в образ і не
  збільшують його.

Тому `developer` і `creator` - це **не** системні пакети. Інакше будь-який образ
із ними тягнув би компілятори й Blender для всіх. `desktop` - навпаки, системний:
без KDE немає що завантажувати.

## Що перевіряється автоматично

`tests/test_profiles.py` тримає чотири інваріанти:

1. кожен профіль має `summary`, `extends`, `license`, `hardware`;
2. `extends` вказує на існуючий профіль;
3. жоден компонент не оголошено у двох профілях - інакше "Desktop не тягне
   Developer" стає неперевірним;
4. **`desktop` не перетинається з `developer` і `creator`**, а `compatibility` не
   перетинається з жодним вільним профілем.

Плюс перевірка, що шрифти з матриці справді є в `systems/desktop.scm` - щоб
документ і конфігурація не розійшлися.

## Compatibility: як саме підключається NVIDIA

Профіль реалізовано окремим файлом `systems/compatibility.scm`, а не прапорцем у
`desktop.scm`: у Free-профілю не має бути жодного шляху, який тягне Nonguix.

Механіка (Nonguix, `nonguix-transformation-nvidia`):

```scheme
(nonguix-transformation-nvidia
 #:driver nvda-580
 #:configure-xorg? sddm-service-type)
```

Три речі, які тут важливі й не є очевидними:

1. **`#:configure-xorg?` приймає тип служби дисплейного менеджера.** Без цього
   Xorg не дізнається про модуль `nvidia`, і графічна сесія не стартує.
2. **SDDM, а не GDM.** У Nonguix прямо сказано: GDM із пропрієтарним драйвером
   має відомі проблеми - не запускаються Wayland-сесії, буває чорний екран на
   switchable graphics. `desktop.scm` уже прибирає GDM, тож конфлікту немає.
3. **`modprobe.blacklist=nouveau`.** Інакше вільний драйвер і пропрієтарний
   борються за ту саму карту.

### Які карти покриває `nvda-580`

За таблицею підтримки Nonguix гілка `nvda-580` покриває від Pascal (GeForce 10)
до Blackwell. Для Pascal це **остання** гілка, яка взагалі підтримує ці карти
пропрієтарним шляхом; `nvda-620` і новіші їх уже не підтримують.

Open-source kernel module від NVIDIA підтримується лише з Turing і є
обов'язковим для Blackwell - тобто для Pascal він не варіант.

### Чого цей профіль не обіцяє

- **Не обіцяє "як Clear Linux".** Той вигравав бенчмарки власним конвеєром
  компіляторів; WSM не має ні build farm, ні команди компіляторів, і не робитиме
  таких заяв.
- **Не вирішує право на розповсюдження.** Nonguix завантажує бінарники з NVIDIA -
  це не те саме, що право покласти їх в ISO. Перед публікацією образу кожен
  nonfree компонент перевіряється окремо ([ETHICS.md](ETHICS.md)).
- **Не входить у live-образ.** Live лишається вільним; Compatibility - свідомо
  окрема збірка.

## Що робить систему придатною для роботи

Різниця між "завантажилось" і "нею можна користуватись" - це кілька служб, яких
у профілі не було.

| Що | Як | Чому саме так |
| --- | --- | --- |
| Звук | PipeWire у home-конфігу | запис екрана й Bluetooth у Plasma 6 живуть у PipeWire |
| Друк | `cups-service-type`, веб-інтерфейс увімкнений | конфіги Guix read-only: `cupsctl WebInterface=yes` нічого не змінить, тож без веб-інтерфейсу мережевий принтер не додати |
| Папір | A4 типово | регіон проєкту |
| Група `lp` | у `supplementary-groups` користувача | без неї CUPS не друкує, і причина неочевидна |
| Bluetooth | `auto-enable? #t` | людину з бездротовою мишею не врятує "безпечніше" вимкнене радіо |

### Про Bluetooth: рішення змінено

Раніше стояло `auto-enable? #f` з аргументом "радіо, якого ніхто не просив".
Аргумент не витримав зустрічі з реальністю: якщо контролер вимкнений,
Bluetooth-мишу чи клавіатуру **нема як підключити** - а підключити мишу без
миші окрема задача. Це рівно той випадок, коли "безпечніше" означає
"непрацездатне".

## Звук: PipeWire, і чому не інакше

`systems/home.scm` - користувацьке середовище. Звук у Guix - це **per-user**
служба: PipeWire стартує в сеансі, там же живе WirePlumber. Системна служба тут
дала б два стеки, які борються за один пристрій.

Чому PipeWire, а не PulseAudio:

- аплет гучності й розділ "Звук" у Plasma 6 розмовляють PulseAudio-протоколом -
  їм байдуже, хто його обслуговує, і `pipewire-pulse` обслуговує;
- **запис екрана** в KWin бере звук із PipeWire-джерел, яких у старого демона
  немає;
- Bluetooth-аудіо живе в WirePlumber, і два стеки починають битися за пристрій.

`enable-pulseaudio?` лишається `#t`: без емуляції половина програм не побачить
сервера взагалі.

### Ризик, який треба перевірити збіркою

Якщо `%desktop-services` у зафіксованій ревізії Guix усе ще тягне системний
`pulseaudio-service-type`, його треба прибрати - інакше два демони ділять один
пристрій. Я **не** додав `(delete pulseaudio-service-type)` навмання: якщо такої
служби в наборі немає, `modify-services` падає на етапі обчислення. Це виявить
перша збірка, і тоді правка буде точною.

## Два образи, не один з опціями

Compatibility - окрема opt-in **системна конфігурація** для оцінювання
Nonguix/NVIDIA. Вона не є live ISO і не входить до нового FPC kernel image:
новий шлях завантаження описано в ADR 0032 та реалізовано в `kernel/`.

| Конфігурація | Канали | Що описує |
| --- | --- | --- |
| Free | лише офіційний Guix | вільний системний профіль |
| Compatibility | Guix + явно названий Nonguix | окремий кандидат NVIDIA, який ще потребує перевірок |

Кожна системна конфігурація має **свій** lock-файл і перевіряється за своєю політикою:

```sh
python3 scripts/check_channels.py --policy free --lock channels.lock.scm
python3 scripts/check_channels.py --policy compatibility --lock channels/compatibility.lock.scm
```

Політика `free` дозволяє лише офіційний Guix. Політика `compatibility`
дозволяє Nonguix - але **не** дозволяє безіменний канал, гілку замість коміта,
`http://`, невідомий хост або канал без introduction.

Різниця принципова: продукт може містити пропрієтарний драйвер, але не може
містити **невідомо що**. Структурний checker доводить лише, що lock має точну
назву каналу, allow-listed repository URL, pinned commit та canonical
introduction. Він **не перевіряє криптографічний підпис конкретного commit**.
Це окремо робить GNU Guix channel authentication із увімкненою автентифікацією.
Lock уже присутній у `channels/compatibility.lock.scm`, але сам факт його
наявності або structural PASS не доводить GPG/channel authentication. Для
окремої Guix-конфігурації оцінюється `systems/compatibility.scm`; це не є
доказом побудови нового FPC kernel image.

### Що це означає для lock-файлів

- `channels.lock.scm` - вільний образ, уже є.
- `channels/compatibility.lock.scm` - окремий pin Guix + Nonguix для
  Compatibility. Структурний checker звіряє URL, commit та introduction, але
  не виконує GPG/channel authentication. До release PASS потрібна окрема
  перевірка через `guix time-machine -C channels/compatibility.lock.scm -- describe -f channels`
  та evaluation `systems/compatibility.scm` у Guix gate.

## Що лишається невідомим

- **Наявність пакетів у зафіксованій ревізії каналу не перевірена.** Це вимагає
  authenticated `channels.lock.scm` ([#39](https://github.com/juv4uk/wsm-desktop/issues/39)) і робочого Guix. Матриця описує намір, не факт.
- **Footprint не виміряний.** Closure `desktop` невідомий, бо не було збірки.
  Числа з'являться після першого `guix system build`.
- **`compatibility` не має жодного перевіреного компонента.** Ліцензії названі
  загально; для кожного файлу firmware право на розповсюдження перевіряється
  окремо ([ETHICS.md](ETHICS.md)).

Тому статус - `proposal`. Профіль, який неможливо зібрати на зафіксованій ревізії,
не вважається існуючим.

Склад і призначення desktop-профілю детальніше описано в [DESKTOP-PROFILE.md](DESKTOP-PROFILE.md).
