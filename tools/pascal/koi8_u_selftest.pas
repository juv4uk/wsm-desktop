{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевіряє юніт koi8_u проти еталонної таблиці: усі 256 байтів,
  а не вибірку. ÷житок: koi8_u_selftest ЕТАЛОН. }
program koi8_u_selftest;
{$mode objfpc}{$H-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
uses koi8_u, SysUtils;
var
  F: Text;
  B, C: Word;
  Line: string;
  n, bad: LongInt;
begin
  if ParamCount < 1 then
  begin
    WriteLn('вжиток: koi8_u_selftest ЕТАЛОН');
    Halt(2);
  end;
  Assign(F, ParamStr(1));
  Reset(F);
  n := 0; bad := 0;
  while not Eof(F) do
  begin
    ReadLn(F, Line);
    if (Length(Line) < 7) or (Line[3] <> ' ') then Continue;
    B := StrToInt('$' + Copy(Line, 1, 2));
    C := StrToInt('$' + Copy(Line, 4, 4));
    Inc(n);
    if Koi8uToCodepoint(Byte(B)) <> C then
    begin
      Inc(bad);
      if bad <= 3 then
        WriteLn('розбіжність: байт ', B, ' -> $', HexStr(Koi8uToCodepoint(Byte(B)), 4), ', еталон $', HexStr(C, 4));
    end;
  end;
  Close(F);
  WriteLn('перевірено ', n, ', розбіжностей ', bad);
  if (n = 256) and (bad = 0) then Halt(0);
  Halt(1);
end.
