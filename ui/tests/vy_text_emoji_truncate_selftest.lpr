{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест обр╕зання рядка з емодз╕.

  Емодз╕ - 4 байти в UTF-8. Обр╕зання мусить рвати рядок лише на меж╕
  символа: ╕накше на екран╕ з'явиться см╕ття з половинки байт╕в.

  Ран╕ше в цьому ж модул╕ знайшли дефект для 2-байтово╖ кирилиц╕ -
  тут перев╕ря╓мо, чи не повторю╓ться в╕н для 4-байтових символ╕в.

  Запуск: vy_text_emoji_truncate_selftest --selftest }

program vy_text_emoji_truncate_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_text;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

{ Чи рядок - повна посл╕довн╕сть UTF-8: жодного об╕рваного символа. }
function ValidUtf8(const S: string): Boolean;
var
  P, Cp: LongInt;
begin
  P := 1;
  while P <= Length(S) do
  begin
    Cp := NextCodePoint(S, P);
    if Cp = $FFFD then Exit(False);
  end;
  Result := True;
end;

var
  Grin, Party, Mixed, R: string;
  N: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_text_emoji_truncate_selftest --selftest');
    Halt(2);
  end;

  Grin := #$F0#$9F#$98#$80;    {  }
  Party := #$F0#$9F#$8E#$89;   {  }

  WriteLn('== Utf8SafeTruncate '#$CE#$C5' '#$D2#$D7#$C5' 4-'#$C2#$C1#$CA#$D4#$CF#$D7#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' ==');

  R := Utf8SafeTruncate(Grin, 1);
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$CE#$C1' 1 '#$C2#$C1#$CA#$D4' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A4'', R = '', '[' + R + ']');

  R := Utf8SafeTruncate(Grin, 2);
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$CE#$C1' 2 '#$C2#$C1#$CA#$D4#$C9' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A4'', R = '', '[' + R + ']');

  R := Utf8SafeTruncate(Grin, 3);
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$CE#$C1' 3 '#$C2#$C1#$CA#$D4#$C9' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A4'', R = '', '[' + R + ']');

  R := Utf8SafeTruncate(Grin, 4);
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$CE#$C1' 4 '#$C2#$C1#$CA#$D4#$C9' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$D3#$C9#$CD#$D7#$CF#$CC'', R = Grin, '[' + R + ']');

  R := Utf8SafeTruncate(Grin + Party, 5);
  Check(' '#$CE#$C1' 5 '#$C2#$C1#$CA#$D4' '#$C4#$C1#$A4' '#$CC#$C9#$DB#$C5' ', R = Grin, '[' + R + ']');

  WriteLn('== '#$F2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$DA#$C1#$D7#$D6#$C4#$C9' '#$D7#$C1#$CC#$A6#$C4#$CE#$C9#$CA' UTF-8 ==');

  for N := 0 to 8 do
  begin
    R := Utf8SafeTruncate(Grin + Party, N);
    Check(Format(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$CE#$C1' %d '#$C2#$C1#$CA#$D4' '#$D7#$C1#$CC#$A6#$C4#$CE#$C5'', [N]), ValidUtf8(R), '[' + R + ']');
  end;

  WriteLn('== FitText '#$A6#$DA' '#$C5#$CD#$CF#$C4#$DA#$A6' ==');

  Mixed := #$F1'' + Grin + #$F1'';
  for N := 0 to 20 do
  begin
    R := FitText(Mixed, N);
    Check(Format('FitText(%d) '#$D7#$C1#$CC#$A6#$C4#$CE#$C9#$CA'', [N]), ValidUtf8(R), '[' + R + ']');
  end;

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
