#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# ADR 0044, P2: програми лежать у /bazar. `wsm-komora populate-cache` бере пакети з кешу bazar/
# (index.txt, narinfo, nar/*.nar.xz), перевіряє їх, розгортає й записує в розділ /bazar GPT-образу.
# Еталон складається окремо: `bazar-source deploy` розгортає ті самі пакети в теку, ключі це NarHash
# з `bazar-source verify`, а перелік файлів складають find/stat/sha256sum. Вміст тому читає shell-читач.
# Беруться пакети поточного system.manifest без fpc (великий і лише сповільнює). Пише лише у тимчасову теку.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
KOM=${WSM_KOMORA:-$ROOT/tools/pascal/wsm-komora}
GPT=${WSM_GPT_IMAGE:-$ROOT/tools/pascal/wsm-gpt-image}
SRC=${WSM_BAZAR_SOURCE:-$ROOT/tools/pascal/bazar-source}
CACHE=${WSM_BAZAR_CACHE:-$ROOT/bazar}
REF=$ROOT/tests/komora-ref-reader.sh
for t in "$KOM" "$GPT" "$SRC"; do
  [ -x "$t" ] || { echo "немає $t" >&2; exit 1; }
done
[ -f "$CACHE/system.manifest" ] || { echo "немає $CACHE/system.manifest" >&2; exit 1; }
command -v sfdisk >/dev/null 2>&1 || { echo "потрібен sfdisk (util-linux)" >&2; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
fails=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fails=$((fails + 1)); }

IDS=$(sed -n 's/^package\.[0-9]*=//p' "$CACHE/system.manifest" | grep -v '^fpc-' || true)
[ -n "$IDS" ] || { echo "у system.manifest нема пакетів, крім fpc" >&2; exit 1; }
count=$(printf '%s\n' "$IDS" | wc -l)
ok "пакетів із кешу для проби: $count"

# --- еталон: розгортання тим самим кодом, що й інсталятор, але окремим викликом ---
mkdir "$WORK/scratch"
# shellcheck disable=SC2086
"$SRC" deploy "$CACHE" "$WORK/scratch" 1 "$WORK/store" $IDS > "$WORK/deploy.out" 2> "$WORK/deploy.err" \
  && ok "bazar-source deploy (еталон)" || { bad "bazar-source deploy"; cat "$WORK/deploy.err"; exit 1; }

hostlist() { # hostlist ТЕКА ПРЕФІКС
  local _d _p _n _f _t _m
  _d=$1; _p=$2
  ls -A "$_d" | LC_ALL=C sort | while IFS= read -r _n; do
    _f="$_d/$_n"
    if [ -L "$_f" ]; then
      _t=$(readlink "$_f")
      printf '%s link 0 %s %s\n' "$_p$_n" "$(printf '%s' "$_t" | wc -c)" "$(printf '%s' "$_t" | sha256sum | cut -d' ' -f1)"
    elif [ -d "$_f" ]; then
      printf '%s dir 0 0 -\n' "$_p$_n"
      hostlist "$_f" "$_p$_n/"
    else
      _m=0; case $(stat -c %A "$_f") in ???x*) _m=1 ;; esac
      printf '%s file %s %s %s\n' "$_p$_n" "$_m" "$(stat -c %s "$_f")" "$(sha256sum < "$_f" | cut -d' ' -f1)"
    fi
  done
}

# ключ = NarHash з verify, ID з рядка "перевірено ID розмір байт sha256:HEX".
# Перше й четверте слова цього рядка - KOI8-U (джерела Pascal фізично в
# KOI8-U), тож у UTF-8 вони не збігаються і розбір мовчки давав нуль ключів.
# Беремо лише ASCII-частину: шаблон не містить жодного кириличного символу,
# а ID і sha256:HEX стоять на своїх місцях. LC_ALL=C обов'язковий: у UTF-8
# локалі sed не зіставляє байти KOI8-U (це не UTF-8 послідовності) і мовчки
# не дає нічого.
# shellcheck disable=SC2086
"$SRC" verify "$CACHE" "$WORK/scratch" 1 $IDS \
  | LC_ALL=C sed -n 's/^[^ ]* \([^ ]*\) [^ ]* [^ ]* sha256:\([0-9a-f][0-9a-f]*\)$/\2 \1/p' \
  | LC_ALL=C sort > "$WORK/keys.txt"
[ "$(wc -l < "$WORK/keys.txt")" -eq "$count" ] && ok "ключі NAR зібрані ($count)" || bad "ключі NAR"

: > "$WORK/expected.txt"
while read -r key id; do
  printf 'pkg %s\n' "$key" >> "$WORK/expected.txt"
  hostlist "$WORK/store/$id" "" >> "$WORK/expected.txt"
done < "$WORK/keys.txt"

