# Ядро «Вишні»

FPC-ядро, що завантажується з UEFI й одразу показує стіл «Вишні». Рішення: [ADR 0032](../docs/decisions/0032-fpc-kernel.md). Віконна система та сама, що на хості: [одна віконна система](ONE-WM.md). Переривання й введення: [K1](K1-INPUT.md).

## Запуск у QEMU (Windows)

```powershell
powershell -File kernel\run-qemu.ps1
```

Типово QEMU наближено до машини власника: 960×540, SATA й NVMe з порожніми дисками, миша без захоплення. `-FullScreen` на весь екран, `-Usb` для USB-вводу (ядро його ще не чує), `-Plain` для малої простої машини, `-Update` для свіжого образу з CI. Що QEMU повторити не вміє, описано на початку скрипта.

## Стан

Перевіряється в OVMF/QEMU на кожну зміну; на фізичному залізі не запускалось.

- є: GOP, власна купа, таймер 1000 Гц, PS/2 і абсолютна миша (`vmmouse`), звіт CPU/пам'яті/ACPI/PCI;
- є: стіл зі значками й меню, вікна, клавіатурні скорочення (той самий `vy_core`, що на хості);
- нема: USB, дисків, мережі, звуку, тому вікна показують «немає» замість даних; налаштування не переживають перезапуск.

## Будова

- `wsm.entry`: `_start` на вбудованому асемблері, власний стек 1 МіБ, головний цикл подій.
- `wsm_kernel.lpr`: корінь збірки; `wsm.rtlboot`, `wsm.runtime`, `wsm.kheap` готують RTL і купу.
- `wsm.bootinfo`, `wsm.gop_surface`: читання BootInfo й малювання; хибна геометрія відхиляється.
- `wsm.desktop`: місток між `vy_wm` і екраном; кадр 960×540 збільшується в ціле число разів.
- `wsm.kernel_irq`, `wsm.input`, `wsm.kernel_input`, `wsm.vmmouse`: переривання й введення.
- `wsm.cpu`, `wsm.memmap`, `wsm.pci`, `wsm.acpi`, `wsm.hwreport`: що за залізо ([ADR 0033](../docs/decisions/0033-hardware-oriented-system.md)).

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

`kernel/toolchain.lock` закріплює FPC `x86_64-embedded` за SHA-256 архіву й ревізією. Оркестрація образу — програма Free Pascal `tools/pascal/wsm_build_uefi_image.pas`; `kernel/build-uefi-image.sh` лишився сумісною точкою входу й лише передає керування FPC-драйверу. Зовнішні linker/GPT/FAT tools поки викликаються як окремі argv-процеси (етап 1 ADR 0032).

Спочатку зберіть і перевірте host-драйвер звичайним FPC, потім передайте йому закріплений embedded compiler і RTL:

```sh
make -C tools/pascal FPC=fpc wsm-build-uefi-image-selftest
FPC_COMPILER=/path/to/ppcrossx64 FPC_RTL=/path/to/x86_64-embedded/rtl \
  bash kernel/build-uefi-image.sh
bash kernel/run-qemu.sh kernel/out/wsm-k0-uefi.img kernel/out/k0-frame.ppm
```

`kernel/build-uefi-image.reference.sh` — frozen shell reference для CI. CI будує обидва образи, порівнює повні 16 MiB файли байт у байт і лише після тотожності завантажує результат FPC-драйвера в QEMU. `run-qemu.sh` порівнює кадр із `ui/expected/kernel-boot.pbm` і перевіряє вікна та введення.
