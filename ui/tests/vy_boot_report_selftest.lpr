{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_boot_report_selftest;
{$mode objfpc}{$H+}
uses vy_boot_report;
var Fails, Checks: LongInt; D: TBootDecision;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== '#$F7#$A6#$C4#$CD#$CF#$D7#$C1' '#$D0#$A6#$C4' '#$DE#$C1#$D3' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C5#$CE#$CE#$D1' ==');

  D := DecideOnFailure(#$C4#$C9#$D3#$CB, bcEssential);
  Check(#$CB#$D2#$C9#$D4#$C9#$DE#$CE#$C9#$CA' '#$CB#$D2#$CF#$CB' '#$2D' '#$DA#$D5#$D0#$C9#$CE#$CB#$C1, D.Verdict = bvHalt);
  Check(#$CB#$D2#$C9#$D4#$C9#$DE#$CE#$C9#$CA' '#$CB#$D2#$CF#$CB' '#$2D' '#$A4' '#$D3#$CC#$A6#$C4, DecisionHasTrace(D));
  Check(#$D5' '#$D3#$CC#$A6#$C4#$A6' '#$CE#$C1#$DA#$D7#$C1' '#$CB#$D2#$CF#$CB#$D5, Pos(#$C4#$C9#$D3#$CB, D.Message) > 0);

  D := DecideOnFailure(#$CD#$C5#$D2#$C5#$D6#$C1, bcDegradable);
  Check(#$CE#$C5#$CB#$D2#$C9#$D4#$C9#$DE#$CE#$C9#$CA' '#$2D' '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$D6#$C5#$CE#$CE#$D1, D.Verdict = bvWarnAndContinue);
  Check(#$CE#$C5#$CB#$D2#$C9#$D4#$C9#$DE#$CE#$C9#$CA' '#$2D' '#$D4#$C5#$D6' '#$A4' '#$D3#$CC#$A6#$C4, DecisionHasTrace(D));

  D := DecideOnSummary(1, 0);
  Check(#$CF#$C4#$C9#$CE' '#$CB#$D2#$C9#$D4#$C9#$DE#$CE#$C9#$CA' '#$2D' '#$DA#$D5#$D0#$C9#$CE#$CB#$C1, D.Verdict = bvHalt);
  D := DecideOnSummary(0, 3);
  Check(#$CC#$C9#$DB#$C5' '#$DE#$C1#$D3#$D4#$CB#$CF#$D7#$A6' '#$2D' '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$D6#$C5#$CE#$CE#$D1, D.Verdict = bvWarnAndContinue);
  D := DecideOnSummary(0, 0);
  Check(#$C2#$C5#$DA' '#$DA#$C2#$CF#$A7#$D7' '#$2D' '#$D0#$D2#$CF#$C4#$CF#$D7#$D6#$D5#$D7#$C1#$D4#$C9, D.Verdict = bvContinue);
  Check(#$C2#$C5#$DA' '#$DA#$C2#$CF#$A7#$D7' '#$2D' '#$D3#$CC#$A6#$C4#$D5' '#$CE#$C5#$CD#$C1#$A4, not DecisionHasTrace(D));

  { головне правило: мовчазно╖ в╕дмови не бува╓ }
  Check(#$D6#$CF#$C4#$C5#$CE' '#$DA#$C2#$A6#$CA' '#$CE#$C5' '#$C2#$D5#$D7#$C1#$A4' '#$C2#$C5#$DA' '#$D3#$CC#$A6#$C4#$D5,
    DecisionHasTrace(DecideOnFailure('x', bcEssential)) and
    DecisionHasTrace(DecideOnFailure('x', bcDegradable)) and
    DecisionHasTrace(DecideOnSummary(1, 0)) and
    DecisionHasTrace(DecideOnSummary(0, 1)));

  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Fails);
  if Fails > 0 then begin WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL'); Halt(1); end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
