#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Кісточка мусить не лише розібрати програму, а й видати такий Pascal,
# який СПРАВЖНІЙ Free Pascal скомпілює й виконає.
#
# Це головний доказ проєкту: компілятор, який перевіряє себе лише
# собою, не доводить нічого. Тут перевіряє чужий компілятор.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
FPC=${FPC:-fpc}
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

if ! command -v "$FPC" >/dev/null 2>&1; then
  echo "SKIP: fpc не знайдено — round trip не перевірено"
  exit 0
fi

# 1. Зібрати Кісточку.
"$FPC" -Mobjfpc -Sh -vewn -FU"$WORK" -o"$WORK/kistochka" \
  "$ROOT/tools/pascal/kistochka/kistochka.lpr" >"$WORK/build.log" 2>&1 || {
    cat "$WORK/build.log" >&2
    echo "FAIL: Кісточка не збирається"
    exit 1
  }

# 2. Програма, яку розбираємо.
cat >"$WORK/src.pas" <<'SRC'
program Rt;
type TPoint = record X: LongInt; Y: LongInt; end;
type TBuf = array[0..7] of Byte;
var p: TPoint;
var b: TBuf;
var i: LongInt;
var x: LongInt;
function Add(A, B: LongInt): LongInt;
begin Add := A + B; end;
begin
  p.X := 1;
  p.Y := 2;
  b[0] := 1;
  b[7] := 2;
  x := 1 + 2 * 3;
  x := Add(x, p.X);
  while x > 5 do x := x - 1;
  if x > 3 then x := 10 else x := 20;
  x := 0;
  for i := 1 to 4 do x := x + i;
  case x of
    10: x := 100;
    1..5: x := 500;
    20: x := 200;
  else
    x := 300;
  end;
  WriteLn(x);
end.
SRC

# 3. Кісточка видає Pascal.
if ! "$WORK/kistochka" --emit "$WORK/src.pas" >"$WORK/gen.pas" 2>"$WORK/emit.err"; then
  cat "$WORK/emit.err" >&2
  echo "FAIL: Кісточка відмовилась видавати код"
  exit 1
fi
test -s "$WORK/gen.pas" || { echo "FAIL: вивід порожній"; exit 1; }

# 4. Чужий компілятор мусить його прийняти.
if ! "$FPC" -Mobjfpc -Sh -FU"$WORK" -o"$WORK/gen" "$WORK/gen.pas" >"$WORK/fpc.log" 2>&1; then
  cat "$WORK/fpc.log" >&2
  echo "FAIL: згенерований Pascal не компілюється"
  exit 1
fi

# 5. І воно мусить запускатись.
"$WORK/gen" >"$WORK/gen.out" 2>&1 || { echo "FAIL: згенерована програма впала"; exit 1; }

# 6. Головне: ПОВЕДІНКА мусить збігтися. «Компілюється» — ще не
#    «правильно»: програма може компілюватись і рахувати не те.
#    Тому той самий source збираємо напряму й порівнюємо вивід.
if ! "$FPC" -Mobjfpc -Sh -FU"$WORK" -o"$WORK/ref" "$WORK/src.pas" >"$WORK/ref.log" 2>&1; then
  cat "$WORK/ref.log" >&2
  echo "FAIL: еталон не збирається"
  exit 1
fi
"$WORK/ref" >"$WORK/ref.out" 2>&1 || { echo "FAIL: еталон упав"; exit 1; }

if ! diff -q "$WORK/ref.out" "$WORK/gen.out" >/dev/null; then
  echo "FAIL: поведінка розійшлася" >&2
  echo "--- еталон ---" >&2; cat "$WORK/ref.out" >&2
  echo "--- Кісточка ---" >&2; cat "$WORK/gen.out" >&2
  exit 1
fi

echo "PASS: Кісточка → Pascal → FPC → бінарник, поведінка збігається"
