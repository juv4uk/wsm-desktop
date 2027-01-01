#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Піни екосистеми: машинна форма й документ мусять казати те саме.
#
# Було: docs/ECOSYSTEM-PINS.md стверджував, що FPC-пін «живе у wsm-lazarus і тут
# не дублюється», а в репозиторії лежав tools/pascal/fpc-trunk.lock з ІНШИМ
# комітом FPC. Дві правди про тулчейн не були записані ніде (issue #3014).
#
# Тест не дає повернути цю тишу: --offline ловить розбіжність lock ↔ properties
# ↔ документ без мережі, тож він годиться для CI.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
fail=0

FPC_SOURCE_SHA=4720c138a5d86132488bbcde0c652d6dbab4155e
FPC_TOOLCHAIN_SHA=05ffd7e44b79c40e912bccef98e44d8d91261379

# Свіже дерево з трьома файлами пінів; правки в ньому не чіпають справжніх.
tree() {
  dir=$1
  rm -rf "$dir"
  mkdir -p "$dir/scripts" "$dir/docs" "$dir/refs" "$dir/tools/pascal"
  cp "$ROOT/scripts/check-ecosystem-pins.sh" "$dir/scripts/"
  cp "$ROOT/docs/ECOSYSTEM-PINS.md" "$dir/docs/"
  cp "$ROOT/refs/ecosystem.properties" "$dir/refs/"
  cp "$ROOT/tools/pascal/fpc-trunk.lock" "$dir/tools/pascal/"
}

# expect <код> <опис> <дерево> [рядок, який мусить бути у виводі]
expect() {
  want=$1 desc=$2 dir=$3 needle=${4:-}
  set +e
  out=$(cd "$dir" && sh scripts/check-ecosystem-pins.sh --offline 2>&1)
  code=$?
  set -e
  if [ "$code" -ne "$want" ]; then
    echo "FAIL $desc: код $code, чекали $want"
    printf '%s\n' "$out" | sed 's/^/     /'
    fail=1
    return 0
  fi
  if [ -n "$needle" ] && ! printf '%s\n' "$out" | grep -Fq "$needle"; then
    echo "FAIL $desc: у виводі немає «$needle»"
    printf '%s\n' "$out" | sed 's/^/     /'
    fail=1
    return 0
  fi
  echo "PASS $desc"
}

# 1. Справжнє дерево чисте.
set +e
real=$(cd "$ROOT" && sh scripts/check-ecosystem-pins.sh --offline 2>&1)
real_code=$?
set -e
if [ "$real_code" -ne 0 ]; then
  echo "FAIL справжнє дерево: --offline код $real_code"
  printf '%s\n' "$real" | sed 's/^/     /'
  fail=1
else
  echo "PASS справжнє дерево чисте"
fi

# 2. gitlab-пін не вдає мережевої перевірки: він SKIP, а не FAIL.
if printf '%s\n' "$real" | grep -q '^SKIP .*gitlab\.com/juv4uk/source'; then
  echo "PASS gitlab-пін позначено SKIP"
else
  echo "FAIL gitlab-пін не позначено SKIP — мережевий режим дав би хибний FAIL"
  fail=1
fi

# 3. Документ не згадує коміт джерела — розбіжність перестала бути записаною.
tree "$WORK/drop-source"
sed -i "s/$FPC_SOURCE_SHA/<втрачено>/g" "$WORK/drop-source/docs/ECOSYSTEM-PINS.md"
expect 1 "документ без коміту джерела FPC" "$WORK/drop-source" "FPC_SOURCE_COMMIT@$FPC_SOURCE_SHA"

# 4. Документ не згадує коміт тулчейну.
tree "$WORK/drop-toolchain"
sed -i "s/$FPC_TOOLCHAIN_SHA/<втрачено>/g" "$WORK/drop-toolchain/docs/ECOSYSTEM-PINS.md"
expect 1 "документ без коміту тулчейну" "$WORK/drop-toolchain" "FPC_TOOLCHAIN_SHA@$FPC_TOOLCHAIN_SHA"

# 5. Машинна форма розійшлася з lock — саме та тиша, з якої почався #3014.
tree "$WORK/drift"
sed -i 's/^FPC_SOURCE_COMMIT=.*/FPC_SOURCE_COMMIT=0123456789abcdef0123456789abcdef01234567/' \
  "$WORK/drift/refs/ecosystem.properties"
expect 1 "properties розійшлися з lock" "$WORK/drift" "FPC_SOURCE_COMMIT="

# 6. lock без повного SHA — пін, який нічого не закріплює.
tree "$WORK/badlock"
sed -i 's/^commit=.*/commit=4720c138/' "$WORK/badlock/tools/pascal/fpc-trunk.lock"
expect 1 "lock з обрізаним commit" "$WORK/badlock" "commit не 40-hex"

# 7. Немає FPC_SOURCE_COMMIT — FPC-пін зник із машинної форми.
tree "$WORK/nosource"
sed -i '/^FPC_SOURCE_COMMIT=/d' "$WORK/nosource/refs/ecosystem.properties"
expect 1 "properties без FPC_SOURCE_COMMIT" "$WORK/nosource" "немає FPC_SOURCE_COMMIT"

# 8. Невідомий режим — не тихо стає перевіркою.
set +e
bad_mode=$(cd "$ROOT" && sh scripts/check-ecosystem-pins.sh --bogus 2>&1)
bad_code=$?
set -e
if [ "$bad_code" -eq 2 ]; then
  echo "PASS невідомий режим відхилено"
else
  echo "FAIL невідомий режим: код $bad_code, чекали 2"
  printf '%s\n' "$bad_mode" | sed 's/^/     /'
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "RESULT: FAIL"
  exit 1
fi
echo "RESULT: PASS піни узгоджені (lock ↔ properties ↔ документ)"
