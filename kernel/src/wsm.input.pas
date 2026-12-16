{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K1: bounded PS/2 Set-1 decoder and event queue compatible with vy_events.TEvent.
  This unit is freestanding: no SysUtils, heap, filesystem, or UI policy. }
unit wsm.input;

{$mode objfpc}{$H+}{$J-}

interface

const
  WSM_EV_MOUSE_MOVE = 0;
  WSM_EV_MOUSE_DOWN = 1;
  WSM_EV_MOUSE_UP = 2;
  WSM_EV_KEY = 3;
  WSM_EV_MOUSE_MENU = 5;

  WSM_MOD_SHIFT = 1;
  WSM_MOD_CTRL = 2;
  WSM_MOD_ALT = 4;
  WSM_MOD_SUPER = 8;

  WSM_KEY_BACKSPACE = 8;
  WSM_KEY_TAB = 9;
  WSM_KEY_ENTER = 13;
  WSM_KEY_ESCAPE = 27;
  WSM_KEY_SPACE = 32;
  WSM_KEY_LEFT = 256;
  WSM_KEY_RIGHT = 257;
  WSM_KEY_UP = 258;
  WSM_KEY_DOWN = 259;
  WSM_KEY_HOME = 260;
  WSM_KEY_END = 261;
  WSM_KEY_PGUP = 262;
  WSM_KEY_PGDN = 263;
  WSM_KEY_DEL = 264;
  WSM_KEY_INS = 265;
  WSM_KEY_F1 = 270;
  WSM_KEY_SUPER = 290;
  WSM_KEY_LAYOUT = 291;
  WSM_KEY_MINUS = 300;
  WSM_KEY_EQUAL = 301;
  WSM_KEY_LBRACKET = 302;
  WSM_KEY_RBRACKET = 303;
  WSM_KEY_SEMICOLON = 304;
  WSM_KEY_QUOTE = 305;
  WSM_KEY_GRAVE = 306;
  WSM_KEY_BACKSLASH = 307;
  WSM_KEY_COMMA = 308;
  WSM_KEY_DOT = 309;
  WSM_KEY_SLASH = 310;

  WSM_INPUT_QUEUE_CAP = 256;

type
  { Field order and 32-bit widths match ui/src/vy_events.pas TEvent. }
  TWsmInputEvent = record
    Kind: LongInt;
    X, Y: LongInt;
    Key, Mods: LongInt;
  end;

procedure WsmInputInit(Width, Height: LongInt);
{ Raw word: bits 7..0 = byte; bit 8 = 1 for mouse, 0 for keyboard. }
procedure WsmInputFeedRaw(Raw: LongInt);
function WsmInputPop(out Event: TWsmInputEvent): Boolean;
{ Абсолютна миша (віртуальна машина): позиція вже в пікселях кадру. }
procedure WsmInputFeedAbsolute(X, Y, Buttons: LongInt);
function WsmInputDropped: LongInt;
function WsmInputMouseX: LongInt;
function WsmInputMouseY: LongInt;

implementation

type
  TEventItems = array[0..WSM_INPUT_QUEUE_CAP - 1] of TWsmInputEvent;

var
  GItems: TEventItems;
  GHead: LongInt = 0;
  GCount: LongInt = 0;
  GDropped: LongInt = 0;
  GWidth: LongInt = 1;
  GHeight: LongInt = 1;
  GMouseX: LongInt = 0;
  GMouseY: LongInt = 0;
  GMouseButtons: Byte = 0;
  { Кнопки з двох джерел: порожній PS/2-пакет абсолютної миші не «відпускає» кнопку. }
  GPsButtons: Byte = 0;
  GAbsButtons: Byte = 0;
  GMousePhase: Byte = 0;
  GMousePacket: array[0..2] of Byte;
  GExtended: Boolean = False;
  GShiftLeft: Boolean = False;
  GShiftRight: Boolean = False;
  GCtrlLeft: Boolean = False;
  GCtrlRight: Boolean = False;
  GAltLeft: Boolean = False;
  GAltRight: Boolean = False;
  GSuperLeft: Boolean = False;
  GSuperRight: Boolean = False;
  GSuperUsed: Boolean = False;
  GChordUsed: Boolean = False;

procedure PushEvent(Kind, X, Y, Key, Mods: LongInt);
var
  Index: LongInt;
