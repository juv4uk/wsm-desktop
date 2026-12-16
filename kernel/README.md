# Ядро «Вишні»

FPC-ядро, що завантажується з UEFI й одразу показує стіл «Вишні». Рішення: [ADR 0032](../docs/decisions/0032-fpc-kernel.md). Віконна система та сама, що на хості: [одна віконна система](ONE-WM.md). Переривання й введення: [K1](K1-INPUT.md). Диски VirtIO в QEMU: [K6](K6-VIRTIO-BLK.md). Диски SATA (AHCI), лише читання: [K6-AHCI](K6-AHCI.md). Диски NVMe, лише читання: [K6-NVME](K6-NVME.md). Вікно «Диски»: [K6-DISKS](K6-DISKS.md).

## Запуск у QEMU (Windows)

```powershell
powershell -File kernel\run-qemu.ps1
```

Типово QEMU наближено до машини власника: 960×540, SATA й NVMe з порожніми дисками, миша без захоплення. `-FullScreen` на весь екран, `-Usb` для USB-вводу (ядро його ще не чує), `-Plain` для малої простої машини, `-Update` для свіжого образу з CI. Що QEMU повторити не вміє, описано на початку скрипта.

## Стан

Перевіряється в OVMF/QEMU на кожну зміну; на фізичному залізі не запускалось.

- є: GOP, власна купа, таймер 1000 Гц, PS/2 і абсолютна миша (`vmmouse`), звіт CPU/пам'яті/ACPI/PCI;
- є: стіл зі значками й меню, вікна, клавіатурні скорочення (той самий `vy_core`, що на хості);
- є лише в QEMU: VirtIO-диск (сектор 0: читання, а на scratch-диску запис), див. [K6](K6-VIRTIO-BLK.md); рядок про нього є на сторінці «Система»;
- є лише в QEMU: SATA (AHCI), лише читання: на віртуальній машині `IDENTIFY` і сектор 0, на фізичній лише огляд регістрів, див. [K6-AHCI](K6-AHCI.md); рядок про нього теж на сторінці «Система»;
- є лише в QEMU: NVMe, лише читання: на віртуальній машині `Identify` і сектор 0, на фізичній лише огляд регістрів, див. [K6-NVME](K6-NVME.md); рядок про нього теж на сторінці «Система»;
- нема: USB, читання фізичних дисків (NVMe і AHCI лише огляд), мережі, звуку, тому вікна показують «немає» замість даних; налаштування не переживають перезапуск.

## Будова

- `wsm.entry`: `_start` на вбудованому асемблері, власний стек 1 МіБ, головний цикл подій.
- `wsm_kernel.lpr`: корінь збірки; `wsm.rtlboot`, `wsm.runtime`, `wsm.kheap` готують RTL і купу.
- `wsm.bootinfo`, `wsm.gop_surface`: читання BootInfo й малювання; хибна геометрія відхиляється.
- `wsm.desktop`: місток між `vy_wm` і екраном; кадр 960×540 збільшується в ціле число разів.
- `wsm.kernel_irq`, `wsm.input`, `wsm.kernel_input`, `wsm.vmmouse`: переривання й введення.
- `wsm.cpu`, `wsm.memmap`, `wsm.pci`, `wsm.acpi`, `wsm.hwreport`: що за залізо ([ADR 0033](../docs/decisions/0033-hardware-oriented-system.md)).
- `wsm_block`, `wsm_dma*`, `wsm_pci_*`, `wsm_virtio_*`, `wsm_mmio_map`, `wsm_block_info`, `wsm.kernel_virtio`: блоки, PCI, DMA і VirtIO-диск ([K6](K6-VIRTIO-BLK.md)); `wsm_ahci`, `wsm.kernel_ahci`, `wsm.kernel_hw`: SATA ([K6-AHCI](K6-AHCI.md)); `wsm_nvme`, `wsm.kernel_nvme`: NVMe ([K6-NVME](K6-NVME.md)).

Відмова на старті друкує в COM1 `WSM-K0 FRAME status=fail code=N`: `1` нема придатного framebuffer, `2` GOP-поверхня не пройшла перевірку, `3` екран менший за 960×540.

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
make -C kernel FPC=fpc selftest
make -C kernel FPC_COMPILER=/path/to/ppcrossx64 FPC_RTL=/path/to/x86_64-embedded/rtl \
  OUT=kernel/out image
bash kernel/run-qemu.sh kernel/out/wsm-k0-uefi.img kernel/out/k0-frame.ppm
```

Етап 1 #1468: `kernel/build_uefi_image.pas` — єдиний FPC-оркестратор. Він
передає зовнішнім інструментам окремі argv-аргументи через `TProcess` (без
shell-команд), сам формує `bootloader_config.inc` і читає FPC link response.
На цьому етапі GPT/FAT, linker, objcopy та fetch helper іще залишаються зовнішніми.
CI порівнює образ FPC-збирача байт у байт із попереднім shell-скриптом; QEMU
завантажує саме FPC-результат.

`run-qemu.sh` порівнює кадр із `ui/expected/kernel-boot.pbm` і перевіряє вікна та введення.
