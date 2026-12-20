#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# ADR 0044, P2: wsm-komora populate запису╓ "Комору" у розд╕л /bazar GPT-образу з реальних тек.
# Незалежна перев╕рка: розташування розд╕лу з sfdisk (не з нашого коду), вм╕ст чита╓ shell-читач
# (tests/komora-ref-reader.sh) ╕з в╕дступом розд╕лу й пор╕вню╓ з перел╕ком, який shell сам склада╓
# з вих╕дних тек (find/stat/sha256sum). ESP ╕ таблиця GPT не мають зм╕нитись. Пише лише у тимчасову теку.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
KOM=${WSM_KOMORA:-$ROOT/tools/pascal/wsm-komora}
GPT=${WSM_GPT_IMAGE:-$ROOT/tools/pascal/wsm-gpt-image}
REF=$ROOT/tests/komora-ref-reader.sh
for t in "$KOM" "$GPT"; do
  [ -x "$t" ] || { echo "нема╓ $t (make -C tools/pascal wsm-komora wsm-gpt-image)" >&2; exit 1; }
done
command -v sfdisk >/dev/null 2>&1 || { echo "потр╕бен sfdisk (util-linux)" >&2; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
fails=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fails=$((fails + 1)); }

# --- вих╕дн╕ пакети ---
P1=$WORK/src/one
P2=$WORK/src/two
mkdir -p "$P1/bin" "$P1/sub/deep" "$P1/emptydir" "$P2"
printf 'readme text' > "$P1/README"
: > "$P1/empty"
head -c 5000 /dev/urandom > "$P1/bin/run"; chmod 755 "$P1/bin/run"
printf 'echo hi' > "$P1/bin/hello"; chmod 755 "$P1/bin/hello"
head -c 3840 /dev/zero | tr '\0' a > "$P1/inline-max"
head -c 3841 /dev/zero | tr '\0' b > "$P1/merkle-min"
head -c 4097 /dev/urandom > "$P1/two-blocks"
head -c 600000 /dev/urandom > "$P1/big"
printf 'a b' > "$P1/a b"
printf 'Z' > "$P1/Z"
printf 'utf8' > "$P1/файл"
printf 'deep' > "$P1/sub/deep/file"
ln -s bin/run "$P1/link"
ln -s /nonexistent/absolute "$P1/dangling"
printf 'one file' > "$P2/only"
K1=1111111111111111111111111111111111111111111111111111111111111111
K2=0000000000000000000000000000000000000000000000000000000000000002

# --- образ ---
IMG=$WORK/disk.img
"$GPT" make "$IMG" 128 64 "ci-seed" > "$WORK/make.out"
[ -f "$IMG" ] && ok "wsm-gpt-image створив образ" || { bad "образ"; exit 1; }
esp_before=$(tail -c +$((2048 * 512 + 1)) "$IMG" | head -c $((131072 * 512)) | sha256sum | cut -d' ' -f1)

"$KOM" populate "$IMG" ci-seed "$K1:$P1" "$K2:$P2" > "$WORK/pop.out" 2> "$WORK/pop.err" \
  && ok "wsm-komora populate" || { bad "populate"; cat "$WORK/pop.err"; exit 1; }

# --- розташування розд╕лу з sfdisk ---
DUMP=$(sfdisk -d "$IMG")
line=$(printf '%s\n' "$DUMP" | grep '0FC63DAF-8483-4772-8E79-3D69D8477DE4')
start=$(printf '%s\n' "$line" | sed -n 's/.*start= *\([0-9]*\),.*/\1/p')
size=$(printf '%s\n' "$line" | sed -n 's/.*size= *\([0-9]*\),.*/\1/p')
base=$((start * 512))
blocks=$((size * 512 / 4096))
[ "$(sed -n 's/^komora.base=//p' "$WORK/pop.out")" = "$base" ] && ok "komora.base зб╕га╓ться з sfdisk ($base)" || bad "komora.base"
[ "$(sed -n 's/^komora.blocks=//p' "$WORK/pop.out")" = "$blocks" ] && ok "komora.blocks зб╕га╓ться з sfdisk ($blocks)" || bad "komora.blocks"
[ "$(sed -n 's/^komora.generation=//p' "$WORK/pop.out")" = "1" ] && ok "покол╕ння 1" || bad "покол╕ння"

