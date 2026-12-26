<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# Перехід активних Pascal-джерел WSM на FPC mode — інвентаризація (#3414)

Знімок: `main@5ec0a8110d0beb415a0aed6c6140439219b3b157`, 26.12.2026.
Це перший крок [#3413](https://github.com/juv4uk/wsm-desktop/issues/3413) і розширення
[#2759](https://github.com/juv4uk/wsm-desktop/issues/2759) на весь активний корпус, а не
лише на Кісточку. Джерела тут не змінені: жодної масової заміни директив, лише перелік,
класифікація й план малих кроків.

## Метод (повторюваний)

- `sh scripts/fpc-mode-inventory.sh` друкує TSV: `шлях`, `розширення`, `вид`
  (`program`/`unit`/`include`), `режим` (`objfpc`/`fpc`/`none`), `область`.
  Знімок на цьому HEAD — `docs/compilers/fpc-mode-inventory.tsv` (831 рядок).
- Режим — перша директива `{$mode …}` **на початку рядка**. Згадка директиви в коментарі
  режимом не вважається: `ui/tests/fpc_mode_hw_provider_selftest.lpr` навмисно без
  директиви і збирається `-Mfpc` (так його шукає `tools/pascal/wsm_pascal_sources.pas`).
- Прапорці збірки — пошук `-Mobjfpc` і `-Mfpc` у `Makefile`, `*.mk`, `*.sh`, `*.ps1`,
  `.github/workflows/*.yml` (окремо від згадок у `*.md`).
- Конструкції — евристика за ключовими словами. Це **не** доказ компіляції: `fpc` у
  цьому середовищі не встановлено, тож кожен файл треба ще скомпілювати `-Mfpc` на
  pinned FPC 3.2.2 і 3.3.1 (див. «План»).

## Зведення

Усього відстежуваних Pascal-файлів (`.pas`, `.pp`, `.lpr`, `.dpr`, `.inc`) — **831**:
556 програм, 263 units, 12 includes (`.inc`).
Режим: **objfpc 611**, **fpc 207**, без директиви 13.

| Область | Файлів | objfpc | fpc | none | програм |
|---|---:|---:|---:|---:|---:|
| kernel, разом | 133 | 131 | 0 | 2 | 61 |
| — `kernel/` (верх) | 39 | 39 | 0 | 0 | 20 |
| — `kernel/src` | 52 | 52 | 0 | 0 | 1 |
| — `kernel/tests` | 35 | 35 | 0 | 0 | 35 |
| — `kernel/tools` | 4 | 4 | 0 | 0 | 4 |
| — `kernel/loader` | 3 | 1 | 0 | 2 | 1 |
| tools, разом | 425 | 213 | 207 | 5 | 351 |
| — `tools/pascal` | 424 | 212 | 207 | 5 | 350 |
| — `tools/fpc-pe` | 1 | 1 | 0 | 0 | 1 |
| ui, разом | 273 | 267 | 0 | 6 | 144 |
| — `ui/src` | 127 | 122 | 0 | 5 | 2 |
| — `ui/tests` | 131 | 130 | 0 | 1 | 131 |
| — `ui/tools` | 11 | 11 | 0 | 0 | 10 |
| — `ui/fp` | 2 | 2 | 0 | 0 | 0 |
| — `ui/fonts` | 2 | 2 | 0 | 0 | 1 |

**Уже в FPC mode** — лише `tools/pascal/kistochka`: 207 файлів — 196 у `compat/`
(185 у `compat/codegen/`), 9 у корені (`kistochka.lpr`, `kistochka_ast.pas`,
`kistochka_codegen.pas`, `kistochka_expression_parser.pas`, `kistochka_kernel_report.pas`,
`kistochka_lexer.pas`, `kistochka_parser.pas`, `kistochka_resolver.pas`,
`kistochka_symbols.pas`) і 2 у `tests/repeat_report/`. Кісточка вже збирається `-Mfpc`
(`tools/pascal/Makefile:20`: `KISTOCHKA_FPCFLAGS ?= -Mfpc -Sh -O2 -vewn -FcUTF8`).
У `tools/pascal/kistochka` лишилось 80 `objfpc` (71 у `compat/` — фікстури, 9 —
selftest-и й `kistochka_att.pas`) і 2 includes без режиму.

**13 файлів без директиви** — це 12 `.inc` (фрагменти, що успадковують режим свого unit:
`kernel/loader/wsm_disks.inc`, `wsm_zond.inc`, `ui/src/vy_cp437.inc`, `vy_icons_data.inc`,
`vy_icons_overrides.inc`, `vy_ornament_data.inc`, `vy_system_icons_data.inc`,
`tools/pascal/bazar_xz_fixtures.inc`, `bazar_xz_makexz.inc`, `wsm_gen_icons_golden.inc`,
`tools/pascal/kistochka/kistochka_codegen_asm.inc`,
`tools/pascal/kistochka/compat/codegen/kernel_include_data.inc`) і один `.lpr` навмисно без
директиви (`ui/tests/fpc_mode_hw_provider_selftest.lpr`). Для `.inc` питання режиму не
стоїть окремо: його задає unit, що їх включає.

**Vendored/стороннього Pascal у корпусі немає**: `third_party/`, `vendor/`, `external/`
не містять відстежуваних `.pas/.pp/.lpr/.inc` (`external/sens` і `external/wsm-lazarus` —
підмодулі). Архівних тек даних окремо не виділено.

## Build- і CI-override'и `-M…`

`-Mobjfpc` — **181 рядок у 29 файлах**; `-Mfpc` — **15 рядків у 6 файлах**.

| Файл | `-Mobjfpc` | `-Mfpc` |
|---|---:|---:|
| `.github/workflows/ui-core.yml` | 74 | 0 |
| `Makefile` | 46 | 0 |
| `.github/workflows/kernel-k5-block.yml` | 14 | 0 |
| `.github/workflows/fpc-wasi-build.yml` | 7 | 0 |
| `scripts/build-bazar-cache.sh` | 4 | 0 |
| `ui/check-fast.ps1` | 4 | 0 |
| `.github/workflows/mcp-server.yml` | 3 | 0 |
| `tools/pascal/Makefile` | 3 | 5 |
| `.github/workflows/bazar-cache.yml`, `fpc-build.yml`, `fpc-package.yml` | по 2 | 0 |
| `scripts/build-fpc-system.sh`, `tests/test-wasi-workflow.sh` | по 2 | 0 |
| `.github/workflows/agent-audit.yml`, `bazar.yml`, `kernel-crash-screen.yml`, `kernel-crashlog.yml`, `kernel-power.yml`, `kernel-watchdog.yml`, `wasm-spilne.yml` | по 1 | 0 |
| `kernel/build-uefi-image.sh`, `scripts/bootstrap-local-fpc.sh`, `scripts/build-fpc-package.sh`, `scripts/check-encoding-tree.sh`, `scripts/check-fpc-warnings.sh`, `tests/test-wasi-float-reachability.sh`, `tools/fpc-pe/Makefile`, `tools/pascal/package_complexity_history.sh`, `ui/Makefile` | по 1 | 0 |
| `.github/workflows/fpc-mode-hw-provider.yml` | 0 | 4 |
| `tools/pascal/kistochka/tests/module_pool_limit.sh` | 0 | 3 |
| `tools/pascal/kistochka/tests/ddc_check_selftest.sh`, `selfbuild_stage_chain.sh`, `source_buffer_lifetime.sh` | 0 | по 1 |

Окремо згадки в `*.md` (15 рядків, не збірка): `docs/FPC-ONLY-BUILD.md`,
`docs/benchmarks/2026-12-17-kistochka-vs-fpc.md`,
`docs/benchmarks/2026-12-18-kistochka-fixture-set.md`,
`docs/performance/KISTOCHKA-BENCHMARKS.md`, `kernel/K6-AHCI.md`, `kernel/K6-DISKS.md`,
`kernel/K6-NVME.md`, `kernel/K6-VIRTIO-BLK.md`, `ui/README.md`.

**Чинний приклад FPC mode вже є**: `.github/workflows/fpc-mode-hw-provider.yml` збирає
`ui/tests/fpc_mode_hw_provider_selftest.lpr` з `-Mfpc` на FPC 3.2.2 і 3.3.1 і запускає
його; `ui/Makefile:13` — `FPCFLAGS ?= -Mobjfpc -Sh -O2 -vewn -Fu../tools/pascal/kistochka`.

## ObjFPC-залежні конструкції — що показав статичний пошук

Сирий підрахунок файлів (з 819 `.pas/.pp/.lpr/.dpr`), які містять ключові слова; це
підказка для порядку робіт, а не класифікація файла:

| Конструкція | Файлів | з них objfpc |
|---|---:|---:|
| `Result` | 450 | 444 |
| `exit(…)` | 259 | 253 |
| `try` (try..except/finally) | 154 | 150 |
| `AnsiString`/`UnicodeString`/`WideString` | 87 | 76 |
| `Default(…)` | 41 | 40 |
| `raise` | 37 | 35 |
| `virtual`/`override`/`abstract` | 23 | 22 |
| `= class` або `class function/procedure/var` | 13 | 13 |
| `property` | 10 | 6 |
| `constructor`/`destructor` | 10 | 9 |
| `for … in` | 5 | 5 |
| `= object` | 2 | 2 |
| `specialize`/`generic` | 1 | 0 |

Що з цього справді заборонено в FPC mode, а що просто збіг ключового слова — треба
встановлювати компіляцією, а не цим пошуком. Класи й віртуальні методи — окрема тема
[#2209](https://github.com/juv4uk/wsm-desktop/issues/2209); їх не можна переписувати
паралельно з ним.

## `Integer` у FPC mode — 16 біт, а не 32

`Integer` у `{$mode fpc}` — 16 біт (SmallInt, −32768…32767), у `{$mode objfpc}` — 32
(LongInt). Компілятор про це не попереджає: тихо змінюється діапазон, а з ним —
лічильники, порівняння й приведення. Тому кожне входження `Integer` в активному корпусі
класифіковане окремо (прохання власника в #3414).

Виміряно на FPC 3.2.2 (Debian 12, x86-64): `SizeOf(Integer)` = 2 під `-Mfpc` і 4 під
`-Mobjfpc`; `SizeInt`/`PtrInt` = 8, `Int32`/`LongWord` = 4 в обох режимах. Там само
видно, що `try` у `{$mode fpc}` немає взагалі, а `{$modeswitch result}` і
`{$modeswitch out}` працюють.

**Замір.** `tools/pascal/wsm_integer_inventory.pas` (`make -C tools/pascal
wsm-integer-inventory`) друкує TSV: `шлях`, `рядок`, `режим`, `роль`, `призначення`,
`цільовий_тип`, `ризик`; на вхід — перелік відстежуваних файлів:

```sh
git ls-files -- '*.pas' '*.pp' '*.lpr' '*.dpr' '*.inc' | sort |
  tools/pascal/wsm-integer-inventory
```

Входження в коментарях і рядкових сталих не рахуються: вони не код. Знімок на
`main@4bdb250` — `docs/compilers/fpc-mode-integer-inventory.tsv`: **761 входження у 118
файлах**; вивід збігається з ним побайтово.

| Роль | Входжень | Цільовий тип | Ризик |
|---|---:|---|---|
| приведення `Integer(…)` | 33 | переглянути поштучно | високий |
| результат функції | 109 | `LongInt` | низький |
| параметр | 99 | `LongInt` (21 → `SizeInt`) | низький/середній |
| оголошення | 509 | `LongInt` (18 → `SizeInt`) | низький/середній |
| елемент масиву | 11 | `LongInt` | низький |

**Правило цільового типу** (від власника): `LongInt` — 32-бітний лічильник, код стану,
код повернення; `SizeInt`/`PtrInt` — розмір і зміщення; явний exact-width (`Int32`,
`LongWord`) — формат на диску й ABI. У сигнатурах, що вже є ABI (експорт ядра, сталі
структури), лишається явний 32-бітний тип: `SizeInt` там змінює розкладку.

**Де вже діє.** 65 входжень у 9 файлах уже під `{$mode fpc}`: `kernel/src` (58 —
`wsm.kernel_komora.pas` 36, `wsm.desktop.pas` 15, `wsm.cpu.pas` 3, `wsm.entry.pas` 2,
`wsm.kernel_virtio.pas` 1, `wsm.kernel_ahci.pas` 1), два самотести ядра (5), 2 у фікстурі
Кісточки. Заміну `Integer` → `LongInt` у `kernel/src` несе відкритий #3422. Решта 696
входжень — у файлах, які ще `{$mode objfpc}`: tools/pascal 557, ui/tests 113, ui/src 19,
tools/fpc-pe 7.

**Приведення, що справді ріжуть ширший вираз** (20 рядків із 33; решта 13 — під
інваріантом: `mod 8`, `C.Fill` у 0..63, `Gen mod KmSlotsPerBlock`, `Left` під межею
`SizeOf(Buffer)` — або в самотесті на малому тестовому образі: `wsm_fat32_selftest.pas:148,
149, 407`, де `Cluster` і `FirstClusterOf` приходять з образу на кілька кілобайт):

| Місце | Вираз | Що ріже |
|---|---|---|
| `kernel/src/wsm.kernel_komora.pas:461` | `Integer(Len)` | `Len: QWord`; зараз урятовано межею `Len > BootsMaxDigits` (20) |
| `tools/fpc-pe/wsm_pe_exports.lpr:212, 221, 236` | `Integer(NumFuncs)`, `Integer(NumNames)` | `LongWord`; перевірка пропускає до 65536 — 32768 уже від'ємне |
| `tools/fpc-pe/wsm_pe_exports.lpr:177` | `Integer(NumSections)` | `Word`, до 65535 |
| `tools/pascal/bazar_nar.pas:370, 372` | `Integer(L)` | `L: QWord`; `SetLength` і `S.Read` отримують від'ємне на великому файлі |
| `tools/pascal/bazar_trust_store.pas:179, 497` | `Integer(ReceiptSize)` | `ReceiptSize: QWord`, без межі |
| `tools/pascal/wsm_fat32.pas:585` | `Integer(ClusterBytes)` | `LongWord` = `Spc × FatSectorSize`; кластер від 32768 байт уже переповнює |
| `tools/pascal/wsm_fat32.pas:1039` | `Integer((Int64(Size) + ClusterBytes - 1) div ClusterBytes)` | кластерів може бути більше за 32767 |
| `tools/pascal/wsm_fat32_selftest.pas:141, 147, 198, 406` | `Integer(Rd32(…, 36))` | читає `u32` з образу |
| `tools/pascal/wsm_komora_commit_selftest.pas:626` | `Integer(At)` | `At: QWord` = `I × … × KmBlockSize` |
| `tools/pascal/bazar_guix_signature.pas:688` | `Integer(Len)` | `SizeUInt`; зараз під межею `Len > 32` |
| `tools/pascal/wsm_komora_commit.pas:747` | `Integer(R)` | `R: QWord`, лічильник кілець — малий, але тип не той |

## План малих кроків

1. **#3415 UI** — 267 `objfpc` (ui/src 122, ui/tests 130, ui/tools 11, ui/fp 2, ui/fonts 2)
   і прапорці: `ui/Makefile:13`, `ui/check-fast.ps1` (4), `Makefile` (46),
   `.github/workflows/ui-core.yml` (74), `.github/workflows/agent-audit.yml` (1). Спершу
   узгодити з #2209, не редагувати ті самі файли паралельно.
2. **#3416 kernel** — 131 `objfpc` (kernel/src 52, kernel/tests 35, kernel 39,
   kernel/tools 4, kernel/loader 1) і прапорці: `Makefile`, `.github/workflows/kernel-k5-block.yml`
   (14), `fpc-wasi-build.yml` (7), `kernel-power.yml`, `kernel-crash-screen.yml`,
   `kernel-crashlog.yml`, `kernel-watchdog.yml`, `kernel/build-uefi-image.sh`. Зберігати
   ABI, вбудований x86-64 асемблер і поведінку завантаження; QEMU-доказ для boot path.
3. **#3417 tools** — 212 `objfpc` у `tools/pascal` (з них 80 у Кісточці) + `tools/fpc-pe`
   (1) і прапорці: `tools/pascal/Makefile` (3 `-Mobjfpc`, 5 `-Mfpc`),
   `scripts/build-bazar-cache.sh` (4), `mcp-server.yml` (3), `bazar-cache.yml`,
   `fpc-build.yml`, `fpc-package.yml`, `build-fpc-system.sh`, `test-wasi-workflow.sh`,
   `bazar.yml`, `wasm-spilne.yml`, `tools/fpc-pe/Makefile`, `scripts/…` по 1.
4. **Документація** — прибрати застарілі згадки `-Mobjfpc` з активної документації
   (`ui/README.md`, `docs/FPC-ONLY-BUILD.md`, `kernel/K6-*.md`) — але не переписувати
   історичні звіти в `docs/benchmarks/` і `docs/performance/`.

Порядок усередині кожного кроку: (а) взяти один файл або невелику групу, (б) прибрати
ObjFPC-конструкцію простішим Pascal-засобом, (в) змінити директиву на `{$mode fpc}`,
(г) скомпілювати pinned FPC 3.2.2 і 3.3.1 з `-Mfpc`, (д) прогнати відповідний selftest
або differential fixture.

Перед (в) — обов'язковий крок із `Integer`: `tools/pascal/wsm-integer-inventory`
показує всі входження файла з роллю й цільовим типом (перелік файлів — на stdin). Після переходу файла в
`{$mode fpc}` жодного `Integer` у ньому лишатись не має: 16-бітна межа інакше спрацює
тихо. Виняток — рядок, де межа вже тримається інваріантом (як `C.Fill` у 0..63 або
`Left` під `SizeOf(Buffer)`); його залишає автор PR із короткою причиною в описі.

## Відкрите й ризики

- Компіляційного доказу в цьому кроці немає: `fpc` не встановлено, знімок статичний.
- `{$mode objfpc}` у файлі не означає, що він не збереться в `-Mfpc`; і навпаки, `fpc`
  у заголовку не доводить, що файл не тягне ObjFPC-залежності з інших unit.
- Межа з #2209 (класи UI) і #2759 (Кісточка) — та сама: не робити паралельних правок
  тих самих файлів.
