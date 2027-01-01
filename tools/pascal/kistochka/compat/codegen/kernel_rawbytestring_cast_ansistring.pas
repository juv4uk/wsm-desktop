{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Приведення AnsiString-значення до RawByteString і назад: те саме значення.

  Стіна: ui/src/vy_text.pas:88 -
  `Result := NextUtf8CodePoint(RawByteString(S), Pos)`, де S: string (у
  режимі H+ це AnsiString). Кісточка вимагала в дужках лише PChar/PAnsiChar і
  відмовляла ceTypeMismatch, хоч FPC приведення не копіює: розкладка в
  AnsiString і RawByteString однакова.

  Що перевіряється:

  - RawByteString(S) і AnsiString(S) від змінної, результату функції та
    виразу конкатенації;
  - приведення передається в const-параметр RawByteString;
  - Length, індексація й порівняння після приведення.

  Обидві програми друкують те саме й виходять з тим самим кодом. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_rawbytestring_cast_ansistring;

function ByteLen(const S: RawByteString): LongInt;
begin
  Result := Length(S);
end;

function FirstOf(const S: RawByteString): Char;
begin
  FirstOf := S[1];
end;

function Make(const S: AnsiString): AnsiString;
begin
  Result := S + '!';
end;

var
  S, T: AnsiString;
  R: RawByteString;
begin
  S := 'hello';
  R := RawByteString(S);
  WriteLn('[', R, '] ', Length(R), ' ', ByteLen(RawByteString(S)));
  if R <> 'hello' then Halt(1);
  if FirstOf(RawByteString(S)) <> 'h' then Halt(2);

  T := AnsiString(S);
  if T <> S then Halt(3);

  R := RawByteString(Make('ab'));
  if R <> 'ab!' then Halt(4);

  R := RawByteString(S + '-x');
  WriteLn(R, ' ', Length(R));
  if R <> 'hello-x' then Halt(5);

  if ByteLen(RawByteString(S + 'y')) <> 6 then Halt(6);

  WriteLn('ok');
  Halt(0);
end.
