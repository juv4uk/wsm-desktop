#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# ADR 0044, P1: образ "Комори", зібраний wsm-komora make, мусить читатися ТРЬОМА шляхами,
# і всі три мусять дати один текст: еталон збирача, читач на Pascal (wsm-komora list) і
# незалежний shell-читач (tests/komora-ref-reader.sh). Далі: пошкодження дають помилку,
# а не хибні дані. Пише лише у тимчасову теку.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TOOL=${WSM_KOMORA:-$ROOT/tools/pascal/wsm-komora}
REF=$ROOT/tests/komora-ref-reader.sh
[ -x "$TOOL" ] || { echo "немає $TOOL (make -C tools/pascal wsm-komora)" >&2; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
fails=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fails=$((fails + 1)); }

IMG=$WORK/store.img
"$TOOL" make "$IMG" > "$WORK/expected.txt" || { echo "make не вдався" >&2; exit 1; }
[ "$(wc -c < "$IMG")" -eq 1048576 ] && ok "образ 1 МіБ" || bad "розмір образу"
[ "$(wc -l < "$WORK/expected.txt")" -ge 40 ] && ok "еталон містить перелік пакетів" || bad "еталон закороткий"

"$TOOL" list "$IMG" > "$WORK/pascal.txt" && ok "wsm-komora list" || bad "wsm-komora list"
sh "$ROOT/scripts/compare-text.sh" "$WORK/expected.txt" "$WORK/pascal.txt" >/dev/null 2>&1 && ok "читач Pascal збігається з еталоном збирача" \
  || { bad "читач Pascal не збігається з еталоном"; diff "$WORK/expected.txt" "$WORK/pascal.txt" | head -5; }

sh "$REF" "$IMG" > "$WORK/shell.txt" && ok "shell-читач відпрацював" || bad "shell-читач відмовив"
sh "$ROOT/scripts/compare-text.sh" "$WORK/expected.txt" "$WORK/shell.txt" >/dev/null 2>&1 && ok "shell-читач збігається з еталоном збирача" \
  || { bad "shell-читач не збігається з еталоном"; diff "$WORK/expected.txt" "$WORK/shell.txt" | head -5; }

"$TOOL" rings "$IMG" > "$WORK/rings.txt"
[ "$(cat "$WORK/rings.txt")" = "ring 1 first
ring 2 second
ring 3 third" ] && ok "кільця: first, second, third" || bad "кільця"

# відтворюваність
"$TOOL" make "$WORK/again.img" > /dev/null
cmp -s "$IMG" "$WORK/again.img" && ok "образ відтворюваний побайтово" || bad "образ не відтворюваний"

# відмови
"$TOOL" make "$IMG" > /dev/null 2>&1 && bad "make мусить відмовити для наявного файла" || ok "make відмовляє для наявного файла"
"$TOOL" make /dev/null/x > /dev/null 2>&1 && bad "make мусить відмовити для /dev" || ok "make відмовляє для /dev"
"$TOOL" list "$WORK/нема.img" > /dev/null 2>&1 && bad "list без файла мусить впасти" || ok "list без файла падає"

# зіпсувати байт: змінити байт за зміщенням у копії
flip() { # flip ФАЙЛ ЗМІЩЕННЯ
  b=$(od -An -v -t u1 -j "$2" -N 1 "$1" | tr -d ' \n')
  printf "$(printf '\\%03o' $(( (b ^ 1) & 255 )))" | dd of="$1" bs=1 seek="$2" conv=notrunc 2>/dev/null
}

# 1) байт у першому блоці даних (кореневий каталог чи перший вузол) -> обидва читачі відмовляють
cp "$IMG" "$WORK/bad1.img"
flip "$WORK/bad1.img" $((32 * 4096 + 300))
"$TOOL" list "$WORK/bad1.img" > "$WORK/bad1.out" 2>/dev/null && rc=0 || rc=$?
if [ $rc -ne 0 ]; then ok "Pascal: пошкодження блока 32 дає помилку"
elif sh "$ROOT/scripts/compare-text.sh" "$WORK/expected.txt" "$WORK/bad1.out" >/dev/null 2>&1; then ok "Pascal: байт у блоці 32 не мав наслідків"
else bad "Pascal віддав ХИБНІ дані після пошкодження"; fi
sh "$REF" "$WORK/bad1.img" > "$WORK/bad1s.out" 2>/dev/null && rc=0 || rc=$?
if [ $rc -ne 0 ]; then ok "shell: пошкодження блока 32 дає помилку"
elif sh "$ROOT/scripts/compare-text.sh" "$WORK/expected.txt" "$WORK/bad1s.out" >/dev/null 2>&1; then ok "shell: байт у блоці 32 не мав наслідків"
else bad "shell віддав ХИБНІ дані після пошкодження"; fi

# 2) зіпсувати кожен 4-й блок даних у першому байті: кожен випадок помилка або еталон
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
[ $wrong -eq 0 ] && ok "жодна з $((errs)) помилок/змін у блоках 32..119 не дала хибних даних" || bad "$wrong хибних відповідей"
[ $errs -gt 5 ] && ok "пошкодження блоків даних виявляються ($errs з 22)" || bad "замало виявлених пошкоджень ($errs)"

# 3) обрізаний образ не відкривається
head -c 524288 "$IMG" > "$WORK/short.img"
"$TOOL" list "$WORK/short.img" > /dev/null 2>&1 && bad "обрізаний образ мусить не відкриватись" || ok "обрізаний образ не відкривається"

# 4) нульовий образ
head -c 1048576 /dev/zero > "$WORK/zero.img"
"$TOOL" list "$WORK/zero.img" > /dev/null 2>&1 && bad "нульовий образ мусить не відкриватись" || ok "нульовий образ не відкривається"

[ $fails -eq 0 ] || { echo "провалів: $fails"; exit 1; }
echo "KOMORA_IMAGE_TEST_OK"
