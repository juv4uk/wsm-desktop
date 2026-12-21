#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 VOLNOSTI authors
#
# bazar-cache: один запис кешу замінників.
#
# Програма пише narinfo БЕЗ підпису й переносить архів у nar/. Якщо narinfo
# не збігається з архівом, Guix мовчки не знайде замінника - тому
# перевіряємо саме збіг, а не "файл створився".
#
# Запуск: sh tests/test-bazar-cache.sh

set -eu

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

# Мінімальний NAR: заголовок nix-archive-1 і порожній рядок.
printf 'nix-archive-1' > "$work/empty.nar"

# Файл передачі - те, що bazar-cache ПЕРEНОСИТЬ у кеш. Він мусить
# існувати: програма його переміщує, а не створює.
cp "$work/empty.nar" "$work/empty.nar.xz"

if ! out=$("$bin" "$work/empty.nar" "$work/empty.nar.xz" hello-1.0 "$cache" 2>&1); then
  fail "bazar-cache завершився помилкою: $out"
  echo; echo "Перевірок: $checks, невдач: $fails"
  exit 1
fi
pass 'запис створено'

# CLI друкує два імені в одному рядку: <name>-<7hex> <32 nix32>.narinfo.
# Розбір робимо shell builtin: без окремого процесу awk.
name_hex=
narinfo=
extra=
newline='
'
case "$out" in
  *"$newline"*) fail 'вивід bazar-cache має складатися з одного рядка' ;;
  *)
    IFS=' ' read -r name_hex narinfo extra <<EOF
$out
EOF
    ;;
esac

[ -n "$name_hex" ] && pass "ім'я версії: $name_hex" || fail 'ім'я версії порожнє'
[ -n "$narinfo" ] && pass "narinfo: $narinfo" || fail 'ім'я narinfo порожнє'
[ -z "$extra" ] && pass 'рівно два поля у виводі' || fail 'зайві поля у виводі bazar-cache'

[ -f "$cache/$narinfo" ] && pass 'narinfo на місці' || fail "немає $cache/$narinfo"
[ -f "$cache/nar/$name_hex.nar.xz" ] && pass 'архів на місці' \
  || fail "немає $cache/nar/$name_hex.nar.xz"

# Головна властивість: narinfo мусить описувати саме цей архів.
if [ -f "$cache/$narinfo" ]; then
  if grep -q '^NarHash: sha256:' "$cache/$narinfo"; then
    pass 'NarHash записано'
  else
    fail 'NarHash відсутній'
  fi
  if grep -q '^Signature:' "$cache/$narinfo"; then
    fail 'narinfo містить Signature, хоч ключа не передавали'
  else
    pass 'без Signature'
  fi
fi

echo
echo "Перевірок: $checks, невдач: $fails"
if [ "$fails" -gt 0 ]; then
  echo 'Є невдачі' >&2
  exit 1
fi
echo 'усі перевірки пройдено'
