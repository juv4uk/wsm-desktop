{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_journal_selftest;
{$mode objfpc}{$H+}{$codepage utf8}
uses vy_journal;
var Fails, Checks: LongInt;

procedure Check(const N: ShortString; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

function Same(const A, B: TJournalEvent): Boolean;
begin
  Result := (A.Kind = B.Kind);
  if not Result then Exit;
  case A.Kind of
    jkKey: Result := (A.Key = B.Key) and (A.Down = B.Down);
    jkMouse: Result := (A.X = B.X) and (A.Y = B.Y);
    jkButton: Result := A.Down = B.Down;
    jkTime: Result := A.Units = B.Units;
  end;
end;

procedure TestBasics;
var
  J: TJournal;
  E: TJournalEvent;
begin
  JournalInit(J);
  Check(#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$DA#$C1#$D0#$C9#$D3#$D5#$A4#$D4#$D8#$D3#$D1'', JournalKey(J, 65, True));
  Check(#$D0#$C5#$D2#$DB#$C1' '#$D0#$CF#$DA#$C9#$C3#$A6#$D1' '#$CD#$C9#$DB#$A6' '#$C1#$C2#$D3#$CF#$CC#$C0#$D4#$CE#$C1': 5 '#$C2#$C1#$CA#$D4#$A6#$D7'',
    JournalMouse(J, 300, 200) and (J.Count = 2 + 5));
  Check(#$D4#$C1' '#$D3#$C1#$CD#$C1' '#$D0#$CF#$DA#$C9#$C3#$A6#$D1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$C9#$DB#$C5'',
    JournalMouse(J, 300, 200) and (J.Count = 7));
  Check(#$CD#$C1#$CC#$C9#$CA' '#$CB#$D2#$CF#$CB' '#$CD#$C9#$DB#$A6': 2 '#$C2#$C1#$CA#$D4#$C9'',
    JournalMouse(J, 303, 195) and (J.Count = 9));
  Check(#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$D3#$D4#$D2#$C9#$C2#$CF#$CB' '#$DA#$CE#$CF#$D7#$D5' '#$C1#$C2#$D3#$CF#$CC#$C0#$D4#$CE#$C9#$CA'',
    JournalMouse(J, 10, 10) and (J.Count = 14));
  Check(#$CB#$CE#$CF#$D0#$CB#$C1'', JournalButton(J, True) and (J.Count = 15));

  JournalRewind(J);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$CB#$CC#$C1#$D7#$A6#$DB#$C1'', JournalNext(J, E) and (E.Kind = jkKey) and
    (E.Key = 65) and E.Down);
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$D0#$C5#$D2#$DB#$C1' '#$D0#$CF#$DA#$C9#$C3#$A6#$D1'', JournalNext(J, E) and (E.Kind = jkMouse) and
    (E.X = 300) and (E.Y = 200));
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$CD#$C1#$CC#$C9#$CA' '#$CB#$D2#$CF#$CB' '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C0#$A4' '#$D0#$CF#$D7#$CE#$D5' '#$D0#$CF#$DA#$C9#$C3#$A6#$C0'',
    JournalNext(J, E) and (E.X = 303) and (E.Y = 195));
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$D3#$D4#$D2#$C9#$C2#$CF#$CB'', JournalNext(J, E) and (E.X = 10) and (E.Y = 10));
  Check(#$DE#$C9#$D4#$C1#$CE#$CE#$D1': '#$CB#$CE#$CF#$D0#$CB#$C1'', JournalNext(J, E) and (E.Kind = jkButton) and E.Down);
  Check(#$CB#$A6#$CE#$C5#$C3#$D8' '#$D6#$D5#$D2#$CE#$C1#$CC#$D5'', not JournalNext(J, E) and (E.Kind = jkEnd));
end;

procedure TestTime;
var
  J: TJournal;
  E: TJournalEvent;
begin
  JournalInit(J);
  Check('30 '#$CD#$D3' - '#$DD#$C5' '#$CE#$C5' '#$CF#$C4#$C9#$CE#$C9#$C3#$D1', '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D0#$C9#$DB#$C5#$CD#$CF'',
    JournalElapsed(J, 30) and (J.Count = 0));
  Check(#$DD#$C5' 30 '#$CD#$D3' - '#$DA#$C1#$CC#$C9#$DB#$CF#$CB' '#$D3#$CB#$CC#$C1#$C4#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$CF#$C4#$CE#$A6#$A4#$A7' '#$CF#$C4#$C9#$CE#$C9#$C3#$A6'',
    JournalElapsed(J, 30) and (J.Count = 2));
  JournalRewind(J);
  Check(#$CF#$C4#$CE#$C1' '#$CF#$C4#$C9#$CE#$C9#$C3#$D1' 50 '#$CD#$D3'', JournalNext(J, E) and (E.Kind = jkTime) and
    (E.Units = 1));
  JournalInit(J);
  Check(#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$D0#$D2#$CF#$CD#$A6#$D6#$CF#$CB' '#$D5' '#$C4#$D7#$CF#$C8' '#$C2#$C1#$CA#$D4#$C1#$C8'',
    JournalElapsed(J, 50 * 1000) and (J.Count = 3));
  JournalRewind(J);
  Check('1000 '#$CF#$C4#$C9#$CE#$C9#$C3#$D8'', JournalNext(J, E) and (E.Units = 1000));
  Check(#$CD#$A6#$CE#$D5#$D3#$CF#$D7#$C9#$CA' '#$DE#$C1#$D3' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not JournalElapsed(J, -1));
end;

procedure TestLimits;
var
  J: TJournal;
  I: LongInt;
  Ok: Boolean;
begin
  JournalInit(J);
  Check(#$CB#$CF#$C4' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$D0#$CF#$DA#$C1' '#$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
    not JournalKey(J, 256, True) and not JournalKey(J, -1, True));
  Check(#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C9' '#$D0#$CF#$DA#$C1' '#$C4#$A6#$C1#$D0#$C1#$DA#$CF#$CE#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
    not JournalMouse(J, -1, 0) and not JournalMouse(J, 0, 70000));
  Ok := True;
  for I := 1 to JOURNAL_CAPACITY do
    if not JournalButton(J, (I and 1) = 0) then
    begin
      Ok := False;
      Break;
    end;
  Check(#$D2#$A6#$D7#$CE#$CF' '#$CD#$A6#$D3#$D4#$CB#$A6#$D3#$D4#$D8' '#$C2#$C1#$CA#$D4#$A6#$D7' '#$D0#$CF#$CD#$A6#$DD#$C1#$A4#$D4#$D8#$D3#$D1'', Ok and (J.Count = JOURNAL_CAPACITY));
  Check(#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$D0#$C9#$DB#$C5' '#$CA' '#$D0#$CF#$DA#$CE#$C1#$DE#$C1#$A4#$D4#$D8#$D3#$D1'',
    not JournalKey(J, 1, True) and J.Overflow and (J.Count = JOURNAL_CAPACITY));
  JournalInit(J);
  J.Count := JOURNAL_CAPACITY - 1;
  Check(#$C4#$D7#$CF#$C2#$C1#$CA#$D4#$CF#$D7#$C9#$CA' '#$DA#$C1#$D0#$C9#$D3' '#$D0#$D2#$C9' '#$CF#$C4#$CE#$CF#$CD#$D5' '#$D7#$A6#$CC#$D8#$CE#$CF#$CD#$D5' '#$C2#$C1#$CA#$D4#$A6' '#$CE#$C5' '#$D0#$C9#$DB#$C5#$D4#$D8#$D3#$D1' '#$CE#$C1#$D7#$D0#$A6#$CC'',
    not JournalKey(J, 7, True) and (J.Count = JOURNAL_CAPACITY - 1));
end;

procedure TestCorrupt;
var
  J: TJournal;
  E: TJournalEvent;
begin
  JournalInit(J);
  J.Data[0] := $F0;
  J.Count := 1;
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CB#$CF#$C4' - '#$D6#$D5#$D2#$CE#$C1#$CC' '#$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$CF'', not JournalNext(J, E));
  JournalInit(J);
  J.Data[0] := $11;
  J.Count := 1;
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C9#$CA' '#$DA#$C1#$D0#$C9#$D3' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not JournalNext(J, E));
  JournalInit(J);
  J.Data[0] := $52; J.Data[1] := 1;
  J.Count := 2;
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C9#$CA' '#$DA#$C1#$D0#$C9#$D3' '#$DE#$C1#$D3#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not JournalNext(J, E));
end;

procedure TestMonkey;
var
  A, B: TMonkey;
  EA, EB: TJournalEvent;
  I: LongInt;
  SameRun, InRange, NoSkipped: Boolean;
begin
  MonkeyInit(A, 12345, 640, 480);
  MonkeyInit(B, 12345, 640, 480);
  SameRun := True;
  for I := 1 to 2000 do
  begin
    MonkeyNext(A, EA);
    MonkeyNext(B, EB);
    if not Same(EA, EB) then SameRun := False;
  end;
  Check(#$D4#$C5' '#$D3#$C1#$CD#$C5' '#$DA#$C5#$D2#$CE#$CF' '#$C4#$C1#$A4' '#$D4#$D5' '#$D3#$C1#$CD#$D5' '#$D0#$CF#$D3#$CC#$A6#$C4#$CF#$D7#$CE#$A6#$D3#$D4#$D8'', SameRun);

  MonkeyInit(A, 1, 640, 480);
  MonkeyInit(B, 2, 640, 480);
  SameRun := True;
  for I := 1 to 200 do
  begin
    MonkeyNext(A, EA);
    MonkeyNext(B, EB);
    if not Same(EA, EB) then SameRun := False;
  end;
  Check(#$A6#$CE#$DB#$C5' '#$DA#$C5#$D2#$CE#$CF' '#$C4#$C1#$A4' '#$A6#$CE#$DB#$D5' '#$D0#$CF#$D3#$CC#$A6#$C4#$CF#$D7#$CE#$A6#$D3#$D4#$D8'', not SameRun);

  MonkeyInit(A, 99, 100, 50);
  Check(#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C5#$CE#$C1' '#$CB#$CC#$C1#$D7#$A6#$DB#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', MonkeySkipKey(A, 46));
  InRange := True;
  NoSkipped := True;
  for I := 1 to 5000 do
  begin
    MonkeyNext(A, EA);
    if EA.Kind = jkEnd then InRange := False;
    if EA.Kind = jkMouse then
      if (EA.X < 0) or (EA.X >= 100) or (EA.Y < 0) or (EA.Y >= 50) then
        InRange := False;
    if EA.Kind = jkKey then
    begin
      if EA.Key = 46 then NoSkipped := False;
      if (EA.Key < 1) or (EA.Key > 127) then InRange := False;
    end;
  end;
  Check(#$CD#$C1#$D7#$D0#$C1' '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' '#$C5#$CB#$D2#$C1#$CE' '#$A6' '#$CE#$C5' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' "'#$CB#$A6#$CE#$C5#$C3#$D8'"', InRange);
  Check(#$CD#$C1#$D7#$D0#$C1' '#$CE#$C5' '#$CE#$C1#$D4#$C9#$D3#$CB#$C1#$A4' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C5#$CE#$D5' '#$CB#$CC#$C1#$D7#$A6#$DB#$D5'', NoSkipped);

  MonkeyInit(A, 7, 10, 10);
  for I := 1 to MONKEY_MAX_SKIP do
    MonkeySkipKey(A, I);
  Check(#$D3#$D0#$C9#$D3#$CF#$CB' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C5#$CE#$C9#$C8' '#$CD#$C1#$A4' '#$CD#$C5#$D6#$D5'', not MonkeySkipKey(A, 100));

  { Вузький екран 1x1: усе одно без виходу за меж╕. }
  MonkeyInit(A, 5, 1, 1);
  InRange := True;
  for I := 1 to 500 do
  begin
    MonkeyNext(A, EA);
    if (EA.Kind = jkMouse) and ((EA.X <> 0) or (EA.Y <> 0)) then
      InRange := False;
  end;
  Check(#$C5#$CB#$D2#$C1#$CE' 1x1 '#$D4#$D2#$C9#$CD#$C1#$A4' '#$CD#$C1#$D7#$D0#$D5' '#$D7' '#$CE#$D5#$CC#$A6'', InRange);
end;

{ Головне: що мавпа зробила, те журнал ╕ в╕дтворю╓. }
procedure TestRoundTrip;
var
  M: TMonkey;
  J: TJournal;
  Exp: array[0..1999] of TJournalEvent;
  E, Back: TJournalEvent;
  I, N, Want, Got, LastX, LastY: LongInt;
  Have, Equal: Boolean;
begin
  MonkeyInit(M, 20261217, 720, 364);
  MonkeySkipKey(M, 46);
  JournalInit(J);
  Want := 0;
  N := 0;
  Have := False;
  LastX := 0;
  LastY := 0;
  for I := 0 to 1999 do
  begin
    MonkeyNext(M, E);
    if not JournalAdd(J, E) then Break;
    Inc(N);
    { Незм╕нену позиц╕ю миш╕ журнал не пише - в еталон ╖╖ теж не кладемо. }
    if (E.Kind = jkMouse) and Have and (E.X = LastX) and (E.Y = LastY) then
      Continue;
    if E.Kind = jkMouse then
    begin
      Have := True;
      LastX := E.X;
      LastY := E.Y;
    end;
    Exp[Want] := E;
    Inc(Want);
  end;
  Check('2000 '#$D0#$CF#$C4#$A6#$CA' '#$CD#$C1#$D7#$D0#$C9' '#$D0#$CF#$CD#$A6#$D3#$D4#$C9#$CC#$C9#$D3#$D1'', N = 2000);

  JournalRewind(J);
  Equal := True;
  Got := 0;
  while JournalNext(J, Back) do
  begin
    if (Got >= Want) or not Same(Back, Exp[Got]) then
      Equal := False;
    Inc(Got);
  end;
  Check(#$D7#$A6#$C4#$D4#$D7#$CF#$D2#$C5#$CE#$CE#$D1' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D4#$C9#$CD', '#$DD#$CF' '#$D2#$CF#$C2#$C9#$CC#$C1' '#$CD#$C1#$D7#$D0#$C1'', Equal and (Got = Want));
  Check(#$D6#$D5#$D2#$CE#$C1#$CC' '#$C4#$CF#$DE#$C9#$D4#$C1#$CE#$CF' '#$C4#$CF' '#$CB#$A6#$CE#$C3#$D1'', J.Cursor = J.Count);
  Check(#$D6#$D5#$D2#$CE#$C1#$CC' '#$D3#$D4#$C9#$D3#$CE#$D5#$D4#$C9#$CA': '#$CD#$C5#$CE#$DB' '#$D1#$CB' 3 '#$C2#$C1#$CA#$D4#$C9' '#$CE#$C1' '#$D0#$CF#$C4#$A6#$C0'',
    J.Count < N * 3);
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== '#$F6#$D5#$D2#$CE#$C1#$CC' '#$D7#$D7#$C5#$C4#$C5#$CE#$CE#$D1' '#$CA' '#$CD#$C1#$D7#$D0#$C1' ==');
  TestBasics;
  TestTime;
  TestLimits;
  TestCorrupt;
  TestMonkey;
  TestRoundTrip;
  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Fails);
  if Fails <> 0 then Halt(1);
end.
