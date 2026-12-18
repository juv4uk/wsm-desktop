{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ðÅÒÅ×¦ÒÑ¤ ÀÎ¦Ô koi8_u ÐÒÏÔÉ ÅÔÁÌÏÎÎÏ§ ÔÁÂÌÉÃ¦: ÕÓ¦ 256 ÂÁÊÔ¦×,
  Á ÎÅ ×ÉÂ¦ÒËÕ. ÷ÖÉÔÏË: koi8_u_selftest åôáìïî. }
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
    WriteLn('×ÖÉÔÏË: koi8_u_selftest åôáìïî');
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
        WriteLn('ÒÏÚÂ¦ÖÎ¦ÓÔØ: ÂÁÊÔ ', B, ' -> $', HexStr(Koi8uToCodepoint(Byte(B)), 4), ', ÅÔÁÌÏÎ $', HexStr(C, 4));
    end;
  end;
  Close(F);
  WriteLn('ÐÅÒÅ×¦ÒÅÎÏ ', n, ', ÒÏÚÂ¦ÖÎÏÓÔÅÊ ', bad);
  if (n = 256) and (bad = 0) then Halt(0);
  Halt(1);
end.
