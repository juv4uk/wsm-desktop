#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Кожне джерело Pascal, у якому ╓ не-ASCII байти, мусить САМЕ СКАЗАТИ,
# з яким кодуванням ми працю╓мо: {$codepage KOI8U} (або {$codepage UTF8}
# для навмисних UTF-8-остров╕в).
#
# Нав╕що: коли кодування визначають здогадом, кожен новий ╕нструмент,
# агент ╕ комп╕лятор вигаду╓ сво╓ - ╕ перекодування доводиться повторювати.
# Директива в файл╕ - це ╓дине м╕сце, де в╕дпов╕дь записана явно.
#
# .inc НЕ перев╕ря╓мо: включення успадкову╓ кодування хоста, ╕ директива
# всередин╕ нього перебила б режим файла, що його включа╓ (серед хост╕в ╓
# навмисн╕ UTF-8-острови).
#
# Перев╕рка детерм╕нована, файл╕в не зм╕ню╓, залежностей не потребу╓.
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

missing=0
checked=0
for f in $(git ls-files '*.pas' '*.lpr' '*.pp'); do
  [ -f "$f" ] || continue
  grep -q '[^ -~	]' "$f" 2>/dev/null || continue
  checked=$((checked + 1))
  grep -q '{\$[Cc][Oo][Dd][Ee][Pp][Aa][Gg][Ee]' "$f" || {
    echo "БЕЗ ДИРЕКТИВИ КОДУВАННЯ: $f"
    missing=$((missing + 1))
  }
done

if [ "$missing" -gt 0 ]; then
  echo "CODEPAGE-DECLARED-FAIL: $missing з $checked джерел не кажуть сво╓ кодування" >&2
  # Долари екрану╓мо: у подв╕йних лапках $codepage п╕дставлявся б як зм╕нна.
  echo 'Додай у файл {$codepage KOI8-U} (або {$codepage UTF8}, якщо це навмисний UTF-8-остр╕в).' >&2
  exit 1
fi
echo "CODEPAGE-DECLARED-PASS: $checked джерел ╕з не-ASCII, кожне каже сво╓ кодування"
