#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# #1272: перев╕ря╓ не згенерований fixture, а NAR ╕ narinfo з опубл╕кованого
# кешу цього репозитор╕ю. Ус╕ записи й в╕дмови в╕дбуваються лише в TMP.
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

[[ -x "$BAZAR" ]] || fail "нема╓ з╕браного Bazar: $BAZAR"
command -v xz >/dev/null 2>&1 || fail "потр╕бен xz"
[[ -s "$INDEX" ]] || fail "нема╓ опубл╕кованого ╕ндексу $INDEX"

# Hodynnyk - малий пакет, який build-bazar-cache.sh включа╓ до кожного
# покол╕ння. Його ID та ╕м'я narinfo беремо з поточного ╕ндексу, не ф╕ксу╓мо
# хеш у тест╕: нове покол╕ння може мати ╕нший вм╕ст.
ENTRY=$(grep -m 1 '^hodynnyk-' "$INDEX" || true)
[[ -n "$ENTRY" ]] || fail "у Bazar index нема╓ hodynnyk"
PACKAGE_ID=
INFO_NAME=
EXTRA=
IFS=' ' read -r PACKAGE_ID INFO_NAME EXTRA <<< "$ENTRY"
[[ -z "$EXTRA" ]] || fail "запис index ма╓ б╕льше двох пол╕в"
[[ "$PACKAGE_ID" =~ ^hodynnyk-1[.]0-[0-9a-f]{7}$ ]] || fail "некоректний ID пакета в index"
[[ "$INFO_NAME" =~ ^[0-9a-df-np-sv-z]{32}[.]narinfo$ ]] || fail "некоректне ╕м'я narinfo в index"

ARCHIVE="$CACHE/nar/$PACKAGE_ID.nar.xz"
INFO="$CACHE/$INFO_NAME"
[[ -s "$ARCHIVE" ]] || fail "нема╓ NAR-арх╕ву $ARCHIVE"
[[ -s "$INFO" ]] || fail "нема╓ narinfo $INFO"
grep -Fxq "StorePath: /bazar/$PACKAGE_ID" "$INFO" || fail "StorePath не в╕дпов╕да╓ ID"
grep -Fxq "URL: nar/$PACKAGE_ID.nar.xz" "$INFO" || fail "URL не в╕дпов╕да╓ арх╕ву"
grep -Eq '^NarHash: sha256:[0-9a-df-np-sv-z]{52}$' "$INFO" || fail "NarHash в╕дсутн╕й або некоректний"
grep -Eq '^NarSize: [1-9][0-9]*$' "$INFO" || fail "NarSize в╕дсутн╕й або нульовий"
[[ "$(grep -c '^NarHash: ' "$INFO")" -eq 1 ]] || fail "narinfo ма╓ не р╕вно один NarHash"
[[ "$(grep -c '^NarSize: ' "$INFO")" -eq 1 ]] || fail "narinfo ма╓ не р╕вно один NarSize"
if grep -q '^Signature: ' "$INFO"; then
  fail "цей unsigned cache entry неоч╕кувано м╕стить Signature"
fi
pass "╕ндекс ╕ narinfo описують $PACKAGE_ID"

WORK=$(mktemp -d)
trap 'rm -rf -- "$WORK"' EXIT
PACKAGE_STEM=${PACKAGE_ID%-???????}
[[ "$PACKAGE_STEM" == "hodynnyk-1.0" ]] || fail "картка hodynnyk ма╓ неоч╕куван╕ name/version: $PACKAGE_STEM"
NAR="$WORK/$PACKAGE_STEM.nar"
xz -t -- "$ARCHIVE"
xz -dc -- "$ARCHIVE" > "$NAR"
[[ -s "$NAR" ]] || fail "розпакований NAR порожн╕й"
pass "реальний NAR усп╕шно розпаковано"

# Повний позитивний шлях: Bazar сам обчислю╓ SHA-256 ╕ розм╕р NAR та
# зв╕ря╓ ╖х з╕ справжн╕м sidecar до створення staging ╕ публ╕кац╕╖.
GOOD_STORE="$WORK/good-store"
"$BAZAR" install "$NAR" --root "$GOOD_STORE" --narinfo "$INFO"
[[ -s "$GOOD_STORE/$PACKAGE_ID/package.card" ]] || fail "пакет не опубл╕ковано у тимчасовому сховищ╕"
pass "bazar install прийняв справжн╕ NarHash ╕ NarSize"

# Зм╕ню╓мо перший символ hash, лишаючи його синтаксично коректним Nix32.
# Це перев╕ря╓ в╕дмову саме через нев╕дпов╕дн╕сть, а не через поганий формат.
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
  fail "bazar install прийняв п╕дм╕нений NarHash"
fi
[[ ! -e "$BAD_HASH_STORE" ]] || fail "п╕сля хибного NarHash було створено сховище"
grep -q 'NarHash' "$WORK/bad-hash.log" || fail "в╕дмова не назвала поле NarHash"
pass "п╕дм╕нений NarHash в╕дхилено до створення сховища з правильною причиною"

sed 's/^NarSize: [0-9][0-9]*$/NarSize: 0/' "$INFO" > "$WORK/bad-size.narinfo"
grep -Fxq 'NarSize: 0' "$WORK/bad-size.narinfo" || fail "не вдалося п╕дм╕нити NarSize"
BAD_SIZE_STORE="$WORK/rejected-size-store"
if "$BAZAR" install "$NAR" --root "$BAD_SIZE_STORE" --narinfo "$WORK/bad-size.narinfo" > "$WORK/bad-size.log" 2>&1; then
  fail "bazar install прийняв п╕дм╕нений NarSize"
fi
[[ ! -e "$BAD_SIZE_STORE" ]] || fail "п╕сля хибного NarSize було створено сховище"
grep -q 'NarSize' "$WORK/bad-size.log" || fail "в╕дмова не назвала поле NarSize"
pass "п╕дм╕нений NarSize в╕дхилено до створення сховища з правильною причиною"

# Той самий арх╕в ╕ його sidecar проходять також кр╕зь реальний host-адаптер
# системного в╕кна. Це доводить зв'язок narinfo -> BazarManager -> видимий статус,
# а не лише окрему повед╕нку CLI та тестового callback.
HOST_TEST="$ROOT/ui/build/vy-packages-host-selftest"
[[ -x "$HOST_TEST" ]] || fail "нема╓ host-в╕конного самотесту $HOST_TEST"

GOOD_WINDOW_ROOT="$WORK/window-good-store"
BAD_HASH_WINDOW_ROOT="$WORK/window-bad-hash-store"
BAD_SIZE_WINDOW_ROOT="$WORK/window-bad-size-store"
GOOD_WINDOW_DIR="$WORK/window-good"
BAD_HASH_WINDOW_DIR="$WORK/window-bad-hash"
BAD_SIZE_WINDOW_DIR="$WORK/window-bad-size"
mkdir -p "$GOOD_WINDOW_ROOT" "$BAD_HASH_WINDOW_ROOT" "$BAD_SIZE_WINDOW_ROOT" \
  "$GOOD_WINDOW_DIR" "$BAD_HASH_WINDOW_DIR" "$BAD_SIZE_WINDOW_DIR"

# HostInstall виводить id/version ╕з назви файлу, тому кожна коп╕я збер╕га╓
# канон╕чне "id-version.nar", а окрем╕ теки розд╕ляють sidecar-файли.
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
pass "системне в╕кно прийняло справжн╕й narinfo через host-адаптер ╕ показало обидв╕ в╕дмови"

echo "BAZAR_PUBLISHED_CACHE_OK $PACKAGE_ID"
