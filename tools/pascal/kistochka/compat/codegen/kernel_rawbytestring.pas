{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `RawByteString` як тип: та сама розкладка, що в AnsiString.

  Стіна: ui/src/vy_utf8.pas:10 - `function NextUtf8CodePoint(const S:
  RawByteString; ...)`. Кісточка знала `AnsiString` і `ShortString`, а
  `RawByteString` відмовляла ceUnsupported, хоч у FPC це AnsiString без
  кодової сторінки (вказівник на дані й заголовок довжини перед ними).

  Що перевіряється:

  - оголошення змінної, `const`-параметра й типу результату з
    `RawByteString`;
  - `Length`, індексація, порівняння, конкатенація з літералом;
  - `RawByteString` -> `AnsiString` і назад - та сама розкладка;
  - порожній рядок.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. Літерали ASCII: цей крок - про тип, не про кодування. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_rawbytestring;

function Utf8Len(const S: RawByteString): LongInt;
begin
  Result := Length(S);
end;

function Same(const A, B: RawByteString): Boolean;
begin
  Result := A = B;
end;

function Echo(const S: RawByteString): RawByteString;
begin
  Result := S;
end;

var
  R: RawByteString;
  A: AnsiString;
begin
  R := 'abc';
  WriteLn('len=', Length(R), ' first=', R[1], ' same=', Same(R, 'abc'));
  WriteLn('utf8len=', Utf8Len(R));
  R := R + 'd';
  WriteLn('cat=', R, ' len=', Length(R), ' echo=', Echo(R));
  A := R;
  R := A;
  WriteLn('ansi=', A, ' rbs=', R);
  R := '';
  WriteLn('empty=', Length(R), ' same=', Same(R, ''));
end.
