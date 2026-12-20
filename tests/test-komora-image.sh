#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# ADR 0044, P1: образ "Комори", з╕браний wsm-komora make, мусить читатися ТРЬОМА шляхами,
# ╕ вс╕ три мусять дати один текст: еталон збирача, читач на Pascal (wsm-komora list) ╕
# незалежний shell-читач (tests/komora-ref-reader.sh). Дал╕: пошкодження дають помилку,
# а не хибн╕ дан╕. Пише лише у тимчасову теку.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TOOL=${WSM_KOMORA:-$ROOT/tools/pascal/wsm-komora}
REF=$ROOT/tests/komora-ref-reader.sh
[ -x "$TOOL" ] || { echo "нема╓ $TOOL (make -C tools/pascal wsm-komora)" >&2; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
fails=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fails=$((fails + 1)); }

IMG=$WORK/store.img
"$TOOL" make "$IMG" > "$WORK/expected.txt" || { echo "make не вдався" >&2; exit 1; }
[ "$(wc -c < "$IMG")" -eq 1048576 ] && ok "образ 1 М╕Б" || bad "розм╕р образу"
[ "$(wc -l < "$WORK/expected.txt")" -ge 40 ] && ok "еталон м╕стить перел╕к пакет╕в" || bad "еталон закороткий"

"$TOOL" list "$IMG" > "$WORK/pascal.txt" && ok "wsm-komora list" || bad "wsm-komora list"
sh "$ROOT/scripts/compare-text.sh" "$WORK/expected.txt" "$WORK/pascal.txt" >/dev/null 2>&1 && ok "читач Pascal зб╕га╓ться з еталоном збирача" \
  || { bad "читач Pascal не зб╕га╓ться з еталоном"; diff "$WORK/expected.txt" "$WORK/pascal.txt" | head -5; }

sh "$REF" "$IMG" > "$WORK/shell.txt" && ok "shell-читач в╕дпрацював" || bad "shell-читач в╕дмовив"
sh "$ROOT/scripts/compare-text.sh" "$WORK/expected.txt" "$WORK/shell.txt" >/dev/null 2>&1 && ok "shell-читач зб╕га╓ться з еталоном збирача" \
  || { bad "shell-читач не зб╕га╓ться з еталоном"; diff "$WORK/expected.txt" "$WORK/shell.txt" | head -5; }

"$TOOL" rings "$IMG" > "$WORK/rings.txt"
[ "$(cat "$WORK/rings.txt")" = "ring 1 first
ring 2 second
ring 3 third" ] && ok "к╕льця: first, second, third" || bad "к╕льця"

# в╕дтворюван╕сть
"$TOOL" make "$WORK/again.img" > /dev/null
cmp -s "$IMG" "$WORK/again.img" && ok "образ в╕дтворюваний побайтово" || bad "образ не в╕дтворюваний"

# в╕дмови
"$TOOL" make "$IMG" > /dev/null 2>&1 && bad "make мусить в╕дмовити для наявного файла" || ok "make в╕дмовля╓ для наявного файла"
"$TOOL" make /dev/null/x > /dev/null 2>&1 && bad "make мусить в╕дмовити для /dev" || ok "make в╕дмовля╓ для /dev"
"$TOOL" list "$WORK/нема.img" > /dev/null 2>&1 && bad "list без файла мусить впасти" || ok "list без файла пада╓"

# з╕псувати байт: зм╕нити байт за зм╕щенням у коп╕╖
flip() { # flip ФАЙЛ ЗМ╤ЩЕННЯ
  b=$(od -An -v -t u1 -j "$2" -N 1 "$1" | tr -d ' \n')
  printf "$(printf '\\%03o' $(( (b ^ 1) & 255 )))" | dd of="$1" bs=1 seek="$2" conv=notrunc 2>/dev/null
}

# 1) байт у першому блоц╕ даних (кореневий каталог чи перший вузол) -> обидва читач╕ в╕дмовляють
cp "$IMG" "$WORK/bad1.img"
flip "$WORK/bad1.img" $((32 * 4096 + 300))
"$TOOL" list "$WORK/bad1.img" > "$WORK/bad1.out" 2>/dev/null && rc=0 || rc=$?
if [ $rc -ne 0 ]; then ok "Pascal: пошкодження блока 32 да╓ помилку"
elif sh "$ROOT/scripts/compare-text.sh" "$WORK/expected.txt" "$WORK/bad1.out" >/dev/null 2>&1; then ok "Pascal: байт у блоц╕ 32 не мав насл╕дк╕в"
else bad "Pascal в╕ддав ХИБН╤ дан╕ п╕сля пошкодження"; fi
sh "$REF" "$WORK/bad1.img" > "$WORK/bad1s.out" 2>/dev/null && rc=0 || rc=$?
if [ $rc -ne 0 ]; then ok "shell: пошкодження блока 32 да╓ помилку"
elif sh "$ROOT/scripts/compare-text.sh" "$WORK/expected.txt" "$WORK/bad1s.out" >/dev/null 2>&1; then ok "shell: байт у блоц╕ 32 не мав насл╕дк╕в"
else bad "shell в╕ддав ХИБН╤ дан╕ п╕сля пошкодження"; fi

# 2) з╕псувати кожен 4-й блок даних у першому байт╕: кожен випадок помилка або еталон
wrong=0; errs=0
nf=$(( $("$TOOL" list "$IMG" | sed -n 's/^komora.blocks=//p') ))
blk=32
while [ $blk -lt 120 ]; do
  cp "$IMG" "$WORK/bad2.img"
  flip "$WORK/bad2.img" $((blk * 4096 + 7))
  if "$TOOL" list "$WORK/bad2.img" > "$WORK/bad2.out" 2>/dev/null; then
    sh "$ROOT/scripts/compare-text.sh" "$WORK/expected.txt" "$WORK/bad2.out" >/dev/null 2>&1 || wrong=$((wrong + 1))
  else
    errs=$((errs + 1))
  fi
  blk=$((blk + 4))
done
[ $wrong -eq 0 ] && ok "жодна з $((errs)) помилок/зм╕н у блоках 32..119 не дала хибних даних" || bad "$wrong хибних в╕дпов╕дей"
[ $errs -gt 5 ] && ok "пошкодження блок╕в даних виявляються ($errs з 22)" || bad "замало виявлених пошкоджень ($errs)"

# 3) обр╕заний образ не в╕дкрива╓ться
head -c 524288 "$IMG" > "$WORK/short.img"
"$TOOL" list "$WORK/short.img" > /dev/null 2>&1 && bad "обр╕заний образ мусить не в╕дкриватись" || ok "обр╕заний образ не в╕дкрива╓ться"

# 4) нульовий образ
head -c 1048576 /dev/zero > "$WORK/zero.img"
"$TOOL" list "$WORK/zero.img" > /dev/null 2>&1 && bad "нульовий образ мусить не в╕дкриватись" || ok "нульовий образ не в╕дкрива╓ться"

[ $fails -eq 0 ] || { echo "провал╕в: $fails"; exit 1; }
echo "KOMORA_IMAGE_TEST_OK"
