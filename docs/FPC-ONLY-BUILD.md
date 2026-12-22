# Збірка active system тільки FPC

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Цей документ описує перший наскрізний шлях збірки active WSM system без GNU Guix. Канонічний entrypoint:

```sh
FPC=/path/to/fpc-3.3.1/bin/fpc \
FPC_COMPILER=/path/to/ppcrossx64 \
FPC_RTL=/path/to/x86_64-embedded/rtl \
  scripts/build-fpc-system.sh build/fpc-system
```

Або через Make:

```sh
make fpc-system \
  FPC=/path/to/fpc-3.3.1/bin/fpc \
  FPC_COMPILER=/path/to/ppcrossx64 \
  FPC_RTL=/path/to/x86_64-embedded/rtl
```

Результат:

- `build/fpc-system/tools/` - native Pascal utilities та `bazar`;
- `build/fpc-system/ui/vyshnia-m0` - host UI;
- `build/fpc-system/kernel/wsm-k0-uefi.img` - UEFI FAT image з embedded FPC kernel;
- `build/fpc-system/manifest.txt` і `SHA256SUMS` - опис входів і digest результатів.

## Підтверджений повний запуск

16 грудня 2026 року цей entrypoint успішно пройшов повну збірку в ARM64 sandbox. Native tools і host UI були зібрані native FPC 3.3.1 (`aarch64`), а kernel - pinned `x86_64-embedded` FPC 3.3.1 та embedded RTL з `kernel/toolchain.lock`. Оскільки host був ARM64, x86_64 compiler запускався через `qemu-x86_64`, а для assembler/linker використовувався пакет `binutils-x86-64-linux-gnu`.

Збірка завершилася такими gate-ами:

- `K0_COMPILE=PASS`;
- `K1_INPUT_UNITS=PASS`;
- `K1_FPC_ASSEMBLER=PASS`;
- `K2_ONE_WM=PASS`;
- `K0_FREESTANDING_LINK=PASS`;
- `K0_UNRESOLVED_SYMBOLS=NONE`;
- `FPC-SYSTEM=PASS`.

Після завершення всі записи `build/fpc-system/SHA256SUMS` були перевірені зі статусом `OK`. Це підтверджує повну збірку active layers і UEFI image з підготовленого FPC toolchain; це не є доказом фізичної hardware compatibility.

## Що цей шлях доводить

`build-fpc-system.sh` явно передає один native FPC усім Pascal build targets і окремо один `x86_64-embedded` FPC kernel compiler. Скрипт не викликає Guix, Python або інший language compiler. `kernel/build-uefi-image.sh` додатково використовує стандартні інструменти компонування та побудови FAT/UEFI image: `ld`, `nm`, `objcopy`, `sgdisk`, `mkfs.vfat`, `mcopy`, `dd`.

Для GOP Full HD `kernel/build-uefi-image.sh` компілює ще одну невелику Pascal-утиліту `kernel/tools/wsm_boot_config.lpr` тим самим native FPC 3.3.1. Вона читає pinned 133-байтовий `BootConfig` шаблон і записує лише два Option-поля мінімальної ширини/висоти (1920×1080); вихід має pinned Git blob SHA, а байти `.bootloader-config` у ELF звіряються з ним після компонування. Сам `BOOTX64.EFI` лишається незмінним prebuilt artifact, який завантажується й перевіряється за Git blob SHA; його Rust source не компілюється в WSM build path і не трансформується. Оскільки upstream loader трактує ці параметри як нижню межу, а не як точний режим, ядро окремо відмовляє, якщо отриманий `BootInfo` не має рівно 1920×1080; QEMU acceptance перевіряє той самий факт.

Це **assembly path**, а не ще повністю реалізоване zero-to-bootstrap self-hosting. Для першого запуску потрібні два FPC inputs:

1. native FPC 3.3.1 для tools/UI;
2. `ppcrossx64` і embedded RTL для freestanding kernel.

Native FPC можна отримати через уже наявний `scripts/build-fpc-package.sh` + `scripts/install-fpc-package.sh`. Embedded compiler зараз постачається окремим checksum-pinned artifact, описаним у `kernel/toolchain.lock`; він ще не збирається автоматично з того самого upstream source lock. Це наступний окремий крок, бо embedded FPC має інший target/RTL/link contract.

## Локальна збірка без мережі

Компілятор не треба ні збирати з джерел, ні тягнути з `freepascal.org`: FPC 3.3.1
уже опублікований як пінований артефакт цього репозиторію - тег `fpc-3.3.1-9f09d0a`,
файли `bazar` і `fpc-3.3.1.nar.xz`, хеші в `scripts/fpc-package.sha256`. Той самий
пакет ставить CI через `.github/actions/fpc`, і той самий пакет ставить локально
`scripts/bootstrap-local-fpc.sh`:

