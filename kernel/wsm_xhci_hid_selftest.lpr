{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест USB HID Boot report decoder: лише моделі в пам'яті. }
program wsm_xhci_hid_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm_xhci_hid;

var
  Checks, Failures: LongInt;

procedure Check(Ok: Boolean; const What: string);
begin
  Inc(Checks);
  if Ok then
    WriteLn('PASS ', What)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure ZeroReport(var Report: array of Byte);
var
  I: LongInt;
begin
  for I := Low(Report) to High(Report) do
    Report[I] := 0;
end;

procedure TestKeyboard;
var
  State: TWsmXhciHidKeyboardState;
  Report: array[0..7] of Byte;
  Events: TWsmXhciHidKeyEvents;
  Count: LongInt;
  Error: TWsmXhciHidError;
  Ok: Boolean;
begin
  WsmXhciHidKeyboardReset(State);
  ZeroReport(Report);

  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Error = wheNone) and (Count = 0),
    'порожній звіт не створює натискань');

  Report[2] := $04; { A }
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 1) and Events[0].Pressed and
    (Events[0].ScanCode = $1E) and (not Events[0].Extended),
    'HID A перетворюється на Set-1 make');

  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 0), 'утримання клавіші не повторює make');

  Report[2] := 0;
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 1) and (not Events[0].Pressed) and
    (Events[0].ScanCode = $1E),
    'відпускання HID A перетворюється на Set-1 break');

  ZeroReport(Report);
  Report[0] := $02; { Left Shift }
  Report[2] := $04; { A }
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 2) and Events[0].Pressed and
    (Events[0].ScanCode = $2A) and Events[1].Pressed and
    (Events[1].ScanCode = $1E),
    'модифікатор натискається перед клавішею');

  ZeroReport(Report);
  Report[2] := $04;
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 1) and (not Events[0].Pressed) and
    (Events[0].ScanCode = $2A),
    'відпускання модифікатора й утримання клавіші розділені');

  ZeroReport(Report);
  Report[0] := $10; { Right Ctrl }
  Report[2] := $4F; { Right Arrow }
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 3) and
    (not Events[0].Pressed) and (not Events[0].Extended) and
    (Events[0].ScanCode = $1E) and
    Events[1].Pressed and Events[1].Extended and
    (Events[1].ScanCode = $1D) and
    Events[2].Pressed and Events[2].Extended and
    (Events[2].ScanCode = $4D),
    'старе A відпускається перед правим Ctrl і стрілкою');

  { Rollover must not destroy the last known held-key state. }
  Report[2] := 1;
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check((not Ok) and (Error = wheKeyboardRollover) and (Count = 0),
    'rollover відхиляється без синтетичних break');

  ZeroReport(Report);
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 2) and (not Events[0].Pressed) and
    (Events[0].Extended) and (Events[0].ScanCode = $1D) and
    (not Events[1].Pressed) and (Events[1].Extended) and
    (Events[1].ScanCode = $4D),
    'після rollover останній достовірний стан звільняється');

  ZeroReport(Report);
  Report[2] := $E7; { Right GUI }
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 1) and Events[0].Pressed and
    Events[0].Extended and (Events[0].ScanCode = $5C),
    'правий GUI відображається у розширений Set-1 код');

  Report[2] := 0;
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 1) and (not Events[0].Pressed) and
    Events[0].Extended and (Events[0].ScanCode = $5C),
    'правий GUI має відповідний break');

  ZeroReport(Report);
  Report[2] := $65; { unknown usage }
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 0), 'невідомий usage ігнорується');

  Report[2] := 0;
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 0), 'ігнорований usage не створює phantom break');

  Ok := WsmXhciHidKeyboardReport(State, @Report[0], 7,
    Events, Count, Error);
  Check((not Ok) and (Error = wheBadKeyboardReport) and (Count = 0),
    'обрізаний keyboard report відхиляється');
  Check(State.Modifiers = 0, 'помилковий звіт не змінює стан модифікаторів');

  Ok := WsmXhciHidKeyboardReport(State, nil, 8, Events, Count, Error);
  Check((not Ok) and (Error = wheBadArgument), 'nil keyboard report відхиляється');
end;

procedure TestDuplicatesAndEventLimit;
var
  State: TWsmXhciHidKeyboardState;
  Report: array[0..7] of Byte;
  Events: TWsmXhciHidKeyEvents;
  Count, I: LongInt;
  Error: TWsmXhciHidError;
  Ok: Boolean;
begin
  WsmXhciHidKeyboardReset(State);
  ZeroReport(Report);
  Report[2] := $04;
  Report[3] := $04;
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 1), 'повторений одного usage у звіті не створює подвійний make');

  ZeroReport(Report);
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 1) and (not Events[0].Pressed),
    'повторений usage звільняється рівно один раз');

  WsmXhciHidKeyboardReset(State);
  Report[0] := $FF;
  for I := 0 to 5 do
    Report[2 + I] := $04 + I;
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = 14), 'повний набір модифікаторів і шести клавіш приймається');

  Report[0] := 0;
  for I := 0 to 5 do
    Report[2 + I] := $0A + I;
  Ok := WsmXhciHidKeyboardReport(State, @Report[0], SizeOf(Report),
    Events, Count, Error);
  Check(Ok and (Count = WSM_XHCI_HID_MAX_KEY_EVENTS),
    'усі 20 make/break transitions вміщуються без втрати');
end;

procedure TestMouse;
var
  Report: array[0..2] of Byte;
  Buttons: Byte;
  DeltaX, DeltaY: SmallInt;
  Error: TWsmXhciHidError;
  Ok: Boolean;
begin
  Report[0] := $05; { left + middle }
  Report[1] := 12;
  Report[2] := $FD; { -3 }

  Ok := WsmXhciHidMouseReport(@Report[0], SizeOf(Report),
    Buttons, DeltaX, DeltaY, Error);
  Check(Ok and (Error = wheNone) and (Buttons = 5) and
    (DeltaX = 12) and (DeltaY = -3),
    'boot mouse report декодує кнопки та знакові дельти');

  Ok := WsmXhciHidMouseReport(@Report[0], 2,
    Buttons, DeltaX, DeltaY, Error);
  Check((not Ok) and (Error = wheBadMouseReport) and
    (Buttons = 0) and (DeltaX = 0) and (DeltaY = 0),
    'обрізаний mouse report fail-closed обнуляє вихід');

  Ok := WsmXhciHidMouseReport(nil, 3,
    Buttons, DeltaX, DeltaY, Error);
  Check((not Ok) and (Error = wheBadMouseReport),
    'nil mouse report відхиляється');
end;

begin
  Checks := 0;
  Failures := 0;
  TestKeyboard;
  TestDuplicatesAndEventLimit;
  TestMouse;
  WriteLn('checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('WSM_XHCI_HID_SELFTEST_OK');
end.
