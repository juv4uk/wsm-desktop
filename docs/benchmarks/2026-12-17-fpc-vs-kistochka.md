<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

# Бенчмарк: FPC і «Кісточка» (2026-12-17)

Локальний замір часу компіляції/parse та розміру виходу на одному ПК. Це **не** рівне порівняння «компілятор проти компілятора»: Кісточка реалізує мале підмножина ObjFPC і простий ELF64-codegen, а FPC виконує повну компіляцію, оптимізацію, RTL і лінкування.

## Середовище

- ОС: Windows (win32 shell), PowerShell `Measure-Command`.
- FPC: `C:\fpcupdeluxe\fpc\bin\x86_64-win64\fpc.exe`, Free Pascal `3.3.1-22571-g05ffd7e44b-dirty [2026/12/10] for x86_64` (Win64).
- Кісточка: зібрана з `tools/pascal/kistochka/kistochka.lpr` тим самим FPC (`-Mobjfpc -Sh -O2 -CX -XX -Xs -Futools/pascal/kistochka`).
- Розмір бінарника Кісточки (лінкований FPC): 81 264 B code / 2 340 B data (звіт лінкера FPC), файл `kistochka.exe` 102 912 B.

## Методика

- Корпус: `tools/pascal/kistochka/compat/codegen/*.pas`, 8 програм (без `refuse_*`), які є спільним сумісним fixture для frontend/codegen Кісточки.
- Кісточка: `kistochka -o out.k.exe file.pas` (parse + codegen у ELF64).
- FPC: `fpc -Mobjfpc -Sh -O2 -FU<dir> -FE<dir> -oout.fpc.exe file.pas` (компіляція + лінк у Windows PE).
- Для кожного файлу 5 прогонів після прогріву; наведено середнє. Перший холодний прогін давав викид (наприклад `arithmetic` ~808 ms для Кісточки), тому його не включено в середнє.
- Окремо виміряно parse-only Кісточки (`kistochka file.pas` без `-o`).
- Код виходу ELF від Кісточки на Windows не запускався (інший формат). У репозиторії є `tools/pascal/kistochka/tests/codegen.sh`, який порівнює exit-code з FPC у сумісному середовищі.

## Результати: compile/codegen

| Файл | Кісточка parse+codegen | FPC compile+link | FPC/Кісточка | Вихід Кісточки (ELF) | Вихід FPC (PE) |
|---|---:|---:|---:|---:|---:|
| `arithmetic.pas` | 19.5 ms | 95.6 ms | 4.90x | 1 029 B | 55 296 B |
| `branches.pas` | 19.0 ms | 95.6 ms | 5.03x | 503 B | 55 296 B |
| `divide_by_zero.pas` | 23.2 ms | 101.6 ms | 4.38x | 236 B | 54 784 B |
| `functions.pas` | 19.7 ms | 107.0 ms | 5.43x | 1 651 B | 55 296 B |
| `loops.pas` | 19.0 ms | 101.5 ms | 5.34x | 640 B | 55 296 B |
| `nested_calls.pas` | 18.9 ms | 100.5 ms | 5.32x | 621 B | 55 296 B |
| `procedures.pas` | 18.7 ms | 97.7 ms | 5.22x | 1 094 B | 55 296 B |
| `wide_compare.pas` | 18.6 ms | 96.1 ms | 5.17x | 433 B | 55 296 B |

## Результати: parse-only Кісточки

| Файл | parse | parse+codegen |
|---|---:|---:|
| `arithmetic.pas` | 21.1 ms | 21.4 ms |
| `branches.pas` | 17.2 ms | 17.3 ms |
| `divide_by_zero.pas` | 17.5 ms | 17.9 ms |
| `functions.pas` | 17.1 ms | 18.1 ms |
| `loops.pas` | 17.4 ms | 17.8 ms |
| `nested_calls.pas` | 20.5 ms | 18.5 ms |
| `procedures.pas` | 17.0 ms | 18.4 ms |
| `wide_compare.pas` | 16.5 ms | 17.0 ms |

## Результати: parse реальних kernel-модулів (лише Кісточка)

| Файл | Середній час (10 прогонів) |
|---|---:|
| `kernel/src/wsm.memmap.pas` | 19.6 ms |
| `kernel/src/wsm.rtc.pas` | 18.4 ms |

## Розмір/пам'ять системи «Вишня» (локальні артефакти)

Ці числа взяті з локальних артефактів/коду станом на 2026-12-17; це не профіль runtime на фізичному залізі.

| Артефакт / параметр | Значення | Джерело |
|---|---:|---|
| UEFI образ `kernel/out/wsm-k0-uefi.img` | 16 777 216 B (16 MiB) | локальний файл (GPT/FAT образ) |
| PE image size ядра (SizeOfImage) | 188 416 B (~184 KiB) | PE header образу |
| Raw секції ядра | 169 984 B (~166 KiB) | PE sections |
| Ненульові байти в 16 MiB образі | ~2 004 843 B (~1.91 MiB) | підрахунок по образу |
| RAM QEMU (`run-qemu.sh`) | 128 MiB | `kernel/run-qemu.sh` (`-m 128M`) |
| Стек ядра | 1 MiB | `kernel/src/wsm.entry.pas` (`StackBytes = 1024*1024`) |
| Heap ядра (статичний) | 16 MiB | `kernel/src/wsm.rtlboot.pas` (`HeapBytes = 16*1024*1024`) |
| Логічний 1bpp кадр 960×540 | 64 800 B (~63.3 KiB) | `ui/src/vy_scene.pas`, `ui/src/vy_frame.pas` |
| GOP framebuffer 960×540@32bpp (оцінка) | 2 073 600 B (~1.98 MiB) | обчислення; реальний режим задає GOP |
| Host UI `ui/build/ws.exe` (Windows) | 198 656 B (194 KiB) | локальний файл |
| Джерела `ui/src` | ~1.69 MB (100 файлів) | локальний підрахунок |
| Джерела `kernel/src` | ~115 KB (22 файли) | локальний підрахунок |

## Обмеження

- Wall-clock на малих входах включає старт процесу; числа залежать від ПК/ОС/антивірусу/кешу.
- Кісточка не покриває повний ObjFPC/FPC; вона швидша/менша на цьому корпусі, бо робить значно менше роботи.
- Розмір PE від FPC включає RTL/runtime для Windows; ELF від Кісточки — мінімальний вихід без RTL. Це не пряме порівняння формату.
- RAM ядра наведено як статичні/конфігураційні межі з коду та QEMU; динамічне фактичне споживання heap не профілювалось.
- Реальний RSS/working set `ws.exe` на Windows/Linux не вимірювався.
