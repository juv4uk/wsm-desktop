# Ядро ~Вишн╕~

FPC-ядро, що завантажу╓ться з UEFI й одразу показу╓ ст╕л ~Вишн╕~. Р╕шення: [ADR 0032](../docs/decisions/0032-fpc-kernel.md). В╕конна система та сама, що на хост╕: [одна в╕конна система](ONE-WM.md). Переривання й введення: [K1](K1-INPUT.md). Диски VirtIO в QEMU: [K6](K6-VIRTIO-BLK.md). Диски SATA (AHCI), лише читання: [K6-AHCI](K6-AHCI.md). Диски NVMe, лише читання: [K6-NVME](K6-NVME.md). В╕кно ~Диски~: [K6-DISKS](K6-DISKS.md).

## Запуск у QEMU (Windows)

```powershell
powershell -File kernel\run-qemu.ps1
```

Типово QEMU наближено до машини власника: 960x540, SATA й NVMe з порожн╕ми дисками, миша без захоплення. `-FullScreen` на весь екран, `-Usb` для USB-вводу (ядро його ще не чу╓), `-Plain` для мало╖ просто╖ машини, `-Update` для св╕жого образу з CI. Що QEMU повторити не вм╕╓, описано на початку скрипта.

## Стан

Перев╕ря╓ться в OVMF/QEMU на кожну зм╕ну; на ф╕зичному зал╕з╕ не запускалось.

- ╓: GOP, власна купа, таймер 1000 Гц, PS/2 ╕ абсолютна миша (`vmmouse`), зв╕т CPU/пам'ят╕/ACPI/PCI;
- ╓: ст╕л з╕ значками й меню, в╕кна, клав╕атурн╕ скорочення (той самий `vy_core`, що на хост╕);
- ╓ лише в QEMU: VirtIO-диск (сектор 0: читання, а на scratch-диску запис), див. [K6](K6-VIRTIO-BLK.md); рядок про нього ╓ на стор╕нц╕ ~Система~;
- ╓ лише в QEMU: SATA (AHCI), лише читання: на в╕ртуальн╕й машин╕ `IDENTIFY` ╕ сектор 0, на ф╕зичн╕й лише огляд рег╕стр╕в, див. [K6-AHCI](K6-AHCI.md); рядок про нього теж на стор╕нц╕ ~Система~;
- ╓ лише в QEMU: NVMe, лише читання: на в╕ртуальн╕й машин╕ `Identify` ╕ сектор 0, на ф╕зичн╕й лише огляд рег╕стр╕в, див. [K6-NVME](K6-NVME.md); рядок про нього теж на стор╕нц╕ ~Система~;
- нема: USB, читання ф╕зичних диск╕в (NVMe ╕ AHCI лише огляд), мереж╕, звуку, тому в╕кна показують ~нема╓~ зам╕сть даних; налаштування не переживають перезапуск.

## Будова

- `wsm.entry`: `_start` на вбудованому асемблер╕, власний стек 1 М╕Б, головний цикл под╕й.
- `wsm_kernel.lpr`: кор╕нь зб╕рки; `wsm.rtlboot`, `wsm.runtime`, `wsm.kheap` готують RTL ╕ купу.
- `wsm.bootinfo`, `wsm.gop_surface`: читання BootInfo й малювання; хибна геометр╕я в╕дхиля╓ться.
- `wsm.desktop`: м╕сток м╕ж `vy_wm` ╕ екраном; кадр 960x540 зб╕льшу╓ться в ц╕ле число раз╕в.
- `wsm.kernel_irq`, `wsm.input`, `wsm.kernel_input`, `wsm.vmmouse`: переривання й введення.
- `wsm.cpu`, `wsm.memmap`, `wsm.pci`, `wsm.acpi`, `wsm.hwreport`: що за зал╕зо ([ADR 0033](../docs/decisions/0033-hardware-oriented-system.md)).
- `wsm_block`, `wsm_dma*`, `wsm_pci_*`, `wsm_virtio_*`, `wsm_mmio_map`, `wsm_block_info`, `wsm.kernel_virtio`: блоки, PCI, DMA ╕ VirtIO-диск ([K6](K6-VIRTIO-BLK.md)); `wsm_ahci`, `wsm.kernel_ahci`, `wsm.kernel_hw`: SATA ([K6-AHCI](K6-AHCI.md)); `wsm_nvme`, `wsm.kernel_nvme`: NVMe ([K6-NVME](K6-NVME.md)).

В╕дмова на старт╕ друку╓ в COM1 `WSM-K0 FRAME status=fail code=N`: `1` нема придатного framebuffer, `2` GOP-поверхня не пройшла перев╕рку, `3` екран менший за 960x540.

## Походження

Upstream inputs заф╕ксован╕ на `f5b78005d448d91bb3f1e3688e49cd47bc49ea88`.

- `kernel/src/wsm.entry.pas`: вх╕д ядра на вбудованому асемблер╕ FPC (механ╕зм `wsm-os-lisp/src/entry.s`); `wsm.serial.pas`: порт COM1.
- `kernel/src/linker.ld`: `wsm-os-lisp/src/linker.ld`.
- `kernel/src/wsm.bootinfo.pas`: `wsm-os-lisp/src/wsm.bootinfo.pas`; розширено декодером GOP.
- `kernel/src/wsm.gop_surface.pas`: `wsm-os-lisp/src/wsm.gop_surface.pas`.
- `kernel/src/wsm.desktop.pas`: м╕сток м╕ж `ui/src/vy_wm` ╕ GOP ([ONE-WM.md](ONE-WM.md)).
- `kernel/fetch-bootloader.sh` отриму╓ `artifacts/bootx64.efi` (blob SHA `6178ad2aec669fa0727552c37c5bd16d7fa81ef4`) та `src/bootloader-config.bin` (blob SHA `3eec812997bbd748b9fb8ae5dd9694985f32181b`) п╕сля перев╕рки Git blob ID.
- П╕сля link `.bootloader-config` витягу╓ться з готового ELF, перев╕ря╓ться розм╕р `133` байти й викону╓ться побайтове пор╕вняння з pinned config; завантаження файлу саме по соб╕ не вважа╓ться доказом.

ABI описано в `docs/TARGET-BOOT-HANDOFF-ABI.md` ╕ `docs/GOP-CONSOLE.md`; framebuffer layout вим╕ряний для `bootloader_api 0.11.17`.

## Зб╕рка

`kernel/toolchain.lock` закр╕плю╓ FPC `x86_64-embedded` за SHA-256 арх╕ву й рев╕з╕╓ю. Образ збира╓ CI:

```sh
FPC_COMPILER=/path/to/ppcrossx64 FPC_RTL=/path/to/x86_64-embedded/rtl \
  bash kernel/build-uefi-image.sh
bash kernel/run-qemu.sh kernel/out/wsm-k0-uefi.img kernel/out/k0-frame.ppm
```

`run-qemu.sh` пор╕вню╓ кадр ╕з `ui/expected/kernel-boot.pbm` ╕ перев╕ря╓ в╕кна та введення.
