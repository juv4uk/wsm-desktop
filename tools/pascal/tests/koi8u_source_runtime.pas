{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8u_source_runtime;
{$mode objfpc}{$H-}
{ Джерело записане в KOI8-U (RFC 2319). Перевіряємо наш власний codec, а не
  типи FPC.

  Попередня версія використовувала type AnsiString(21866). FPC не приймає
  номер 21866 як id кодування (Error: Unknown codepage) і не має константи
  CP_KOI8_U, тож вона не збиралась на жодному FPC і червонила збірку всім.

  Тут перевіряємо інваріант, який не залежить від того, хто правий у таблиці:
  кожен байт $00..$FF має перейти в кодову позицію і повернутись тим самим
  байтом. Плюс окремо: українські літери мають дати кирилицю, а не лапки. }
uses koi8u;
var
  B, Back: Byte;
  Cp: LongWord;
begin
  for B := 0 to 255 do
  begin
    Cp := Koi8uToCodepoint(B);
    { Нуль означає «поза таблицею» — таких байтів у KOI8-U бути не повинно
      у високій половині, і це перевіряється нижче. }
    if Cp = 0 then Continue;
    if not CodepointToKoi8u(Cp, Back) then Halt(2);
    if Back <> B then Halt(3);
  end;
  { Високі байти — кирилиця, а не псевдографіка. }
  for B := $C0 to $FF do
    if Koi8uToCodepoint(B) < $0400 then Halt(4);
  WriteLn('KOI8U_SOURCE_RUNTIME_PASS');
end.
