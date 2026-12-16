# Образ ISO для UEFI, зібраний на FPC

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

Переклад англійською: [FPC-ISO-BUILD.en.md](FPC-ISO-BUILD.en.md).

Перший крок пакування ядра на оптичний носій: уже зібраний системний розділ EFI (FAT) загортається в образ ISO 9660 із записом El Torito для завантаження через EFI. Це **попередній образ**, а не повний дистрибутив: усередині ядро K0 та його завантажувач, без завершеного стільничного середовища, мережі, звуку й інсталятора.

## Збірка

Спершу зібрати ядро або активні шари FPC:

```sh
bash kernel/build-uefi-image.sh kernel/out
# або
make fpc-system
```

Далі спакувати:

```sh
bash scripts/build-fpc-iso.sh kernel/out build/fpc-iso
# або
bash scripts/build-fpc-iso.sh build/fpc-system build/fpc-iso
```

Пакувальник очікує від збирача UEFI-образу `esp.fat`, `wsm-k0-uefi.img` і `kernel-x86_64`. Потрібні інструменти хоста: `xorriso`, `mtools`, `dosfstools` і coreutils.

## Що виходить

`wsm-fpc-uefi-preview.iso`, `manifest.txt` (джерело, версії, хеші входів і образу), `SHA256SUMS` та `eltorito-report.txt`. Перед створенням ISO пакувальник звіряє окремий образ FAT із розділом усередині GPT-образу, а після створення витягує обидва з ISO й порівнює побайтово.

## Відтворюваність

`SOURCE_DATE_EPOCH` за замовчуванням `315532800` (1980-01-01 UTC). Тест збирає той самий набір двічі й вимагає однакових байтів. Між різними версіями `xorriso` однаковість не обіцяна; версія записується в `manifest.txt`.

```sh
(cd build/fpc-iso && sha256sum --check SHA256SUMS)
```

## Межа перевірки

Самотест пакування перевіряє файлову систему ISO, каталог El Torito, вміст,
контрольні суми й відтворюваність. CI розділяє збірку та завантажувальне
приймання:

1. `Free Pascal build` збирає ISO, `manifest.txt` і `SHA256SUMS` та завантажує
   їх як artifact `wsm-fpc-iso-*` разом із FPC framebuffer verifier.
2. `OVMF/QEMU ISO acceptance (CD-ROM + TCG)` завантажує саме цей ISO з того
   самого workflow run, перевіряє `SHA256SUMS`, `iso_sha256` та точний
   `source_commit`, після чого запускає ISO як read-only CD-ROM (`-cdrom`)
   в OVMF із `-accel tcg,thread=single`. Serial log мусить містити
   `UEFI QEMU DVD-ROM`, що підтверджує вибір firmware саме оптичного носія.
3. Runner виконує наявні перевірки ядра, клавіатури, миші й віконного менеджера,
   знімає framebuffer та порівнює його з `ui/expected/kernel-boot.pbm`.
   QEMU завершується штатною командою монітора; примусове завершення не є PASS.

Artifact `wsm-qemu-iso-acceptance-*` містить ISO manifest/checksums і El Torito
report, `serial.log`, список `acceptance-assertions.txt`, QEMU stdout/stderr
та команду, `frame.ppm` й
`acceptance.txt` з SHA-256 ISO, source commit, версіями QEMU/OVMF,
хешами firmware та результатом/причиною завершення. Це автоматизоване
приймання для [#1683](https://github.com/juv4uk/wsm-desktop/issues/1683):
доказ x86_64 UEFI у TCG-віртуальній машині, а не фізичної сумісності.

Публікація релізу автоматично не виконується; ISO preview лишається draft до
окремого рішення власника.
