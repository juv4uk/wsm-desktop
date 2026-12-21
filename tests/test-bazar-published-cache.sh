#!/usr/bin/env bash
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# #1272: перевіряє не згенерований fixture, а NAR і narinfo з опублікованого
# кешу цього репозиторію. Усі записи й відмови відбуваються лише в TMP.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)
BAZAR="$ROOT/tools/pascal/bazar"
CACHE="$ROOT/bazar"
INDEX="$CACHE/index.txt"

fail() {
  echo "FAIL  $*" >&2
  exit 1
}
pass() {
  echo "ok    $*"
}

[[ -x "$BAZAR" ]] || fail "немає зібраного Bazar: $BAZAR"
command -v xz >/dev/null 2>&1 || fail "потрібен xz"
[[ -s "$INDEX" ]] || fail "немає опублікованого індексу $INDEX"

# Hodynnyk - малий пакет, який build-bazar-cache.sh включає до кожного
# покоління. Його ID та ім'я narinfo беремо з поточного індексу, не фіксуємо
# хеш у тесті: нове покоління може мати інший вміст.
ENTRY=$(grep -m 1 '^hodynnyk-' "$INDEX" || true)
[[ -n "$ENTRY" ]] || fail "у Bazar index немає hodynnyk"
PACKAGE_ID=
INFO_NAME=
EXTRA=
IFS=' ' read -r PACKAGE_ID INFO_NAME EXTRA <<< "$ENTRY"
[[ -z "$EXTRA" ]] || fail "запис index має більше двох полів"
[[ "$PACKAGE_ID" =~ ^hodynnyk-1[.]0-[0-9a-f]{7}$ ]] || fail "некоректний ID пакета в index"
[[ "$INFO_NAME" =~ ^[0-9a-df-np-sv-z]{32}[.]narinfo$ ]] || fail "некоректне ім'я narinfo в index"

ARCHIVE="$CACHE/nar/$PACKAGE_ID.nar.xz"
INFO="$CACHE/$INFO_NAME"
[[ -s "$ARCHIVE" ]] || fail "немає NAR-архіву $ARCHIVE"
[[ -s "$INFO" ]] || fail "немає narinfo $INFO"
grep -Fxq "StorePath: /bazar/$PACKAGE_ID" "$INFO" || fail "StorePath не відповідає ID"
grep -Fxq "URL: nar/$PACKAGE_ID.nar.xz" "$INFO" || fail "URL не відповідає архіву"
grep -Eq '^NarHash: sha256:[0-9a-df-np-sv-z]{52}$' "$INFO" || fail "NarHash відсутній або некоректний"
grep -Eq '^NarSize: [1-9][0-9]*$' "$INFO" || fail "NarSize відсутній або нульовий"
[[ "$(grep -c '^NarHash: ' "$INFO")" -eq 1 ]] || fail "narinfo має не рівно один NarHash"
[[ "$(grep -c '^NarSize: ' "$INFO")" -eq 1 ]] || fail "narinfo має не рівно один NarSize"
if grep -q '^Signature: ' "$INFO"; then
  fail "цей unsigned cache entry неочікувано містить Signature"
fi
pass "індекс і narinfo описують $PACKAGE_ID"

WORK=$(mktemp -d)
trap 'rm -rf -- "$WORK"' EXIT
PACKAGE_STEM=${PACKAGE_ID%-???????}
[[ "$PACKAGE_STEM" == "hodynnyk-1.0" ]] || fail "картка hodynnyk має неочікувані name/version: $PACKAGE_STEM"
NAR="$WORK/$PACKAGE_STEM.nar"
xz -t -- "$ARCHIVE"
xz -dc -- "$ARCHIVE" > "$NAR"
[[ -s "$NAR" ]] || fail "розпакований NAR порожній"
pass "реальний NAR успішно розпаковано"

# Повний позитивний шлях: Bazar сам обчислює SHA-256 і розмір NAR та
# звіряє їх зі справжнім sidecar до створення staging і публікації.
GOOD_STORE="$WORK/good-store"
"$BAZAR" install "$NAR" --root "$GOOD_STORE" --narinfo "$INFO"
[[ -s "$GOOD_STORE/$PACKAGE_ID/package.card" ]] || fail "пакет не опубліковано у тимчасовому сховищі"
pass "bazar install прийняв справжні NarHash і NarSize"

# Змінюємо перший символ hash, лишаючи його синтаксично коректним Nix32.
# Це перевіряє відмову саме через невідповідність, а не через поганий формат.
ORIGINAL_HASH=$(sed -n 's/^NarHash: sha256://p' "$INFO")
[[ "${#ORIGINAL_HASH}" -eq 52 ]] || fail "не вдалося прочитати повний Nix32 NarHash"
case "${ORIGINAL_HASH:0:1}" in
  0) BAD_FIRST=1 ;;
  *) BAD_FIRST=0 ;;
