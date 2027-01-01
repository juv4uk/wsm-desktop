# Кісточка: звідки різниця між FPC-built Stage 0 і Kistochka-built Stage 1

<!-- SPDX-License-Identifier: LicenseRef-VOLNOSTI -->

- Статус: **вимір**. Код не змінено; усі числа відтворювані командами нижче.
- Дата: 2026-12-24
- Пов'язане: [#2204](https://github.com/juv4uk/wsm-desktop/issues/2204), [#2760](https://github.com/juv4uk/wsm-desktop/issues/2760), [ADR 0043](../decisions/0043-sovereign-self-hosting.md), `tools/pascal/kistochka/README.md` (розділ "Свіже порівняння Stage 0 і Stage 1")

## Питання

`tools/pascal/kistochka/tests/selfbuild_stage_chain.sh` доводить побайтову тотожність Stage 1 = Stage 2. Stage 0 (той самий `kistochka.lpr`, зібраний FPC) і Stage 1 (його збирає Кісточка) різні: **252 248** і **433 791** байт. Цей запис показує, з чого складається різниця у 181 543 байти.

## Як міряно

FPC 3.3.1 зі стору пакета релізу `fpc-3.3.1-4720c13-wsm-4824090` (той самий, що бере CI), джерела `tools/pascal/kistochka`.

    # Stage 0, як у Makefile: KISTOCHKA_FPCFLAGS + KISTOCHKA_SIZE_FLAGS
    fpc -Mfpc -Sh -O2 -vewn -FcUTF8 -CX -XX -Xs -Fukistochka \
        -FUout -FEout -okistochka kistochka.lpr

    # FPC без розмірних прапорців
    fpc -Mfpc -Sh -O2 -vewn -FcUTF8 -Fukistochka \
        -FUout -FEout -ok0_nosize kistochka.lpr

    # Stage 1 (і так само Stage 2 зі Stage 1)
    kistochka --diag -o stage1 -Fu . kistochka.lpr

## Числа

| збірка | прапорці | розмір файла |
|---|---|---:|
| Stage 0 | FPC `-CX -XX -Xs` | 252 248 |
| FPC без розмірних прапорців | FPC | 469 944 |
| FPC лише `-XX` | FPC | 252 248 |
| FPC лише `-CX` | FPC | 469 944 |
| FPC лише `-Xs` | FPC | 469 944 |
| Stage 1 | Кісточка | 433 791 |
| Stage 2 | Кісточка (Stage 1) | 433 791, побайтово = Stage 1 |

## Причина 1: увесь розрив у розмірі дає `-XX` (smart linking)

З чотирьох прапорців Makefile на розмір впливає лише `-XX`: `-CX` і `-Xs` дають ті самі 469 944, що й без прапорців.

`-XX` прибирає недосяжні підпрограми, а Кісточка їх не прибирає. Перевірка на крихітній програмі:

    program dead;
    {$mode fpc}{$H-}
    procedure NeverCalled;
    begin
      WriteLn('UNIQUE-MARKER-STRING-12345');
    end;
    begin
      WriteLn('main');
    end.

| компілятор | чи є маркер у образі (`grep -c`) |
|---|---:|
| Кісточка | 1 |
| FPC `-XX` | 0 |

Отже, в **однакових умовах** (FPC без `-XX`) Кісточка дає менший образ: 433 791 проти 469 944, тобто на **36 153 байти (7,69 %)** менше. Різниця 181 543 байти — це не «гірший код» Кісточки, а `-XX` у Stage 0.

Для довідки, `.text`: FPC з `-XX` — 230 288 байт, FPC без `-XX` — 376 736 байт, решта в FPC-образі — `.rodata` 19 880, `.data.rel.ro` 48 040, `.data` 18 528, `.fpcdata` 64.

## Причина 2: інша будова ELF

| | Stage 0 (FPC) | Stage 1 (Кісточка) |
|---|---|---|
| програмних заголовків | 7 | 2 |
| таблиця секцій | 11 секцій | немає (`e_shnum = 0`) |
| точка входу | `0x401000` | `0x4000b0` = `0x400000` + 176 |
| LOAD-сегменти | 4: R (`.note`), R E (`.text`), R (`.rodata`), RW (`.data` + `.bss`) | 2: R E (усе разом, `p_filesz = 0x69e7f`), RW (лише `.bss`, `p_filesz = 0`, `p_memsz = 0x31f7420`) |
| `.note.ABI-tag` | є | немає |
| `PT_GNU_STACK` | є | немає |
| `PT_GNU_RELRO` | є | немає |
| `.rodata` / `.data.rel.ro` / `.data` | окремі секції | злиті в R E сегмент |

Точка входу Кісточки — просто кінець її заголовка: 64 байти ELF + 2 × 56 байт програмних заголовків = 176 = `0xb0`. FPC ставить `.text` на наступну сторінку після заголовків, тому в нього `0x401000`.

## Причина 3: `.bss` різний на 7 272 байти

| | Stage 0 | Stage 1 |
|---|---:|---:|
| `.bss`, байт | 52 400 264 (`0x31f9088`) | 52 392 992 (`0x31f7420`) |
| різниця | | 7 272 |

Причину не встановлено. Найпростіше пояснення — глобальні змінні RTL FPC (`System` тощо), яких у мінімальному образі Кісточки немає. Це гіпотеза, а не вимір.

## Що з цього випливає

1. Порівнювати FPC-built і Kistochka-built образи треба в однакових умовах: **FPC без `-XX`** (469 944 проти 433 791). З `-XX` Stage 0 прибирає код, якого Кісточка не прибирає, тож різниця 181 543 байти нічого не каже про якість кодогенерації.
2. Побайтова рівність Stage 0 = Stage 1 потребує щонайменше однакового ELF-writer (таблиця секцій, `.note.ABI-tag`, `PT_GNU_STACK`, `PT_GNU_RELRO`, 4 LOAD, точка входу на початку `.text`), однакової поведінки з недосяжними підпрограмами (dead-code elimination або FPC без `-XX`) і однакового `.bss`. Самого лише «того самого коду» для цього не досить.
3. Найдешевший наступний крок — не чіпати ELF-writer: якщо вимагати рівність, то лише для FPC без `-XX`, бо `-XX` змінює сам склад коду.
