#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Межа діапазону точного значення (ADR 0048, issue #3008).
#
# Питання було: чи вистачає пари Int64 для точних дробів. Відповідь «ні»
# тримається на одному числі: перехресне множення безпечне лише до
# sqrt(2^63-1) = 3037000499, а реальні величини проєкту вже більші за нього.
# Тест рахує саме це — у 64-бітній цілій арифметиці оболонки, без float і без
# python (його на FPC-раннері немає).
#
# Всі проміжні добутки тут навмисно тримаються в межах int64: 3037000499^2
# вкладається, а 3037000500^2 — вже ні, тому верхня межа перевіряється
# діленням, а не піднесенням до квадрата.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
fail=0

EXACT="$ROOT/ui/src/vy_exact.pas"
GPT="$ROOT/tools/pascal/wsm_gpt_image.pas"
NAR="$ROOT/tools/pascal/bazar_source.pas"
ADR="$ROOT/docs/decisions/0048-rational-range-boundary.md"

MAX_I64=9223372036854775807          # 2^63 - 1
CROSS_SAFE=3037000499                # floor(sqrt(2^63 - 1))
CROSS_SAFE_NEXT=3037000500           # ceil, для перевірки діленням
D48=281474976710656                  # 2^48
GIB=4294967296                       # 2^32
TIB=1099511627776                    # 2^40

bad() {
  echo "FAIL $1"
  fail=1
}

# 1. Ширина домену в коді — та сама, що в ADR.
if grep -Eq '^[[:space:]]*ExactWidthFirst = 12;' "$EXACT"; then
  echo "PASS ExactWidthFirst = 12"
else
  bad "vy_exact: ExactWidthFirst більше не 12"
fi
width_last=$(sed -n 's/^[[:space:]]*ExactWidthLast = \([0-9][0-9]*\);.*/\1/p' "$EXACT" | head -1)
if [ "$width_last" = "48" ]; then
  echo "PASS ExactWidthLast = 48"
else
  bad "vy_exact: ExactWidthLast = '${width_last}', ADR 0048 каже 48 — оновіть ADR разом із кодом"
fi

# 2. Проміжки справді 128-бітні: без цього 48-бітні модулі переповнюються.
if grep -q '128' "$EXACT"; then
  echo "PASS vy_exact згадує 128-бітні проміжки"
else
  bad "vy_exact більше не документує 128-бітні проміжки"
fi

# 3. Межі реальних величин у коді.
if grep -Fq 'GptMaxImageBytes = Int64(1) * 1024 * 1024 * 1024 * 1024;' "$GPT"; then
  echo "PASS межа образу GPT = 1 TiB"
else
  bad "wsm_gpt_image: GptMaxImageBytes більше не 1 TiB — переміряйте ADR 0048"
fi
if grep -Fq 'NarSizeMax = Int64(4) * 1024 * 1024 * 1024;' "$NAR"; then
  echo "PASS межа NAR = 4 GiB"
else
  bad "bazar_source: NarSizeMax більше не 4 GiB — переміряйте ADR 0048"
fi

# 4. Арифметика межі — точно, в int64.
if [ $((CROSS_SAFE * CROSS_SAFE)) -le "$MAX_I64" ]; then
  echo "PASS $CROSS_SAFE^2 вкладається в int64"
else
  bad "$CROSS_SAFE^2 не вкладається в int64 — константа межі неправильна"
fi
if [ $((MAX_I64 / CROSS_SAFE_NEXT)) -eq "$CROSS_SAFE" ]; then
  echo "PASS $CROSS_SAFE — точний floor(sqrt(2^63-1))"
else
  bad "межа перехресного множення не $CROSS_SAFE"
fi
if [ "$GIB" -gt "$CROSS_SAFE" ] && [ "$TIB" -gt "$CROSS_SAFE" ]; then
  echo "PASS реальні величини (4 GiB, 1 TiB) більші за межу int64-множення"
else
  bad "реальні величини більше не перевищують межу — ADR 0048 застарів"
fi
if [ $((D48 / TIB)) -eq 256 ]; then
  echo "PASS D48 = 256 TiB, запас 256x над образом"
else
  bad "D48 більше не 256x над межею образу"
fi
if [ $((TIB / 512)) -eq 2147483648 ]; then
  echo "PASS 1 TiB = 2147483648 секторів по 512 байтів"
else
  bad "арифметика секторів розійшлася"
fi
if [ $((MAX_I64 / 100)) -eq 92233720368547758 ]; then
  echo "PASS відсоткова арифметика розмітки має запас до ~81.9 PiB"
else
  bad "запас відсоткової арифметики інший, ніж у ADR"
fi

# 5. ADR і код не розходяться: числа ADR мусять бути на місці.
for needle in 3037000499 281474976710656 1099511627776 4294967296 \
              92233720368547758 256 362 1.41; do
  if grep -Fq "$needle" "$ADR"; then
    :
  else
    bad "в ADR 0048 немає числа $needle — документ і код розійшлися"
  fi
done
[ "$fail" -eq 0 ] && echo "PASS числа ADR 0048 на місці"

if [ "$fail" -ne 0 ]; then
  echo "RESULT: FAIL"
  exit 1
fi
echo "RESULT: PASS межа діапазону виміряна й закріплена (ADR 0048)"
