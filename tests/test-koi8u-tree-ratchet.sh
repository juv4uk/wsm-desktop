#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Поведінковий тест ратчета KOI8-U: перевищення бази мусить падати, рівність
# проходити, а зменшення - просити знизити базу. Без цього тесту ратчет може
# тихо зламатись і дати хибно-зелений: база вже `koi8u=0`, тож "нуль завжди"
# виглядає як успіх навіть тоді, коли скрипт нічого не порахував.
set -eu
LC_ALL=C; export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT HUP INT TERM

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

# Кожен випадок - окремий репозиторій: скрипт міряє git ls-files від кореня.
new_repo() {
  dir="$tmp/$1"
  mkdir -p "$dir/scripts" "$dir/tools/encoding"
  cp "$root/scripts/check-koi8u-tree.sh" "$dir/scripts/"
  git -C "$dir" init -q
  git -C "$dir" config user.name "WSM encoding test"
  git -C "$dir" config user.email "encoding-test@example.invalid"
  printf '%s\n' "$dir"
}

write_baseline() {
  printf 'KOI8U_TREE koi8u=%s\n' "$2" > "$1/tools/encoding/koi8u-tree-baseline.txt"
}

# Файл із KOI8-U-байтами: 0xC0 0xC1 не є валідним UTF-8, тобто "ще не перекодовано".
koi8u_source() {
  {
    printf '%s\n' '{$mode objfpc}{$H+}{$CODEPAGE 21866}'
    printf '%s\n' 'program Koi8uLeftover;'
    printf 'begin writeln(%s); end.\n' "'$(printf '\300\301')'"
  } > "$1"
}

utf8_source() {
  {
    printf '%s\n' '{$mode objfpc}{$H+}{$CODEPAGE UTF8}'
    printf '%s\n' 'program Utf8Source;'
    printf 'begin writeln(%s); end.\n' "'Джерело в UTF-8'"
  } > "$1"
}

run_ratchet() {
  # $1 - репозиторій; друкує stdout, stderr і код виходу через файли
  set +e
  ( cd "$1" && sh scripts/check-koi8u-tree.sh ) > "$1/out.txt" 2> "$1/err.txt"
  code=$?
  set -e
  echo "$code"
}

# 1. Перевищення бази - червоний, і саме з поясненням, а не з мовчазним кодом.
repo=$(new_repo above)
write_baseline "$repo" 0
koi8u_source "$repo/leftover.pas"
git -C "$repo" add -A
code=$(run_ratchet "$repo")
[ "$code" = "1" ] || fail "перевищення бази дало код $code, а мусило 1"
grep -Fq 'koi8u=1 база=0' "$repo/out.txt" || fail "немає рядка підрахунку для перевищення"
grep -Fq 'побільшало' "$repo/err.txt" || fail "перевищення не пояснене в stderr"

# 2. Рівність базі - зелено.
repo=$(new_repo equal)
write_baseline "$repo" 1
koi8u_source "$repo/leftover.pas"
git -C "$repo" add -A
code=$(run_ratchet "$repo")
[ "$code" = "0" ] || fail "рівність базі дала код $code, а мусила 0"
grep -Fq 'koi8u=1 база=1' "$repo/out.txt" || fail "немає рядка підрахунку для рівності"

# 3. Стало менше - зелено, але скрипт мусить попросити знизити базу.
repo=$(new_repo below)
write_baseline "$repo" 2
koi8u_source "$repo/leftover.pas"
git -C "$repo" add -A
code=$(run_ratchet "$repo")
[ "$code" = "0" ] || fail "зменшення дало код $code, а мусило 0"
grep -Fq 'Зниж базу' "$repo/out.txt" || fail "зменшення не просить знизити базу"

# 4. UTF-8 з кирилицею не рахується: ратчет міряє саме не-UTF-8 джерела.
repo=$(new_repo utf8)
write_baseline "$repo" 0
utf8_source "$repo/ok.pas"
git -C "$repo" add -A
code=$(run_ratchet "$repo")
[ "$code" = "0" ] || fail "UTF-8-джерело дало код $code, а мусило 0"
grep -Fq 'koi8u=0 база=0' "$repo/out.txt" || fail "UTF-8-джерело пораховане як KOI8-U"

# 5. Немає бази - це не "нуль", а помилка інструмента (код 2).
repo=$(new_repo nobaseline)
koi8u_source "$repo/leftover.pas"
git -C "$repo" add -A
code=$(run_ratchet "$repo")
[ "$code" = "2" ] || fail "відсутня база дала код $code, а мусила 2"
grep -Fq 'немає бази' "$repo/err.txt" || fail "відсутність бази не пояснена"

# 6. База без рядка KOI8U_TREE - теж помилка інструмента, не нуль.
repo=$(new_repo emptybaseline)
printf 'щось інше\n' > "$repo/tools/encoding/koi8u-tree-baseline.txt"
koi8u_source "$repo/leftover.pas"
git -C "$repo" add -A
code=$(run_ratchet "$repo")
[ "$code" = "2" ] || fail "база без KOI8U_TREE дала код $code, а мусила 2"
grep -Fq 'немає рядка KOI8U_TREE' "$repo/err.txt" || fail "база без рядка не пояснена"

# 7. Справжнє дерево мусить бути на своїй базі - інакше тест вище нічого не вартий.
( cd "$root" && sh scripts/check-koi8u-tree.sh ) > "$tmp/tree.txt" 2>&1 \
  || fail "ратчет червоний на справжньому дереві: $(cat "$tmp/tree.txt")"

echo "PASS: ратчет KOI8-U падає на перевищенні, проходить на рівності й просить знизити базу"