begin
  if GCount >= WSM_INPUT_QUEUE_CAP then
  begin
    if GDropped < High(LongInt) then
      Inc(GDropped);
    Exit;
  end;
  Index := (GHead + GCount) mod WSM_INPUT_QUEUE_CAP;
  GItems[Index].Kind := Kind;
  GItems[Index].X := X;
  GItems[Index].Y := Y;
  GItems[Index].Key := Key;
  GItems[Index].Mods := Mods;
  Inc(GCount);
end;

function CurrentMods: LongInt;
begin
  Result := 0;
  if GShiftLeft or GShiftRight then Result := Result or WSM_MOD_SHIFT;
  if GCtrlLeft or GCtrlRight then Result := Result or WSM_MOD_CTRL;
  if GAltLeft or GAltRight then Result := Result or WSM_MOD_ALT;
  if GSuperLeft or GSuperRight then Result := Result or WSM_MOD_SUPER;
end;

function MapSet1(Scan: Byte; Extended: Boolean): LongInt;
begin
  Result := 0;
  if Extended then
  begin
    case Scan of
      $1C: Result := WSM_KEY_ENTER;
      $47: Result := WSM_KEY_HOME;
      $49: Result := WSM_KEY_PGUP;
      $4B: Result := WSM_KEY_LEFT;
      $4D: Result := WSM_KEY_RIGHT;
      $4F: Result := WSM_KEY_END;
      $50: Result := WSM_KEY_DOWN;
      $48: Result := WSM_KEY_UP;
      $51: Result := WSM_KEY_PGDN;
      $52: Result := WSM_KEY_INS;
      $53: Result := WSM_KEY_DEL;
    end;
    Exit;
  end;

  case Scan of
    $01: Result := WSM_KEY_ESCAPE;
    $02: Result := Ord('1');
    $03: Result := Ord('2');
    $04: Result := Ord('3');
    $05: Result := Ord('4');
    $06: Result := Ord('5');
    $07: Result := Ord('6');
    $08: Result := Ord('7');
    $09: Result := Ord('8');
    $0A: Result := Ord('9');
    $0B: Result := Ord('0');
    $0C: Result := WSM_KEY_MINUS;
    $0D: Result := WSM_KEY_EQUAL;
    $0E: Result := WSM_KEY_BACKSPACE;
    $0F: Result := WSM_KEY_TAB;
    $10: Result := Ord('q');
    $11: Result := Ord('w');
    $12: Result := Ord('e');
    $13: Result := Ord('r');
    $14: Result := Ord('t');
    $15: Result := Ord('y');
    $16: Result := Ord('u');
    $17: Result := Ord('i');
    $18: Result := Ord('o');
    $19: Result := Ord('p');
    $1A: Result := WSM_KEY_LBRACKET;
    $1B: Result := WSM_KEY_RBRACKET;
    $1C: Result := WSM_KEY_ENTER;
    $1E: Result := Ord('a');
    $1F: Result := Ord('s');
    $20: Result := Ord('d');
    $21: Result := Ord('f');
    $22: Result := Ord('g');
    $23: Result := Ord('h');
    $24: Result := Ord('j');
    $25: Result := Ord('k');
    $26: Result := Ord('l');
    $27: Result := WSM_KEY_SEMICOLON;
    $28: Result := WSM_KEY_QUOTE;
    $29: Result := WSM_KEY_GRAVE;
    $2B: Result := WSM_KEY_BACKSLASH;
    $2C: Result := Ord('z');
    $2D: Result := Ord('x');
    $2E: Result := Ord('c');
    $2F: Result := Ord('v');
    $30: Result := Ord('b');
    $31: Result := Ord('n');
    $32: Result := Ord('m');
    $33: Result := WSM_KEY_COMMA;
    $34: Result := WSM_KEY_DOT;
    $35: Result := WSM_KEY_SLASH;
    $39: Result := WSM_KEY_SPACE;
    $3B..$44: Result := WSM_KEY_F1 + LongInt(Scan) - $3B;
    $57: Result := WSM_KEY_F1 + 10;
    $58: Result := WSM_KEY_F1 + 11;
  end;
end;

procedure ModifierTransition(ModsBefore, ModsAfter, Modifier: LongInt;
  IsMake: Boolean);
const
  LayoutMods = WSM_MOD_SHIFT or WSM_MOD_ALT;
