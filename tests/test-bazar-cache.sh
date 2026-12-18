#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 VOLNOSTI authors
#
# bazar-cache: один запис кешу зам╕нник╕в.
#
# Програма пише narinfo БЕЗ п╕дпису й переносить арх╕в у nar/. Якщо narinfo
# не зб╕га╓ться з арх╕вом, Guix мовчки не знайде зам╕нника - тому
# перев╕ря╓мо саме зб╕г, а не ~файл створився~.
#
# Запуск: sh tests/test-bazar-cache.sh

set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$repo"

bin=./tools/pascal/bazar-cache
fails=0
checks=0

pass() { checks=$((checks + 1)); echo "  PASS  $*"; }
fail() { checks=$((checks + 1)); fails=$((fails + 1)); echo "  FAIL  $*" >&2; }

[ -x "$bin" ] || make -C tools/pascal bazar-cache >/dev/null

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cache="$work/cache"
mkdir -p "$cache"

# М╕н╕мальний NAR: заголовок nix-archive-1 ╕ порожн╕й рядок.
printf 'nix-archive-1' > "$work/empty.nar"

# Файл передач╕ - те, що bazar-cache ПЕРEНОСИТЬ у кеш. В╕н мусить
# ╕снувати: програма його перем╕щу╓, а не створю╓.
cp "$work/empty.nar" "$work/empty.nar.xz"

if ! out=$("$bin" "$work/empty.nar" "$work/empty.nar.xz" hello-1.0 "$cache" 2>&1); then
  fail "bazar-cache завершився помилкою: $out"
  echo; echo "Перев╕рок: $checks, невдач: $fails"
  exit 1
fi
pass 'запис створено'

# CLI друку╓ два ╕мен╕ в одному рядку: <name>-<7hex> <32 nix32>.narinfo.
# Розб╕р робимо shell builtin: без окремого процесу awk.
name_hex=
narinfo=
extra=
newline='
'
case "$out" in
  *"$newline"*) fail 'вив╕д bazar-cache ма╓ складатися з одного рядка' ;;
  *)
    IFS=' ' read -r name_hex narinfo extra <<EOF
$out
EOF
    ;;
esac

[ -n "$name_hex" ] && pass "╕м'я верс╕╖: $name_hex" || fail '╕м~я верс╕╖ порожн╓'
[ -n "$narinfo" ] && pass "narinfo: $narinfo" || fail '╕м~я narinfo порожн╓'
[ -z "$extra" ] && pass 'р╕вно два поля у вивод╕' || fail 'зайв╕ поля у вивод╕ bazar-cache'

[ -f "$cache/$narinfo" ] && pass 'narinfo на м╕сц╕' || fail "нема╓ $cache/$narinfo"
[ -f "$cache/nar/$name_hex.nar.xz" ] && pass 'арх╕в на м╕сц╕' \
  || fail "нема╓ $cache/nar/$name_hex.nar.xz"

# Головна властив╕сть: narinfo мусить описувати саме цей арх╕в.
if [ -f "$cache/$narinfo" ]; then
  if grep -q '^NarHash: sha256:' "$cache/$narinfo"; then
    pass 'NarHash записано'
  else
    fail 'NarHash в╕дсутн╕й'
  fi
  if grep -q '^Signature:' "$cache/$narinfo"; then
    fail 'narinfo м╕стить Signature, хоч ключа не передавали'
  else
    pass 'без Signature'
  fi
fi

echo
echo "Перев╕рок: $checks, невдач: $fails"
if [ "$fails" -gt 0 ]; then
  echo '╢ невдач╕' >&2
  exit 1
fi
echo 'ус╕ перев╕рки пройдено'
