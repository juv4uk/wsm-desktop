# Образ ISO для UEFI, зібраний на FPC

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Переклад англійською: [FPC-ISO-BUILD.en.md](FPC-ISO-BUILD.en.md).

Перший крок пакування ядра на оптичний носій: уже зібраний системний розділ EFI (FAT) загортається в образ ISO 9660 із записом El Torito для завантаження через EFI. Це **попередній образ**, а не повний дистрибутив: усередині ядро K0 та його завантажувач, без завершеного стільничного середовища, мережі, звуку й інсталятора.

## Збірка

Спершу зібрати ядро або активні шари FPC:

```sh
FPC_HOST_COMPILER=/path/to/fpc-3.3.1/bin/fpc \
FPC_COMPILER=/path/to/ppcrossx64 \
FPC_RTL=/path/to/x86_64-embedded/rtl \
  bash kernel/build-uefi-image.sh kernel/out
# або
make fpc-system FPC=/path/to/fpc-3.3.1/bin/fpc \
  FPC_COMPILER=/path/to/ppcrossx64 \
  FPC_RTL=/path/to/x86_64-embedded/rtl
```

`kernel/build-uefi-image.sh` компілює `kernel/tools/wsm_boot_config.lpr` native FPC 3.3.1. Утиліта формує 133-байтовий BootConfig з незмінного pinned шаблону й задає UEFI мінімум 1920×1080. Ядро після handoff приймає тільки точні 1920×1080; інший режим завершує старт із відмовою. Pinned `BOOTX64.EFI` не перебудовується й не патчиться. QEMU acceptance має підтвердити фактичні розміри через BootInfo — самі аргументи EDID не є доказом.

Далі спакувати:

```sh
bash scripts/build-fpc-iso.sh kernel/out build/fpc-iso
# або
bash scripts/build-fpc-iso.sh build/fpc-system build/fpc-iso
```

Пакувальник очікує від збирача UEFI-образу `esp.fat`, `wsm-k0-uefi.img` і `kernel-x86_64`. Потрібні інструменти хоста: `xorriso`, `mtools`, `dosfstools` і coreutils.

## Що виходить

`wsm-fpc-uefi-preview.iso`, `manifest.txt` (джерело, версії, хеші входів і образу), `SHA256SUMS` та `eltorito-report.txt`. Перед створенням ISO пакувальник звіряє окремий образ FAT із розділом усередині GPT-образу, а після створення витягує обидва з ISO й порівнює побайтово.

Пакувальник завжди пише `wsm-fpc-uefi-preview.iso`. Чернетка релізу публікує цей самий файл під іменем із глобальною міткою часу: `wsm-fpc-uefi-preview-<РРРР-ММ-ДДTГГ-ХХ-ССZ>.iso`, де мітка - це UTC-час автора джерельного коміту. `SHA256SUMS` у бандлі переписується під опубліковане ім'я, тож `sha256sum --check` і далі звіряє завантажений ISO.

## Відтворюваність

`SOURCE_DATE_EPOCH` за замовчуванням `315532800` (1980-01-01 UTC). Тест збирає той самий набір двічі й вимагає однакових байтів. Між різними версіями `xorriso` однаковість не обіцяна; версія записується в `manifest.txt`.

```sh
(cd build/fpc-iso && sha256sum --check SHA256SUMS)
```

## Межа перевірки

Самотест пакування перевіряє файлову систему ISO, каталог El Torito, вміст, контрольні суми й відтворюваність. Workflow `Free Pascal build` ще й завантажує сам ISO як компакт-диск в OVMF/QEMU з тими самими перевірками екрана, клавіатури, миші та віконного менеджера; докази лежать у `kernel/out/iso-qemu-evidence/` ([#1683](https://github.com/juv4uk/wsm-desktop/issues/1683)). Це доводить гостьову систему x86_64 UEFI, а не сумісність із фізичним залізом.
