#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Самотест гварда KOI8-U (scripts/check-koi8u-push.sh).
#
# Гвард ма╓ ловити саме те, що заявлено, ╕ не ловити н╕чого зайвого. Тому
# перев╕ря╓мо на справжн╕й ╕стор╕╖ в тимчасовому репозитор╕╖:
#   1) KOI8-U джерело проходить;
#   2) UTF-8 джерело в╕дхиля╓ться з кодом 1 ╕ згадкою шляху;
#   3) перекодоване джерело знову проходить;
#   4) зм╕на, що не торка╓ться Pascal-джерел, проходить;
#   5) файл ╕з символом зам╕ни U+FFFD в╕дхиля╓ться;
#   6) файл ╕з нев╕дображуваними керуючими байтами в╕дхиля╓ться;
#   7) чисто ASCII джерело проходить.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
guard="$root/scripts/check-koi8u-push.sh"
[ -f "$guard" ] || { echo "ПОМИЛКА: нема╓ $guard" >&2; exit 2; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

cd "$tmp"
git init -q .
git config user.email selftest@example.invalid
git config user.name selftest
mkdir -p scripts ui/src
cp "$guard" scripts/check-koi8u-push.sh

fails=0
pass() { echo "  PASS  $1"; }
fail() { echo "  FAIL  $1" >&2; fails=$((fails + 1)); }

commit() {
  git add -A
  git commit -q -m "$1"
  git rev-parse HEAD
}

# 0. База: порожн╕й ком╕т з одним файлом.
printf 'base\n' > README
base=$(commit base)

# 1. KOI8-U джерело проходить.
printf 'unit a;\ninterface\n{ \262\345\361\362 }\nimplementation\nend.\n' > ui/src/a.pas
c1=$(commit 'koi8u source')
if sh scripts/check-koi8u-push.sh "$base" "$c1" > /dev/null 2>&1; then
  pass 'KOI8-U джерело проходить'
else
  fail 'KOI8-U джерело мало пройти, але гвард в╕дмовив'
fi

# 2. UTF-8 джерело в╕дхиля╓ться.
printf 'unit b;\ninterface\n{ \321\226\321\201\321\202 }\nimplementation\nend.\n' > ui/src/b.pas
c2=$(commit 'utf8 source')
if sh scripts/check-koi8u-push.sh "$c1" "$c2" > /dev/null 2> "$tmp/err2"; then
  fail 'UTF-8 джерело мало бути в╕дхилене, але гвард пропустив'
else
  if grep -q 'ui/src/b.pas' "$tmp/err2"; then
    pass 'UTF-8 джерело в╕дхилено з назвою файлу'
  else
    fail 'в╕дмова ╓, але без назви файлу'
  fi
fi

# 3. Перекодоване джерело знову проходить.
printf 'unit b;\ninterface\n{ \263\361\362 }\nimplementation\nend.\n' > ui/src/b.pas
c3=$(commit 'converted')
if sh scripts/check-koi8u-push.sh "$c2" "$c3" > /dev/null 2>&1; then
  pass 'перекодоване джерело проходить'
else
  fail 'перекодоване джерело мало пройти'
fi

# 4. Зм╕на без Pascal-джерел проходить (гвард не судить .md ╕ машинн╕ формати).
printf '{ \321\226\321\226 }\n' > docs.md
c4=$(commit 'markdown only')
if sh scripts/check-koi8u-push.sh "$c3" "$c4" > /dev/null 2>&1; then
  pass 'зм╕на без Pascal-джерел проходить'
else
  fail 'гвард зачепив файл, який не судить'
fi

# 5. Символ зам╕ни U+FFFD в╕дхиля╓ться нав╕ть у KOI8-U-файл╕.
printf 'unit d;\ninterface\n{ \357\277\275 }\nimplementation\nend.\n' > ui/src/d.pas
c5=$(commit 'replacement char')
if sh scripts/check-koi8u-push.sh "$c4" "$c5" > /dev/null 2> "$tmp/err5"; then
  fail 'файл ╕з U+FFFD мав бути в╕дхилений'
else
  if grep -q 'U+FFFD' "$tmp/err5"; then
    pass 'символ зам╕ни U+FFFD в╕дхилено'
  else
    fail 'в╕дмова ╓, але без пояснення про U+FFFD'
  fi
fi

# 6. Нев╕дображуван╕ керуюч╕ байти в╕дхиляються.
printf 'unit e;\ninterface\n{ \001 }\nimplementation\nend.\n' > ui/src/e.pas
c6=$(commit 'control byte')
if sh scripts/check-koi8u-push.sh "$c5" "$c6" > /dev/null 2> "$tmp/err6"; then
  fail 'файл ╕з керуючим байтом мав бути в╕дхилений'
else
  if grep -q 'керуюч╕' "$tmp/err6"; then
    pass 'нев╕дображуван╕ керуюч╕ байти в╕дхилено'
  else
    fail 'в╕дмова ╓, але без пояснення про керуюч╕ байти'
  fi
fi

# 7. Чисто ASCII джерело проходить.
printf 'unit c;\ninterface\nimplementation\nend.\n' > ui/src/c.pas
c8=$(commit 'ascii source')
if sh scripts/check-koi8u-push.sh "$c6" "$c8" > /dev/null 2>&1; then
  pass 'чисто ASCII джерело проходить'
else
  fail 'ASCII джерело мало пройти'
fi

if [ "$fails" -gt 0 ]; then
  echo "KOI8U_PUSH_GUARD=FAIL ($fails)" >&2
  exit 1
fi
echo 'KOI8U_PUSH_GUARD=PASS'
