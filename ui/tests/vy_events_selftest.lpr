{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_events: черга под╕й ╕ розб╕р назв клав╕ш.

  Модуль не мав перев╕рок, хоч через нього проходять ус╕ под╕╖.
  Покрито порядок черги, порожн╓ вилучення, переповнення,
  створення под╕й ╕ круговий розб╕р KeyName/ParseKey.

  Запуск: vy_events_selftest --selftest }

program vy_events_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_events;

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
  Q: TEventQueue;
  E, Got: TEvent;
  i, Pushed: LongInt;
  Key: LongInt;
  Name: string;
  Ok: Boolean;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_events_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$FE#$C5#$D2#$C7#$C1' ==');

  QueueInit(Q);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$DE#$C5#$D2#$C7#$C1' '#$CE#$C5' '#$D7#$A6#$C4#$C4#$C1#$A4' '#$D0#$CF#$C4#$A6#$C0'', not QueuePop(Q, Got));

  QueueInit(Q);
  E := MakeKey(65, 0);
  Check(#$D0#$CF#$C4#$A6#$D1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', QueuePush(Q, E));
  Check(#$D0#$CF#$C4#$A6#$D1' '#$D7#$C9#$CC#$D5#$DE#$C1#$A4#$D4#$D8#$D3#$D1'', QueuePop(Q, Got));
  Check(#$D7#$C9#$CC#$D5#$DE#$C5#$CE#$CF' '#$D4#$D5' '#$D3#$C1#$CD#$D5' '#$CB#$CC#$C1#$D7#$A6#$DB#$D5'', Got.Key = 65, Format('%d', [Got.Key]));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$C9#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$DE#$C5#$D2#$C7#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', not QueuePop(Q, Got));

  WriteLn('== '#$F0#$CF#$D2#$D1#$C4#$CF#$CB' ==');

  QueueInit(Q);
  for i := 1 to 3 do
    QueuePush(Q, MakeKey(i, 0));
  Ok := True;
  for i := 1 to 3 do
    if QueuePop(Q, Got) then
    begin
      if Got.Key <> i then
        Ok := False;
    end
    else
      Ok := False;
  Check(#$D0#$CF#$C4#$A6#$A7' '#$D7#$C9#$C8#$CF#$C4#$D1#$D4#$D8' '#$D5' '#$D0#$CF#$D2#$D1#$C4#$CB#$D5' '#$D7#$C8#$CF#$C4#$D5'', Ok);

  WriteLn('== '#$F0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' ==');

  QueueInit(Q);
  Pushed := 0;
  for i := 1 to 10000 do
    if QueuePush(Q, MakeKey(i, 0)) then
      Inc(Pushed);
  Check(#$DE#$C5#$D2#$C7#$C1' '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$C2#$C5#$DA#$CB#$A6#$CE#$C5#$DE#$CE#$CF'', Pushed < 10000,
    Format(#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF' %d', [Pushed]));
  Check(#$DE#$C5#$D2#$C7#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$C8#$CF#$DE' '#$DD#$CF#$D3#$D8'', Pushed > 0);
  while QueuePop(Q, Got) do ;

  WriteLn('== '#$F3#$D4#$D7#$CF#$D2#$C5#$CE#$CE#$D1' '#$D0#$CF#$C4#$A6#$CA' ==');

  E := MakeKey(65, 1);
  Check('MakeKey '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' '#$CB#$CC#$C1#$D7#$A6#$DB#$D5'', E.Key = 65);
  Check('MakeKey '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' '#$CD#$CF#$C4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2'', E.Mods = 1);

  E := MakeMouse(0, 10, 20);
  Check('MakeMouse '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' X', E.X = 10);
  Check('MakeMouse '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' Y', E.Y = 20);

  WriteLn('== '#$F2#$CF#$DA#$C2#$A6#$D2' '#$CE#$C1#$DA#$D7' '#$CB#$CC#$C1#$D7#$A6#$DB' ==');

  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$CE#$C1#$DA#$D7#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not ParseKey('', Key));
  Check(#$D3#$CD#$A6#$D4#$D4#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not ParseKey(#$D4#$C1#$CB#$CF#$A7'-'#$CB#$CC#$C1#$D7#$A6#$DB#$A6'-'#$CE#$C5#$CD#$C1'', Key));

  { Коди клав╕ш л╕тер це коди малих л╕тер. }
  Name := KeyName(Ord('a'));
  Check('KeyName '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C4#$CC#$D1' '#$CC#$A6#$D4#$C5#$D2#$C9'', Name <> '');
  Ok := ParseKey(Name, Key);
  Check('KeyName/ParseKey '#$CB#$D2#$D5#$C7#$CF#$D7#$A6'', Ok and (Key = Ord('a')),
    Format('"%s" -> %d', [Name, Key]));

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