begin
  if IsMake then
  begin
    { Кожне нове натискання Super починає окреме життя chord. }
    if (Modifier = WSM_MOD_SUPER) and
       ((ModsBefore and WSM_MOD_SUPER) = 0) and
       ((ModsAfter and WSM_MOD_SUPER) <> 0) then
      GSuperUsed := False;
    { Alt+Shift перемикає розкладку тільки коли між ними не було іншої клавіші. }
    if ((ModsBefore and LayoutMods) <> LayoutMods) and
       ((ModsAfter and LayoutMods) = LayoutMods) then
      GChordUsed := False;
    Exit;
  end;

  { kSuper надсилається лише після відпускання останньої клавіші Super,
    якщо під час утримання не натискали іншу клавішу. }
  if (Modifier = WSM_MOD_SUPER) and
     ((ModsBefore and WSM_MOD_SUPER) <> 0) and
     ((ModsAfter and WSM_MOD_SUPER) = 0) and
     (not GSuperUsed) then
    PushEvent(WSM_EV_KEY, 0, 0, WSM_KEY_SUPER, ModsAfter);

  { Та сама семантика, що й у host vy_input: Alt+Shift є окремою дією
    лише при чистому відпусканні пари без іншого натискання. }
  if ((ModsBefore and LayoutMods) = LayoutMods) and
     ((ModsAfter and LayoutMods) <> LayoutMods) and
     (not GChordUsed) then
    PushEvent(WSM_EV_KEY, 0, 0, WSM_KEY_LAYOUT, ModsAfter);
end;

procedure FeedKeyboard(B: Byte);
var
  Scan: Byte;
  IsBreak, WasExtended: Boolean;
  Key, ModsBefore, ModsAfter, Modifier: LongInt;
begin
  if B = $E0 then
  begin
    GExtended := True;
    Exit;
  end;
  if B = $E1 then
  begin
    GExtended := False;
    Exit;
  end;

  WasExtended := GExtended;
  GExtended := False;
  IsBreak := (B and $80) <> 0;
  Scan := B and $7F;

  { PS/2 distinguishes left/right modifiers. Keep both sides so releasing
    one side cannot clear a modifier that is still physically held. }
  Modifier := 0;
  if not WasExtended then
  begin
    case Scan of
      $2A: Modifier := WSM_MOD_SHIFT;
      $36: Modifier := WSM_MOD_SHIFT;
      $1D: Modifier := WSM_MOD_CTRL;
      $38: Modifier := WSM_MOD_ALT;
    end;
  end
  else
  begin
    case Scan of
      $1D: Modifier := WSM_MOD_CTRL;   { right Ctrl }
      $38: Modifier := WSM_MOD_ALT;    { right Alt }
      $5B, $5C: Modifier := WSM_MOD_SUPER;
    end;
  end;

  if Modifier <> 0 then
  begin
    ModsBefore := CurrentMods;
    case Modifier of
      WSM_MOD_SHIFT:
        if not WasExtended then
          if Scan = $2A then GShiftLeft := not IsBreak
          else GShiftRight := not IsBreak;
      WSM_MOD_CTRL:
        if WasExtended then GCtrlRight := not IsBreak
        else GCtrlLeft := not IsBreak;
      WSM_MOD_ALT:
        if WasExtended then GAltRight := not IsBreak
        else GAltLeft := not IsBreak;
      WSM_MOD_SUPER:
        if Scan = $5B then GSuperLeft := not IsBreak
        else GSuperRight := not IsBreak;
    end;
    ModsAfter := CurrentMods;
    ModifierTransition(ModsBefore, ModsAfter, Modifier, not IsBreak);
    Exit;
  end;

  if IsBreak then Exit;

  Key := MapSet1(Scan, WasExtended);
  if Key <> 0 then
  begin
    ModsAfter := CurrentMods;
    if (ModsAfter and WSM_MOD_SUPER) <> 0 then
      GSuperUsed := True;
    if (ModsAfter and (WSM_MOD_SHIFT or WSM_MOD_ALT)) =
       (WSM_MOD_SHIFT or WSM_MOD_ALT) then
      GChordUsed := True;
    PushEvent(WSM_EV_KEY, 0, 0, Key, ModsAfter);
  end;
end;

function AddClamped(Current, Delta, Maximum: LongInt): LongInt;
begin
  if Delta > 0 then
  begin
    if Current > Maximum - Delta then Exit(Maximum);
    Exit(Current + Delta);
  end;
  if Delta < 0 then
  begin
    if Current < -Delta then Exit(0);
    Exit(Current + Delta);
  end;
  Result := Current;
end;

