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

- `build/fpc-system/tools/` — native Pascal utilities та `bazar`;
- `build/fpc-system/ui/vyshnia-m0` — host UI;
- `build/fpc-system/kernel/wsm-k0-uefi.img` — UEFI FAT image з embedded FPC kernel;
- `build/fpc-system/manifest.txt` і `SHA256SUMS` — опис входів і digest результатів.

## Підтверджений повний запуск

16 грудня 2026 року цей entrypoint успішно пройшов повну збірку в ARM64 sandbox. Native tools і host UI були зібрані native FPC 3.3.1 (`aarch64`), а kernel — pinned `x86_64-embedded` FPC 3.3.1 та embedded RTL з `kernel/toolchain.lock`. Оскільки host був ARM64, x86_64 compiler запускався через `qemu-x86_64`, а для assembler/linker використовувався пакет `binutils-x86-64-linux-gnu`.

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

Це **assembly path**, а не ще повністю реалізоване zero-to-bootstrap self-hosting. Для першого запуску потрібні два FPC inputs:

1. native FPC 3.3.1 для tools/UI;
2. `ppcrossx64` і embedded RTL для freestanding kernel.

Native FPC можна отримати через уже наявний `scripts/build-fpc-package.sh` + `scripts/install-fpc-package.sh`. Embedded compiler зараз постачається окремим checksum-pinned artifact, описаним у `kernel/toolchain.lock`; він ще не збирається автоматично з того самого upstream source lock. Це наступний окремий крок, бо embedded FPC має інший target/RTL/link contract.

## Етапи переходу до повного FPC-only

### Етап 1 — наскрізна збірка active шарів

Зроблено цим entrypoint:

- native tools і Bazar;
- host UI;
- freestanding UEFI kernel;
- один manifest/checksum output;
- відсутність Guix у active build command path.

### Етап 2 — FPC-only CI gate

Наступно потрібно додати окремий workflow, який:

- встановлює/перевіряє pinned native FPC package;
- отримує embedded FPC лише через digest-verified artifact або будує його з pinned source;
- запускає `make fpc-system`;
- зберігає image, manifest і `SHA256SUMS`;
- запускає QEMU acceptance без Guix.

### Етап 3 — самозбирання embedded compiler

Потрібен окремий reproducible recipe для FPC source:

- bootstrap compiler як явно оголошений Stage 0;
- target `x86_64-embedded` і точний RTL subset;
- source commit, compiler flags, binutils version і archive digest;
- порівняння compiler version і produced RTL;
- package/reuse через Bazar, без Guix recipe.

До завершення цього етапу чесне твердження таке: **active system збирається FPC-only з підготовленого FPC toolchain**, але toolchain itself ще не повністю self-hosted.

### Етап 4 — FPC-native system image contents

Kernel image наразі є K0/K1 UEFI image і не є повною desktop distribution. Для «всієї системи» ще потрібні Pascal-native реалізації або порти:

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