```sh
scripts/bootstrap-local-fpc.sh --work-dir build/local-fpc
. build/local-fpc/env.sh
cd tools/pascal && fpc -Mobjfpc -Sh -o/tmp/wsm-hwcheck wsm_hwcheck.pas
/tmp/wsm-hwcheck
```

Скрипт робить п'ять кроків: бере два артефакти (з мережі або з кешу `--dist`),
звіряє їх із `scripts/fpc-package.sha256`, ставить пакет через
`scripts/install-fpc-package.sh` у локальний Bazar-store, готує карту CP21866
через `scripts/prepare-fpc-koi8u-codepage.sh` і пише `<work-dir>/env.sh` разом з
обгорткою `<work-dir>/bin/fpc`, яка додає `-Fm21866`.

### PATH і кеш локальних програм у WSL

Щоб відкрити закріплені компілятори та Bazar у поточній оболонці, збережіть
машинні шляхи в ігнорованому файлі `bazar/local-tools/toolchain-paths.sh`:

```sh
export FPC_PREFIX=/absolute/path/to/native-fpc
export PPC_CONFIG_PATH=/absolute/path/to/fpc-cfg
export PPC_EXEC_PATH=/absolute/path/to/fpc/lib/fpc/3.3.1
export WSM_EMBEDDED_TOOLCHAIN=/absolute/path/to/embedded/toolchain
export WSM_WASI_ROOT=/absolute/path/to/wasi/toolchain
```

Потім виконайте `. scripts/activate-local-tools.sh`. Скрипт додає native,
embedded і WASI компілятори та Bazar до `PATH`, встановлює `BAZAR_ROOT` у
`bazar/local-tools/bazar`, а `WSM_PROGRAM_CACHE` задає рекомендоване місце для
локальних результатів у `bazar/local-tools/build`. Компілятор не використовує
цю змінну автоматично: для ручної збірки передавайте відповідні `-FE`/`-FU`.
Обидва каталоги ігноруються Git, тож локальні пакети й артефакти не потрапляють
до комітів. Native FPC можна встановити в цей локальний Bazar-store командою
`scripts/bootstrap-local-fpc.sh --work-dir bazar/local-tools/native`; параметр
`--dist bazar/local-tools/native/dist` залишає перевірені завантаження в тому ж
репозиторному кеші.

### PATH у Windows

У Windows нативні `fpc.exe`, `make.exe`, `qemu-img.exe` та
`qemu-system-x86_64.exe` лишаються звичайними Windows-командами. Щоб так само
викликати з PowerShell Linux-only Bazar, cross-компілятори й інструменти збірки
через WSL, у PowerShell виконайте:

```powershell
. .\scripts\activate-local-tools.ps1
```

Він перевіряє WSL toolchain, створює `.cmd`-переходи в
`bazar\local-tools\windows\bin` і додає цей каталог та знайдені каталоги
Windows FPC/Make/QEMU до User `PATH` без дублікатів. Каталог із переходами
ігнорується Git разом із рештою `bazar\local-tools`. Наприклад, у PowerShell
після активації доступні `bazar`, `ppcrossx64`, `ppcrosswasm32`, `jq` і
`wsm-classify`. Назви, що можуть збігатися з Windows-програмами, мають префікс
`wsl-`: наприклад, `wsl-fpc`, `wsl-make`, `wsl-gcc`, `wsl-ld`, `wsl-curl`,
`wsl-qemu-img` і `wsl-qemu-system-x86_64`; це не затінює нативні Windows-команди.
Переходи запускають WSL-інструменти з поточної теки й перетворюють абсолютні
Windows-шляхи у звичайних аргументах та FPC `-F*` прапорцях. Щоб змінити саме
поточну консоль, виконуйте команду dot-source в ній; для нових процесів,
запущених зі старого IDE або термінала, може знадобитися перезапустити цей
батьківський застосунок, щоб він успадкував оновлений User `PATH`.

Передумови: `sha256sum`, `xz`, `gcc` (тягне за собою `libc6-dev` і `binutils`),
`iconv`, `curl` - і нічого з Guix. Кожна відмова має власний код виходу:
2 - помилка вжитку, 3 - немає інструмента, 4 - немає пакета або маніфесту,
5 - не збігся хеш, 6 - Bazar не поставив пакет, 7 - карта CP21866 не готова
(або лінкування не працює), 8 - немає прав на робочу теку, 9 - мережа
недоступна. Мовчазного падіння немає.

### Які хости все ж потрібні

"Без мережі" тут означає без `freepascal.org` і без збірки компілятора з
джерел, а не без мережі взагалі. Потрібні рівно два хости:

| Крок | Хост | Навіщо | Чи можна обійти |
|---|---|---|---|
| 1 | `github.com` | `bazar` і `fpc-3.3.1.nar.xz` з релізу `fpc-3.3.1-9f09d0a` | так: `--dist` із уже завантаженими файлами |
| 4 | `raw.githubusercontent.com` | карта CP21866 (`rtl/ucmaps/koi8-u.txt`, коміт `9f09d0a`, SHA-256 `854bad6a`) | ні, доки `prepare-fpc-koi8u-codepage.sh` тягне її сам |