esac
BAD_HASH="${BAD_FIRST}${ORIGINAL_HASH:1}"
sed "s/^NarHash: sha256:.*/NarHash: sha256:$BAD_HASH/" "$INFO" > "$WORK/bad-hash.narinfo"
BAD_HASH_STORE="$WORK/rejected-hash-store"
if "$BAZAR" install "$NAR" --root "$BAD_HASH_STORE" --narinfo "$WORK/bad-hash.narinfo" > "$WORK/bad-hash.log" 2>&1; then
  fail "bazar install прийняв підмінений NarHash"
fi
[[ ! -e "$BAD_HASH_STORE" ]] || fail "після хибного NarHash було створено сховище"
grep -q 'NarHash' "$WORK/bad-hash.log" || fail "відмова не назвала поле NarHash"
pass "підмінений NarHash відхилено до створення сховища з правильною причиною"

sed 's/^NarSize: [0-9][0-9]*$/NarSize: 0/' "$INFO" > "$WORK/bad-size.narinfo"
grep -Fxq 'NarSize: 0' "$WORK/bad-size.narinfo" || fail "не вдалося підмінити NarSize"
BAD_SIZE_STORE="$WORK/rejected-size-store"
if "$BAZAR" install "$NAR" --root "$BAD_SIZE_STORE" --narinfo "$WORK/bad-size.narinfo" > "$WORK/bad-size.log" 2>&1; then
  fail "bazar install прийняв підмінений NarSize"
fi
[[ ! -e "$BAD_SIZE_STORE" ]] || fail "після хибного NarSize було створено сховище"
grep -q 'NarSize' "$WORK/bad-size.log" || fail "відмова не назвала поле NarSize"
pass "підмінений NarSize відхилено до створення сховища з правильною причиною"

# Той самий архів і його sidecar проходять також крізь реальний host-адаптер
# системного вікна. Це доводить зв'язок narinfo -> BazarManager -> видимий статус,
# а не лише окрему поведінку CLI та тестового callback.
HOST_TEST="$ROOT/ui/build/vy-packages-host-selftest"
[[ -x "$HOST_TEST" ]] || fail "немає host-віконного самотесту $HOST_TEST"

GOOD_WINDOW_ROOT="$WORK/window-good-store"
BAD_HASH_WINDOW_ROOT="$WORK/window-bad-hash-store"
BAD_SIZE_WINDOW_ROOT="$WORK/window-bad-size-store"
GOOD_WINDOW_DIR="$WORK/window-good"
BAD_HASH_WINDOW_DIR="$WORK/window-bad-hash"
BAD_SIZE_WINDOW_DIR="$WORK/window-bad-size"
mkdir -p "$GOOD_WINDOW_ROOT" "$BAD_HASH_WINDOW_ROOT" "$BAD_SIZE_WINDOW_ROOT" \
  "$GOOD_WINDOW_DIR" "$BAD_HASH_WINDOW_DIR" "$BAD_SIZE_WINDOW_DIR"

# HostInstall виводить id/version із назви файлу, тому кожна копія зберігає
# канонічне "id-version.nar", а окремі теки розділяють sidecar-файли.
GOOD_WINDOW_NAR="$GOOD_WINDOW_DIR/$PACKAGE_STEM.nar"
BAD_HASH_WINDOW_NAR="$BAD_HASH_WINDOW_DIR/$PACKAGE_STEM.nar"
BAD_SIZE_WINDOW_NAR="$BAD_SIZE_WINDOW_DIR/$PACKAGE_STEM.nar"
cp -- "$NAR" "$GOOD_WINDOW_NAR"
cp -- "$NAR" "$BAD_HASH_WINDOW_NAR"
cp -- "$NAR" "$BAD_SIZE_WINDOW_NAR"
cp -- "$INFO" "$GOOD_WINDOW_DIR/$PACKAGE_STEM.narinfo"
cp -- "$WORK/bad-hash.narinfo" "$BAD_HASH_WINDOW_DIR/$PACKAGE_STEM.narinfo"
cp -- "$WORK/bad-size.narinfo" "$BAD_SIZE_WINDOW_DIR/$PACKAGE_STEM.narinfo"

BAZAR_ROOT="$GOOD_WINDOW_ROOT" BAZAR_TRUSTED_KEYS= BAZAR_CPU_LEVEL=v1 \
  "$HOST_TEST" \
  "$GOOD_WINDOW_ROOT" "$GOOD_WINDOW_NAR" \
  "$BAD_HASH_WINDOW_ROOT" "$BAD_HASH_WINDOW_NAR" \
  "$BAD_SIZE_WINDOW_ROOT" "$BAD_SIZE_WINDOW_NAR" \
  "$PACKAGE_ID"
pass "системне вікно прийняло справжній narinfo через host-адаптер і показало обидві відмови"

echo "BAZAR_PUBLISHED_CACHE_OK $PACKAGE_ID"
