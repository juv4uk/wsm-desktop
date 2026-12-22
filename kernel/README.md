# Ядро "Вишні"

FPC-ядро, що завантажується з UEFI й одразу показує стіл "Вишні". Рішення: [ADR 0032](../docs/decisions/0032-fpc-kernel.md). Віконна система та сама, що на хості: [одна віконна система](ONE-WM.md). Переривання й введення: [K1](K1-INPUT.md). Диски VirtIO в QEMU: [K6](K6-VIRTIO-BLK.md). Диски SATA (AHCI), лише читання: [K6-AHCI](K6-AHCI.md). Диски NVMe, лише читання: [K6-NVME](K6-NVME.md). Вікно "Диски": [K6-DISKS](K6-DISKS.md).

## Запуск у QEMU (Windows)

```powershell
powershell -File kernel\run-qemu.ps1
```

Типово QEMU використовує GOP EDID 1920x1080 (Full HD), SATA й NVMe з порожніми дисками та мишу без захоплення. Іншу фізичну роздільну здатність ядро не приймає. `-FullScreen` на весь екран, `-Usb` для USB-вводу (ядро його ще не чує), `-Plain` для малої простої машини, `-Update` для свіжого образу з CI. Що QEMU повторити не вміє, описано на початку скрипта.

## Стан

Перевіряється в OVMF/QEMU на кожну зміну. Перший фізичний UEFI boot власник підтвердив 20.12.2026 на Gigabyte H170 Gaming 3: Вишня показала базову GOP-поверхню (`H170-OBSERVED`). Це не є доказом фізичного режиму 1920x1080 або повної роботи пристроїв. QEMU-приймальня тепер вимагає рівно 1920x1080 і відмовляє на іншій геометрії; фізичний Full HD acceptance ще має виконати власник. Поточний реєстр доказів: [функціональний паритет Guix → Вишня](../docs/NATIVE-KERNEL-PARITY.md).

- для QEMU налаштовано GOP EDID 1920x1080, а kernel/CI guard вимагає саме таку геометрію; до проходження нового workflow це ще gate, а не завершений QEMU-FUNCTIONAL доказ; базовий K0/K1 acceptance перевіряє купу, таймер, PS/2 і звіт CPU/пам'яті/ACPI/PCI;
- є: стіл зі значками й меню, вікна, клавіатурні скорочення (той самий `vy_core`, що на хості);
- є лише в QEMU: VirtIO-диск (сектор 0: читання, а на scratch-диску запис), див. [K6](K6-VIRTIO-BLK.md); рядок про нього є на сторінці "Система";
- є лише в QEMU: SATA (AHCI), лише читання: на віртуальній машині `IDENTIFY` і сектор 0, на фізичній лише огляд регістрів, див. [K6-AHCI](K6-AHCI.md); рядок про нього теж на сторінці "Система";
- є лише в QEMU: NVMe, лише читання: на віртуальній машині `Identify` і сектор 0, на фізичній лише огляд регістрів, див. [K6-NVME](K6-NVME.md); рядок про нього теж на сторінці "Система";
- не реалізовано або не доведено наскрізно: USB HID, нативна мережа, звук, монтування файлової системи й постійне сховище, встановлення та recovery; налаштування не переживають перезапуск.

## Будова

