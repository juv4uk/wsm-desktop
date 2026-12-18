{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_shepherd: збалансован╕сть ╕ розб╕р S-вираз╕в.

  Модуль не мав перев╕рок. Покрито дужковий баланс ╕ розб╕р
  S-вираз╕в на хибних входах: незакрит╕, зайв╕, вкладен╕,
  порожн╕.

  Запуск: vy_shepherd_selftest --selftest }

program vy_shepherd_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_shepherd;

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

var
  T: TSxTree;
  Err: string;
  Ok: Boolean;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_shepherd_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$E4#$D5#$D6#$CB#$CF#$D7#$C9#$CA' '#$C2#$C1#$CC#$C1#$CE#$D3' ==');

  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6' '#$C4#$D5#$D6#$CB#$C9' '#$DA#$C2#$C1#$CC#$C1#$CE#$D3#$CF#$D7#$C1#$CE#$A6'', SxBalanced('()'));
  Check(#$CF#$C4#$CE#$C1' '#$D0#$C1#$D2#$C1' '#$DA' '#$D7#$CD#$A6#$D3#$D4#$CF#$CD'', SxBalanced('(a)'));
  Check(#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$A6' '#$DA#$C2#$C1#$CC#$C1#$CE#$D3#$CF#$D7#$C1#$CE#$A6'', SxBalanced('(a (b) c)'));
  Check(#$C7#$CC#$C9#$C2#$CF#$CB#$CF' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$A6'', SxBalanced('(((a)))'));
  Check(#$C4#$D7#$A6' '#$D0#$C1#$D2#$C9' '#$D0#$CF#$D3#$D0#$A6#$CC#$D8'', SxBalanced('(a) (b)'));

  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C1' '#$C4#$D5#$D6#$CB#$C1' '#$C2#$C5#$DA' '#$D0#$C1#$D2#$C9'', not SxBalanced('('));
  Check(#$DA#$C1#$CB#$D2#$C9#$D4#$C1' '#$C4#$D5#$D6#$CB#$C1' '#$C2#$C5#$DA' '#$D0#$C1#$D2#$C9'', not SxBalanced(')'));
  Check(#$C2#$D2#$C1#$CB#$D5#$A4' '#$DA#$C1#$CB#$D2#$C9#$D7#$CE#$CF#$A7'', not SxBalanced('(a (b)'));
  { Зайва закривна завершу╓ читання в╕дпов╕д╕ (чекати дал╕ нема чого), а в╕дхиля╓ ╖╖ розб╕р. }
  Check(#$DA#$C1#$CA#$D7#$C1' '#$DA#$C1#$CB#$D2#$C9#$D7#$CE#$C1' '#$DA#$C1#$D7#$C5#$D2#$DB#$D5#$A4' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'', SxBalanced('a) (b)'));
  Check(#$C2#$D2#$C1#$CB#$D5#$A4' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$CE#$CF#$A7': '#$D2#$CF#$DA#$C2#$A6#$D2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4'', SxParse('a) (b)', T) <> '');
  Check(#$DA#$C1#$CA#$D7#$C1' '#$DA#$C1#$CB#$D2#$C9#$D7#$CE#$C1': '#$D2#$CF#$DA#$C2#$A6#$D2' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4'', SxParse('(a))', T) <> '');
  Check(#$DA#$C1#$CA#$D7#$C1' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$CE#$C1'', not SxBalanced('((a)'));

  WriteLn('== '#$F2#$CF#$DA#$C2#$A6#$D2' S-'#$D7#$C9#$D2#$C1#$DA#$A6#$D7' ==');

  Err := SxParse('', T);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  Err := SxParse('(', T);
  Check(#$CE#$C5#$DA#$C1#$CB#$D2#$C9#$D4#$C1' '#$C4#$D5#$D6#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  Err := SxParse(')', T);
  Check(#$DA#$C1#$CA#$D7#$C1' '#$DA#$C1#$CB#$D2#$C9#$D7#$CE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  Err := SxParse('(a (b)', T);
  Check(#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$C1' '#$CE#$C5#$DA#$C1#$CB#$D2#$C9#$D4#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  Ok := (SxParse('()', T) = '');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1'', Ok);

  Ok := (SxParse('(a)', T) = '');
  Check(#$D3#$D0#$C9#$D3#$CF#$CB' '#$DA' '#$C5#$CC#$C5#$CD#$C5#$CE#$D4#$CF#$CD' '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1'', Ok);

  Ok := (SxParse('(a (b) c)', T) = '');
  Check(#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$C9#$CA' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1'', Ok);

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
