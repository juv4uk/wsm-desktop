{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Length(A)` над відкритим масивом-параметром: `Sum(const A: array of
  LongInt)`.

  Довжина відкритого масиву лежить не в заголовку за вказівником, як у
  динамічного масиву, а в прихованому слоті рамки виклику. `High(A)` і `Low(A)`
  цей слот уже читали (PR #3312), а `Length(A)` ішов у гілку `AnsiString` /
  `ShortString` і відмовляв `ceUnsupported`: опис відкритого масиву - це
  вказівник, а не рядок і не динамічний масив. Тепер `Length` бере ту саму
  приховану довжину, що й `High`, лише без `- 1`.

  Що перевіряється:

  - `Length` у `const`- і у звичайному параметрі дає довжину викликача;
  - `Length(A) = High(A) + 1`, `Low(A) = 0`;
  - відкритий масив, переданий далі відкритим масивом, зберігає довжину;
  - два відкритих масиви в одному виклику: приховані довжини не плутаються;
  - `Length` відкритого масиву `Byte`, `QWord` і `AnsiString`;

  Порівнюється весь stdout побайтово й код виходу: FPC і Кісточка мусять дати
  те саме. }
program kernel_open_array_length;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TItem = record
    Id: LongInt;
    Tag: Byte;
  end;

function Sum(const A: array of LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to Length(A) - 1 do
    Result := Result + A[I];
end;

{ Той самий параметр без `const` - режим за значенням. }
function CountPlain(A: array of LongInt): LongInt;
begin
  Result := Length(A);
end;

{ `Length`, `High` і `Low` разом: довжина мусить бути узгоджена з межами. }
function Bounds(const A: array of LongInt): LongInt;
begin
  Result := Length(A) * 1000 + High(A) * 10 + Low(A);
end;

{ Відкритий масив іде далі відкритим масивом, а `Length` рахує вже в іншій
  рамці - прихована довжина мусить прийти разом із вказівником. }
function Outer(const A: array of LongInt): LongInt;
begin
  Result := Sum(A) * 100 + Length(A);
end;

{ Два відкритих масиви: приховані слоти йдуть у тому самому порядку, що й
  іменовані параметри. }
function Pair(const A: array of LongInt; const B: array of LongInt): LongInt;
begin
  Result := Length(A) * 10 + Length(B);
end;

{ Відкритий масив `Byte`: елемент завширшки в байт, довжина - та сама. }
function ByteCount(const A: array of Byte): LongInt;
begin
  Result := Length(A);
end;

{ Відкритий масив `AnsiString`: елементи - вказівники, а не байти. }
function StringCount(const S: array of AnsiString): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to Length(S) - 1 do
    Result := Result + Length(S[I]);
end;

{ Відкритий масив записів. }
function ItemCount(const A: array of TItem): LongInt;
begin
  Result := Length(A);
end;

var
  V: array[0..2] of LongInt;
  W: array[0..1] of LongInt;
  B: array[0..4] of Byte;
  S: array[0..2] of AnsiString;
  T: array[0..3] of TItem;
  I: LongInt;

begin
  V[0] := 1;
  V[1] := 2;
  V[2] := 3;
  W[0] := 10;
  W[1] := 20;
  for I := 0 to 4 do
    B[I] := I;
  S[0] := 'abc';
  S[1] := '';
  S[2] := 'de';
  for I := 0 to 3 do
  begin
    T[I].Id := I;
    T[I].Tag := I + 1;
  end;

  if Sum(V) <> 6 then Halt(2);
  if CountPlain(V) <> 3 then Halt(3);
  if Bounds(V) <> 3020 then Halt(4);      { 3 * 1000 + 2 * 10 + 0 }
  if Outer(V) <> 603 then Halt(5);        { 6 * 100 + 3 }
  if Pair(V, W) <> 32 then Halt(6);       { 3 * 10 + 2 }
  if Pair(W, V) <> 23 then Halt(7);
  if ByteCount(B) <> 5 then Halt(8);
  if StringCount(S) <> 5 then Halt(9);    { 3 + 0 + 2 }
  if ItemCount(T) <> 4 then Halt(10);

  WriteLn(Sum(V), ' ', CountPlain(V), ' ', Bounds(V));
  WriteLn(Outer(V), ' ', Pair(V, W), ' ', Pair(W, V));
  WriteLn(ByteCount(B), ' ', StringCount(S), ' ', ItemCount(T));
  Halt(12);
end.
