# Ядро "Вишні"

FPC-ядро, що завантажується з UEFI й одразу показує стіл "Вишні". Рішення: [ADR 0032](../docs/decisions/0032-fpc-kernel.md). Віконна система та сама, що на хості: [одна віконна система](ONE-WM.md). Переривання й введення: [K1](K1-INPUT.md). Диски VirtIO в QEMU: [K6](K6-VIRTIO-BLK.md). Диски SATA (AHCI), лише читання: [K6-AHCI](K6-AHCI.md). Диски NVMe, лише читання: [K6-NVME](K6-NVME.md). Вікно "Диски": [K6-DISKS](K6-DISKS.md).

## Запуск у QEMU (Windows)

```powershell
powershell -File kernel\run-qemu.ps1
```

Типово QEMU наближено до машини власника: 960x540, SATA й NVMe з порожніми дисками, миша без захоплення. `-FullScreen` на весь екран, `-Usb` для USB-вводу (ядро його ще не чує), `-Plain` для малої простої машини, `-Update` для свіжого образу з CI. Що QEMU повторити не вміє, описано на початку скрипта.

## Стан

Ядро перевіряється в OVMF/QEMU. 20 грудня 2026 року власник підтвердив один запуск Вишні на фізичній Gigabyte H170 Gaming 3 із показом графічного інтерфейсу (H170-OBSERVED). Це ще не функціональне приймання пристроїв: точний SHA образу та журнал того запуску не зафіксовані. Див. [запис першого фізичного запуску](../docs/hardware/PHYSICAL-BOOT-2026-12-20.md). Фізична зміна роздільної здатності досі не працює.

- є в QEMU: GOP framebuffer, власна купа, таймер близько 1000 Гц, PS/2-введення та базовий робочий стіл; окреме функціональне приймання цих пристроїв на фізичній H170 не проводилося;
- логічне полотно має QEMU-перевірки зміни, підтвердження й автоматичного відкату (PR [#2824](https://github.com/juv4uk/wsm-desktop/pull/2824)); це не перемикання фізичного GOP-режиму монітора;
- VMMouse тепер опитується незалежно від наявності PS/2-подій у циклі, але окремий наскрізний доказ абсолютного руху та фізичний тест ще потрібні;
- є лише в QEMU: VirtIO-диск — читання й запис сектору 0 на тимчасовому scratch-образі з flush/readback, див. [K6](K6-VIRTIO-BLK.md);
- є лише в QEMU: SATA (AHCI) і NVMe — виявлення, Identify та читання на тимчасових QEMU-образах; фізичні пристрої не проходили функціональне читання/запис;
- нема: функціонального USB HID, нативної мережі й звуку, монтування файлової системи та постійного `/bazar`; налаштування не переживають перезапуск.

## Будова

- `wsm.entry`: `_start` на вбудованому асемблері, власний стек 1 МіБ, головний цикл подій.
- `wsm_kernel.lpr`: корінь збірки; `wsm.rtlboot`, `wsm.runtime`, `wsm.kheap` готують RTL і купу.
- `wsm.bootinfo`, `wsm.gop_surface`: читання BootInfo й малювання; хибна геометрія відхиляється.
- `wsm.desktop`: місток між `vy_wm` і екраном; кадр 960x540 збільшується в ціле число разів.
- `wsm.kernel_irq`, `wsm.input`, `wsm.kernel_input`, `wsm.vmmouse`: переривання й введення.
- `wsm.cpu`, `wsm.memmap`, `wsm.pci`, `wsm.acpi`, `wsm.hwreport`: що за залізо ([ADR 0033](../docs/decisions/0033-hardware-oriented-system.md)).
- `wsm_block`, `wsm_dma*`, `wsm_pci_*`, `wsm_virtio_*`, `wsm_mmio_map`, `wsm_block_info`, `wsm.kernel_virtio`: блоки, PCI, DMA і VirtIO-диск ([K6](K6-VIRTIO-BLK.md)); `wsm_ahci`, `wsm.kernel_ahci`, `wsm.kernel_hw`: SATA ([K6-AHCI](K6-AHCI.md)); `wsm_nvme`, `wsm.kernel_nvme`: NVMe ([K6-NVME](K6-NVME.md)).

Відмова на старті друкує в COM1 `WSM-K0 FRAME status=fail code=N`: `1` нема придатного framebuffer, `2` GOP-поверхня не пройшла перевірку, `3` екран менший за 960x540.

## Походження

Upstream inputs зафіксовані на `f5b78005d448d91bb3f1e3688e49cd47bc49ea88`.

- `kernel/src/wsm.entry.pas`: вхід ядра на вбудованому асемблері FPC (механізм `wsm-os-lisp/src/entry.s`); `wsm.serial.pas`: порт COM1.
- `kernel/src/linker.ld`: `wsm-os-lisp/src/linker.ld`.
- `kernel/src/wsm.bootinfo.pas`: `wsm-os-lisp/src/wsm.bootinfo.pas`; розширено декодером GOP.
- `kernel/src/wsm.gop_surface.pas`: `wsm-os-lisp/src/wsm.gop_surface.pas`.
- `kernel/src/wsm.desktop.pas`: місток між `ui/src/vy_wm` і GOP ([ONE-WM.md](ONE-WM.md)).
- `kernel/fetch-bootloader.sh` отримує `artifacts/bootx64.efi` (blob SHA `6178ad2aec669fa0727552c37c5bd16d7fa81ef4`) та `src/bootloader-config.bin` (blob SHA `3eec812997bbd748b9fb8ae5dd9694985f32181b`) після перевірки Git blob ID.
- Після link `.bootloader-config` витягується з готового ELF, перевіряється розмір `133` байти й виконується побайтове порівняння з pinned config; завантаження файлу саме по собі не вважається доказом.

ABI описано в `docs/TARGET-BOOT-HANDOFF-ABI.md` і `docs/GOP-CONSOLE.md`; framebuffer layout виміряний для `bootloader_api 0.11.17`.

## Збірка

`kernel/toolchain.lock` закріплює FPC `x86_64-embedded` за SHA-256 архіву й ревізією. Образ збирає CI:

```sh
FPC_COMPILER=/path/to/ppcrossx64 FPC_RTL=/path/to/x86_64-embedded/rtl \
  bash kernel/build-uefi-image.sh
bash kernel/run-qemu.sh kernel/out/wsm-k0-uefi.img kernel/out/k0-frame.ppm
```

`run-qemu.sh` порівнює кадр із `ui/expected/kernel-boot.pbm` і перевіряє вікна та введення.
