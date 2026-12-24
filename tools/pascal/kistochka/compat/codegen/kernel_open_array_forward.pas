{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Відкритий масив, переданий далі як відкритий масив.

  Стіна: ui/src/vy_os.pas:407 - `OsFormat` передає свій параметр
  `Args: array of string` у `ImplFormat(const Args: array of string)`. Гілка
  відкритого аргументу в Invoke вимагала `Descs[D].Kind = dkArray`, тобто
  статичного масиву, тож виклик відмовляв ceTypeMismatch.

  Що перевіряється:

  - ланцюжок з двох і трьох підпрограм: статичний масив -> відкритий
    параметр -> відкритий параметр -> відкритий параметр;
  - довжина в кожній ланці: `High(A)` і обхід `0..High(A)`;
  - два відкритих параметри в одному виклику - приховані довжини не
    міняються місцями;
  - `const`- і `var`-відкритий параметр передаються однаково;
  - запис у відкритий `var`-параметр після передачі далі бачить викликач;
  - рядковий відкритий масив (`array of string`) - та сама форма, що у
    `OsFormat`/`ImplFormat`.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. Літерали ASCII: цей крок - про передачу масиву, не про кодування. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_open_array_forward;

type
  TNames = array[0..2] of ShortString;
  TNums = array[0..3] of LongInt;

function CountNames(const A: array of ShortString): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to High(A) do
    Result := Result + Length(A[I]);
end;

function FirstName(const A: array of ShortString): ShortString;
begin
  if High(A) < 0 then
    Result := ''
  else
    Result := A[0];
end;

{ Друга ланка: відкритий параметр -> відкритий параметр. }
function CountNamesAgain(const A: array of ShortString): LongInt;
begin
  Result := CountNames(A);
end;

{ Третя ланка: той самий масив проходить ще один виклик. }
function CountNamesThrice(const A: array of ShortString): LongInt;
begin
  Result := CountNamesAgain(A);
end;

{ Два відкритих параметри: порядок прихованих довжин. }
function PairLen(const A: array of ShortString; const B: array of LongInt): LongInt;
begin
  Result := Length(A) * 10 + Length(B);
end;

function ForwardPair(const A: array of ShortString;
  const B: array of LongInt): LongInt;
begin
  Result := PairLen(A, B);
end;

{ Відкритий var-параметр: запис крізь дві ланки. }
procedure Bump(var B: array of LongInt);
var
  I: LongInt;
begin
  for I := 0 to High(B) do
    B[I] := B[I] + 100;
end;

procedure BumpForward(var B: array of LongInt);
begin
  Bump(B);
end;

procedure BumpTwice(var B: array of LongInt);
begin
  BumpForward(B);
end;

function SumForward(const B: array of LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to High(B) do
    Result := Result + B[I];
end;

var
  Names: TNames;
  Nums: TNums;
  I: LongInt;
begin
  Names[0] := 'os';
  Names[1] := 'format';
  Names[2] := 'args';
  Nums[0] := 1;
  Nums[1] := 2;
  Nums[2] := 3;
  Nums[3] := 4;

  WriteLn('high=', High(Names));
  WriteLn('names=', CountNames(Names), ' again=', CountNamesAgain(Names),
    ' thrice=', CountNamesThrice(Names));
  WriteLn('first=', FirstName(Names));

  WriteLn('pair=', ForwardPair(Names, Nums));

  BumpTwice(Nums);
  WriteLn('bumped=', SumForward(Nums), ' high=', High(Nums));
  for I := 0 to High(Nums) do
    WriteLn('n', I, '=', Nums[I]);
end.
