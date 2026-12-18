{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_core: ст╕йк╕сть диспетчера до нев╕домих под╕й.

  Модуль ядра не мав перев╕рок, хоч через CoreHandle проходять
  ус╕ под╕╖ системи. Покрито те, що можна довести без малювання:
  нев╕дома под╕я не валить програму, не створю╓ ушкоджень ╕ не
  зм╕ню╓ к╕льк╕сть в╕кон.

  Запуск: vy_core_selftest --selftest }

program vy_core_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_wm, vy_cmd, vy_events, vy_region, vy_core;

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
  Wm: TWm;
  Reg: TCmdRegistry;
  E: TEvent;
  Damage: TRegion;
  Before: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_core_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$F0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CD#$C5#$CE#$C5#$C4#$D6#$C5#$D2' ==');

  WmInit(Wm, 80, 30);
  RegInit(Reg);
  RegisterStandard(Reg);

  SetLength(Damage, 0);
  E := MakeKey(0, 0);
  E.Kind := -1;
  CoreHandle(Wm, Reg, E, Damage);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$D0#$CF#$C4#$A6#$D1' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$D0#$CF#$C4#$A6#$D1' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4' '#$D5#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$D8'', Length(Damage) = 0,
    Format('%d', [Length(Damage)]));
  Check(#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D7#$A6#$CB#$CF#$CE' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$CC#$C1#$D3#$D8'', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  WriteLn('== '#$F0#$CF#$C4#$A6#$D1' '#$C2#$C5#$DA' '#$D7#$A6#$CB#$CF#$CE' ==');

  WmInit(Wm, 80, 30);
  SetLength(Damage, 0);
  E := MakeKey(65, 0);
  CoreHandle(Wm, Reg, E, Damage);
  Check(#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$C2#$C5#$DA' '#$D7#$A6#$CB#$CF#$CE' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);
  Check(#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D7#$A6#$CB#$CF#$CE' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$CC#$C1#$D3#$D8'', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  WriteLn('== '#$F0#$CF#$C4#$A6#$D1' '#$DA' '#$D7#$A6#$CB#$CE#$CF#$CD' ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 2, 2, 20, 10, 0, #$F7#$A6#$CB#$CE#$CF'');
  Before := Wm.Count;
  SetLength(Damage, 0);
  E := MakeMouse(0, 5, 5);
  CoreHandle(Wm, Reg, E, Damage);
  Check(#$D0#$CF#$C4#$A6#$D1' '#$CD#$C9#$DB#$A6' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);
  Check(#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D7#$A6#$CB#$CF#$CE' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$CC#$C1#$D3#$D8'', Wm.Count = Before,
    Format('%d '#$D0#$D2#$CF#$D4#$C9' %d', [Wm.Count, Before]));

  WriteLn('== '#$F7#$C9#$D2#$CF#$C4#$D6#$C5#$CE#$A6' '#$D0#$CF#$C4#$A6#$A7' ==');

  WmInit(Wm, 80, 30);
  SetLength(Damage, 0);
  E := MakeMouse(0, -100, -100);
  CoreHandle(Wm, Reg, E, Damage);
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$A6' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C9' '#$CE#$C5' '#$D7#$C1#$CC#$D1#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);

  SetLength(Damage, 0);
  E := MakeKey(-1, -1);
  CoreHandle(Wm, Reg, E, Damage);
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$CB#$CF#$C4' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