- `wsm.entry`: `_start` на вбудованому асемблері, власний стек 1 МіБ, головний цикл подій.
- `wsm_kernel.lpr`: корінь збірки; `wsm.rtlboot`, `wsm.runtime`, `wsm.kheap` готують RTL і купу.
- `wsm.bootinfo`, `wsm.gop_surface`: читання BootInfo й малювання; хибна геометрія відхиляється.
- `wsm.desktop`: місток між `vy_wm` і екраном; кадр 960x540 збільшується в ціле число разів.
- `wsm.kernel_irq`, `wsm.input`, `wsm.kernel_input`, `wsm.vmmouse`: переривання й введення.
- `wsm.cpu`, `wsm.memmap`, `wsm.pci`, `wsm.acpi`, `wsm.hwreport`: що за залізо ([ADR 0033](../docs/decisions/0033-hardware-oriented-system.md)).
- `wsm_block`, `wsm_dma*`, `wsm_pci_*`, `wsm_virtio_*`, `wsm_mmio_map`, `wsm_block_info`, `wsm.kernel_virtio`: блоки, PCI, DMA і VirtIO-диск ([K6](K6-VIRTIO-BLK.md)); `wsm_ahci`, `wsm.kernel_ahci`, `wsm.kernel_hw`: SATA ([K6-AHCI](K6-AHCI.md)); `wsm_nvme`, `wsm.kernel_nvme`: NVMe ([K6-NVME](K6-NVME.md)).

Відмова на старті друкує в COM1 `WSM-K0 FRAME status=fail code=N`: `1` нема придатного framebuffer, `2` GOP-поверхня не пройшла перевірку, `3` екран менший за логічне полотно, `4` UEFI не передав рівно 1920x1080.

## Походження

Upstream inputs зафіксовані на `f5b78005d448d91bb3f1e3688e49cd47bc49ea88`.

- `kernel/src/wsm.entry.pas`: вхід ядра на вбудованому асемблері FPC (механізм `wsm-os-lisp/src/entry.s`); `wsm.serial.pas`: порт COM1.
- `kernel/src/linker.ld`: `wsm-os-lisp/src/linker.ld`.
- `kernel/src/wsm.bootinfo.pas`: `wsm-os-lisp/src/wsm.bootinfo.pas`; розширено декодером GOP.
- `kernel/src/wsm.gop_surface.pas`: `wsm-os-lisp/src/wsm.gop_surface.pas`.
- `kernel/src/wsm.desktop.pas`: місток між `ui/src/vy_wm` і GOP ([ONE-WM.md](ONE-WM.md)).
- `kernel/fetch-bootloader.sh` отримує `artifacts/bootx64.efi` (blob SHA `6178ad2aec669fa0727552c37c5bd16d7fa81ef4`) та `src/bootloader-config.bin` (blob SHA `3eec812997bbd748b9fb8ae5dd9694985f32181b`) після перевірки Git blob ID.
- `kernel/tools/wsm_boot_config.lpr` (native FPC 3.3.1) створює WSM BootConfig із незмінного 133-байтового шаблону: тільки minimum framebuffer width/height стають 1920/1080. Результат має pinned Git blob SHA `3fd90484f01ed0840f248392cc6028a2c06f811b`; ядро вбудовує саме його й побайтно звіряє `.bootloader-config` після link. Pinned `BOOTX64.EFI` не перебудовується й не патчиться; upstream minimum-поля є нижньою межею, тому ядро окремо перевіряє фактичний `BootInfo` і зупиняється, якщо розмір не рівно 1920x1080.
- Після link `.bootloader-config` витягується з готового ELF, перевіряється розмір `133` байти й виконується побайтове порівняння з pinned config; завантаження файлу саме по собі не вважається доказом.

ABI описано в `docs/TARGET-BOOT-HANDOFF-ABI.md` і `docs/GOP-CONSOLE.md`; framebuffer layout виміряний для `bootloader_api 0.11.17`.

## Збірка

`kernel/toolchain.lock` закріплює FPC `x86_64-embedded` за SHA-256 архіву й ревізією. Образ збирає CI:

```sh
FPC_HOST_COMPILER=/path/to/fpc-3.3.1/bin/fpc \
FPC_COMPILER=/path/to/ppcrossx64 FPC_RTL=/path/to/x86_64-embedded/rtl \
  bash kernel/build-uefi-image.sh
bash kernel/run-qemu.sh kernel/out/wsm-k0-uefi.img kernel/out/k0-frame.ppm
```

`run-qemu.sh` порівнює кадр із `ui/expected/kernel-boot.pbm` і перевіряє вікна та введення.