cache_before=$(cd "$CACHE" && ls -lR --time-style=full-iso | sha256sum)
# --- образ і запис ---
IMG=$WORK/disk.img
"$GPT" make "$IMG" 128 64 cache-seed > /dev/null
esp_before=$(tail -c +$((2048 * 512 + 1)) "$IMG" | head -c $((131072 * 512)) | sha256sum | cut -d' ' -f1)
# shellcheck disable=SC2086
"$KOM" populate-cache "$IMG" cache-seed "$CACHE" 1 $IDS > "$WORK/pop.out" 2> "$WORK/pop.err" \
  && ok "wsm-komora populate-cache" || { bad "populate-cache"; cat "$WORK/pop.err"; exit 1; }
[ "$(sed -n 's/^komora.packages=//p' "$WORK/pop.out")" = "$count" ] && ok "записано пакетів: $count" || bad "кількість пакетів"
for id in $IDS; do
  grep -qx "komora.package=$id" "$WORK/pop.out" || bad "у звіті нема $id"
done

DUMP=$(sfdisk -d "$IMG")
line=$(printf '%s\n' "$DUMP" | grep '0FC63DAF-8483-4772-8E79-3D69D8477DE4')
start=$(printf '%s\n' "$line" | sed -n 's/.*start= *\([0-9]*\),.*/\1/p')
size=$(printf '%s\n' "$line" | sed -n 's/.*size= *\([0-9]*\),.*/\1/p')
base=$((start * 512)); blocks=$((size * 512 / 4096))
{ cat "$WORK/expected.txt"; echo "komora.generation=1"; echo "komora.blocks=$blocks"; } > "$WORK/expected-full.txt"

sh "$REF" "$IMG" "$base" "$blocks" > "$WORK/shell.txt" 2> "$WORK/shell.err" \
  && ok "shell-читач прочитав розділ /bazar" || { bad "shell-читач"; cat "$WORK/shell.err"; }
cmp -s "$WORK/expected-full.txt" "$WORK/shell.txt" \
  && ok "у /bazar рівно ті пакети, що розгорнув інсталятор: імена, режими, розміри, SHA-256 ($(wc -l < "$WORK/expected.txt") рядків)" \
  || { bad "вміст /bazar не збігається з розгорнутими пакетами"; diff "$WORK/expected-full.txt" "$WORK/shell.txt" | head -8; }

esp_after=$(tail -c +$((2048 * 512 + 1)) "$IMG" | head -c $((131072 * 512)) | sha256sum | cut -d' ' -f1)
[ "$esp_before" = "$esp_after" ] && ok "ESP не змінився" || bad "ESP змінився"
sfdisk --verify "$IMG" > /dev/null 2>&1 && ok "sfdisk --verify" || bad "sfdisk --verify"
cache_after=$(cd "$CACHE" && ls -lR --time-style=full-iso | sha256sum)
[ "$cache_before" = "$cache_after" ] && ok "кеш не змінено (імена, розміри, часи)" || bad "кеш змінено"

# --- кеш лише читається, тимчасове сховище знято ---
left=$(ls -d "${TMPDIR:-/tmp}"/komora-cache-* 2>/dev/null | wc -l)
[ "$left" -eq 0 ] && ok "тимчасове сховище знято" || bad "лишилось тимчасових тек: $left"

# --- відмови ---
IMG2=$WORK/disk2.img
"$GPT" make "$IMG2" 128 64 cache-seed > /dev/null
"$KOM" populate-cache "$IMG2" s "$CACHE" 1 нема-такого-1.0-0000000 > /dev/null 2>&1 \
  && bad "невідомий ID" || ok "невідомий ID відхилено"
"$KOM" populate-cache "$IMG2" s "$CACHE" 9 $IDS > /dev/null 2>&1 \
  && bad "рівень 9" || ok "рівень поза 1..4 відхилено"
"$KOM" populate-cache "$IMG2" s "$WORK/нема-кешу" 1 > /dev/null 2>&1 \
  && bad "нема кешу" || ok "відсутній кеш відхилено"
"$KOM" populate-cache /dev/null/x s "$CACHE" 1 $IDS > /dev/null 2>&1 \
  && bad "пристрій" || ok "шлях під /dev відхилено"
# після відмови образ лишився з порожнім розділом (жодного покоління)
sh "$REF" "$IMG2" "$base" "$blocks" > /dev/null 2>&1 \
  && bad "після відмови образ не мав би читатись як "Комора"" || ok "після відмов розділ не містить половини запису"
left=$(ls -d "${TMPDIR:-/tmp}"/komora-cache-* 2>/dev/null | wc -l)
[ "$left" -eq 0 ] && ok "після відмов тимчасових тек нема" || bad "після відмов лишилось тимчасових тек: $left"

[ $fails -eq 0 ] || { echo "провалів: $fails"; exit 1; }
echo "KOMORA_CACHE_TEST_OK"
