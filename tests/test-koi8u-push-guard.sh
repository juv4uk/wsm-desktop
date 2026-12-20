#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Самотест гварда кодування (scripts/check-koi8u-push.sh).
#
# Гвард судить УС╤ текстов╕ файли, а не т╕льки Pascal. Тому й перев╕ря╓мо
# р╕зн╕ типи: джерело, документац╕ю, скрипт ╕ виняток для машинного формату.
#
# Випадки:
#   1) KOI8-U джерело проходить;
#   2) UTF-8 джерело в╕дхиля╓ться з назвою файлу;
#   3) перекодоване джерело проходить;
#   4) UTF-8 документац╕я (.md) в╕дхиля╓ться - вона теж наша;
#   5) KOI8-U документац╕я проходить;
#   6) символ зам╕ни U+FFFD в╕дхиля╓ться;
#   7) нев╕дображуван╕ керуюч╕ байти в╕дхиляються;
#   8) UTF-8 .json проходить: це машинний формат, не наш текст;
#   9) чисто ASCII файл проходить.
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
mkdir -p scripts ui/src docs
cp "$guard" scripts/check-koi8u-push.sh
cp "$root/scripts/koi8u-boundaries.sh" scripts/

fails=0
pass() { echo "  PASS  $1"; }
fail() { echo "  FAIL  $1" >&2; fails=$((fails + 1)); }

commit() {
  git add -A
  git commit -q -m "$1"
  git rev-parse HEAD
}

# expect_ok <база> <голова> <опис>
expect_ok() {
  if sh scripts/check-koi8u-push.sh "$1" "$2" > /dev/null 2>&1; then
    pass "$3"
  else
    fail "$3 - гвард в╕дмовив, а не мав"
  fi
}

# expect_bad <база> <голова> <опис> <рядок у пов╕домленн╕>
expect_bad() {
  if sh scripts/check-koi8u-push.sh "$1" "$2" > /dev/null 2> "$tmp/err"; then
    fail "$3 - гвард пропустив, а не мав"
  elif grep -q "$4" "$tmp/err"; then
    pass "$3"
  else
    fail "$3 - в╕дмова без пояснення про '$4'"
  fi
}

# База: один порожн╕й файл.
printf 'base\n' > README
base=$(commit base)

# 1. KOI8-U джерело проходить. KOI8-U "тест" = D4 C5 D3 D4.
printf 'unit a;\ninterface\n{ \324\305\323\324 }\nimplementation\nend.\n' > ui/src/a.pas
c1=$(commit 'koi8u source')
expect_ok "$base" "$c1" 'KOI8-U джерело проходить'

# 2. UTF-8 джерело в╕дхиля╓ться.
printf 'unit b;\ninterface\n{ \321\202\320\265\321\201\321\202 }\nimplementation\nend.\n' > ui/src/b.pas
c2=$(commit 'utf8 source')
expect_bad "$c1" "$c2" 'UTF-8 джерело в╕дхилено' 'ui/src/b.pas'

# 3. Перекодоване джерело проходить.
printf 'unit b;\ninterface\n{ \324\305\323\324 }\nimplementation\nend.\n' > ui/src/b.pas
c3=$(commit 'converted')
expect_ok "$c2" "$c3" 'перекодоване джерело проходить'

# 4. UTF-8 документац╕я в╕дхиля╓ться: вона теж наша.
printf '# \321\202\320\265\321\201\321\202\n' > docs/rules.md
c4=$(commit 'utf8 markdown')
expect_bad "$c3" "$c4" 'UTF-8 документац╕я в╕дхилена' 'docs/rules.md'

# 5. KOI8-U документац╕я проходить.
printf '# \324\305\323\324\n' > docs/rules.md
c5=$(commit 'koi8u markdown')
expect_ok "$c4" "$c5" 'KOI8-U документац╕я проходить'

# 6. Символ зам╕ни U+FFFD в╕дхиля╓ться.
printf 'unit d;\ninterface\n{ \357\277\275 }\nimplementation\nend.\n' > ui/src/d.pas
c6=$(commit 'replacement char')
expect_bad "$c5" "$c6" 'символ зам╕ни U+FFFD в╕дхилено' 'U+FFFD'

# 7. Керуюч╕ байти в╕дхиляються.
printf 'unit e;\ninterface\n{ \001 }\nimplementation\nend.\n' > ui/src/e.pas
c7=$(commit 'control byte')
expect_bad "$c6" "$c7" 'нев╕дображуван╕ керуюч╕ байти в╕дхилено' 'керуюч╕'

# 8. UTF-8 .json проходить: машинний формат, не наш текст.
printf '{ "name": "\321\202\320\265\321\201\321\202" }\n' > data.json
c8=$(commit 'utf8 json')
expect_ok "$c7" "$c8" 'UTF-8 .json проходить як виняток'

# 9. Чисто ASCII файл проходить.
printf 'plain ascii\n' > notes.txt
c9=$(commit 'ascii text')
expect_ok "$c8" "$c9" 'чисто ASCII файл проходить'

if [ "$fails" -gt 0 ]; then
  echo "KOI8U_PUSH_GUARD=FAIL ($fails)" >&2
  exit 1
fi
echo 'KOI8U_PUSH_GUARD=PASS'
