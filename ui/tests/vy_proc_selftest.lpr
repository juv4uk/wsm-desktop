{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_proc: хибн╕ шляхи й виклики без запущеного процесу.

  Модуль запуску програм не мав перев╕рок. Справжн╕й доч╕рн╕й
  процес тут не потр╕бен: перев╕ряються шляхи в╕дмови - хибний
  шлях, порожн╕й шлях, читання й зупинка незапущеного процесу.

  Запуск: vy_proc_selftest --selftest }

program vy_proc_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_proc_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Хибн╕ шляхи ==');

  FillChar(P, SizeOf(P), 0);
  Err := ProcStart(P, '/тако╖/програми/нема', 80, 24);
  Check('не╕снуюча програма да╓ помилку', Err <> '', 'помилки не було');

  FillChar(P, SizeOf(P), 0);
  Err := ProcStart(P, '', 80, 24);
  Check('порожн╕й шлях да╓ помилку', Err <> '', 'помилки не було');

  WriteLn('== Виклики без запуску ==');

  FillChar(P, SizeOf(P), 0);
  Got := ProcLine(P, Line);
  Check('читання незапущеного не да╓ рядка', not Got);
  Check('рядок лиша╓ться порожн╕м', Line = '', '"' + Line + '"');

  FillChar(P, SizeOf(P), 0);
  ProcPoll(P);
  Check('опитування незапущеного не валить програму', True);

  FillChar(P, SizeOf(P), 0);
  ProcSend(P, 'текст');
  Check('надсилання незапущеному не валить програму', True);

  FillChar(P, SizeOf(P), 0);
  ProcStop(P);
  Check('зупинка незапущеного не валить програму', True);

  WriteLn('== Повторна зупинка ==');

  FillChar(P, SizeOf(P), 0);
  ProcStop(P);
  ProcStop(P);
  Check('дв╕ зупинки посп╕ль не валять програму', True);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
