# Ядро "Вишні"

FPC-ядро, що завантажується з UEFI й одразу показує стіл "Вишні". Рішення: [ADR 0032](../docs/decisions/0032-fpc-kernel.md). Віконна система та сама, що на хості: [одна віконна система](ONE-WM.md). Переривання й введення: [K1](K1-INPUT.md). Диски VirtIO в QEMU: [K6](K6-VIRTIO-BLK.md). Диски SATA (AHCI), лише читання: [K6-AHCI](K6-AHCI.md). Диски NVMe, лише читання: [K6-NVME](K6-NVME.md). Вікно "Диски": [K6-DISKS](K6-DISKS.md).

## Запуск у QEMU (Windows)

```powershell
powershell -File kernel\run-qemu.ps1
```

Типово QEMU просить UEFI GOP EDID рівно 1920x1080 (Full HD); логічне полотно Вишні масштабується всередині цього режиму. SATA й NVMe — порожні тимчасові диски, миша без захоплення. `-FullScreen` на весь екран, `-Usb` для USB-вводу (ядро його ще не чує), `-Plain` для малої простої машини, `-Update` для свіжого образу з CI. Що QEMU повторити не вміє, описано на початку скрипта.

## Стан

Перевіряється в OVMF/QEMU на кожну зміну. Перший фізичний UEFI boot власник підтвердив 20.12.2026 на Gigabyte H170 Gaming 3: Вишня показала базову GOP-поверхню. Це рівень `H170-OBSERVED`, а не повна функціональна приймальня обладнання. Окремі фізичні сценарії введення, USB, мережі, дисків, живлення та Full HD GOP не слід вважати перевіреними без окремого підтвердження власника. QEMU-режим Full HD стане доказом лише після зеленого exact-head acceptance з маркером `K0_GOP_FULL_HD=PASS`. Поточний реєстр доказів: [функціональний паритет Guix → Вишня](../docs/NATIVE-KERNEL-PARITY.md).

- є: час ядра (`wsm.time`): дата з CMOS один раз на старті, далі власний таймер; усередині UTC, показ за Києвом; годинник плати вважається місцевим (як у Windows);
- є: GOP, власна купа, таймер 1000 Гц, PS/2 і абсолютна миша (`vmmouse`), звіт CPU/пам'яті/ACPI/PCI;
- є: стіл зі значками й меню, вікна, клавіатурні скорочення (той самий `vy_core`, що на хості);
- є лише в QEMU: VirtIO-диск (сектор 0: читання, а на scratch-диску запис), див. [K6](K6-VIRTIO-BLK.md); рядок про нього є на сторінці "Система";
- є лише в QEMU: SATA (AHCI): читання, а запис тільки в том «Комори» з `wsm.state`, коли його нема на VirtIO; на віртуальній машині `IDENTIFY` і сектор 0, на фізичній лише огляд регістрів, див. [K6-AHCI](K6-AHCI.md); рядок про нього теж на сторінці "Система";
- є лише в QEMU: NVMe, лише читання: на віртуальній машині `Identify` і сектор 0, на фізичній лише огляд регістрів, див. [K6-NVME](K6-NVME.md); рядок про нього теж на сторінці "Система";
- є лише в QEMU: USB-клавіатура й миша через xHCI (`bash kernel/qemu-usb.sh`); на фізичній машині контролер лише оглядається;
- є лише в QEMU: постійне сховище «Комора» на диску стану VirtIO, а коли його нема, на SATA-диску; на ньому ядро тримає лічильник запусків і налаштування ([код](src/wsm.kernel_komora.pas)); формат ще не затверджено;
- є: налаштування з вікна (екран, миша й режим захоплення, клавіатура, годинник і часовий пояс, стіл, тема, смітник), вимкнення й перезавантаження з «Системи»;
- не реалізовано або не доведено наскрізно: USB на фізичній машині, нативна мережа, звук, монтування файлової системи й постійне сховище на фізичному диску, встановлення та recovery, пейджинг ядра (таблиці будуються, режим не ввімкнено); на фізичній машині налаштування не переживають перезапуск.

## Будова

