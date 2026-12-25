{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Динамічний масив як аргумент відкритого параметра.

  Стіна: ui/src/vy_fontparse.pas:145 - `SeenCode(Result, AFrom, NA, Code)`
  передає `AFrom: array of LongInt` (динамічний масив) у
  `const A: array of LongInt`. Гілка відкритого аргументу в Invoke вимагала
  `Descs[D].Kind = dkArray`, тобто статичного масиву, тож виклик відмовляв
  ceTypeMismatch.

  Що перевіряється:

  - динамічний масив у відкритий параметр: вказівник на дані й довжина з
    заголовка [ptr-8];
  - порожній (`SetLength(A, 0)`) і `nil` - довжина 0, обхід не виконується;
  - ланцюжок: динамічний масив -> відкритий параметр -> відкритий параметр;
  - два відкритих параметри в одному виклику, один динамічний, другий
    статичний - порядок прихованих довжин;
  - поле запису-динамічний масив як аргумент;
  - `array of string` - та сама форма, що у `SeenCode` і `ImplFormat`.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. Літерали ASCII: цей крок - про передачу масиву, не про кодування. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_open_array_dynarg;

type
  TNums = array of LongInt;
  TNames = array of string;
  TSet = record
    Count: LongInt;
    Items: TNums;
  end;

function Sum(const A: array of LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to High(A) do
    Result := Result + A[I];
end;

function Count(const A: array of LongInt): LongInt;
begin
  Result := High(A) + 1;
end;

{ Друга ланка: відкритий параметр -> відкритий параметр. }
function SumAgain(const A: array of LongInt): LongInt;
begin
  Result := Sum(A);
end;

function Seen(const A: array of LongInt; Value: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to High(A) do
    if A[I] = Value then
      Exit(True);
end;

function Joined(const A: array of string): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to High(A) do
    Result := Result + A[I];
end;

function PairLen(const A: array of LongInt; const B: array of LongInt): LongInt;
begin
  Result := (High(A) + 1) * 10 + (High(B) + 1);
end;

var
  A, B: TNums;
  Names: TNames;
  S: TSet;
  Fixed: array[0..1] of LongInt;
begin
  SetLength(A, 3);
  A[0] := 4;
  A[1] := 9;
  A[2] := 16;
  WriteLn('sum=', Sum(A), ' again=', SumAgain(A), ' len=', Count(A));
  WriteLn('seen9=', Seen(A, 9), ' seen5=', Seen(A, 5));

  SetLength(A, 0);
  WriteLn('empty=', Sum(A), ' len=', Count(A), ' high=', High(A));
  A := nil;
  WriteLn('nil=', Sum(A), ' len=', Count(A), ' high=', High(A));

  SetLength(A, 2);
  A[0] := 1;
  A[1] := 2;
  Fixed[0] := 5;
  Fixed[1] := 6;
  WriteLn('pair=', PairLen(A, Fixed), ' swapped=', PairLen(Fixed, A));

  SetLength(B, 2);
  B[0] := 7;
  B[1] := 8;
  S.Count := 2;
  S.Items := B;
  WriteLn('field=', Sum(S.Items), ' len=', Count(S.Items));

  SetLength(Names, 2);
  Names[0] := 'os';
  Names[1] := 'format';
  WriteLn('names=', Joined(Names), ' len=', Length(Names));
end.
