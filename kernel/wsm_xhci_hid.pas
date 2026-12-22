{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: чистий декодер USB HID Boot reports.
  Не звертається до PCI/MMIO/DMA та не виконує USB-команд.
  Клавіатурні usage переводяться у Set-1 make/break події, щоб повторно
  використати вже перевірений K1 декодер і його спільну чергу.
}
unit wsm_xhci_hid;

{$mode objfpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

const
  WSM_XHCI_HID_KEYBOARD_REPORT_BYTES = 8;
  WSM_XHCI_HID_MOUSE_REPORT_BYTES = 3;
  WSM_XHCI_HID_MAX_KEY_EVENTS = 20;

type
  TWsmXhciHidError = (
    wheNone,
    wheBadArgument,
    wheBadKeyboardReport,
    wheKeyboardRollover,
    wheBadMouseReport
  );

  TWsmXhciHidKeyEvent = record
    ScanCode: Byte;
    Extended: Boolean;
    Pressed: Boolean;
  end;

  TWsmXhciHidKeyEvents = array[0..WSM_XHCI_HID_MAX_KEY_EVENTS - 1] of
    TWsmXhciHidKeyEvent;

  TWsmXhciHidKeyboardState = record
    Modifiers: Byte;
    Keys: array[0..5] of Byte;
  end;

{ Start with a clear state before accepting the first USB keyboard report. }
procedure WsmXhciHidKeyboardReset(var State: TWsmXhciHidKeyboardState);

{ Decodes an eight-byte USB HID Boot Keyboard report into Set-1 key transitions.
  Invalid lengths and rollover reports leave State unchanged. Unknown usages are
  remembered but ignored, so they cannot create phantom transitions later. }
function WsmXhciHidKeyboardReport(var State: TWsmXhciHidKeyboardState;
  Report: PByte; ReportBytes: PtrUInt; out Events: TWsmXhciHidKeyEvents;
  out EventCount: LongInt; out Error: TWsmXhciHidError): Boolean;

{ Decodes the three-byte USB HID Boot Mouse report.
  DeltaY uses the USB convention: positive means down. }
function WsmXhciHidMouseReport(Report: PByte; ReportBytes: PtrUInt;
  out Buttons: Byte; out DeltaX, DeltaY: SmallInt;
  out Error: TWsmXhciHidError): Boolean;

implementation

function ContainsUsage(const Keys: array of Byte; Usage: Byte): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if Usage = 0 then
    Exit;
  for I := Low(Keys) to High(Keys) do
    if Keys[I] = Usage then
      Exit(True);
end;

function ContainsEarlierUsage(const Keys: array of Byte; Index: LongInt;
  Usage: Byte): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if Usage = 0 then
    Exit;
  for I := Low(Keys) to Index - 1 do
    if Keys[I] = Usage then
      Exit(True);
end;

function UsageToSet1(Usage: Byte; out ScanCode: Byte;
  out Extended: Boolean): Boolean;
const
  LetterScan: array[0..25] of Byte = (
    $1E, $30, $2E, $20, $12, $21, $22, $23, $17, $24, $25, $26, $32,
    $31, $18, $19, $10, $13, $1F, $14, $16, $2F, $11, $2D, $15, $2C
  );
  NumberScan: array[0..9] of Byte = (
    $02, $03, $04, $05, $06, $07, $08, $09, $0A, $0B
  );
begin
  ScanCode := 0;
  Extended := False;
  Result := True;

  if (Usage >= $04) and (Usage <= $1D) then
  begin
    ScanCode := LetterScan[Usage - $04];
    Exit;
  end;

  if (Usage >= $1E) and (Usage <= $27) then
  begin
    ScanCode := NumberScan[Usage - $1E];
    Exit;
  end;

  case Usage of
    $28: ScanCode := $1C;  { Enter }
    $29: ScanCode := $01;  { Escape }
    $2A: ScanCode := $0E;  { Backspace }
    $2B: ScanCode := $0F;  { Tab }
    $2C: ScanCode := $39;  { Space }
    $2D: ScanCode := $0C;  { - }
    $2E: ScanCode := $0D;  { = }
    $2F: ScanCode := $1A;  { [ }
    $30: ScanCode := $1B;  { ] }
    $31: ScanCode := $2B;  { backslash }
    $33: ScanCode := $27;  { ; }
    $34: ScanCode := $28;  { ' }
    $35: ScanCode := $29;  { grave }
    $36: ScanCode := $33;  { , }
    $37: ScanCode := $34;  { . }
    $38: ScanCode := $35;  { / }
    $39: ScanCode := $3A;  { Caps Lock }
    $3A..$43: ScanCode := $3B + Usage - $3A; { F1..F10 }
    $44: ScanCode := $57;  { F11 }
    $45: ScanCode := $58;  { F12 }
    $49: begin ScanCode := $52; Extended := True; end; { Insert }
    $4A: begin ScanCode := $47; Extended := True; end; { Home }
    $4B: begin ScanCode := $49; Extended := True; end; { Page Up }
    $4C: begin ScanCode := $53; Extended := True; end; { Delete }
    $4D: begin ScanCode := $4F; Extended := True; end; { End }
    $4E: begin ScanCode := $51; Extended := True; end; { Page Down }
    $4F: begin ScanCode := $4D; Extended := True; end; { Right }
    $50: begin ScanCode := $4B; Extended := True; end; { Left }
    $51: begin ScanCode := $50; Extended := True; end; { Down }
    $52: begin ScanCode := $48; Extended := True; end; { Up }
    $E0: ScanCode := $1D; { Left Ctrl }
    $E1: ScanCode := $2A; { Left Shift }
    $E2: ScanCode := $38; { Left Alt }
    $E3: begin ScanCode := $5B; Extended := True; end; { Left GUI }
    $E4: begin ScanCode := $1D; Extended := True; end; { Right Ctrl }
    $E5: ScanCode := $36; { Right Shift }
    $E6: begin ScanCode := $38; Extended := True; end; { Right Alt }
    $E7: begin ScanCode := $5C; Extended := True; end; { Right GUI }
  else
    Result := False;
  end;
end;

procedure AppendEvent(Usage: Byte; Pressed: Boolean;
  var Events: TWsmXhciHidKeyEvents; var EventCount: LongInt);
var
  ScanCode: Byte;
  Extended: Boolean;
begin
  if not UsageToSet1(Usage, ScanCode, Extended) then
    Exit;
  if EventCount >= Length(Events) then
    Exit;
  Events[EventCount].ScanCode := ScanCode;
  Events[EventCount].Extended := Extended;
  Events[EventCount].Pressed := Pressed;
  Inc(EventCount);
end;

procedure ClearEvents(out Events: TWsmXhciHidKeyEvents);
var
  I: LongInt;
begin
  for I := Low(Events) to High(Events) do
  begin
    Events[I].ScanCode := 0;
    Events[I].Extended := False;
    Events[I].Pressed := False;
  end;
end;

procedure WsmXhciHidKeyboardReset(var State: TWsmXhciHidKeyboardState);
var
  I: LongInt;
begin
  State.Modifiers := 0;
  for I := 0 to 5 do
    State.Keys[I] := 0;
end;

function WsmXhciHidKeyboardReport(var State: TWsmXhciHidKeyboardState;
  Report: PByte; ReportBytes: PtrUInt; out Events: TWsmXhciHidKeyEvents;
  out EventCount: LongInt; out Error: TWsmXhciHidError): Boolean;
var
  NewModifiers: Byte;
  NewKeys: array[0..5] of Byte;
  I: LongInt;
  Usage: Byte;
begin
  ClearEvents(Events);
  EventCount := 0;
  Error := wheBadArgument;
  Result := False;

  if Report = nil then
    Exit;
  if ReportBytes <> WSM_XHCI_HID_KEYBOARD_REPORT_BYTES then
  begin
    Error := wheBadKeyboardReport;
    Exit;
  end;

  NewModifiers := Report[0];
  for I := 0 to 5 do
    NewKeys[I] := Report[2 + I];

  { HID reserves usages 1..3 for rollover/error. Do not release the last
    valid keys when the keyboard reports that its matrix state is unknown. }
  for I := 0 to 5 do
    if (NewKeys[I] >= 1) and (NewKeys[I] <= 3) then
    begin
      Error := wheKeyboardRollover;
      Exit;
    end;

  { Releases first, then presses. This preserves modifier semantics when
    a key and its modifier change in the same USB report. }
  for I := 0 to 7 do
    if ((State.Modifiers and (1 shl I)) <> 0) and
       ((NewModifiers and (1 shl I)) = 0) then
      AppendEvent($E0 + I, False, Events, EventCount);

  for I := 0 to 5 do
  begin
    Usage := State.Keys[I];
    if (Usage <> 0) and (not ContainsEarlierUsage(State.Keys, I, Usage)) and
       (not ContainsUsage(NewKeys, Usage)) then
      AppendEvent(Usage, False, Events, EventCount);
  end;

  for I := 0 to 7 do
    if ((NewModifiers and (1 shl I)) <> 0) and
       ((State.Modifiers and (1 shl I)) = 0) then
      AppendEvent($E0 + I, True, Events, EventCount);

  for I := 0 to 5 do
  begin
    Usage := NewKeys[I];
    if (Usage <> 0) and (not ContainsEarlierUsage(NewKeys, I, Usage)) and
       (not ContainsUsage(State.Keys, Usage)) then
      AppendEvent(Usage, True, Events, EventCount);
  end;

  State.Modifiers := NewModifiers;
  for I := 0 to 5 do
    State.Keys[I] := NewKeys[I];

  Error := wheNone;
  Result := True;
end;

function DecodeSignedByte(Value: Byte): SmallInt;
begin
  if Value < 128 then
    Result := Value
  else
    Result := SmallInt(LongInt(Value) - 256);
end;

function WsmXhciHidMouseReport(Report: PByte; ReportBytes: PtrUInt;
  out Buttons: Byte; out DeltaX, DeltaY: SmallInt;
  out Error: TWsmXhciHidError): Boolean;
begin
  Buttons := 0;
  DeltaX := 0;
  DeltaY := 0;
  Error := wheBadMouseReport;
  Result := False;

  if (Report = nil) or (ReportBytes <> WSM_XHCI_HID_MOUSE_REPORT_BYTES) then
    Exit;

  Buttons := Report[0] and $07;
  DeltaX := DecodeSignedByte(Report[1]);
  DeltaY := DecodeSignedByte(Report[2]);
  Error := wheNone;
  Result := True;
end;

end.
