{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_proc: хибн╕ шляхи й виклики без запущеного процесу.

  Модуль запуску програм не мав перев╕рок. Справжн╕й доч╕рн╕й
  процес тут не потр╕бен: перев╕ряються шляхи в╕дмови - хибний
  шлях, порожн╕й шлях, читання й зупинка незапущеного процесу.

  Запуск: vy_proc_selftest --selftest }

program vy_proc_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_proc;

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
  P: TProc;
  Err: string;
  Line: string;
  Got: Boolean;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_proc_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== '#$E8#$C9#$C2#$CE#$A6' '#$DB#$CC#$D1#$C8#$C9' ==');

  FillChar(P, SizeOf(P), 0);
  Err := ProcStart(P, '/'#$D4#$C1#$CB#$CF#$A7'/'#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'/'#$CE#$C5#$CD#$C1'', 80, 24);
  Check(#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$C4#$C1#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  FillChar(P, SizeOf(P), 0);
  Err := ProcStart(P, '', 80, 24);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8' '#$C4#$C1#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'', Err <> '', #$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5' '#$C2#$D5#$CC#$CF'');

  WriteLn('== '#$F7#$C9#$CB#$CC#$C9#$CB#$C9' '#$C2#$C5#$DA' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5' ==');

  FillChar(P, SizeOf(P), 0);
  Got := ProcLine(P, Line);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$CE#$C5#$DA#$C1#$D0#$D5#$DD#$C5#$CE#$CF#$C7#$CF' '#$CE#$C5' '#$C4#$C1#$A4' '#$D2#$D1#$C4#$CB#$C1'', not Got);
  Check(#$D2#$D1#$C4#$CF#$CB' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CD'', Line = '', '"' + Line + '"');

  FillChar(P, SizeOf(P), 0);
  ProcPoll(P);
  Check(#$CF#$D0#$C9#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5#$DA#$C1#$D0#$D5#$DD#$C5#$CE#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);

  FillChar(P, SizeOf(P), 0);
  ProcSend(P, #$D4#$C5#$CB#$D3#$D4'');
  Check(#$CE#$C1#$C4#$D3#$C9#$CC#$C1#$CE#$CE#$D1' '#$CE#$C5#$DA#$C1#$D0#$D5#$DD#$C5#$CE#$CF#$CD#$D5' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);

  FillChar(P, SizeOf(P), 0);
  ProcStop(P);
  Check(#$DA#$D5#$D0#$C9#$CE#$CB#$C1' '#$CE#$C5#$DA#$C1#$D0#$D5#$DD#$C5#$CE#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$C1#$CC#$C9#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);

  WriteLn('== '#$F0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$DA#$D5#$D0#$C9#$CE#$CB#$C1' ==');

  FillChar(P, SizeOf(P), 0);
  ProcStop(P);
  ProcStop(P);
  Check(#$C4#$D7#$A6' '#$DA#$D5#$D0#$C9#$CE#$CB#$C9' '#$D0#$CF#$D3#$D0#$A6#$CC#$D8' '#$CE#$C5' '#$D7#$C1#$CC#$D1#$D4#$D8' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', True);

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
