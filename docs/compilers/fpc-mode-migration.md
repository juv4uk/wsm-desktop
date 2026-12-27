<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->
# Перехід активних Pascal-джерел WSM на FPC mode — інвентаризація (#3414)

Знімок: `main@abc44b8`, 27.12.2026 (після кроку з прапорцями збірки).
Це перший крок [#3413](https://github.com/juv4uk/wsm-desktop/issues/3413) і розширення
[#2759](https://github.com/juv4uk/wsm-desktop/issues/2759) на весь активний корпус, а не
лише на Кісточку.

**Стан на 27.12.2026:** усі живі Pascal-джерела — у чистому `{$mode fpc}`; `{$mode objfpc}`
лишився тільки у 71 фікстурі Кісточки (`kistochka/compat/codegen`). У збірці й CI
`-Mobjfpc` більше немає — скрізь `-Mfpc`.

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

Усього відстежуваних Pascal-файлів (`.pas`, `.pp`, `.lpr`, `.dpr`, `.inc`) — **862**:
574 програми, 277 units, 11 includes (`.inc`).
Режим: **fpc 779**, **objfpc 71** (усі — фікстури), без директиви 12 (11 `.inc` і 1 `.lpr`).

| Область | Файлів | objfpc | fpc | none |
|---|---:|---:|---:|---:|
| kernel, разом | 132 | 0 | 131 | 1 |
| — `kernel/` (верх) | 39 | 0 | 39 | 0 |
| — `kernel/src` | 52 | 0 | 52 | 0 |
| — `kernel/tests` | 35 | 0 | 35 | 0 |
| — `kernel/tools` | 4 | 0 | 4 | 0 |
| — `kernel/loader` | 2 | 0 | 1 | 1 |
| tools, разом | 444 | 71 | 368 | 5 |
| — `tools/pascal` | 443 | 71 | 367 | 5 |
| — `tools/fpc-pe` | 1 | 0 | 1 | 0 |
| ui, разом | 286 | 0 | 280 | 6 |
| — `ui/src` | 140 | 0 | 135 | 5 |
| — `ui/tests` | 131 | 0 | 130 | 1 |
| — `ui/tools` | 11 | 0 | 11 | 0 |
| — `ui/fp` | 2 | 0 | 2 | 0 |
| — `ui/fonts` | 2 | 0 | 2 | 0 |

**objfpc лишився тільки у фікстурах Кісточки** — 69 файлів
`tools/pascal/kistochka/compat/codegen/*.pas`: це вхідні тести парсера ObjFPC-підмножини,
їхній сенс — саме ObjFPC-синтаксис. Ратчет `sh scripts/check-fpc-mode-ratchet.sh` дає
`objfpc=69` (база `docs/compilers/fpc-mode-ratchet.txt`). Живих `{$mode objfpc}` у
репозиторії немає.

**12 файлів без директиви** — це 11 `.inc` (фрагменти, що успадковують режим свого unit:
`kernel/loader/wsm_disks.inc`, `wsm_zond.inc`, `ui/src/vy_cp437.inc`, `vy_icons_data.inc`,
`vy_icons_overrides.inc`, `vy_ornament_data.inc`, `vy_system_icons_data.inc`,
`tools/pascal/bazar_xz_fixtures.inc`, `bazar_xz_makexz.inc`, `wsm_gen_icons_golden.inc`,
`tools/pascal/kistochka/kistochka_codegen_asm.inc`) і один `.lpr` навмисно без
директиви (`ui/tests/fpc_mode_hw_provider_selftest.lpr`). Для `.inc` питання режиму не
стоїть окремо: його задає unit, що їх включає.

**Vendored/стороннього Pascal у корпусі немає**: `third_party/`, `vendor/`, `external/`
не містять відстежуваних `.pas/.pp/.lpr/.inc` (`external/sens` і `external/wsm-lazarus` —
підмодулі). Архівних тек даних окремо не виділено.

## Build- і CI-прапорці `-M…`

`-Mobjfpc` у збірці — **0**. Усі виклики `fpc` у `Makefile`, `ui/Makefile`,
`tools/pascal/Makefile`, `tools/fpc-pe/Makefile`, `ui/check-fast.ps1`, `scripts/*.sh`,
`tests/*.sh`, `kernel/build-uefi-image.sh`, `.github/workflows/*.yml`,
`kernel/tools/wsm_build.lpr`, `tools/pascal/bazar_cpu_build.pas`, `wsm_cpu_bench.pas`,
`tools/pascal/wsm_selftest_coverage.pas` і `wsm/packages/vyshnia.scm` — `-Mfpc`
(217 рядків у 43 файлах). Джерела мають власну `{$mode fpc}`, тож прапорець лише явно
називає той самий режим.

Історичні звіти `docs/benchmarks/*` і `docs/performance/*` досі згадують `-Mobjfpc` — їх
не переписували.

**Чинний приклад FPC mode**: `.github/workflows/fpc-mode-hw-provider.yml` збирає
`ui/tests/fpc_mode_hw_provider_selftest.lpr` з `-Mfpc` на FPC 3.2.2 і 3.3.1 і запускає
його; `ui/Makefile:13` — `FPCFLAGS ?= -Mfpc -Sh -O2 -vewn -Fu../tools/pascal/kistochka`.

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

**Політика Вишні (27.12.2026).** Те, що upstream FPC технічно підтримує ці
перемикачі, не означає, що вони входять до нашого профілю. Кісточка приймає
лише чистий `{$mode fpc}` без `{$modeswitch ...}`: замість `out` у джерелі
використовується `var`, а результат функції задається її власним ім'ям.
Неявний `Result`, `out` і `advancedrecords` залишені за межами цільового
корпусу; окремі ObjFPC fixtures не є кодом Вишні.

**Замір.** `tools/pascal/wsm_integer_inventory.pas` (`make -C tools/pascal
wsm-integer-inventory`) друкує TSV: `шлях`, `рядок`, `режим`, `роль`, `призначення`,
`цільовий_тип`, `ризик`; на вхід — перелік відстежуваних файлів:

```sh
git ls-files -- '*.pas' '*.pp' '*.lpr' '*.dpr' '*.inc' | sort |
  tools/pascal/wsm-integer-inventory
```

Входження в коментарях і рядкових сталих не рахуються: вони не код. Знімок на
`main@f53ca60` — `docs/compilers/fpc-mode-integer-inventory.tsv`: **753 входження у 115
файлах**; вивід збігається з ним побайтово.

| Роль | Входжень | Цільовий тип | Ризик |
|---|---:|---|---|
| приведення `Integer(…)` | 33 | переглянути поштучно | високий |
| результат функції | 109 | `LongInt` | низький |
| параметр | 97 | `LongInt` (21 → `SizeInt`) | низький/середній |
| оголошення | 503 | `LongInt` (18 → `SizeInt`) | низький/середній |
| елемент масиву | 11 | `LongInt` | низький |

**Правило цільового типу** (від власника): `LongInt` — 32-бітний лічильник, код стану,
код повернення; `SizeInt`/`PtrInt` — розмір і зміщення; явний exact-width (`Int32`,
`LongWord`) — формат на диску й ABI. У сигнатурах, що вже є ABI (експорт ядра, сталі
структури), лишається явний 32-бітний тип: `SizeInt` там змінює розкладку.

**Де вже діє.** Після переходу всі живі файли — `{$mode fpc}`, тож 16-бітна межа
`Integer` діє скрізь. Залишкові `Integer` у коді прибрано (27.12.2026):
`tools/pascal/wsm_komora_build.pas` (16), `tools/pascal/vyshnia_mcp.lpr` (13),
`tools/pascal/bazar_trust_store.pas` (8), `tools/pascal/bazar_sha256.pas` (7),
`tools/pascal/bazar.pas` (2) — усі на `LongInt`. `Integer` лишився лише в коментарях,
рядкових літералах і в самому `tools/pascal/wsm_integer_inventory.pas` (інструмент описує
саме `Integer`).

**Приведення, що справді різали ширший вираз** (знімок 26.12, до переходу; 20 рядків із 33; решта 13 — під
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

## План малих кроків — виконано

1. **#3415 UI** — виконано: `ui/` (140 + 131 + 11 + 2 + 2 файли) на `{$mode fpc}`, 0 objfpc.
2. **#3416 kernel** — виконано: ядро, UEFI-завантажувач і kernel-тести на `{$mode fpc}`.
3. **#3417 tools** — виконано: Bazar, Кісточка й Pascal-інструменти на `{$mode fpc}`;
   objfpc лишився тільки у 71 фікстурі `kistochka/compat/codegen`.
4. **Прапорці й документація** — виконано (27.12.2026): `-Mobjfpc` у збірці, CI й активній
   документації замінено на `-Mfpc`; ратчет — `objfpc=71`.

Порядок усередині кожного кроку лишається той самий: (а) один файл або невелика група,
(б) прибрати ObjFPC-конструкцію простішим Pascal-засобом, (в) директива `{$mode fpc}`,
(г) скомпілювати pinned FPC 3.2.2 і 3.3.1, (д) selftest або differential fixture.

## Відкрите й ризики

- Статичний знімок не заміняє компіляцію: доказ — CI на pinned FPC 3.2.2 і 3.3.1 (`-Mfpc`).
- `{$mode objfpc}` у файлі не означає, що він не збереться в `-Mfpc`; і навпаки, `fpc`
  у заголовку не доводить, що файл не тягне ObjFPC-залежності з інших unit.
- Межа з #2209 (класи UI) і #2759 (Кісточка) — та сама: не робити паралельних правок
  тих самих файлів.
