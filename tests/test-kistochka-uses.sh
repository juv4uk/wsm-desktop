#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# «uses»: програма бачить контракт юніта (його interface), але не
# переписує чужі оголошення собі.
#
# Перевіряємо ДВІ речі, бо обидві ламались:
#   1) вивід компілюється й дає те саме число, що FPC;
#   2) у виводі НЕМАЄ оголошень юніта — лише рядок uses.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
FPC=${FPC:-fpc}
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

"$FPC" -Mobjfpc -Sh -CX -XX -Xs -Futools/pascal/kistochka \
  -FU"$WORK" -o"$WORK/kistochka" tools/pascal/kistochka/kistochka.lpr \
  >"$WORK/build.log" 2>&1 || { echo "FAIL: компілятор не збирається" >&2; tail -5 "$WORK/build.log" >&2; exit 1; }

cat >"$WORK/lib.pas" <<'SRC'
unit Lib;
interface
const K = 7;
function Twice(V: LongInt): LongInt;
implementation
function Twice(V: LongInt): LongInt;
begin Twice := V * 2; end;
end.
SRC

cat >"$WORK/main.pas" <<'SRC'
program Main;
uses Lib;
var X: LongInt;
begin
  X := Twice(K);
  WriteLn(X);
end.
SRC

"$WORK/kistochka" --emit "$WORK/main.pas" >"$WORK/gen.pas" 2>"$WORK/emit.err" \
  || { echo "FAIL: --emit відмовив" >&2; cat "$WORK/emit.err" >&2; exit 1; }

# 1. Чужі оголошення не мають потрапити у вивід.
if grep -q 'const' "$WORK/gen.pas"; then
  echo "FAIL: у вивід потрапила секція const з юніта" >&2
  cat "$WORK/gen.pas" >&2
  exit 1
fi
if grep -q 'Twice' "$WORK/gen.pas" && grep -qE '^function Twice' "$WORK/gen.pas"; then
  echo "FAIL: у вивід потрапив заголовок функції з юніта" >&2
  exit 1
fi

# 2. Рядок uses мусить бути — інакше текст не самодостатній.
grep -q '^uses Lib;' "$WORK/gen.pas" || {
  echo "FAIL: у виводі немає рядка uses Lib;" >&2
  cat "$WORK/gen.pas" >&2
  exit 1
}

# 3. Поведінка мусить збігтися з FPC.
"$FPC" -Mobjfpc -Sh -FU"$WORK" -o"$WORK/gen" "$WORK/gen.pas" >"$WORK/gen.log" 2>&1 \
  || { echo "FAIL: вивід не компілюється" >&2; tail -5 "$WORK/gen.log" >&2; exit 1; }
"$FPC" -Mobjfpc -Sh -FU"$WORK" -o"$WORK/ref" "$WORK/main.pas" >"$WORK/ref.log" 2>&1 \
  || { echo "FAIL: еталон не збирається" >&2; tail -5 "$WORK/ref.log" >&2; exit 1; }

GOT=$("$WORK/gen")
EXP=$("$WORK/ref")
[ "$GOT" = "$EXP" ] || { echo "FAIL: Кісточка=$GOT, FPC=$EXP" >&2; exit 1; }

echo "PASS: uses — контракт юніта видно, чужі оголошення не друкуються, вивід $GOT = FPC $EXP"
