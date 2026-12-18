# Зб╕рка active system т╕льки FPC

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Цей документ опису╓ перший наскр╕зний шлях зб╕рки active WSM system без GNU Guix. Канон╕чний entrypoint:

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
- `build/fpc-system/manifest.txt` ╕ `SHA256SUMS` - опис вход╕в ╕ digest результат╕в.

## П╕дтверджений повний запуск

16 грудня 2026 року цей entrypoint усп╕шно пройшов повну зб╕рку в ARM64 sandbox. Native tools ╕ host UI були з╕бран╕ native FPC 3.3.1 (`aarch64`), а kernel - pinned `x86_64-embedded` FPC 3.3.1 та embedded RTL з `kernel/toolchain.lock`. Оск╕льки host був ARM64, x86_64 compiler запускався через `qemu-x86_64`, а для assembler/linker використовувався пакет `binutils-x86-64-linux-gnu`.

Зб╕рка завершилася такими gate-ами:

- `K0_COMPILE=PASS`;
- `K1_INPUT_UNITS=PASS`;
- `K1_FPC_ASSEMBLER=PASS`;
- `K2_ONE_WM=PASS`;
- `K0_FREESTANDING_LINK=PASS`;
- `K0_UNRESOLVED_SYMBOLS=NONE`;
- `FPC-SYSTEM=PASS`.

П╕сля завершення вс╕ записи `build/fpc-system/SHA256SUMS` були перев╕рен╕ з╕ статусом `OK`. Це п╕дтверджу╓ повну зб╕рку active layers ╕ UEFI image з п╕дготовленого FPC toolchain; це не ╓ доказом ф╕зично╖ hardware compatibility.

## Що цей шлях доводить

`build-fpc-system.sh` явно переда╓ один native FPC ус╕м Pascal build targets ╕ окремо один `x86_64-embedded` FPC kernel compiler. Скрипт не виклика╓ Guix, Python або ╕нший language compiler. `kernel/build-uefi-image.sh` додатково використову╓ стандартн╕ ╕нструменти компонування та побудови FAT/UEFI image: `ld`, `nm`, `objcopy`, `sgdisk`, `mkfs.vfat`, `mcopy`, `dd`.

Це **assembly path**, а не ще повн╕стю реал╕зоване zero-to-bootstrap self-hosting. Для першого запуску потр╕бн╕ два FPC inputs:

1. native FPC 3.3.1 для tools/UI;
2. `ppcrossx64` ╕ embedded RTL для freestanding kernel.

Native FPC можна отримати через уже наявний `scripts/build-fpc-package.sh` + `scripts/install-fpc-package.sh`. Embedded compiler зараз постача╓ться окремим checksum-pinned artifact, описаним у `kernel/toolchain.lock`; в╕н ще не збира╓ться автоматично з того самого upstream source lock. Це наступний окремий крок, бо embedded FPC ма╓ ╕нший target/RTL/link contract.

## Етапи переходу до повного FPC-only

### Етап 1 - наскр╕зна зб╕рка active шар╕в

Зроблено цим entrypoint:

- native tools ╕ Bazar;
- host UI;
- freestanding UEFI kernel;
- один manifest/checksum output;
- в╕дсутн╕сть Guix у active build command path.

### Етап 2 - FPC-only CI gate

Наступно потр╕бно додати окремий workflow, який:

- встановлю╓/перев╕ря╓ pinned native FPC package;
- отриму╓ embedded FPC лише через digest-verified artifact або буду╓ його з pinned source;
- запуска╓ `make fpc-system`;
- збер╕га╓ image, manifest ╕ `SHA256SUMS`;
- запуска╓ QEMU acceptance без Guix.

### Етап 3 - самозбирання embedded compiler

Потр╕бен окремий reproducible recipe для FPC source:

- bootstrap compiler як явно оголошений Stage 0;
- target `x86_64-embedded` ╕ точний RTL subset;
- source commit, compiler flags, binutils version ╕ archive digest;
- пор╕вняння compiler version ╕ produced RTL;
- package/reuse через Bazar, без Guix recipe.

До завершення цього етапу чесне твердження таке: **active system збира╓ться FPC-only з п╕дготовленого FPC toolchain**, але toolchain itself ще не повн╕стю self-hosted.

### Етап 4 - FPC-native system image contents

Kernel image нараз╕ ╓ K0/K1 UEFI image ╕ не ╓ повною desktop distribution. Для ~вс╕╓╖ системи~ ще потр╕бн╕ Pascal-native реал╕зац╕╖ або порти:

- ф╕зична пам'ять/pages ╕ storage drivers;
- власна filesystem/store integration;
- USB, network, audio ╕ GPU paths;
- WASM/WASI runtime у kernel;
- UI windows для Bazar/package management;
- persistent settings/filesystem;
- installer APPLY, який поки навмисно disabled.

Guix removal ╕з документац╕╖ або видалення legacy profiles не робить ц╕ runtime features реал╕зованими.

## Security ╕ provenance правила

- Не приймати `FPC`, `FPC_COMPILER` або RTL ╕з незаф╕ксованого PATH у release job без version/digest перев╕рки.
- Не розпаковувати toolchain до перев╕рки SHA-256/signature.
- Не вмикати installer APPLY лише тому, що з'явився FPC-only build.
- Не називати QEMU image доказом ф╕зично╖ hardware compatibility.
- Legacy Guix profiles залишаються окремою ╕сторичною/compatibility л╕н╕╓ю, доки не буде окремого р╕шення про ╖х видалення.

## Образ для оптичного нос╕я

З╕браний системний розд╕л загорта╓ться в образ для завантаження: [Образ ISO для UEFI](FPC-ISO-BUILD.md).
