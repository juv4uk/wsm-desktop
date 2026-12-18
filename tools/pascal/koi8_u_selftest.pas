{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перев╕ря╓ юн╕т koi8_u проти еталонно╖ таблиц╕: ус╕ 256 байт╕в,
  а не виб╕рку. Вжиток: koi8_u_selftest ЕТАЛОН. }
program koi8_u_selftest;
{$mode objfpc}{$H-}
uses koi8_u, SysUtils;
var
  F: Text;
  B, C: Word;
  Line: string;
  n, bad: LongInt;
begin
  if ParamCount < 1 then
  begin
    WriteLn(#$D7#$D6#$C9#$D4#$CF#$CB': koi8_u_selftest '#$E5#$F4#$E1#$EC#$EF#$EE'');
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
        WriteLn(#$D2#$CF#$DA#$C2#$A6#$D6#$CE#$A6#$D3#$D4#$D8': '#$C2#$C1#$CA#$D4' ', B, ' -> $', HexStr(Koi8uToCodepoint(Byte(B)), 4), ', '#$C5#$D4#$C1#$CC#$CF#$CE' $', HexStr(C, 4));
    end;
  end;
  Close(F);
  WriteLn(#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$CF' ', n, ', '#$D2#$CF#$DA#$C2#$A6#$D6#$CE#$CF#$D3#$D4#$C5#$CA' ', bad);
  if (n = 256) and (bad = 0) then Halt(0);
  Halt(1);
end.
