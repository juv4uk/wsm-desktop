{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест розбору д╕агностик FPC: координати, severity та UTF-8 шляхи. }
program vy_fpc_diag_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Failed := 0;

  Check(FpcDiagnosticParseLine(
    '/tmp/Про╓кт ╕з проб╕лом/модуль(7,19) Error: нев╕домий ╕дентиф╕катор',
    D), 'кириличний шлях ╕ проб╕ли розбираються');
  Check((D.FileName = '/tmp/Про╓кт ╕з проб╕лом/модуль') and
    (D.Line = 7) and (D.Column = 19) and (D.Kind = fdkError) and
    (D.MessageText = 'нев╕домий ╕дентиф╕катор'), 'поля помилки точн╕');

  Check(FpcDiagnosticParseLine('unit(12,3) Warning: test warning'#13, D) and
    (D.Kind = fdkWarning) and (D.Line = 12) and (D.Column = 3),
    'попередження та CRLF');
  Check(FpcDiagnosticParseLine('unit(2,1) Fatal: fatal text', D) and
    (D.Kind = fdkFatal), 'fatal д╕агностика');
  Check(FpcDiagnosticParseLine('unit(4) Note: note text', D) and
    (D.Kind = fdkNote) and (D.Line = 4) and (D.Column = 0),
    'д╕агностика без стовпця');
  Check(FpcDiagnosticParseLine('dir(name)/unit(8,2) Hint: hint text', D) and
    (D.FileName = 'dir(name)/unit'), 'дужки в ╕мен╕ шляху');
  Check(FpcDiagnosticParseLine('unit(9,4) Error: unexpected token (near "x")', D) and
    (D.Line = 9) and (D.Column = 4) and
    (D.MessageText = 'unexpected token (near "x")'),
    'дужки в текст╕ д╕агностики не плутаються з координатами');
  Check(not FpcDiagnosticParseLine('Compiling unit.pas', D),
    'рядок прогресу ╕гнору╓ться');
  Check(not FpcDiagnosticParseLine('Error: файл не знайдено', D),
    'глобальна помилка без координат не маску╓ться');
  Check(not FpcDiagnosticParseLine('unit(0,2) Error: bad line', D),
    'нульова координата в╕дхиля╓ться');

  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Failed);
  if Failed > 0 then Halt(1);
end.
