{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ UTF8String - стандартний FPC AnsiString(65001).
  У підмножині використовується наявний AnsiString ABI: вказівник і довжина.
  Джерело UTF-8; автоматичного перекодування між різними кодовими сторінками
  цей профіль не обіцяє. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_utf8string;

var
  A, B: UTF8String;

function Echo(const S: UTF8String): UTF8String;
begin
  Echo := S;
end;

function MakeName: UTF8String;
begin
  MakeName := 'Вишня';
end;

begin
  A := 'Вишня';
  B := Echo(A);
  WriteLn(B, ':', Length(B), ':', Ord(B[1]), ':', Ord(B[2]));
  B := MakeName;
  B := B + UTF8String(' — Вільності');
  WriteLn(B);
  if B <> UTF8String('Вишня — Вільності') then
    Halt(1);
  Halt(0);
end.