- `wsm.entry`: `_start` на вбудованому асемблері, власний стек 1 МіБ, головний цикл подій.
- `wsm_kernel.lpr`: корінь збірки; `wsm.rtlboot`, `wsm.runtime`, `wsm.kheap` готують RTL і купу.
- `wsm.bootinfo`, `wsm.gop_surface`: читання BootInfo й малювання; хибна геометрія відхиляється.
- `wsm.desktop`: місток між `vy_wm` і екраном; кадр 960x540 збільшується в ціле число разів.
- `wsm.kernel_irq`, `wsm.input`, `wsm.kernel_input`, `wsm.vmmouse`: переривання й введення.
- `wsm.cpu`, `wsm.memmap`, `wsm.pci`, `wsm.acpi`, `wsm.hwreport`: що за залізо ([ADR 0033](../docs/decisions/0033-hardware-oriented-system.md)).
- Нульова сторінка: завантажувач не відображає адреси 0–4 КіБ у тотожному вікні (вікно фізичної пам'яті лишається цілим), тож звертання через `nil` дає #PF з екраном аварії. Ядро друкує `WSM-K2 NULL=guarded`, приймальня VirtIO-blk це перевіряє. Заборони виконання й запису для окремих сегментів тотожного вікна ще немає.
- Образ у вмістилищі пакетів: `kernel/package-bazar.sh` кладе зібраний образ і чистий диск стану в `/bazar/wsm-vyshnia-<версія>-<7 hex>` (на Windows `C:\bazar`), CI додає цей пакет до артефакту збірки, а `run-qemu.ps1` запускає найновіший; дані користувача лишаються в `data\` поруч зі скриптом.
- Керування ззовні: `run-qemu.ps1` відкриває QMP на `127.0.0.1:4445`, а `tools/pascal/vyshnia_mcp.lpr` (`make -C tools/pascal vyshnia-mcp`) дає агентові через MCP знімок екрана, мишку й клавіші. Агента всередині ядра для цього не потрібно.
- Файли користувача: на власному томі системи Командер показує пакет `wsm.home` (плоска тека, до 63 файлів). Перший запуск кладе туди `прочитай.txt`; приймальня AHCI перевіряє, що файл переживає перезапуск. Enter на `.txt`, `.md` чи Pascal-файлі відкриває «Листочок»: Ctrl+S зберігає (файл до 64 КіБ), Ctrl+N починає новий (`записка.txt`). «Файл → Видалити» в Командері переносить позначені файли в Кошик; звідти їх повертає «Скасувати дію», а стирає «Спорожнити Кошик». Копіювати й перейменовувати ще не можна.
- `wsm.paging`: тотожні таблиці сторінок ядра 2 MiB у арені викликача, з парою «фізична адреса арени + вказівник» і лінійним зсувом. Перевірений самотестом на хості (`wsm_paging_selftest`); режим пейджингу в ядрі ще не ввімкнено, CR3 ніхто не пише. Арену беруть кадрами з `wsm.frames` (`WsmPagingArenaFromFrames`).
- `wsm_block`, `wsm_dma*`, `wsm_pci_*`, `wsm_virtio_*`, `wsm_mmio_map`, `wsm_block_info`, `wsm.kernel_virtio`: блоки, PCI, DMA і VirtIO-диск ([K6](K6-VIRTIO-BLK.md)); `wsm_ahci`, `wsm.kernel_ahci`, `wsm.kernel_hw`: SATA ([K6-AHCI](K6-AHCI.md)); `wsm_nvme`, `wsm.kernel_nvme`: NVMe ([K6-NVME](K6-NVME.md)).

Відмова на старті друкує в COM1 `WSM-K0 FRAME status=fail code=N`: `1` нема придатного framebuffer, `2` GOP-поверхня не пройшла перевірку, `3` екран менший за логічне полотно, `4` UEFI передав режим, відмінний від точного 1920x1080.

## Походження

Upstream inputs зафіксовані на `f5b78005d448d91bb3f1e3688e49cd47bc49ea88`.

- `kernel/src/wsm.entry.pas`: вхід ядра на вбудованому асемблері FPC (механізм `wsm-os-lisp/src/entry.s`); `wsm.serial.pas`: порт COM1.
- розкладка в `kernel/tools/wsm_link.lpr`: `wsm-os-lisp/src/linker.ld`.
- `kernel/src/wsm.bootinfo.pas`: `wsm-os-lisp/src/wsm.bootinfo.pas`; розширено декодером GOP.
- `kernel/src/wsm.gop_surface.pas`: `wsm-os-lisp/src/wsm.gop_surface.pas`.
- `kernel/src/wsm.desktop.pas`: місток між `ui/src/vy_wm` і GOP ([ONE-WM.md](ONE-WM.md)).
- `kernel/loader/wsm_loader.lpr`: власний UEFI-завантажувач на Pascal; його збирають FPC і `wsm_link --efi` в `kernel/boot/BOOTX64.EFI`. Чужий `bootloader-x86_64-uefi` більше не використовується.
- `kernel/tools/wsm_build.lpr` збирає весь образ однією програмою (FPC, `wsm_link`, `wsm_elf`, `wsm_boot_image`); `kernel/build-uefi-image.sh` лише компілює й запускає її. Мережа для збірки не потрібна.

ABI описано в `docs/TARGET-BOOT-HANDOFF-ABI.md` і `docs/GOP-CONSOLE.md`; зсуви BootInfo виміряні для `bootloader_api 0.11.17`, і наш завантажувач пише саме їх.

## Збірка

`kernel/toolchain.lock` закріплює FPC `x86_64-embedded` за SHA-256 архіву й ревізією. Образ збирає CI:

```sh
FPC_HOST_COMPILER=/path/to/fpc-3.3.1/bin/fpc \
FPC_COMPILER=/path/to/ppcrossx64 FPC_RTL=/path/to/x86_64-embedded/rtl \
  bash kernel/build-uefi-image.sh
bash kernel/run-qemu.sh kernel/out/wsm-k0-uefi.img kernel/out/k0-frame.ppm
```

`run-qemu.sh` порівнює кадр із `ui/expected/kernel-boot.pbm` і перевіряє вікна та введення.