`freepascal.org` не потрібен на жодному кроці: джерела FPC не компілюються.

### Скільки триває

Виміряно на x86_64-linux: завантаження 53 MB - близько 1 с; розпакування NAR і
встановлення Bazar - близько 38-40 с (на диску 435 MB); карта CP21866 і проба
компілятора - менше секунди. Разом близько 40 с на холодну теку і близько 39 с
на повторний прогін із кешем `--dist`. Сам компілятор швидкий: невеликий таргет
(`wsm_hwcheck`, `wsm_classify`) збирається за 0,1-0,2 с.

### Чого скрипт НЕ робить

- не ставить Guix і не звертається до нього;
- не компілює FPC із джерел - пакет береться готовим і лишається пінованим
  артефактом;
- не ставить `ppcrossx64` для embedded UEFI kernel і `ppcrosswasm32` для WASI: у
  пакеті є лише `ppcx64`, тому ціль збірки - x86_64-linux;
- не запускає QEMU-приймальню і не збирає ISO: `qemu-system-x86_64`, OVMF,
  `mkfs.vfat`, `mcopy` і `sgdisk` не входять у передумови;
- не перекодовує наявні файли, не чіпає `.gitattributes` і не кладе бінарники
  FPC у репозиторій;
- не замінює CI: локальний прогін не лишає сліду в історії дерева і не є доказом
  для рев'ю (чому - у шапці `.github/workflows/fpc-build.yml`).

### Що лишається обмеженням

QEMU-приймальня потребує `qemu-system-x86_64` і образів OVMF, яких у дереві
немає, тому локальна збірка доводить компіляцію і лінкування, але не завантаження
образу. Embedded kernel потребує `ppcrossx64` і embedded RTL з
`kernel/toolchain.lock`, а WASI-модулі - `ppcrosswasm32` з апстрімового знімка
`downloads.freepascal.org`; ні того, ні того в пінованому пакеті немає, і локальний
скрипт їх не ставить.

FPC тут - пінований реліз-артефакт репозиторію, а не нове джерело правди:
версію і байти визначають `scripts/fpc-package.sha256` і тег релізу, прапорці -
`.github/actions/fpc`, а крос-компілятор ядра - `kernel/toolchain.lock`.

## Етапи переходу до повного FPC-only

### Етап 1 - наскрізна збірка active шарів

Зроблено цим entrypoint:

- native tools і Bazar;
- host UI;
- freestanding UEFI kernel;
- один manifest/checksum output;
- відсутність Guix у active build command path.

### Етап 2 - FPC-only CI gate

Наступно потрібно додати окремий workflow, який:

- встановлює/перевіряє pinned native FPC package;
- отримує embedded FPC лише через digest-verified artifact або будує його з pinned source;
- запускає `make fpc-system`;
- зберігає image, manifest і `SHA256SUMS`;
- запускає QEMU acceptance без Guix.

### Етап 3 - самозбирання embedded compiler

Потрібен окремий reproducible recipe для FPC source:

- bootstrap compiler як явно оголошений Stage 0;
- target `x86_64-embedded` і точний RTL subset;
- source commit, compiler flags, binutils version і archive digest;
- порівняння compiler version і produced RTL;
- package/reuse через Bazar, без Guix recipe.

До завершення цього етапу чесне твердження таке: **active system збирається FPC-only з підготовленого FPC toolchain**, але toolchain itself ще не повністю self-hosted.

### Етап 4 - FPC-native system image contents

Kernel image наразі є K0/K1 UEFI image і не є повною desktop distribution. Для "всієї системи" ще потрібні Pascal-native реалізації або порти:

- фізична пам'ять/pages і storage drivers;
- власна filesystem/store integration;
- USB, network, audio і GPU paths;
- WASM/WASI runtime у kernel;
- UI windows для Bazar/package management;
- persistent settings/filesystem;
- installer APPLY, який поки навмисно disabled.

Guix removal із документації або видалення legacy profiles не робить ці runtime features реалізованими.

## Security і provenance правила

- Не приймати `FPC`, `FPC_COMPILER` або RTL із незафіксованого PATH у release job без version/digest перевірки.
- Не розпаковувати toolchain до перевірки SHA-256/signature.
- Не вмикати installer APPLY лише тому, що з'явився FPC-only build.
- Не називати QEMU image доказом фізичної hardware compatibility.
- Legacy Guix profiles залишаються окремою історичною/compatibility лінією, доки не буде окремого рішення про їх видалення.

## Образ для оптичного носія

Зібраний системний розділ загортається в образ для завантаження: [Образ ISO для UEFI](FPC-ISO-BUILD.md).
