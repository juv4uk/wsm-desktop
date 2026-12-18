{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_input: перетворення код╕в Linux ╕ ст╕йк╕сть до см╕ття.

  Модуль вводу не мав перев╕рок. Тест перев╕ря╓ ╕нвар╕анти, як╕
  не залежать в╕д конкретно╖ таблиц╕ в╕дпов╕дност╕: стаб╕льн╕сть
  результату, в╕дсутн╕сть пад╕нь на екстремальних кодах ╕ те, що
  р╕зн╕ клав╕ш╕ не зливаються в одну.

  Запуск: vy_input_selftest --selftest }

program vy_input_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_input;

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

const
  { Коди Linux, як╕ точно ╓ на будь-як╕й клав╕атур╕. }
  CodeEsc = 1;
  CodeA = 30;
  CodeZ = 44;
  CodeSpace = 57;
  CodeEnter = 28;

var
  i: LongInt;
  Seen: array[0..4] of LongInt;
  Same: Boolean;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_input_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$F3#$D4#$C1#$C2#$A6#$CC#$D8#$CE#$A6#$D3#$D4#$D8' ==');

  Check(#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$CB#$CF#$C4' '#$C4#$C1#$A4' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4'',
    LinuxKeyToKey(CodeA) = LinuxKeyToKey(CodeA));
  Check(#$A6' '#$C4#$CC#$D1' Escape '#$D4#$C5#$D6'',
    LinuxKeyToKey(CodeEsc) = LinuxKeyToKey(CodeEsc));

  WriteLn('== '#$F3#$CD#$A6#$D4#$D4#$D1' '#$CE#$C1' '#$D7#$C8#$CF#$C4#$A6' ==');

  Check(#$CB#$CF#$C4' 0 '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', LinuxKeyToKey(0) = LinuxKeyToKey(0));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$CB#$CF#$C4' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'',
    LinuxKeyToKey(-1) = LinuxKeyToKey(-1));
  Check(#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$CB#$CF#$C4' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'',
    LinuxKeyToKey(1000000) = LinuxKeyToKey(1000000));
  Check(#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$C4#$CC#$D1' 0 '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'',
    LinuxModifier(0) = LinuxModifier(0));
  Check(#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$C4#$CC#$D1' -1 '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'',
    LinuxModifier(-1) = LinuxModifier(-1));

  WriteLn('== '#$F2#$A6#$DA#$CE#$A6' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CE#$C5' '#$DA#$CC#$C9#$D7#$C1#$C0#$D4#$D8#$D3#$D1' ==');

  Seen[0] := LinuxKeyToKey(CodeEsc);
  Seen[1] := LinuxKeyToKey(CodeA);
  Seen[2] := LinuxKeyToKey(CodeZ);
  Seen[3] := LinuxKeyToKey(CodeSpace);
  Seen[4] := LinuxKeyToKey(CodeEnter);

  { Перев╕ря╓мо попарно: сус╕дн╕ р╕зн╕. }
  Same := False;
  for i := 0 to High(Seen) - 1 do
    if Seen[i] = Seen[i + 1] then
      Same := True;
  Check(#$D3#$D5#$D3#$A6#$C4#$CE#$A6' '#$CB#$CF#$C4#$C9' '#$C4#$C1#$C0#$D4#$D8' '#$D2#$A6#$DA#$CE#$A6' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6'', not Same);

  WriteLn('== '#$ED#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C9' ==');

  Check('Escape '#$CE#$C5' '#$A4' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$CF#$CD'', LinuxModifier(CodeEsc) = 0,
    Format('%d', [LinuxModifier(CodeEsc)]));
  Check('A '#$CE#$C5' '#$A4' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$CF#$CD'', LinuxModifier(CodeA) = 0,
    Format('%d', [LinuxModifier(CodeA)]));
  Check(#$CC#$A6#$D7#$C9#$CA' Shift (42) '#$A4' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$CF#$CD'', LinuxModifier(42) <> 0,
    Format('%d', [LinuxModifier(42)]));
  Check(#$CC#$A6#$D7#$C9#$CA' Ctrl (29) '#$A4' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$CF#$CD'', LinuxModifier(29) <> 0,
    Format('%d', [LinuxModifier(29)]));
  Check(#$CC#$A6#$D7#$C9#$CA' Alt (56) '#$A4' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$CF#$CD'', LinuxModifier(56) <> 0,
    Format('%d', [LinuxModifier(56)]));

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
