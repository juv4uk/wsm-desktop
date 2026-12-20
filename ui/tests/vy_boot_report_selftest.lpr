{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_boot_report_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
uses vy_boot_report;
var Fails, Checks: LongInt; D: TBootDecision;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Fails := 0; Checks := 0;
  WriteLn('== В╕дмова п╕д час завантаження ==');

  D := DecideOnFailure('диск', bcEssential);
  Check('критичний крок - зупинка', D.Verdict = bvHalt);
  Check('критичний крок - ╓ сл╕д', DecisionHasTrace(D));
  Check('у сл╕д╕ назва кроку', Pos('диск', D.Message) > 0);

  D := DecideOnFailure('мережа', bcDegradable);
  Check('некритичний - попередження', D.Verdict = bvWarnAndContinue);
  Check('некритичний - теж ╓ сл╕д', DecisionHasTrace(D));

  D := DecideOnSummary(1, 0);
  Check('один критичний - зупинка', D.Verdict = bvHalt);
  D := DecideOnSummary(0, 3);
  Check('лише частков╕ - попередження', D.Verdict = bvWarnAndContinue);
  D := DecideOnSummary(0, 0);
  Check('без збо╖в - продовжувати', D.Verdict = bvContinue);
  Check('без збо╖в - сл╕ду нема╓', not DecisionHasTrace(D));

  { головне правило: мовчазно╖ в╕дмови не бува╓ }
  Check('жоден зб╕й не бува╓ без сл╕ду',
    DecisionHasTrace(DecideOnFailure('x', bcEssential)) and
    DecisionHasTrace(DecideOnFailure('x', bcDegradable)) and
    DecisionHasTrace(DecideOnSummary(1, 0)) and
    DecisionHasTrace(DecideOnSummary(0, 1)));

  WriteLn;
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Fails);
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
