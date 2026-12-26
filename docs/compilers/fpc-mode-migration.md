# Міграція активних Pascal-джерел WSM на FPC mode: інвентаризація

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **інвентаризація; жодного джерела не змінено**
- Дата: 2026-12-26
- База: `main@5ec0a8110d0beb415a0aed6c6140439219b3b157`
- Задача: [#3414](https://github.com/juv4uk/wsm-desktop/issues/3414) — перший крок [#3413](https://github.com/juv4uk/wsm-desktop/issues/3413)
- Продовжує [#2759](https://github.com/juv4uk/wsm-desktop/issues/2759) (аудит для самозбірки Кісточки); пов'язані [#2758](https://github.com/juv4uk/wsm-desktop/issues/2758), [#2760](https://github.com/juv4uk/wsm-desktop/issues/2760), [#3390](https://github.com/juv4uk/wsm-desktop/issues/3390), [#2209](https://github.com/juv4uk/wsm-desktop/issues/2209)

## Як пораховано

Числа нижче — машинний обхід дерева `main@5ec0a811` (лише читання, без компіляції).
Режим узято з **першої** директиви `{$mode ...}` файла: директива в тексті
перекриває `-M...` з командного рядка (FPC Programmer's Guide, «Compiler modes»),
тож одного Makefile замало.

```sh
git ls-files '*.pas' '*.pp' '*.lpr' '*.inc' | wc -l            # 831
git ls-files '*.pas' '*.pp' '*.lpr' '*.inc' | while read -r f; do
  m=$(grep -o -m1 -iE '\{\$mode[[:space:]]+[a-zA-Z]+' "$f" | awk '{print tolower($2)}')
  echo "${m:-none}"
done | sort | uniq -c                                          # 612 objfpc, 207 fpc, 12 none
git grep -c -e '-Mobjfpc' | awk -F: '{s+=$2; n++} END {print s, n}'   # 220 рядків, 52 файли
git grep -c -e '-Mfpc'    | awk -F: '{s+=$2; n++} END {print s, n}'   # 19 рядків, 9 файлів
```

| показник | число |
|---|---|
| Pascal-файлів | 831 (`.pas` 612, `.lpr` 207, `.inc` 12) |
| `{$mode objfpc}` першою директивою | 612 |
| `{$mode fpc}` | 207 |
| без директиви | 12 — усі `.inc`, входять у файл-носій |
| `-Mobjfpc` у дереві | 220 рядків у 52 файлах |
| `-Mfpc` у дереві | 19 рядків у 9 файлах |

## Режим за теками

| тека | файлів | objfpc | fpc | без | що це |
|---|---:|---:|---:|---:|---|
| `tools/pascal/kistochka/compat/codegen` | 236 | 67 | 168 | 1 | фікстури кодогенерації Кісточки |
| `tools/pascal` | 134 | 131 | 0 | 3 | інструменти й Bazar |
| `ui/tests` | 131 | 131 | 0 | 0 | самотести UI |
| `ui/src` | 127 | 122 | 0 | 5 | оболонка «Вишні» (M0) |
| `kernel/src` | 52 | 52 | 0 | 0 | ядро WSM |
| `kernel` | 39 | 39 | 0 | 0 | завантажувач і K6-самотести |
| `kernel/tests` | 35 | 35 | 0 | 0 | тести ядра |
| `tools/pascal/kistochka` | 18 | 8 | 9 | 1 | компілятор Кісточка |
| `tools/pascal/kistochka/compat/codegen/modules` | 17 | 0 | 17 | 0 | модульні фікстури |
| `ui/tools` | 11 | 11 | 0 | 0 | генератори й приклади UI |
| `tools/pascal/kistochka/compat` | 9 | 0 | 9 | 0 | прості фікстури |
| `kernel/tools` | 4 | 4 | 0 | 0 | складальні інструменти ядра |
| `tools/pascal/kistochka/compat/objfpc` | 4 | 4 | 0 | 0 | **навмисні ObjFPC-фікстури** |
| `kernel/loader` | 3 | 1 | 0 | 2 | завантажувач |
| `ui/fp` | 2 | 2 | 0 | 0 | міст IDE Free Vision |
| `ui/fonts/studies` | 2 | 2 | 0 | 0 | дослідження шрифту |
| `tools/pascal/kistochka/compat/uefi` | 2 | 0 | 2 | 0 | UEFI-фікстури |
| `tools/pascal/kistochka/tests/repeat_report` | 2 | 0 | 2 | 0 | фікстури звіту |
| `tools/pascal/kistochka/tests` | 1 | 1 | 0 | 0 | самотест Кісточки |
| `tools/pascal/tests/rtlboot-wide-callbacks` | 1 | 1 | 0 | 0 | фікстура `heapmgr.pas` |
| `tools/fpc-pe` | 1 | 1 | 0 | 0 | читач PE |

## Обхід `-Mobjfpc`: де саме стоїть прапорець

| джерело | рядків | що задає |
|---|---:|---|
| `.github/workflows/ui-core.yml` | 74 | збірка й самотести UI |
| `Makefile` | 46 | цілі `ui/build/*` і самотести |
| `.github/workflows/kernel-k5-block.yml` | 14 | K5 block framing |
| `.github/workflows/fpc-wasi-build.yml` | 7 | WASI-збірки |
| `ui/check-fast.ps1` | 4 | швидка перевірка UI |
| `scripts/build-bazar-cache.sh` | 4 | кеш Bazar |
| `tools/pascal/Makefile` | 3 | цілі tools |
| `kernel/tools/wsm_build.lpr` | 3 | команди збірки в тексті |
| `tools/pascal/wsm_selftest_coverage.pas` | 8 | **самотест, що звіряє тексти workflow** |
| решта workflow (11 файлів) | 16 | mcp-server 3, fpc-package 2, fpc-build 2, bazar-cache 2, bazar, agent-audit, wasm-spilne, kernel-watchdog/power/crashlog/crash-screen |
| решта Makefile (2 файли) | 2 | `ui/Makefile`, `tools/fpc-pe/Makefile` |
| решта скриптів (9 файлів) | 11 | build-fpc-system 2, test-wasi-workflow 2, bootstrap-local-fpc, check-fpc-warnings, check-encoding-tree, build-fpc-package, build-uefi-image, test-wasi-float-reachability, package_complexity_history |
| Pascal-джерела (3 файли) | 4 | `bazar_cpu_build.pas` 2, `wsm_cpu_bench.pas`, `ui/tools/icon_workbench.pas` |
| `wsm/*.scm` | 2 | пакунки Guix |
| документація й записи (16 файлів) | 22 | `ui/README.md`, `docs/FPC-ONLY-BUILD.md`, K6-*.md, бенчмарки |
| **разом** | **220** | |

`-Mfpc` уже стоїть у `tools/pascal/Makefile` (5 рядків, цілі Кісточки),
`.github/workflows/fpc-mode-hw-provider.yml` (4) і в тестах Кісточки.

## ObjFPC-залежні конструкції (обхід за словом, не AST)

Серед 612 файлів із `{$mode objfpc}`:

| конструкція | файлів | у FPC mode | найменший простий варіант | потрібне для ABI/заліза |
|---|---:|---|---|---|
| `try` / `except` / `finally` | 150 | ні | переписати без винятків: код помилки, `Result`, `Exit` | ні |
| `raise` | 35 | ні | те саме; у host-шарах — повертати код помилки | ні |
| `class` (тип) | 13 | ні | запис + процедури (або `object`) | ні |
| `property` | 5 | ні | getter/setter-процедури | 1: `kernel/wsm_dma.pas` |
| `generic` / `specialize` | 1 | ні | конкретний тип | ні |
| `Result :=` | 433 | так, через `{$modeswitch result}` | присвоєння імені функції | ні |
| `out`-параметр | 195 | так, через `{$modeswitch out}` | `var`-параметр | ні |
| `{$H+}` / `AnsiString` | 518 | так, `{$H+}` діє і в FPC mode | лишити | ні |
| `{$modeswitch ...}` | 5 | — | лишити лише з обґрунтуванням | — |

Позначку «у FPC mode: ні» треба підтвердити першою компіляцією кандидата:
обхід тут лексичний (`grep`), а не AST, і жодного `fpc` у пісочниці немає.

### Файли з твердими блокаторами (try/raise/class/property/generic)

| тека | objfpc-файлів | з блокатором | лише директива |
|---|---:|---:|---:|
| `ui/` (src, tests, tools, fonts/studies) | 268 | 57 | 211 |
| `kernel/` (src, tests, tools, loader) | 131 | 9 | 122 |
| `tools/pascal` (без kistochka) | 132 | 88 | 44 |
| `tools/pascal/kistochka` (+ compat, fixtures) | 80 | 5 | 75 |
| `tools/fpc-pe` | 1 | 1 | 0 |
| **разом** | **612** | **160** | **452** |

Найбільші скупчення блокаторів: `tools/pascal` (86 `try`, 26 `raise`, 5 `class`),
`ui/src` (22 `try`, 4 `class`), `ui/tests` (24 `try`), `kernel/tools` (4 `try`).

## Поза активним обсягом (винятки з поясненням)

| файли | чому objfpc лишається |
|---|---|
| `tools/pascal/kistochka/compat/objfpc/*.pas` (4) | навмисні ObjFPC-фікстури Кісточки: `try/finally`, `ansistring`-літерали, `procvar const record` |
| `tools/pascal/kistochka/compat/codegen/kernel_record_property.pas`, `refuse_record_property_write.pas`, `kernel_exit_try_finally.pas` | фікстури з `property` і `try/finally` — перевіряють саме ці конструкції |
| `ui/fonts/studies/*` (2) | дослідження шрифту, не входить у `ui/Makefile`; збирається лише `ui-core.yml:156` |
| `ui/fp/*` (2) | міст IDE Free Vision (`vyshnia_drv`, `vyshnia_menu`), окремий пакунок `wsm/packages/vyshnia.scm`, не в `ui/Makefile` |
| `tools/fpc-pe/wsm_pe_exports.lpr` | читач PE, власний `Makefile`, ціль `check-fpc-pe-exports` |
| `tools/pascal/tests/rtlboot-wide-callbacks/heapmgr.pas` | фікстура для `wsm-rtlboot-wide-callbacks-selftest` |
| 12 `.inc` без директиви | входять у файл-носій: 5 — згенеровані таблиці `ui/src` (`vy_icons_data.inc`, `vy_ornament_data.inc`, …), 2 — `kernel/loader`, 4 — `tools/pascal`, 1 — `compat/codegen` |

`external/` (sens, wsm-lazarus) у цьому дереві не має жодного Pascal-файла
(підмодулі не розгорнуті), тож у підрахунок не входить.

## План малих кроків

1. **Цей крок (#3414):** інвентаризація й документ. Нічого не змінено.
2. **#3415 UI:** 268 objfpc → 211 «лише директива» (найменші: по одному
   модулю з його самотестом, із збіркою в `-Mfpc` на 3.2.2 і 3.3.1) + 57 з
   блокаторами. Пілот уже є: `ui/tests/fpc_mode_hw_provider_selftest.lpr`
   збирається лише з `-Mfpc` (`fpc-mode-hw-provider.yml`).
3. **#3416 kernel:** 131 objfpc → 122 «лише директива» + 9 з блокаторами;
   перший окремий кандидат — `kernel/wsm_dma.pas` (`property`), далі
   `kernel/tools/*` (4 `try`).
4. **#3417 tools/pascal:** 132 objfpc → 44 «лише директива» + 88 з блокаторами
   (найбільший кусок: `bazar_*`, `wsm_*`); Кісточка — 75 «лише директива»
   і 5 фікстур, які лишаються objfpc.
5. **Прапорці:** 220 `-Mobjfpc` у 52 файлах — перемикати разом із відповідними
   джерелами, не раніше; `tools/pascal/wsm_selftest_coverage.pas` звіряє тексти
   workflow, тож його 8 згадок треба оновити в тому ж PR, що й workflow.
6. **Документація:** `ui/README.md`, `docs/FPC-ONLY-BUILD.md`, `kernel/K6-*.md`,
   `docs/performance/KISTOCHKA-BENCHMARKS.md` — прибрати згадки ObjFPC.

## Що не перевірено

- Жодного compile witness: `fpc` у пісочниці немає. Числа — лексичний обхід
  `main@5ec0a811`, не AST.
- Класифікація «у FPC mode: ні» — за довідником FPC і [#2759](https://github.com/juv4uk/wsm-desktop/issues/2759);
  кожен файл підтверджується компіляцією у своєму кроці.
- Чи входить `ui/fp` і `ui/fonts/studies` до цільового обсягу — питання до
  власника; тут позначені як винятки.
