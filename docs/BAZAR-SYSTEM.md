# Bazar як пакетний менеджер системи (модель Guix)

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

> Стан 2026-12-27. Це опис напряму й чесний зліпок того, що вже працює, а
> що ще ні. Старий Guix-канал (`docs/GUIX-CHANNEL.md`) - архів, не інструкція.
> Декларативна модель (залізо, пакети, інтерфейс) - у
> [BAZAR-DECLARATIVE.md](BAZAR-DECLARATIVE.md).

## Мета

Bazar стає менеджером системи за моделлю Guix: система описана декларативно
(перелік пакетів і налаштувань), Bazar сам збирає її з джерел, кладе в
сховище, перемикає покоління й уміє відкотитись. Один бекенд збірки -
Кісточка (власний компілятор FPC-підмножини), запасний - FPC.

## Що вже працює

| Шар | Де | Стан |
|---|---|---|
| Сховище пакетів `ім'я-версія-хеш` | `tools/pascal/bazar_manager.pas` | install/remove/list/check/gc --dry-run |
| NAR, narinfo, підписи й довіра | `bazar_nar.pas`, `bazar_narinfo*.pas`, `bazar_trust*.pas` | працює, звіряється з guix |
| Збірка пакета з джерел | `bazar_build.pas`, `bazar_cpu_build.pas` | `bazar build ДЖЕРЕЛА ПРОЄКТ.pas` (FPC, кеш за вмістом) |
| Кісточка як бекенд збірки | `bazar_kistochka_build.pas` | `compiler.N=kistochka`; `target.N=linux|uefi` (для UEFI лише Кісточка; базова x86-64, v1) |
| Індекс bazar-cache | `bazar/index.txt` у гілці `bazar-cache` | `bazar install`, `bazar system manifest` |
| Маніфест покоління | `bazar_system_manifest.pas` | `bazar system manifest ІНДЕКС --generation N [--previous M]` |
| Покоління на диску | `bazar_system_generation.pas` | `bazar system switch/rollback/current КАТАЛОГ` |
| Активація покоління | `bazar_system_profile.pas` | `bazar system profile КАТАЛОГ СХОВИЩЕ ПРОФІЛЬ` — ПРОФІЛЬ → ПРОФІЛЬ-<N> із симлінками на пакети |
| Збірка системи з декларації | `bazar_system_decl.pas`, `bazar_system_build.pas` | `bazar system build ДЕКЛАРАЦІЯ --root СХОВИЩЕ --out КЕШ` збирає пакети, для яких задано повні рецепти `source.N/project.N`; `target.N` і `define.N` налаштовують ціль та варіант конкретного пакета. Поточний `bazar/system.wsm` поки описує склад покоління, а не повну самозбірку. |
| Образ із покоління | `bazar_system_image.pas` | `bazar system image КЕШ ОБРАЗ ...` (план, згода, запис) |
| Типові налаштування покоління | `bazar_system_config.pas` | `bazar system manifest ІНДЕКС --config ФАЙЛ`, `bazar system config КАТАЛОГ` (лише маніфест, `settings.conf` не чіпається) |
| Звірка маніфеста з індексом | `bazar_system_manifest.pas` | `bazar system verify МАНІФЕСТ ІНДЕКС` — друкує покоління й кількість пакетів, відмова на розбіжності |
| Звірка декларації із залізом (ADR 0050) | `bazar_system_hw.pas` | `bazar system verify-hw ДЕКЛАРАЦІЯ [--cpuinfo ФАЙЛ]` — ціль збірки не вища за підтверджений клас машини |
| Дії поколінь у Кроні (ADR 0050, п.7) | `ui/src/vy_actions_generation.pas` | `system.generation.switch` і `system.generation.rollback` від джерела `bazar`; коли поколінь немає або активне перше — дії сірі з причиною |
| Інтерфейс у декларації (ADR 0050, п.4) | `bazar_system_decl.pas` | `interface.desktop`, `interface.app.N`, `interface.action.N`, `interface.theme`, `interface.language`; `bazar system interface ДЕКЛАРАЦІЯ` друкує оголошений набір для Крони |

