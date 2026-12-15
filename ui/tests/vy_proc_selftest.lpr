{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_proc: запуск програми, читання рядків, зупинка.
  Запускає /bin/sh у тимчасовому оточенні; інших програм не чіпає. }
program vy_proc_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_proc;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

var
  P: TProc;
  R, Line: string;
  I, Tries: LongInt;
  Seen: Boolean;
begin
  Failures := 0;

  { 1. Неіснуюча програма — відмова з причиною, Pid лишається 0. }
  FillChar(P, SizeOf(P), 0);
  R := ProcStart(P, '/немає/такої/програми', 80, 24);
  Check(R <> '', 'неіснуюча програма відхиляється');
  Check(Pos('не знайдено', R) > 0, 'причина — програму не знайдено');
  Check(P.Pid = 0, 'після відмови Pid = 0');

  { 2. Каталог замість програми — теж відмова. }
  FillChar(P, SizeOf(P), 0);
  R := ProcStart(P, '/tmp', 80, 24);
  Check(R <> '', 'каталог замість програми відхиляється');

  { 3. Справжній запуск /bin/sh. }
  FillChar(P, SizeOf(P), 0);
  R := ProcStart(P, '/bin/sh', 80, 24);
  Check(R = '', 'запуск /bin/sh без помилки');
  Check(P.Pid > 0, 'після запуску Pid додатний');

  { 4. Команда доходить, відповідь читається. }
  ProcSend(P, 'echo привіт' + #10);
  Seen := False;
  Tries := 0;
  while (not Seen) and (Tries < 200) do
  begin
    ProcPoll(P);
    while ProcLine(P, Line) do
      if Pos('привіт', Line) > 0 then
        Seen := True;
    Inc(Tries);
  end;
  Check(Seen, 'рядок від програми прочитано');

  { 5. Зупинка гасить процес. }
  ProcStop(P);
  Check(not P.Alive, 'після ProcStop Alive = False');

  WriteLn('vy_proc selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
