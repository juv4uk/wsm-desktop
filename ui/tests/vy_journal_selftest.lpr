{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_journal_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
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
  Check('клав╕ша запису╓ться', JournalKey(J, 65, True));
  Check('перша позиц╕я миш╕ абсолютна: 5 байт╕в',
    JournalMouse(J, 300, 200) and (J.Count = 2 + 5));
  Check('та сама позиц╕я н╕чого не пише',
    JournalMouse(J, 300, 200) and (J.Count = 7));
  Check('малий крок миш╕: 2 байти',
    JournalMouse(J, 303, 195) and (J.Count = 9));
  Check('великий стрибок знову абсолютний',
    JournalMouse(J, 10, 10) and (J.Count = 14));
  Check('кнопка', JournalButton(J, True) and (J.Count = 15));

  JournalRewind(J);
  Check('читання: клав╕ша', JournalNext(J, E) and (E.Kind = jkKey) and
    (E.Key = 65) and E.Down);
  Check('читання: перша позиц╕я', JournalNext(J, E) and (E.Kind = jkMouse) and
    (E.X = 300) and (E.Y = 200));
  Check('читання: малий крок в╕дновлю╓ повну позиц╕ю',
    JournalNext(J, E) and (E.X = 303) and (E.Y = 195));
  Check('читання: стрибок', JournalNext(J, E) and (E.X = 10) and (E.Y = 10));
  Check('читання: кнопка', JournalNext(J, E) and (E.Kind = jkButton) and E.Down);
  Check('к╕нець журналу', not JournalNext(J, E) and (E.Kind = jkEnd));
end;

procedure TestTime;
var
  J: TJournal;
  E: TJournalEvent;
begin
  JournalInit(J);
  Check('30 мс - ще не одиниця, н╕чого не пишемо',
    JournalElapsed(J, 30) and (J.Count = 0));
  Check('ще 30 мс - залишок склада╓ться до одн╕╓╖ одиниц╕',
    JournalElapsed(J, 30) and (J.Count = 2));
  JournalRewind(J);
  Check('одна одиниця 50 мс', JournalNext(J, E) and (E.Kind = jkTime) and
    (E.Units = 1));
  JournalInit(J);
  Check('великий пром╕жок у двох байтах',
    JournalElapsed(J, 50 * 1000) and (J.Count = 3));
  JournalRewind(J);
  Check('1000 одиниць', JournalNext(J, E) and (E.Units = 1000));
  Check('м╕нусовий час в╕дхилено', not JournalElapsed(J, -1));
end;

procedure TestLimits;
var
  J: TJournal;
  I: LongInt;
  Ok: Boolean;
begin
  JournalInit(J);
  Check('код клав╕ш╕ поза д╕апазоном в╕дхилено',
    not JournalKey(J, 256, True) and not JournalKey(J, -1, True));
  Check('координати поза д╕апазоном в╕дхилено',
    not JournalMouse(J, -1, 0) and not JournalMouse(J, 0, 70000));
  Ok := True;
  for I := 1 to JOURNAL_CAPACITY do
    if not JournalButton(J, (I and 1) = 0) then
    begin
      Ok := False;
      Break;
    end;
  Check('р╕вно м╕стк╕сть байт╕в пом╕ща╓ться', Ok and (J.Count = JOURNAL_CAPACITY));
  Check('переповнення не пише й познача╓ться',
    not JournalKey(J, 1, True) and J.Overflow and (J.Count = JOURNAL_CAPACITY));
  JournalInit(J);
  J.Count := JOURNAL_CAPACITY - 1;
  Check('двобайтовий запис при одному в╕льному байт╕ не пишеться навп╕л',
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
  Check('нев╕домий код - журнал пошкоджено', not JournalNext(J, E));
  JournalInit(J);
  J.Data[0] := $11;
  J.Count := 1;
  Check('обр╕заний запис клав╕ш╕ в╕дхилено', not JournalNext(J, E));
  JournalInit(J);
  J.Data[0] := $52; J.Data[1] := 1;
  J.Count := 2;
  Check('обр╕заний запис часу в╕дхилено', not JournalNext(J, E));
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
  Check('те саме зерно да╓ ту саму посл╕довн╕сть', SameRun);

  MonkeyInit(A, 1, 640, 480);
  MonkeyInit(B, 2, 640, 480);
  SameRun := True;
  for I := 1 to 200 do
  begin
    MonkeyNext(A, EA);
    MonkeyNext(B, EB);
    if not Same(EA, EB) then SameRun := False;
  end;
  Check('╕нше зерно да╓ ╕ншу посл╕довн╕сть', not SameRun);

  MonkeyInit(A, 99, 100, 50);
  Check('заборонена клав╕ша прийма╓ться', MonkeySkipKey(A, 46));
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
  Check('мавпа не виходить за екран ╕ не поверта╓ "к╕нець"', InRange);
  Check('мавпа не натиска╓ заборонену клав╕шу', NoSkipped);

  MonkeyInit(A, 7, 10, 10);
  for I := 1 to MONKEY_MAX_SKIP do
    MonkeySkipKey(A, I);
  Check('список заборонених ма╓ межу', not MonkeySkipKey(A, 100));

  { Вузький екран 1x1: усе одно без виходу за меж╕. }
  MonkeyInit(A, 5, 1, 1);
  InRange := True;
  for I := 1 to 500 do
  begin
    MonkeyNext(A, EA);
    if (EA.Kind = jkMouse) and ((EA.X <> 0) or (EA.Y <> 0)) then
      InRange := False;
  end;
  Check('екран 1x1 трима╓ мавпу в нул╕', InRange);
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
  Check('2000 под╕й мавпи пом╕стилися', N = 2000);

  JournalRewind(J);
  Equal := True;
  Got := 0;
  while JournalNext(J, Back) do
  begin
    if (Got >= Want) or not Same(Back, Exp[Got]) then
      Equal := False;
    Inc(Got);
  end;
  Check('в╕дтворення зб╕га╓ться з тим, що робила мавпа', Equal and (Got = Want));
  Check('журнал дочитано до к╕нця', J.Cursor = J.Count);
  Check('журнал стиснутий: менш як 3 байти на под╕ю',
    J.Count < N * 3);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Fails := 0; Checks := 0;
  WriteLn('== Журнал введення й мавпа ==');
  TestBasics;
  TestTime;
  TestLimits;
  TestCorrupt;
  TestMonkey;
  TestRoundTrip;
  WriteLn;
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Fails);
  if Fails <> 0 then Halt(1);
end.
