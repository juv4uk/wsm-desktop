#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Кожна одиниця Pascal ма╓ явно вказати стор╕нку кодування в заголовку.
# KOI8-U: {$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}
# UTF-8:   {$CODEPAGE UTF8}; numeric CP21866: {$CODEPAGE 21866}.
#
# ASCII ╓ п╕дмножиною KOI8-U, тому ASCII-only джерела також мають
# умовну директиву KOI8-U. Режим комп╕ляц╕╖ не визнача╓ кодування.
#
# .inc не перев╕ря╓мо: фрагмент успадкову╓ кодування хост-одиниц╕.
# Файл не зм╕ню╓ться; перев╕рка лише чита╓ перш╕ 60 рядк╕в.
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

missing=0
checked=0
for f in $(git ls-files "*.pas" "*.lpr" "*.pp"); do
  [ -f "$f" ] || continue
  checked=$((checked + 1))
  if ! (sed -n "1,60p" "$f" | grep -Fqi '{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}' || sed -n "1,60p" "$f" | grep -Fqi '{$CODEPAGE UTF8}' || sed -n "1,60p" "$f" | grep -Fqi '{$CODEPAGE 21866}'); then
    echo "БЕЗ ЯВНО╥ ДИРЕКТИВИ КОДУВАННЯ: $f"
    missing=$((missing + 1))
  fi
done

if [ "$missing" -gt 0 ]; then
  echo "CODEPAGE-DECLARED-FAIL: $missing з $checked Pascal-джерел без явного кодування" >&2
  echo "Дозволен╕ записи: умовний KOI8-U, UTF8 або числовий CP21866 (21866)." >&2
  exit 1
fi
echo "CODEPAGE-DECLARED-PASS: $checked Pascal-джерел, ус╕ мають явну стор╕нку кодування"