### Покоління

```
КАТАЛОГ/generations/<N>   незмінний маніфест покоління N
КАТАЛОГ/current           номер активного покоління
```

```sh
bazar system manifest ../../bazar/index.txt --generation 1 --system-dir /var/lib/bazar/system
bazar system switch  /var/lib/bazar/system --generation 1
bazar system current /var/lib/bazar/system
bazar system manifest ../../bazar/index.txt --generation 2 --previous 1 --system-dir /var/lib/bazar/system
bazar system switch  /var/lib/bazar/system --generation 2
bazar system rollback /var/lib/bazar/system      # назад на previous= з маніфеста
```

Покоління незмінне: повторний запис номера - відмова. `current` пишеться
через тимчасовий файл і перейменування. Відкат веде на `previous=` з
маніфеста активного покоління; з першого покоління відкотитись нема куди -
відмова.

## Компілятор пакета з декларації

`compiler.N=kistochka` збирає пакет N Кісточкою, решта - FPC (усталено).
Шлях до Кісточки дає `--kistochka ПУТЬ/КОМПІЛЯТОР` (або `--fpc`, якщо він указує
на файл із ім'ям `kistochka*`). Без шляху - відмова до першої збірки, а не тиха
підміна FPC. `target.N` за замовчуванням дорівнює `linux`; `target.N=uefi`
підтримується лише для `compiler.N=kistochka`, передається як `-Tuefi` і
розділяє cache key та NAR metadata через `target-os=uefi`. FPC поки підтримує
лише Linux. Кісточка вміє лише базову x86-64 (v1): пакет із нею при вищому
рівні відмовляє з причиною.

## Повнота рецептів поточної системи

Поточний `bazar/system.wsm` задає шість ID пакетів і налаштування покоління,
але ще не задає для них повний набір `source.N/project.N/compiler.N/target.N`.
Тому цей файл зараз є декларацією бажаного складу покоління, а не
clean-room рецептом, з якого Базар сам відтворює всю Вишню.

Шість пакетів мають різні реальні входи; їх не можна чесно звести до
однакового `source.N + project.N` без розширення опису рецептів:

| Пакет | Підтверджені входи в репозиторії | Що ще потрібно для рецепта Базара |
|---|---|---|
| `bazar` | `tools/pascal/bazar.pas` та модулі з `tools/pascal` | Повний список unit roots і склад пакета зібрати декларативно; окремої package card у корені цього source tree немає. |
| `fpc` | `tools/pascal/fpc-trunk.lock`, pinned source commit, `scripts/build-fpc-package.sh` | Описати відтворюване bootstrap-збирання, встановлення дерева compiler/RTL та пакування; це не один Pascal project. |
| `hodynnyk` | `ui/packages/hodynnyk/package.card`, `icon.txt` | Це data-only пакет; сама картка прямо не оголошує `run`, бо `clock.wasm` ще відсутній. Не вигадувати executable recipe. |
| `kernel` | `kernel/package/package.card`, `kernel/build-uefi-image.sh`, `kernel/package-bazar.sh` | Спершу формується UEFI image і state disk; потім обидва артефакти кладуться у NAR. Потрібен задекларований image-build крок і його повний input closure. |
| `vyshneva-theme` | `ui/packages/vyshneva-theme/{font.txt,theme.conf,icons/}`, `package.card.in` | Data-only дерево; остаточна картка генерується з точним ID залежності від пакета Вишні. |
| `vyshnia` | `ui/src/vyshnia_m0.lpr` і модулі з `ui/src`, `ui/tools`, `tools/pascal`, `tools/pascal/kistochka` | Потрібен повний список unit roots, compiler identity та selftest як частина одного відтворюваного рецепта. |

Поточний `scripts/build-bazar-cache.sh` підтверджує ці окремі кроки, але сам
ще виконує складання дерева пакетів поза `bazar system build`. Переносити
його поведінку до декларативного Базара треба як типізовані, хешовані входи
та кроки побудови — не як довільні shell-рядки в декларації.

Приймальний критерій повної самозбірки: чистий запуск із зафіксованих
джерел/інструментів будує кожен пакет покоління, а кожен вхід, builder,
compiler/backend, target, define і dependency бере участь у cache identity.
Поки це не виконано, наявність шести `package.N` у `system.wsm` не означає,
що система самовідтворюється.

### Compile defines пакета

Необов'язковий `define.N=WSM_SYMBOL[,WSM_OTHER_SYMBOL...]` задає conditional symbols тільки
для пакета N. Він має посилатися на існуючий пакет із `source.N` та `project.N`;
порожній чи неіснуючий recipe не може прийняти define. Допускається до 16
унікальних Pascal-ідентифікаторів із префіксом `WSM_`, кожен передається
компілятору окремим аргументом `-dІМ'Я`. Це параметри політики/варіанта пакета,
а не спосіб описати апаратні факти.

Простори CPU, ISA, ABI, endian і ОС зарезервовано за перевіреним компілятором
та target profile. Тому `CPU64`, `ENDIAN_LITTLE`, `UNIX`, `WIN64`,
`WSM_CPU_*`, `WSM_TARGET_*`, `WSM_ABI_*`, `WSM_ENDIAN_*`, `WSM_OS_*` та
`WSM_ARCH_*` не можна підставити через `define.N`. Зокрема, `WSM_KERNEL`
не доводить ISA або ABI: це лише вибір kernel-гілки вихідного пакета.

Ключ локальної збірки включає канонічний шлях і SHA-256 кінцевого executable.
Для Кісточки це один compiler binary. Для FPC Bazar спершу резолвить driver,
потім бере повний шлях backend безпосередньо з `fpc -PB` — результату пошуку,
який виконав сам FPC driver. Bazar не шукає повторно лише basename у власному
`PATH`, бо порядок пошуку може вибрати інший `ppcXYZ`. Обидва шляхи
резолвляться до кінцевих звичайних виконуваних файлів і хешуються. Якщо
драйвер або backend не повертає однозначний повний шлях чи не є виконуваним
звичайним файлом, збірка відмовляє. Обидва resolved path записуються разом
із digest у `bazar-build.meta` формату 4. Отже заміна лише FPC driver або
лише `ppcXYZ` змінює cache key.
Старі записи форматів 1–3 не підміняють нову збірку: для формату 4
використовується новий ключ.

```ini
compiler.4=kistochka
define.4=WSM_KERNEL,WSM_USB_PHYSICAL
```

```sh
bazar system build bazar/system.wsm --root /bazar --out КЕШ \
      --fpc /usr/bin/fpc --kistochka tools/pascal/kistochka
```

## Інтерфейс у декларації

Ядро — це інтерфейс, тож Базар курує й ним декларативно (ADR 0050, п.4).
Необов'язковий блок у кінці `bazar/system.wsm` (після `boot.kernel`):

```
interface.desktop=vyshnia
interface.app.1=hodynnyk
interface.action.1=vy_settings:clock
interface.theme=vyshneva
interface.language=uk
```

`interface.app.N` і `interface.action.N` нумеруються підряд від 1; ім'я з
`[A-Za-z0-9._:-/]`, без повторів; невідомий ключ, діра в нумерації чи
неканонічний порядок — відмова з причиною. Декларація без блоку лишається
байт-у-байт старою.

`bazar system build` кладе оголошений набір у покоління (`system.manifest`) тим
самим способом, що й типові налаштування: канонічний блок і digest.

```
interface.count=7
interface.1=desktop=vyshnia
interface.2=app.1=hodynnyk
interface.4=action.1=vy_settings:clock
interface.5=theme=vyshneva
interface.6=language=uk
interface-digest=sha256:...
```

Канонічний порядок записів: `desktop`, `app.N`, `action.N`, `theme`, `language`.
Підмінений `interface-digest`, діра в номерах чи неканонічний блок — відмова
при розборі маніфеста. Маніфест без `interface.*` лишається байт-у-байт старим.

`bazar system interface ДЕКЛАРАЦІЯ|КАТАЛОГ` друкує набір: із файла декларації
або з маніфеста активного покоління каталогу поколінь (`current` +
`generations/<N>`). Нічого не пише — це той перелік, який Крона отримує від
покоління.

## Драйвер як окремий пакет

Драйвер оголошується окремим пакетом покоління (ADR 0050, крок 4): тека
`drivers/xhci/` тримає `package.card` формату `card=2` (id, версія, ліцензія,
`system`, `hw=v1`, `needs.1=kernel-0.1.0-fdf1126` — точний ID пакета ядра з
`bazar/index.txt`, `run=xhci`, `icon=icon.txt`) і найменший проєкт збірки
`xhci.pas` із `uses wsm.kernel_xhci`. Декларація кличе його звичайними
`package.N` / `source.N` / `project.N` / `compiler.N`, а пару
`device.N=pci:<ven>:<dev>` + `driver.N=<пакет>` (ADR 0050) прив'язує драйвер до
пристрою:

```
package.1=xhci-0.1.0
source.1=drivers/xhci
project.1=xhci.pas
compiler.1=fpc
device.1=pci:1b21:1142
driver.1=xhci-0.1.0
```

`bazar system build` будує такий пакет тим самим шляхом, що й будь-який інший:
тека `<ім'я-версія>-<7hex>` у сховищі, `nar/<id>.nar`, `narinfo`, `index.txt`,
`system.manifest`. Нових ключів у будівнику для цього не треба.

Чесно про межі: модулі драйвера лежать у дереві ядра (`kernel/src/wsm.kernel_xhci.pas`
і його оточення), а `bazar build` компілює пакет лише з його власної теки джерел,
тож збірка `drivers/xhci` сьогодні відмовляє з причиною
`Can't find unit wsm.kernel_xhci` і не лишає ні кешу, ні каталогу в сховищі.
Самотест `bazar-driver-package-selftest` доводить обидва боки: зразковий драйвер
із власною одиницею збирається й лягає в кеш як звичайний пакет покоління, а
справжній `drivers/xhci` і драйвер із неіснуючою одиницею відмовляють із
причиною. Щоб драйвер справді збирався окремим пакетом, його модулі мають
переїхати у `drivers/xhci/` (або збірка пакета має брати теки одиниць із
`needs.N`) — це наступний крок.

## Образ із покоління

`bazar system image` не має свого списку пакетів: він читає `system.manifest` і `index.txt` з теки кешу
і складає з них канонічний план (`bazar_install_plan`), а потім пише образ (`wsm_install_system`).
Два кроки, як у фазах плану:

```sh
# 1. План: друкує текст плану, його digest і токен згоди. Нічого не пише.
bazar system image КЕШ ОБРАЗ --identity РЯДОК --firmware uefi|bios \
      --cpu-level v1..v4 --disk-mib N --plan-only

# 2. Запис: той самий план ще раз, згода на digest (або токен) і аж потім образ.
bazar system image КЕШ ОБРАЗ --identity РЯДОК --firmware uefi|bios \
      --cpu-level v1..v4 --disk-mib N \
      --consent ДАЙДЖЕСТ --loader BOOTX64.EFI --kernel kernel-x86_64
```

Факти машини план читає сам: `/proc/cpuinfo` (або `--cpuinfo ФАЙЛ`) і `/proc/meminfo`
(або `--meminfo ФАЙЛ`). Рівень CPU цілі не може бути вищим за підтверджений клас
машини, пам'ять — меншою за `hw.memory-mib` декларації, а `hw.cpu-level` із маніфеста
не може розходитися з `--cpu-level`. Немає фактів — відмова. `HwReportConfirmed` у
плані більше не обіцянка з командного рядка (`--hw-confirmed` відхиляється), а
наслідок цієї звірки (ADR 0050, п.3).

Маніфест мусить містити пакет `kernel-…`: з нього береться `boot.kernel` плану, і без нього
план відмовляє («у маніфесті нема пакета kernel-»). Найменший образ — 12801 МіБ
(`PlanMinRootMib`), менший розмір відхиляється.

Ланцюг «декларація → кеш → план» перевірено наскрізь: `bazar system build` двопакетної
декларації (`kernel-0.1.0` і `smoke-1.0`, FPC) дав кеш із `system.manifest` на 2 пакети, а
`bazar system image КЕШ ОБРАЗ … --plan-only` склав із нього план із `boot.kernel=kernel-0.1.0-…`,
digest і токеном згоди.

`--consent` приймає або `sha256:...` з першого кроку, або 64 hex токена згоди. Зміна будь-якого
байта маніфеста, пакета в кеші чи ідентичності цілі змінює digest - стара згода не діє.
Наявний файл, блоковий пристрій, пакет без narinfo, ID не зі свого NarHash - відмова з
причиною, нічого не записано. `NarHash`/`NarSize` беруться з narinfo; сам NAR.xz не читається,
а пакети в образ writer не кладе - в образ ідуть завантажувач, ядро й порожній стан.

## Вікно Bazar і покоління системи

Вікно Bazar використовує той самий host-адаптер, що й операції зі сховищем пакетів:
`PackagesHostBind` у `ui/src/vy_packages_host.pas` підключає типізовані обробники, а
`ui/src/vy_packages.pas` лишається інтерфейсом без файлової системи й NAR-коду.

Перший системний зріз у вікні — дія **«Покоління»** (`packages.system.current`):
- каталог поколінь береться з `BAZAR_SYSTEM_DIR`; типове значення — `/var/lib/bazar/system`;
- host читає `current` через `BazarSystemGenerationCurrent`, далі розбирає `system.manifest` і звіряє номер покоління;
- вікно показує номер покоління, кількість пакетів і наявний апаратний та інтерфейсний профіль.

Це **лише читання**. Збірка, перемикання та відкат покоління ще не підключені як дії в цьому вікні;
не можна показувати їх активними, доки для них немає перевірених host-обробників та end-to-end самотестів.
Командний рушій Bazar лишається внутрішнім; користувач керує системою через вікна.
## Чого ще немає

1. **Інсталятор** - `bazar_install_plan.pas` уже описує план установки з
   маніфеста, `bazar system image` уже кличе його й writer із CLI; у вікно
   інсталятора й `InstallPlanMayApply` ще не під'єднано, і пакетів в образі нема.
2. **Збірка з декларації до образу** - ланцюг перевірено наскрізь двома
   командами: `bazar system build ДЕКЛАРАЦІЯ --root СХОВИЩЕ --out КЕШ
   --generation 1` (кеш і `system.manifest` із блоками `hw.*`/`config.*`/
   `interface.*`) → `bazar system image КЕШ ОБРАЗ … --plan-only` (план, digest,
   токен згоди) → той самий виклик із `--consent sha256:…` і `--loader`/
   `--kernel` → образ: GPT-заголовок на місці, файл розріджений (13 000 МіБ
   образу - 2.2 МіБ на диску). Лишається одна команда замість двох.
3. **Залізо в декларації (ADR 0050, крок 1)** - блок `hardware.*` у `system.wsm`
   вже є (`hardware.cpu-level`, `hardware.screen`, `hardware.memory-mib`,
   `hardware.board`, пари `device.N`/`driver.N`), і його вже перенесено в
   `system.manifest`: ключі `hw.count`, `hw.cpu-level`, `hw.screen`,
   `hw.memory-mib`, `hw.board`, `hw.device.N`, `hw.driver.N` і `hw-digest`
   (`sha256:` від канонічного блоку; `BazarSystemHwBlockBuild`,
   `BazarSystemHwBlockDigest`, `BazarSystemHwFromDecl`); граматика значень
   одна на декларацію й маніфест - `bazar_system_hwfmt.pas`. `bazar system
   build` уже переносить блок у маніфест: покоління саме пише `hw.*` і
   `hw-digest`.
4. **Інтерфейс у декларації (ADR 0050, крок 4)** - `interface.*` → перелік дій
   для Крони й типові значення інтерфейсу в поколінні.

## Порядок роботи

Кожен крок - окремий коміт у `main` зі своїм самотестом у
`tools/pascal/Makefile` і кроком у `.github/workflows/bazar.yml`; чуже
не ламати, ратчет покриття Кісточки (`tools/pascal/kistochka/tests/`)
не знижувати.
