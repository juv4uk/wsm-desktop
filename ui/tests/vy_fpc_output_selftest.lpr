{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест парсера повідомлень Free Pascal (#1474). }
program vy_fpc_output_selftest;

{$mode objfpc}{$H+}

uses
  vy_fpc_output;

var
  Checks, Failed: LongInt;
  D: TFpcDiagnostic;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL ', Name);
  end;
end;

begin
  Checks := 0;
  Failed := 0;

  Check('error із рядком і стовпцем',
    FpcParseDiagnostic('src/unit.pas(12,7) Error: Identifier not found "Foo"', D) and
    (D.Path = 'src/unit.pas') and (D.Line = 12) and (D.Column = 7) and
    (D.Severity = fpcError) and (D.MessageText = 'Identifier not found "Foo"'));

  Check('кириличний UTF-8 шлях не перекодовується',
    FpcParseDiagnostic('/tmp/тестовий проєкт/головний модуль.pas(41,3) Fatal: Syntax error', D) and
    (D.Path = '/tmp/тестовий проєкт/головний модуль.pas') and
    (D.Line = 41) and (D.Column = 3) and (D.Severity = fpcFatal));

  Check('Windows path із двокрапкою',
    FpcParseDiagnostic('C:\Проєкт\одиниця.pas(4,9) Warning: Symbol is deprecated', D) and
    (D.Path = 'C:\Проєкт\одиниця.pas') and (D.Line = 4) and (D.Column = 9) and
    (D.Severity = fpcWarning));

  Check('шлях із пробілами й дужками',
    FpcParseDiagnostic('/tmp/build (debug)/main.pp(8,2) Hint: Local variable not used', D) and
    (D.Path = '/tmp/build (debug)/main.pp') and (D.Line = 8) and (D.Column = 2) and
    (D.Severity = fpcHint));

  Check('формат без стовпця має колонку 1',
    FpcParseDiagnostic('module.pas(9) Note: Compiling unit', D) and
    (D.Path = 'module.pas') and (D.Line = 9) and (D.Column = 1) and
    (D.Severity = fpcNote));

  Check('пробіли навколо severity та повідомлення',
    FpcParseDiagnostic('  file.pas(3,5)   Error:   bad token  ', D) and
    (D.MessageText = 'bad token'));

  Check('дужки в тексті помилки не плутаються з координатами',
    FpcParseDiagnostic('file.pas(14,2) Error: Syntax error, ")" expected but "END" found', D) and
    (D.Path = 'file.pas') and (D.Line = 14) and (D.Column = 2) and
    (D.MessageText = 'Syntax error, ")" expected but "END" found'));

  Check('підсумковий Fatal без координат — не діагностика',
    not FpcParseDiagnostic('Fatal: There were 1 errors compiling module', D));

  Check('рядок версії компілятора — не діагностика',
    not FpcParseDiagnostic('Free Pascal Compiler version 3.2.2', D));

  Check('порожній шлях відхиляється',
    not FpcParseDiagnostic('(3,2) Error: no source', D));

  Check('нульовий рядок відхиляється',
    not FpcParseDiagnostic('file.pas(0,2) Error: invalid line', D));

  Check('нульовий стовпець відхиляється',
    not FpcParseDiagnostic('file.pas(2,0) Error: invalid column', D));

  Check('переповнення координати відхиляється',
    not FpcParseDiagnostic('file.pas(999999999999,2) Error: overflow', D));

  Check('невідомий рівень відхиляється',
    not FpcParseDiagnostic('file.pas(2,1) Verbose: noise', D));

  Check('рядок без позиції відхиляється',
    not FpcParseDiagnostic('Error: linking failed', D));

  WriteLn('перевірок: ', Checks, ', помилок: ', Failed);
  if Failed <> 0 then Halt(1);
end.
