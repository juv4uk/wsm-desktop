{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Приведення AnsiString-значення до тієї самої розкладки: RawByteString(S)
  і AnsiString(S), де S уже AnsiString.
  Стіна: ui/src/vy_text.pas:88 -
    Result := NextUtf8CodePoint(RawByteString(S), Pos);
  з S: string і NextUtf8CodePoint(const S: RawByteString; var Pos: LongInt).
  Кісточка відмовляла ceTypeMismatch на S усередині дужок: AnsiCastExpr
  знав лише AnsiString(PChar) і EmitAnsiFromPChar чекав вказівник на Char.
  FPC приймає таке приведення: розкладка AnsiString і RawByteString та сама
  (вісім байтів - вказівник на дані, довжина в заголовку перед ними), тож
  це переінтерпретація вказівника, а не копіювання байтів.
  Що перевіряється:
  - RawByteString(S) як аргумент `const RawByteString` (та сама форма, що в
    vy_text.pas:88): довжина й байти ті самі, рядок переживає виклик;
  - AnsiString(S) з AnsiString - те саме значення;
  - приведення в присвоєнні, у порівнянні, в конкатенації й у Length;
  - кирилиця: довжина в байтах UTF-8 не змінюється (12 для 'привіт');
  - приведення літерала й результату Copy.
  Обидві програми друкують те саме й виходять з тим самим кодом. }
{$mode fpc}{$CODEPAGE UTF8}{$H+}
program kernel_ansistring_rawbytestring_cast;

var
  S, T: AnsiString;
  R: RawByteString;
  P: LongInt;
  N: Integer;

{ Форма з vy_text.pas:88: const-параметр RawByteString, далі var-параметр. }
function NextUtf8CodePoint(const S: RawByteString; var Pos: LongInt): LongInt;
begin
  if Pos > Length(S) then
    NextUtf8CodePoint := -1
  else
  begin
    NextUtf8CodePoint := Ord(S[Pos]);
    Inc(Pos);
  end;
end;

function NextCodePoint(const S: string; var Pos: LongInt): LongInt;
begin
  NextCodePoint := NextUtf8CodePoint(RawByteString(S), Pos);
end;

function Echo(const S: RawByteString): LongInt;
begin
  Echo := Length(S);
end;

begin
  S := 'hello';
  R := RawByteString(S);
  WriteLn('[', R, '] ', Length(R));
  if R <> S then Halt(1);
  if Length(R) <> 5 then Halt(2);

  T := AnsiString(S);
  if T <> 'hello' then Halt(3);

  { Та сама форма, що в vy_text.pas:88. }
  P := 1;
  N := NextCodePoint(S, P);
  WriteLn('code=', N, ' pos=', P);
  if N <> Ord('h') then Halt(4);
  if P <> 2 then Halt(5);

  { Кирилиця: довжина в байтах UTF-8 лишається 12. }
  S := 'привіт';
  R := RawByteString(S);
  WriteLn('[', R, '] ', Length(R));
  if Length(R) <> 12 then Halt(6);
  if R <> S then Halt(7);
  if Echo(RawByteString(S)) <> 12 then Halt(8);

  { Приведення як значення у виразі: порівняння, конкатенація, Length. }
  S := 'abc';
  if not (RawByteString(S) = 'abc') then Halt(9);
  if RawByteString(S) + '!' <> 'abc!' then Halt(10);
  if Length(AnsiString(S)) <> 3 then Halt(11);
  if Length(RawByteString('xyz')) <> 3 then Halt(12);

  { Результат Copy і конкатенації - теж AnsiString-значення. }
  T := RawByteString(Copy(S, 2, 2));
  WriteLn('[', T, '] ', Length(T));
  if T <> 'bc' then Halt(13);
  T := AnsiString(S + 'de');
  if T <> 'abcde' then Halt(14);

  WriteLn('ok');
  Halt(0);
end.
