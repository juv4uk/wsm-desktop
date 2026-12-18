{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест д╕аграм В╕рта: чи справд╕ будуються, а не зшит╕ з рядк╕в. }
program vy_wirth_selftest;

{$mode objfpc}{$H+}

uses
  vy_wirth;

var
  Failures: LongInt;

procedure Check(const What: string; Ok: Boolean);
begin
  if Ok then
    WriteLn('ok   ', What)
  else
  begin
    WriteLn('FAIL ', What);
    Inc(Failures);
  end;
end;

function HasText(const Haystack, Needle: string): Boolean;
begin
  Result := Pos(Needle, Haystack) > 0;
end;

var
  T: TWirthTable;
  S: string;
begin
  Failures := 0;

  Check(#$D0#$CF#$D3#$CC#$A6#$C4#$CF#$D7#$CE#$A6#$D3#$D4#$D8' '#$DA#$DB#$C9#$D7#$C1#$A4' '#$DE#$C5#$D2#$C5#$DA' '#$80#$80'',
    WirthSeq(['a', 'b']) = 'a '#$80#$80' b');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$D1' '#$DE#$C1#$D3#$D4#$C9#$CE#$C1' '#$CE#$C5' '#$CC#$C9#$DB#$C1#$A4' '#$DA#$C1#$CA#$D7#$C9#$C8' '#$D2#$C9#$D3#$CF#$CB'',
    WirthSeq(['a', '', 'b']) = 'a '#$80#$80' b');
  Check(#$CE#$C5#$CF#$C2#$CF#$D7''''#$D1#$DA#$CB#$CF#$D7#$C5' '#$D7' '#$C4#$D5#$D6#$CB#$C1#$C8'',
    WirthOptional('x') = '[ x ]');
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$C5#$CE#$CE#$D1' '#$D5' '#$C6#$A6#$C7#$D5#$D2#$CE#$C9#$C8'',
    WirthRepeat('x') = '{ x }');
  Check(#$D2#$CF#$DA#$D7#$C9#$CC#$CB#$C1' '#$CD#$C1#$A4' '#$CF#$C2#$C9#$C4#$D7#$A6' '#$C7#$A6#$CC#$CB#$C9'',
    HasText(WirthChoice(['a', 'b']), #$88#$80' a '#$80#$88'') and
    HasText(WirthChoice(['a', 'b']), #$84#$80' b '#$80#$85''));
  Check(#$D0#$D2#$C1#$D7#$C9#$CC#$CF' '#$CD#$C1#$A4' '#$A6#$CD''''#$D1' '#$A6' '#$C4#$A6#$C1#$C7#$D2#$C1#$CD#$D5'',
    HasText(WirthRuleText(#$D7#$C9#$D2#$C1#$DA'', 'x'), #$D7#$C9#$D2#$C1#$DA' = '#$80#$80' x '#$80#$80''));

  WirthInit(T);
  Check(#$D4#$C1#$C2#$CC#$C9#$C3#$D1' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'', T.Count >= 5);

  S := WirthFind(T, #$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2'');
  Check(#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF'', S <> '');
  Check(#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2' '#$DA#$CE#$C1#$A4' if', HasText(S, '"if"'));
  Check(#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2' '#$DA#$CE#$C1#$A4' while', HasText(S, '"while"'));
  Check(#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2' '#$DA#$CE#$C1#$A4' for', HasText(S, '"for"'));
  Check(#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2' '#$DA#$CE#$C1#$A4' repeat', HasText(S, '"repeat"'));

  S := WirthFind(T, #$D7#$C9#$D2#$C1#$DA'');
  Check(#$D7#$C9#$D2#$C1#$DA' '#$DA#$CE#$C1#$A4' '#$D0#$CF#$D2#$A6#$D7#$CE#$D1#$CE#$CE#$D1'', HasText(S, '"<="'));
  Check(#$D7#$C9#$D2#$C1#$DA' '#$EE#$E5' '#$DA#$CE#$C1#$A4' is', not HasText(S, '"is"'));
  Check(#$D7#$C9#$D2#$C1#$DA' '#$EE#$E5' '#$DA#$CE#$C1#$A4' in', not HasText(S, '"in"'));

  S := WirthFind(T, #$CD#$CE#$CF#$D6#$CE#$C9#$CB'');
  Check(#$CD#$CE#$CF#$D6#$CE#$C9#$CB' '#$DA#$CE#$C1#$A4' div', HasText(S, '"div"'));
  Check(#$CD#$CE#$CF#$D6#$CE#$C9#$CB' '#$EE#$E5' '#$DA#$CE#$C1#$A4' '#$D0#$CF#$C8#$C9#$CC#$CF#$C7#$CF' '#$C4#$A6#$CC#$C5#$CE#$CE#$D1'', not HasText(S, '"/"'));

  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$A4' '#$D7' '#$D4#$C1#$C2#$CC#$C9#$C3#$A6'', WirthFind(T, #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'') <> '');
  Check(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$DA#$CE#$C1#$A4' program', HasText(WirthFind(T, #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1''), '"program"'));
  Check(#$CD#$CF#$C4#$D5#$CC#$D8' '#$DA#$CE#$C1#$A4' interface',
    HasText(WirthFind(T, #$CD#$CF#$C4#$D5#$CC#$D8''), '"interface"'));
  Check(#$D7#$D6#$C9#$D7#$C1#$CE#$CE#$D1' '#$DA#$CE#$C1#$A4' uses', HasText(WirthFind(T, #$D7#$D6#$C9#$D7#$C1#$CE#$CE#$D1''), '"uses"'));
  Check(#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1' '#$D0#$C5#$D2#$C5#$CC#$A6#$DE#$D5#$A4' '#$D2#$CF#$DA#$C4#$A6#$CC#$C9'',
    HasText(WirthFind(T, #$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1''), #$D2#$CF#$DA#$C4#$A6#$CC'-'#$D3#$D4#$C1#$CC#$C9#$C8''));
  Check(#$D0#$A6#$C4#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$DA#$CE#$C1#$A4' function',
    HasText(WirthFind(T, #$D0#$A6#$C4#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1''), '"function"'));
  Check(#$D0#$C1#$D2#$C1#$CD#$C5#$D4#$D2#$C9' '#$CD#$C1#$C0#$D4#$D8' '#$C4#$D5#$D6#$CB#$C9'',
    HasText(WirthFind(T, #$D0#$C1#$D2#$C1#$CD#$C5#$D4#$D2#$C9''), '"("'));
  Check(#$C1#$D3#$C5#$CD#$C2#$CC#$C5#$D2' '#$DA#$CE#$C1#$A4' asm', HasText(WirthFind(T, #$C1#$D3#$C5#$CD#$C2#$CC#$C5#$D2''), '"asm"'));
  Check(#$D2#$CF#$DA#$C4#$A6#$CC'-'#$D3#$D4#$C1#$CC#$C9#$C8' '#$DA#$CE#$C1#$A4' const',
    HasText(WirthFind(T, #$D2#$CF#$DA#$C4#$A6#$CC'-'#$D3#$D4#$C1#$CC#$C9#$C8''), '"const"'));
  Check(#$D2#$CF#$DA#$C4#$A6#$CC'-'#$D4#$C9#$D0#$A6#$D7' '#$DA#$CE#$C1#$A4' type',
    HasText(WirthFind(T, #$D2#$CF#$DA#$C4#$A6#$CC'-'#$D4#$C9#$D0#$A6#$D7''), '"type"'));
  Check(#$D2#$CF#$DA#$C4#$A6#$CC'-'#$DA#$CD#$A6#$CE#$CE#$C9#$C8' '#$DA#$CE#$C1#$A4' var',
    HasText(WirthFind(T, #$D2#$CF#$DA#$C4#$A6#$CC'-'#$DA#$CD#$A6#$CE#$CE#$C9#$C8''), '"var"'));
  Check(#$D4#$A6#$CC#$CF' '#$DA#$CE#$C1#$A4' forward', HasText(WirthFind(T, #$D4#$A6#$CC#$CF''), '"forward"'));
  Check(#$D2#$D1#$C4#$CF#$CB' '#$DA#$CE#$C1#$A4' '#$A6#$CE#$D3#$D4#$D2#$D5#$CB#$C3#$A6#$C0'',
    HasText(WirthFind(T, #$D2#$D1#$C4#$CF#$CB''), #$A6#$CE#$D3#$D4#$D2#$D5#$CB#$C3#$A6#$D1''));
  Check(#$D0#$CF#$CC#$D1' '#$CD#$C1#$C0#$D4#$D8' '#$C4#$D7#$CF#$CB#$D2#$C1#$D0#$CB#$D5'', HasText(WirthFind(T, #$D0#$CF#$CC#$D1''), '"^":') or
    HasText(WirthFind(T, #$D0#$CF#$CC#$D1''), '":"'));
  Check(#$CD#$C5#$D6#$A6' '#$CD#$C1#$C0#$D4#$D8' '#$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE'', HasText(WirthFind(T, #$CD#$C5#$D6#$A6''), '".."'));
  Check(#$A4' '#$D0#$D2#$C1#$D7#$C9#$CC#$CF' '#$A6#$CD#$C5#$CE#$A6'', WirthFind(T, #$A6#$CD''''#$D1'') <> '');
  Check(#$A4' '#$D3#$CB#$CC#$C1#$C4#$C5#$CE#$C5' '#$A6#$CD''''#$D1'', HasText(WirthFind(T, #$D3#$CB#$CC#$C1#$C4#$C5#$CE#$C5'-'#$A6#$CD''''#$D1''), '"."'));
  Check(#$A4' '#$DE#$C9#$CE#$CE#$C9#$CB'', WirthFind(T, #$DE#$C9#$CE#$CE#$C9#$CB'') <> '');
  Check(#$A4' '#$CE#$C1#$CC#$C5#$D6#$C9#$D4#$D8'', HasText(WirthFind(T, #$CE#$C1#$CC#$C5#$D6#$C9#$D4#$D8''), '"in"'));
  Check(#$A4' '#$D0#$C1#$CD''''#$D1#$D4#$D8'', HasText(WirthFind(T, #$D0#$C1#$CD''''#$D1#$D4#$D8''), '"["'));
  Check(#$A4' '#$CD#$A6#$D4#$CB#$C9'', WirthFind(T, #$CD#$A6#$D4#$CB#$C9'') <> '');
  Check(#$D0#$CF#$CB#$D2#$C9#$D4#$D4#$D1' '#$C4#$CF#$CB#$D5#$CD#$C5#$CE#$D4#$C1': 36 '#$D0#$D2#$C1#$D7#$C9#$CC'', T.Count = 36);
  Check(#$D4#$C1#$C2#$CC#$C9#$C3#$D1' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$C1'', T.Count <= WirthMaxRules);

  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C5' '#$D0#$D2#$C1#$D7#$C9#$CC#$CF' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'', WirthFind(T, #$CE#$C5#$CD#$C1' '#$D4#$C1#$CB#$CF#$C7#$CF'') = '');
  Check('if '#$D7#$C5#$C4#$C5' '#$C4#$CF' '#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2#$C1'', WirthRuleForKeyword('if') = #$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2'');
  Check('asm '#$D7#$C5#$C4#$C5' '#$C4#$CF' '#$C1#$D3#$C5#$CD#$C2#$CC#$C5#$D2#$C1'', WirthRuleForKeyword('asm') = #$C1#$D3#$C5#$CD#$C2#$CC#$C5#$D2'');
  Check('program '#$D7#$C5#$C4#$C5' '#$C4#$CF' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'', WirthRuleForKeyword('program') = #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'');
  Check('unit '#$D7#$C5#$C4#$C5' '#$C4#$CF' '#$CD#$CF#$C4#$D5#$CC#$D1'', WirthRuleForKeyword('unit') = #$CD#$CF#$C4#$D5#$CC#$D8'');
  Check('procedure '#$D7#$C5#$C4#$C5' '#$C4#$CF' '#$D0#$A6#$C4#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'', WirthRuleForKeyword('procedure') = #$D0#$A6#$C4#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'');
  Check('const '#$D7#$C5#$C4#$C5' '#$C4#$CF' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$D8'', WirthRuleForKeyword('const') = #$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CE#$D1'');
  Check('record '#$D7#$C5#$C4#$C5' '#$C4#$CF' '#$D4#$C9#$D0#$D5'', WirthRuleForKeyword('record') = #$D4#$C9#$D0'');
  Check('div '#$D7#$C5#$C4#$C5' '#$C4#$CF' '#$CD#$CE#$CF#$D6#$CE#$C9#$CB#$C1'', WirthRuleForKeyword('div') = #$CD#$CE#$CF#$D6#$CE#$C9#$CB'');
  Check(#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C5' '#$D3#$CC#$CF#$D7#$CF' '#$CE#$A6#$CB#$D5#$C4#$C9' '#$CE#$C5' '#$D7#$C5#$C4#$C5'', WirthRuleForKeyword(#$CB#$A6#$CE#$D8'') = '');

  if Failures = 0 then
    WriteLn('vy_wirth: '#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$DB#$CC#$C9'')
  else
  begin
    WriteLn('vy_wirth: ', Failures, ' '#$CE#$C5#$D7#$C4#$C1#$DE'');
    Halt(1);
  end;
end.
