{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  128-бітна беззнакова арифметика (TU128: два QWord) для проміжних
  добутків точних значень Вишні: множення 64x64, додавання, віднімання,
  порівняння, зсув, ділення з остачею й gcd.
  Виділено з vy_exact.pas за правилом 4 #3390 (один модуль - одна
  відповідальність): точне значення домену лишилось у vy_exact.pas,
  а ця одиниця нічого не знає про TExact. Тіла перенесено дослівно,
  поведінка та сама.
}
unit vy_u128;

{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}

interface

type
  TU128 = record
    Hi, Lo: QWord;
  end;

function U128From64(V: QWord): TU128;
function U128IsZero(const A: TU128): Boolean;
function U128Mul(A, B: QWord): TU128;
function U128Add(const A, B: TU128): TU128;
function U128Sub(const A, B: TU128): TU128;
function U128Cmp(const A, B: TU128): LongInt;
function U128Bit(const A: TU128; AIndex: LongInt): Boolean;
function U128Shl1(const A: TU128): TU128;
function U128DivMod(const A, B: TU128; var Q: TU128): TU128;
function U128Gcd(A, B: TU128): TU128;
function U128To64(const A: TU128; var V: QWord): Boolean;

implementation

{ ---- 128-бітні проміжні результати ---- }

function U128From64(V: QWord): TU128;
begin
  U128From64.Hi := 0;
  U128From64.Lo := V;
end;

function U128IsZero(const A: TU128): Boolean;
begin
  U128IsZero := (A.Hi = 0) and (A.Lo = 0);
end;

{ Повний добуток 64x64 у 128 бітів, по 32-бітних половинах. }
function U128Mul(A, B: QWord): TU128;
var
  A0, A1, B0, B1, P0, P1, P2, P3, Mid, Carry: QWord;
begin
  A0 := A and $FFFFFFFF;
  A1 := A shr 32;
  B0 := B and $FFFFFFFF;
  B1 := B shr 32;
  P0 := A0 * B0;
  P1 := A0 * B1;
  P2 := A1 * B0;
  P3 := A1 * B1;
  Mid := (P0 shr 32) + (P1 and $FFFFFFFF) + (P2 and $FFFFFFFF);
  U128Mul.Lo := (P0 and $FFFFFFFF) or (Mid shl 32);
  Carry := Mid shr 32;
  U128Mul.Hi := P3 + (P1 shr 32) + (P2 shr 32) + Carry;
end;

function U128Add(const A, B: TU128): TU128;
var
  Sum: QWord;
begin
  Sum := A.Lo + B.Lo;
  U128Add.Lo := Sum;
  U128Add.Hi := A.Hi + B.Hi;
  if Sum < A.Lo then
    Inc(U128Add.Hi);
end;

{ A - B; викликач гарантує A >= B. }
function U128Sub(const A, B: TU128): TU128;
begin
  U128Sub.Lo := A.Lo - B.Lo;
  U128Sub.Hi := A.Hi - B.Hi;
  if A.Lo < B.Lo then
    Dec(U128Sub.Hi);
end;

function U128Cmp(const A, B: TU128): LongInt;
begin
  if A.Hi <> B.Hi then
  begin
    if A.Hi < B.Hi then
      U128Cmp := -1
    else
      U128Cmp := 1;
    Exit;
  end;
  if A.Lo < B.Lo then
    U128Cmp := -1
  else if A.Lo > B.Lo then
    U128Cmp := 1
  else
    U128Cmp := 0;
end;

function U128Bit(const A: TU128; AIndex: LongInt): Boolean;
begin
  if AIndex >= 64 then
    U128Bit := ((A.Hi shr (AIndex - 64)) and 1) = 1
  else
    U128Bit := ((A.Lo shr AIndex) and 1) = 1;
end;

function U128Shl1(const A: TU128): TU128;
begin
  U128Shl1.Hi := (A.Hi shl 1) or (A.Lo shr 63);
  U128Shl1.Lo := A.Lo shl 1;
end;

{ Ділення з остачею: побітове віднімання, 128 ітерацій. Повільно, але
  передбачувано і без float. }
function U128DivMod(const A, B: TU128; var Q: TU128): TU128;
var
  I: LongInt;
begin
  Q.Hi := 0;
  Q.Lo := 0;
  U128DivMod.Hi := 0;
  U128DivMod.Lo := 0;
  if U128IsZero(B) then
    Exit;
  for I := 127 downto 0 do
  begin
    U128DivMod := U128Shl1(U128DivMod);
    if U128Bit(A, I) then
      U128DivMod.Lo := U128DivMod.Lo or 1;
    Q := U128Shl1(Q);
    if U128Cmp(U128DivMod, B) >= 0 then
    begin
      U128DivMod := U128Sub(U128DivMod, B);
      Q.Lo := Q.Lo or 1;
    end;
  end;
end;

function U128Gcd(A, B: TU128): TU128;
var
  T, Q: TU128;
begin
  while not U128IsZero(B) do
  begin
    { остача й частка - у різні змінні: передавати A одночасно як вхід і як
      out-параметр не можна, інакше частка затирає вхід і gcd виходить хибним }
    T := U128DivMod(A, B, Q);
    A := B;
    B := T;
  end;
  U128Gcd := A;
end;

function U128To64(const A: TU128; var V: QWord): Boolean;
begin
  V := A.Lo;
  U128To64 := A.Hi = 0;
end;

end.
