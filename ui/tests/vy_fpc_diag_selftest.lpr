{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест розбору діагностик FPC: координати, severity та UTF-8 шляхи. }
program vy_fpc_diag_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_fpc_diag;

var
  Checks, Failed: LongInt;
  D: TFpcDiagnostic;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failed); WriteLn('FAIL ', Name); end;
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Checks := 0;
  Failed := 0;

  Check(FpcDiagnosticParseLine(
    '/tmp/Проєкт із пробілом/модуль(7,19) Error: невідомий ідентифікатор',
    D), 'кириличний шлях і пробіли розбираються');
  Check((D.FileName = '/tmp/Проєкт із пробілом/модуль') and
    (D.Line = 7) and (D.Column = 19) and (D.Kind = fdkError) and
    (D.MessageText = 'невідомий ідентифікатор'), 'поля помилки точні');

  Check(FpcDiagnosticParseLine('unit(12,3) Warning: test warning'#13, D) and
    (D.Kind = fdkWarning) and (D.Line = 12) and (D.Column = 3),
    'попередження та CRLF');
  Check(FpcDiagnosticParseLine('unit(2,1) Fatal: fatal text', D) and
    (D.Kind = fdkFatal), 'fatal діагностика');
  Check(FpcDiagnosticParseLine('unit(4) Note: note text', D) and
    (D.Kind = fdkNote) and (D.Line = 4) and (D.Column = 0),
    'діагностика без стовпця');
  Check(FpcDiagnosticParseLine('dir(name)/unit(8,2) Hint: hint text', D) and
    (D.FileName = 'dir(name)/unit'), 'дужки в імені шляху');
  Check(FpcDiagnosticParseLine('unit(9,4) Error: unexpected token (near "x")', D) and
    (D.Line = 9) and (D.Column = 4) and
    (D.MessageText = 'unexpected token (near "x")'),
    'дужки в тексті діагностики не плутаються з координатами');
  Check(not FpcDiagnosticParseLine('Compiling unit.pas', D),
    'рядок прогресу ігнорується');
  Check(not FpcDiagnosticParseLine('Error: файл не знайдено', D),
    'глобальна помилка без координат не маскується');
  Check(not FpcDiagnosticParseLine('unit(0,2) Error: bad line', D),
    'нульова координата відхиляється');

  WriteLn('Перевірок: ', Checks, ', провалів: ', Failed);
  if Failed > 0 then Halt(1);
end.
