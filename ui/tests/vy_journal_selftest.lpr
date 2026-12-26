{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_journal_selftest;
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} vy_journal;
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
  Check('клавіша записується', JournalKey(J, 65, True));
  Check('перша позиція миші абсолютна: 5 байтів',
    JournalMouse(J, 300, 200) and (J.Count = 2 + 5));
  Check('та сама позиція нічого не пише',
    JournalMouse(J, 300, 200) and (J.Count = 7));
  Check('малий крок миші: 2 байти',
    JournalMouse(J, 303, 195) and (J.Count = 9));
  Check('великий стрибок знову абсолютний',
    JournalMouse(J, 10, 10) and (J.Count = 14));
  Check('кнопка', JournalButton(J, True) and (J.Count = 15));

  JournalRewind(J);
  Check('читання: клавіша', JournalNext(J, E) and (E.Kind = jkKey) and
    (E.Key = 65) and E.Down);
  Check('читання: перша позиція', JournalNext(J, E) and (E.Kind = jkMouse) and
    (E.X = 300) and (E.Y = 200));
  Check('читання: малий крок відновлює повну позицію',
    JournalNext(J, E) and (E.X = 303) and (E.Y = 195));
  Check('читання: стрибок', JournalNext(J, E) and (E.X = 10) and (E.Y = 10));
  Check('читання: кнопка', JournalNext(J, E) and (E.Kind = jkButton) and E.Down);
  Check('кінець журналу', not JournalNext(J, E) and (E.Kind = jkEnd));
end;

procedure TestTime;
var
  J: TJournal;
  E: TJournalEvent;
begin
  JournalInit(J);
  Check('30 мс - ще не одиниця, нічого не пишемо',
    JournalElapsed(J, 30) and (J.Count = 0));
  Check('ще 30 мс - залишок складається до однієї одиниці',
    JournalElapsed(J, 30) and (J.Count = 2));
  JournalRewind(J);
  Check('одна одиниця 50 мс', JournalNext(J, E) and (E.Kind = jkTime) and
    (E.Units = 1));
  JournalInit(J);
  Check('великий проміжок у двох байтах',
    JournalElapsed(J, 50 * 1000) and (J.Count = 3));
  JournalRewind(J);
  Check('1000 одиниць', JournalNext(J, E) and (E.Units = 1000));
  Check('мінусовий час відхилено', not JournalElapsed(J, -1));
end;

procedure TestLimits;
var
  J: TJournal;
  I: LongInt;
  Ok: Boolean;
begin
  JournalInit(J);
  Check('код клавіші поза діапазоном відхилено',
    not JournalKey(J, 256, True) and not JournalKey(J, -1, True));
  Check('координати поза діапазоном відхилено',
    not JournalMouse(J, -1, 0) and not JournalMouse(J, 0, 70000));
  Ok := True;
  for I := 1 to JOURNAL_CAPACITY do
    if not JournalButton(J, (I and 1) = 0) then
    begin
      Ok := False;
      Break;
    end;
  Check('рівно місткість байтів поміщається', Ok and (J.Count = JOURNAL_CAPACITY));
  Check('переповнення не пише й позначається',
    not JournalKey(J, 1, True) and J.Overflow and (J.Count = JOURNAL_CAPACITY));
  JournalInit(J);
  J.Count := JOURNAL_CAPACITY - 1;
  Check('двобайтовий запис при одному вільному байті не пишеться навпіл',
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
  Check('невідомий код - журнал пошкоджено', not JournalNext(J, E));
  JournalInit(J);
  J.Data[0] := $11;
  J.Count := 1;
  Check('обрізаний запис клавіші відхилено', not JournalNext(J, E));
  JournalInit(J);
  J.Data[0] := $52; J.Data[1] := 1;
  J.Count := 2;
  Check('обрізаний запис часу відхилено', not JournalNext(J, E));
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
  Check('те саме зерно дає ту саму послідовність', SameRun);

  MonkeyInit(A, 1, 640, 480);
  MonkeyInit(B, 2, 640, 480);
  SameRun := True;
  for I := 1 to 200 do
  begin
    MonkeyNext(A, EA);
    MonkeyNext(B, EB);
    if not Same(EA, EB) then SameRun := False;
  end;
  Check('інше зерно дає іншу послідовність', not SameRun);

  MonkeyInit(A, 99, 100, 50);
  Check('заборонена клавіша приймається', MonkeySkipKey(A, 46));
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
  Check('мавпа не виходить за екран і не повертає "кінець"', InRange);
  Check('мавпа не натискає заборонену клавішу', NoSkipped);

  MonkeyInit(A, 7, 10, 10);
  for I := 1 to MONKEY_MAX_SKIP do
    MonkeySkipKey(A, I);
  Check('список заборонених має межу', not MonkeySkipKey(A, 100));

  { Вузький екран 1x1: усе одно без виходу за межі. }
  MonkeyInit(A, 5, 1, 1);
  InRange := True;
  for I := 1 to 500 do
  begin
    MonkeyNext(A, EA);
    if (EA.Kind = jkMouse) and ((EA.X <> 0) or (EA.Y <> 0)) then
      InRange := False;
  end;
  Check('екран 1x1 тримає мавпу в нулі', InRange);
end;

{ Головне: що мавпа зробила, те журнал і відтворює. }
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
    { Незмінену позицію миші журнал не пише - в еталон її теж не кладемо. }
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
  Check('2000 подій мавпи помістилися', N = 2000);

  JournalRewind(J);
  Equal := True;
  Got := 0;
  while JournalNext(J, Back) do
  begin
    if (Got >= Want) or not Same(Back, Exp[Got]) then
      Equal := False;
    Inc(Got);
  end;
  Check('відтворення збігається з тим, що робила мавпа', Equal and (Got = Want));
  Check('журнал дочитано до кінця', J.Cursor = J.Count);
  Check('журнал стиснутий: менш як 3 байти на подію',
    J.Count < N * 3);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Fails := 0; Checks := 0;
  WriteLn('== Журнал введення й мавпа ==');
  TestBasics;
  TestTime;
  TestLimits;
  TestCorrupt;
  TestMonkey;
  TestRoundTrip;
  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Fails);
  if Fails <> 0 then Halt(1);
end.