{ Подію дає лише зміна обʼєднаного стану кнопок. }
procedure SetButtons;
var
  NewButtons: Byte;
  Button: LongInt;
begin
  NewButtons := GPsButtons or GAbsButtons;
  for Button := 0 to 2 do
  begin
    if (NewButtons and (1 shl Button)) <>
       (GMouseButtons and (1 shl Button)) then
    begin
      if (NewButtons and (1 shl Button)) <> 0 then
      begin
        if Button = 1 then
          PushEvent(WSM_EV_MOUSE_MENU, GMouseX, GMouseY, 0, 0)
        else
          PushEvent(WSM_EV_MOUSE_DOWN, GMouseX, GMouseY, 0, 0);
      end
      else
        PushEvent(WSM_EV_MOUSE_UP, GMouseX, GMouseY, 0, 0);
    end;
  end;
  GMouseButtons := NewButtons;
end;

procedure FeedMouse(B: Byte);
var
  Flags: Byte;
  DX, DY: ShortInt;
  NewX, NewY: LongInt;
begin
  case GMousePhase of
    0:
      begin
        if (B and $08) = 0 then Exit;
        GMousePacket[0] := B;
        GMousePhase := 1;
        Exit;
      end;
    1:
      begin
        GMousePacket[1] := B;
        GMousePhase := 2;
        Exit;
      end;
    2:
      begin
        GMousePacket[2] := B;
        GMousePhase := 0;
      end;
  else
    GMousePhase := 0;
    Exit;
  end;

  Flags := GMousePacket[0];
  if (Flags and $C0) <> 0 then Exit;  { PS/2 X/Y overflow: drop packet }
  DX := ShortInt(GMousePacket[1]);
  DY := ShortInt(GMousePacket[2]);
  NewX := AddClamped(GMouseX, LongInt(DX), GWidth - 1);
  NewY := AddClamped(GMouseY, -LongInt(DY), GHeight - 1);
  if (NewX <> GMouseX) or (NewY <> GMouseY) then
  begin
    GMouseX := NewX;
    GMouseY := NewY;
    PushEvent(WSM_EV_MOUSE_MOVE, GMouseX, GMouseY, 0, 0);
  end;

  GPsButtons := Flags and $07;
  SetButtons;
end;

procedure WsmInputFeedAbsolute(X, Y, Buttons: LongInt);
begin
  X := AddClamped(0, X, GWidth - 1);
  Y := AddClamped(0, Y, GHeight - 1);
  if (X <> GMouseX) or (Y <> GMouseY) then
  begin
    GMouseX := X;
    GMouseY := Y;
    PushEvent(WSM_EV_MOUSE_MOVE, GMouseX, GMouseY, 0, 0);
  end;
  GAbsButtons := Buttons and $07;
  SetButtons;
end;

procedure WsmInputInit(Width, Height: LongInt);
begin
  GHead := 0;
  GCount := 0;
  GDropped := 0;
  if Width < 1 then Width := 1;
  if Height < 1 then Height := 1;
  GWidth := Width;
  GHeight := Height;
  GMouseX := Width div 2;
  GMouseY := Height div 2;
  GMouseButtons := 0;
  GPsButtons := 0;
  GAbsButtons := 0;
  GMousePhase := 0;
  GExtended := False;
  GShiftLeft := False;
  GShiftRight := False;
  GCtrlLeft := False;
  GCtrlRight := False;
  GAltLeft := False;
  GAltRight := False;
  GSuperLeft := False;
  GSuperRight := False;
  GSuperUsed := False;
  GChordUsed := False;
end;

procedure WsmInputFeedRaw(Raw: LongInt);
begin
  if (Raw and $100) <> 0 then
    FeedMouse(Byte(Raw and $FF))
  else
    FeedKeyboard(Byte(Raw and $FF));
end;

function WsmInputPop(out Event: TWsmInputEvent): Boolean;
begin
  if GCount = 0 then
  begin
    Event.Kind := -1;
    Event.X := 0;
    Event.Y := 0;
    Event.Key := 0;
    Event.Mods := 0;
    Exit(False);
  end;
  Event := GItems[GHead];
  GHead := (GHead + 1) mod WSM_INPUT_QUEUE_CAP;
  Dec(GCount);
  Result := True;
end;

function WsmInputDropped: LongInt;
begin
  Result := GDropped;
end;

function WsmInputMouseX: LongInt;
begin
  Result := GMouseX;
end;

function WsmInputMouseY: LongInt;
begin
  Result := GMouseY;
end;

end.
