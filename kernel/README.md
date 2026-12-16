# K0: власний UEFI/FPC кадр Вишні

> K2 додає мінімальну віконну взаємодію на K1: [K2 — вікна Вишні](K2-WINDOWS.md). Це freestanding-підмножина фокусу, перетягування й закриття, не повний перенос `vy_wm`.

> Наступний шар — [K1: IDT, таймер і PS/2-введення](K1-INPUT.md). Переривання реалізовані в FPC asm-блоках; окремого IRQ `.s`-файлу немає.

Запуск у QEMU на Windows: `powershell -File kernel\run-qemu.ps1` (`-Update` бере свіжий образ з CI).

Конфігурація, близька до машини власника: `powershell -File kernel\run-qemu.ps1 -H170` (`-Ps2`, щоб друкувати: драйвера USB ще нема). Що QEMU повторити не вміє, описано на початку скрипта.

**Стан:** реалізація K0 у Draft; компіляція та QEMU screendump мають бути доведені exact-head GitHub Actions. Фізичний hardware pass не заявляється.

## Цей зріз

- UEFI bootloader 0.11.17 передає `&BootInfo` у `RDI`.
- `wsm.entry` реалізує `_start` усередині FPC UNIT через `assembler; nostackframe`; він переходить на власний 64-КіБ стек, вирівнює його та викликає `KMain`, не припускаючи вирівнювання стека bootloader.
- `wsm.bootinfo` читає лише виміряні поля `BootInfo.framebuffer`; невідомі теги, формат, геометрія, короткий буфер і переповнення відхиляються.
- `wsm.gop_surface` — borrowed view, не драйвер; пам'ять не виділяється й не звільняється.
- `wsm.kernel_frame` відтворює готовий кадр `ui/expected/m4-showcase.pbm` (P4 960×540, Git blob `f5b981026085aed8a526652b726758f1462f0815`), сформований наявним M4 UI (`vy_frame`/`vy_text`); bitmap вбудовується через `.incbin`, тож у kernel немає файлового RTL чи heap. Кадр центрується на білому GOP-полотні.
- QEMU лишається працювати після серійного маркера; CI робить screendump і FPC-верифікатор порівнює кожен RGB-піксель із `ui/expected/m4-showcase.pbm`, включно з білим полем навколо центрованого кадру. Артефакт зберігається.

## Діагностика відмови

`_start` зберігає код `wsm_kernel_draw_frame` у серійному маркері `WSM-K0 FRAME status=fail code=N`. Значення поки однозначні для K0:

| Код | Рівень відмови |
|---:|---|
| `1` | BootInfo не містить допустимого framebuffer або його дескриптор відхилено |
| `2` | GOP surface не пройшла перевірку формату, геометрії, довжини чи адресного діапазону |
| `3` | GOP-режим не вміщує еталон 960×540 або виходить за верхню межу K0 |
| `4` | Не знайдено вбудований PBM bitmap |
| `5` | Горизонтальний span записав не ту кількість пікселів |
| `6` | Очищення GOP-полотна не записало всі пікселі |

Успішний маркер лишається `WSM-K0 FRAME status=ok`; QEMU-перевірка продовжує шукати той самий fail-префікс.

## Походження

Upstream inputs зафіксовані на `f5b78005d448d91bb3f1e3688e49cd47bc49ea88`.

- `kernel/src/wsm.entry.pas`: вхід ядра на вбудованому асемблері FPC (механізм `wsm-os-lisp/src/entry.s`); `wsm.serial.pas`: порт COM1.
- `kernel/src/linker.ld`: `wsm-os-lisp/src/linker.ld`.
- `kernel/src/wsm.bootinfo.pas`: `wsm-os-lisp/src/wsm.bootinfo.pas`; розширено декодером GOP.
- `kernel/src/wsm.gop_surface.pas`: `wsm-os-lisp/src/wsm.gop_surface.pas`.
- `kernel/src/wsm.kernel_frame.pas` і `kernel/src/frame-data.s`: незмінний bitmap із `ui/expected/m4-showcase.pbm`; його еталонний вихід побудовано з `ui/expected/m4-showcase.replay` через чинні `ui/src/vy_frame.pas` і `ui/src/vy_text.pas`.
- `kernel/fetch-bootloader.sh` отримує `artifacts/bootx64.efi` (blob SHA `6178ad2aec669fa0727552c37c5bd16d7fa81ef4`) та `src/bootloader-config.bin` (blob SHA `3eec812997bbd748b9fb8ae5dd9694985f32181b`) після перевірки Git blob ID.
- Після link `.bootloader-config` витягується з готового ELF, перевіряється розмір `133` байти й виконується побайтове порівняння з pinned config; завантаження файлу саме по собі не вважається доказом.

ABI описано в `docs/TARGET-BOOT-HANDOFF-ABI.md` і `docs/GOP-CONSOLE.md`; framebuffer layout виміряний для `bootloader_api 0.11.17`.

## Toolchain і запуск

`kernel/toolchain.lock` закріплює FPC x86_64-embedded snapshot за SHA-256 архіву, source commit і compiler version. PROGRAM startup/exception/threadvar не використовується; no-op RTL stubs не допускаються.

```sh
mkdir -p /tmp/k0-units /tmp/k0-bin
fpc -Mobjfpc -Sh -Fu kernel/src -FU/tmp/k0-units -FE/tmp/k0-bin \
  kernel/tests/wsm_kernel_frame_selftest.lpr
/tmp/k0-bin/wsm_kernel_frame_selftest

FPC_COMPILER=/path/to/ppcrossx64 FPC_RTL=/path/to/x86_64-embedded/rtl \
  bash kernel/build-uefi-image.sh
bash kernel/run-qemu.sh kernel/out/wsm-k0-uefi.img kernel/out/k0-frame.ppm
```

**Межа доказу:** hosted test не доводить UEFI boot; QEMU golden comparison доводить лише точне відтворення цього M4 кадру в OVMF/QEMU. Він не доводить фізичне обладнання, compositor, event loop, повний дисплейний стек або підтримку конкретного GPU-драйвера. K0 ще не є завершеною Вишнею.
