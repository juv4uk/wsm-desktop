{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_boot_report_selftest;
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} vy_boot_report;
var Fails, Checks: LongInt; D: TBootDecision;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Fails := 0; Checks := 0;
  WriteLn('== Відмова під час завантаження ==');

  D := DecideOnFailure('диск', bcEssential);
  Check('критичний крок - зупинка', D.Verdict = bvHalt);
  Check('критичний крок - є слід', DecisionHasTrace(D));
  Check('у сліді назва кроку', Pos('диск', D.Message) > 0);

  D := DecideOnFailure('мережа', bcDegradable);
  Check('некритичний - попередження', D.Verdict = bvWarnAndContinue);
  Check('некритичний - теж є слід', DecisionHasTrace(D));

  D := DecideOnSummary(1, 0);
  Check('один критичний - зупинка', D.Verdict = bvHalt);
  D := DecideOnSummary(0, 3);
  Check('лише часткові - попередження', D.Verdict = bvWarnAndContinue);
  D := DecideOnSummary(0, 0);
  Check('без збоїв - продовжувати', D.Verdict = bvContinue);
  Check('без збоїв - сліду немає', not DecisionHasTrace(D));

  { головне правило: мовчазної відмови не буває }
  Check('жоден збій не буває без сліду',
    DecisionHasTrace(DecideOnFailure('x', bcEssential)) and
    DecisionHasTrace(DecideOnFailure('x', bcDegradable)) and
    DecisionHasTrace(DecideOnSummary(1, 0)) and
    DecisionHasTrace(DecideOnSummary(0, 1)));

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Fails);
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
