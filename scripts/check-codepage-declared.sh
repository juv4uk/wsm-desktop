#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Кожна одиниця Pascal має явно вказати сторінку кодування в заголовку.
# KOI8-U: {$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
# UTF-8:   {$CODEPAGE UTF8}; numeric CP21866: {$CODEPAGE 21866}.
#
# ASCII є підмножиною KOI8-U, тому ASCII-only джерела також мають
# умовну директиву KOI8-U. Режим компіляції не визначає кодування.
#
# .inc не перевіряємо: фрагмент успадковує кодування хост-одиниці.
# Файл не змінюється; перевірка лише читає перші 60 рядків.
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

missing=0
checked=0
for f in $(git ls-files "*.pas" "*.lpr" "*.pp"); do
  [ -f "$f" ] || continue
  checked=$((checked + 1))
  if ! (sed -n "1,60p" "$f" | grep -Fqi '{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}' || sed -n "1,60p" "$f" | grep -Fqi '{$CODEPAGE UTF8}' || sed -n "1,60p" "$f" | grep -Fqi '{$CODEPAGE 21866}'); then
    echo "БЕЗ ЯВНОЇ ДИРЕКТИВИ КОДУВАННЯ: $f"
    missing=$((missing + 1))
  fi
done

if [ "$missing" -gt 0 ]; then
  echo "CODEPAGE-DECLARED-FAIL: $missing з $checked Pascal-джерел без явного кодування" >&2
  echo "Дозволені записи: умовний KOI8-U, UTF8 або числовий CP21866 (21866)." >&2
  exit 1
fi
echo "CODEPAGE-DECLARED-PASS: $checked Pascal-джерел, усі мають явну сторінку кодування"
