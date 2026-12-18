# Образ ISO для UEFI, з╕браний на FPC

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Переклад англ╕йською: [FPC-ISO-BUILD.en.md](FPC-ISO-BUILD.en.md).

Перший крок пакування ядра на оптичний нос╕й: уже з╕браний системний розд╕л EFI (FAT) загорта╓ться в образ ISO 9660 ╕з записом El Torito для завантаження через EFI. Це **попередн╕й образ**, а не повний дистрибутив: усередин╕ ядро K0 та його завантажувач, без завершеного ст╕льничного середовища, мереж╕, звуку й ╕нсталятора.

## Зб╕рка

Спершу з╕брати ядро або активн╕ шари FPC:

```sh
bash kernel/build-uefi-image.sh kernel/out
# або
make fpc-system
```

Дал╕ спакувати:

```sh
bash scripts/build-fpc-iso.sh kernel/out build/fpc-iso
# або
bash scripts/build-fpc-iso.sh build/fpc-system build/fpc-iso
```

Пакувальник оч╕ку╓ в╕д збирача UEFI-образу `esp.fat`, `wsm-k0-uefi.img` ╕ `kernel-x86_64`. Потр╕бн╕ ╕нструменти хоста: `xorriso`, `mtools`, `dosfstools` ╕ coreutils.

## Що виходить

`wsm-fpc-uefi-preview.iso`, `manifest.txt` (джерело, верс╕╖, хеш╕ вход╕в ╕ образу), `SHA256SUMS` та `eltorito-report.txt`. Перед створенням ISO пакувальник зв╕ря╓ окремий образ FAT ╕з розд╕лом усередин╕ GPT-образу, а п╕сля створення витягу╓ обидва з ISO й пор╕вню╓ побайтово.

## В╕дтворюван╕сть

`SOURCE_DATE_EPOCH` за замовчуванням `315532800` (1980-01-01 UTC). Тест збира╓ той самий наб╕р дв╕ч╕ й вимага╓ однакових байт╕в. М╕ж р╕зними верс╕ями `xorriso` однаков╕сть не об╕цяна; верс╕я запису╓ться в `manifest.txt`.

```sh
(cd build/fpc-iso && sha256sum --check SHA256SUMS)
```

## Межа перев╕рки

Самотест пакування перев╕ря╓ файлову систему ISO, каталог El Torito, вм╕ст, контрольн╕ суми й в╕дтворюван╕сть. Workflow `Free Pascal build` ще й завантажу╓ сам ISO як компакт-диск в OVMF/QEMU з тими самими перев╕рками екрана, клав╕атури, миш╕ та в╕конного менеджера; докази лежать у `kernel/out/iso-qemu-evidence/` ([#1683](https://github.com/juv4uk/wsm-desktop/issues/1683)). Це доводить гостьову систему x86_64 UEFI, а не сум╕сн╕сть ╕з ф╕зичним зал╕зом.
