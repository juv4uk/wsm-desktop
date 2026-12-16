program wsm_fpc_diagnostics_selftest;
{$mode objfpc}{$H+}{$codepage utf8}
uses SysUtils, wsm_fpc_diagnostics;
var Fails, Checks: LongInt; D: TFpcDiag;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Розбір виводу FPC ==');

  Check('звичайна помилка',
    ParseFpcLine('prog.pas(12,34) Error: identifier not found', D) and
    (D.FileName = 'prog.pas') and (D.Line = 12) and (D.Column = 34) and
    (D.Kind = dkError) and (D.Message = 'identifier not found'));

  Check('кириличний шлях',
    ParseFpcLine('програма/вишня.pas(3,7) Fatal: unexpected end', D) and
    (D.FileName = RawByteString('програма/вишня.pas')) and (D.Line = 3) and
    (D.Kind = dkFatal));

  Check('без колонки',
    ParseFpcLine('a.pas(9) Warning: unused variable', D) and
    (D.Line = 9) and (D.Column = 0) and (D.Kind = dkWarning));

  Check('без позиції',
    ParseFpcLine('Fatal: Can''t find unit system', D) and
    (D.Line = 0) and (D.Kind = dkFatal) and
    (D.Message = 'Can''t find unit system'));

  Check('не діагностика — заголовок',
    not ParseFpcLine('Free Pascal Compiler version 3.3.1', D));

  Check('порожній рядок', not ParseFpcLine('', D));

  Check('Note і Hint',
    ParseFpcLine('x.pas(1,1) Note: щось', D) and (D.Kind = dkNote) and
    ParseFpcLine('x.pas(1,1) Hint: щось', D) and (D.Kind = dkHint));

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Fails);
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
