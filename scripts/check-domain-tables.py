#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
"""Перевірка таблиць доменів SENS проти правил FPC-завантажувача.

Питання, на яке відповідає скрипт: чи прийме `wsm-domain`
(`wsm-lazarus/packages/wsm-domain`, реалізація в `src/wsm.domain.pas`)
таблицю `sens/lib/domains/dN.lisp` без змін.

Правила взяті з `ValidateWholeDomainSyntax` і `LoadDomainTable`:

1. рівно одна коренева форма;
2. корінь — список із 2^Width + 1 дітей;
3. перша дитина — атом `domain-table-1`;
4. кожен рядок — список рівно з 7 дітей;
5. ключ — атом рівно Width символів, лише `0`/`1`, без повторів;
6. далі шість колонок у порядку `ук укр san en LISP sym`,
   кожна — пара `(назва значення)`;
7. вкладена форма значення мусить бути порожньою `()`.

Додатково: сам завантажувач приймає лише Width 1..10.

Використання:
    scripts/check-domain-tables.py --sens /шлях/до/sens
"""

from __future__ import annotations

import argparse
import glob
import os
import sys

COLUMNS = ["ук", "укр", "san", "en", "LISP", "sym"]
MIN_WIDTH, MAX_WIDTH = 1, 10


def tokenize(text: str) -> list:
    out: list = []
    i, n = 0, len(text)
    while i < n:
        ch = text[i]
        if ch == ";":                      # коментар до кінця рядка
            while i < n and text[i] != "\n":
                i += 1
        elif ch in "()":
            out.append(ch)
            i += 1
        elif ch.isspace():
            i += 1
        elif ch == '"':                    # рядок у лапках — один атом
            j = i + 1
            buf = []
            while j < n:
                if text[j] == "\\" and j + 1 < n:
                    buf.append(text[j + 1])
                    j += 2
                    continue
                if text[j] == '"':
                    break
                buf.append(text[j])
                j += 1
            out.append(("atom", '"' + "".join(buf) + '"'))
            i = j + 1
        else:
            j = i
            while j < n and not text[j].isspace() and text[j] not in '()"':
                j += 1
            out.append(("atom", text[i:j]))
            i = j
    return out


def parse(tokens: list) -> list:
    pos = 0

    def read():
        nonlocal pos
        tok = tokens[pos]
        pos += 1
        if tok == "(":
            items = []
            while tokens[pos] != ")":
                items.append(read())
            pos += 1
            return ("list", items)
        if tok == ")":
            raise ValueError("зайва закриваюча дужка")
        return ("atom", tok[1])

    forms = []
    while pos < len(tokens):
        forms.append(read())
    return forms


def check_table(path: str, width: int) -> list[str]:
    errors: list[str] = []
    with open(path, encoding="utf-8") as handle:
        forms = parse(tokenize(handle.read()))

    if len(forms) != 1:
        return [f"кореневих форм {len(forms)}, треба 1"]
    root = forms[0]
    if root[0] != "list":
        return ["корінь не список"]

    children = root[1]
    expected = 2 ** width
    if len(children) != expected + 1:
        errors.append(f"рядків {len(children) - 1}, треба {expected}")
    if children[0] != ("atom", "domain-table-1"):
        errors.append(f"голова {children[0][1]!r}, треба 'domain-table-1'")

    seen: set[str] = set()
    for index, item in enumerate(children[1:], 1):
        if item[0] != "list" or len(item[1]) != 7:
            errors.append(f"рядок {index}: дітей не 7")
            continue
        key = item[1][0][1]
        if len(key) != width:
            errors.append(f"рядок {index}: ширина ключа {len(key)}, треба {width}")
        if set(key) - set("01"):
            errors.append(f"рядок {index}: ключ не двійковий {key!r}")
        if key in seen:
            errors.append(f"рядок {index}: ключ {key} повторюється")
        seen.add(key)
        for column in range(6):
            node = item[1][column + 1]
            if node[0] != "list" or len(node[1]) != 2:
                errors.append(f"рядок {index}: колонка {column + 1} не пара")
                continue
            if node[1][0][1] != COLUMNS[column]:
                errors.append(
                    f"рядок {index}: колонка {column + 1} названа "
                    f"{node[1][0][1]!r}, треба {COLUMNS[column]!r}"
                )
            value = node[1][1]
            if value[0] == "list" and len(value[1]) != 0:
                errors.append(f"рядок {index}: {COLUMNS[column]} має непорожню форму")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--sens", required=True, help="шлях до клону juv4uk/sens")
    args = parser.parse_args()

    pattern = os.path.join(args.sens, "lib", "domains", "d*.lisp")
    files = sorted(
        glob.glob(pattern),
        key=lambda p: int(os.path.basename(p)[1:].split(".")[0]),
    )
    if not files:
        print(f"FAIL: не знайдено таблиць у {pattern}", file=sys.stderr)
        return 1

    good = 0
    for path in files:
        name = os.path.basename(path)
        width = int(name[1:].split(".")[0])
        if width < MIN_WIDTH or width > MAX_WIDTH:
            print(f"SKIP {name:10} ширина {width:2}  поза межами FPC (1..10)")
            continue
        errors = check_table(path, width)
        if errors:
            print(f"FAIL {name:10} ширина {width:2}  проблем: {len(errors)}")
            for error in errors[:3]:
                print(f"       {error}")
        else:
            good += 1
            print(f"OK   {name:10} ширина {width:2}  {2 ** width} рядків, колонки на місці")

    print(f"\nпридатні для FPC-завантажувача: {good}")
    return 0 if good else 1


if __name__ == "__main__":
    sys.exit(main())