# --- еталонний перел╕к ╕з вих╕дних тек, складений shell ---
hostlist() { # hostlist ТЕКА ПРЕФ╤КС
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
{
  printf 'pkg %s\n' "$K2"; hostlist "$P2" ""
  printf 'pkg %s\n' "$K1"; hostlist "$P1" ""
  echo "komora.generation=1"
  echo "komora.blocks=$blocks"
} > "$WORK/expected.txt"
[ "$(wc -l < "$WORK/expected.txt")" -gt 20 ] && ok "еталонний перел╕к складений ($(wc -l < "$WORK/expected.txt") рядк╕в)" || bad "еталон закороткий"

sh "$REF" "$IMG" "$base" "$blocks" > "$WORK/shell.txt" 2> "$WORK/shell.err" \
  && ok "shell-читач в╕дпрацював на розд╕л╕ з╕ зм╕щенням $base" || { bad "shell-читач"; cat "$WORK/shell.err"; }
sh "$ROOT/scripts/compare-text.sh" "$WORK/expected.txt" "$WORK/shell.txt" \
  && ok "том зб╕га╓ться з вих╕дними теками (незалежн╕ шляхи: find/stat/sha256sum ╕ shell-читач)" \
  || { bad "том не зб╕га╓ться з вих╕дними теками"; diff "$WORK/expected.txt" "$WORK/shell.txt" | head -8; }

# --- н╕чого поза розд╕лом не зачеплено ---
esp_after=$(tail -c +$((2048 * 512 + 1)) "$IMG" | head -c $((131072 * 512)) | sha256sum | cut -d' ' -f1)
[ "$esp_before" = "$esp_after" ] && ok "ESP не зм╕нився" || bad "ESP зм╕нився"
sfdisk --verify "$IMG" > /dev/null 2>&1 && ok "sfdisk --verify п╕сля запису" || bad "sfdisk --verify"
"$GPT" verify "$IMG" > /dev/null 2>&1 && ok "wsm-gpt-image verify п╕сля запису" || bad "gpt verify"

# --- в╕дтворюван╕сть ---
IMG2=$WORK/disk2.img
"$GPT" make "$IMG2" 128 64 "ci-seed" > /dev/null
"$KOM" populate "$IMG2" ci-seed "$K2:$P2" "$K1:$P1" > /dev/null
cmp -s "$IMG" "$IMG2" && ok "образ в╕дтворюваний (порядок аргумент╕в не важливий)" || bad "образ не в╕дтворюваний"

# --- з╕псований образ: shell-читач в╕дмовля╓ або в╕дда╓ той самий текст ---
wrong=0; errs=0; blk=40
while [ $blk -lt 200 ]; do
  cp "$IMG" "$WORK/bad.img"
  b=$(od -An -v -t u1 -j $((base + blk * 4096 + 9)) -N 1 "$WORK/bad.img" | tr -d ' \n')
  printf "$(printf '\\%03o' $(( (b ^ 1) & 255 )))" | dd of="$WORK/bad.img" bs=1 seek=$((base + blk * 4096 + 9)) conv=notrunc 2>/dev/null
  if sh "$REF" "$WORK/bad.img" "$base" "$blocks" > "$WORK/bad.txt" 2>/dev/null; then
    cmp -s "$WORK/expected.txt" "$WORK/bad.txt" || wrong=$((wrong + 1))
  else
    errs=$((errs + 1))
  fi
  blk=$((blk + 13))
done
[ $wrong -eq 0 ] && ok "жодне з пошкоджень не дало хибних даних" || bad "$wrong хибних в╕дпов╕дей"
[ $errs -gt 3 ] && ok "пошкодження виявляються ($errs)" || bad "замало виявлених пошкоджень ($errs)"

# --- в╕дмови ---
"$KOM" populate /dev/null/x s "$K1:$P1" > /dev/null 2>&1 && bad "пристр╕й мусить бути в╕дхилений" || ok "шлях п╕д /dev в╕дхилено"
"$KOM" populate "$WORK/нема.img" s "$K1:$P1" > /dev/null 2>&1 && bad "нема образу" || ok "в╕дсутн╕й образ в╕дхилено"
"$KOM" populate "$IMG" s "abc:$P1" > /dev/null 2>&1 && bad "поганий ключ" || ok "поганий ключ в╕дхилено"
"$KOM" populate "$IMG" s "$K1:$WORK/нема" > /dev/null 2>&1 && bad "нема теки" || ok "в╕дсутню теку пакета в╕дхилено"
mkfifo "$WORK/src/two/pipe"
"$KOM" populate "$IMG" s "$K2:$P2" > /dev/null 2>&1 && bad "FIFO" || ok "канал FIFO у пакет╕ в╕дхилено"

[ $fails -eq 0 ] || { echo "провал╕в: $fails"; exit 1; }
echo "KOMORA_POPULATE_TEST_OK"
