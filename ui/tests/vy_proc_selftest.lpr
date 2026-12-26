{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_proc: хибні шляхи й виклики без запущеного процесу.

  Модуль запуску програм не мав перевірок. Справжній дочірній
  процес тут не потрібен: перевіряються шляхи відмови - хибний
  шлях, порожній шлях, читання й зупинка незапущеного процесу.

  Запуск: vy_proc_selftest --selftest }

program vy_proc_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_proc;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_proc_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Хибні шляхи ==');

  FillChar(P, SizeOf(P), 0);
  Err := ProcStart(P, '/такої/програми/нема', 80, 24);
  Check('неіснуюча програма дає помилку', Err <> '', 'помилки не було');

  FillChar(P, SizeOf(P), 0);
  Err := ProcStart(P, '', 80, 24);
  Check('порожній шлях дає помилку', Err <> '', 'помилки не було');

  WriteLn('== Виклики без запуску ==');

  FillChar(P, SizeOf(P), 0);
  Got := ProcLine(P, Line);
  Check('читання незапущеного не дає рядка', not Got, '');
  Check('рядок лишається порожнім', Line = '', '"' + Line + '"');

  FillChar(P, SizeOf(P), 0);
  ProcPoll(P);
  Check('опитування незапущеного не валить програму', True, '');

  FillChar(P, SizeOf(P), 0);
  ProcSend(P, 'текст');
  Check('надсилання незапущеному не валить програму', True, '');

  FillChar(P, SizeOf(P), 0);
  ProcStop(P);
  Check('зупинка незапущеного не валить програму', True, '');

  WriteLn('== Повторна зупинка ==');

  FillChar(P, SizeOf(P), 0);
  ProcStop(P);
  ProcStop(P);
  Check('дві зупинки поспіль не валять програму', True, '');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
