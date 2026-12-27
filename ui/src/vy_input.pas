{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Введення вказівника з /dev/input/event* (Linux, віха M1, #948).

  Підтримано відносні пристрої (миша) й абсолютні (планшет QEMU usb-tablet).
  Події віддаються в пікселях екрана; кнопка = BTN_LEFT або BTN_TOUCH.
  На інших системах OpenInput повертає 0 пристроїв.
}
unit vy_input;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

type
  TInEvent = record
    Kind: LongInt;   { 0 рух, 1 кнопка натиснута, 2 відпущена, 3 клавіша, 5 права кнопка натиснута }
    X, Y: LongInt;
    Key, Mods: LongInt;   { для Kind = 3, ідентифікатори з vy_events }
  end;

  TInput = record
    N: LongInt;
    Fds: array[0..31] of LongInt;
    IsAbs: array[0..31] of Boolean;
    AbsMaxX, AbsMaxY: array[0..31] of LongInt;
    PX, PY: LongInt;
    MinX, MaxX, MinY, MaxY: LongInt;
    W, H: LongInt;
    Mods: LongInt;   { натиснуті модифікатори: 1 shift, 2 ctrl, 4 alt, 8 super }
    ModifierDown: array[0..31] of Byte; { маска восьми модифікаторів окремо для кожного fd }
    DiscardUntilSync: array[0..31] of Boolean; { SYN_DROPPED: ігнорувати до SYN_REPORT }
    HeldDevice: LongInt; { fd, з якого надійшла клавіша HeldKey }
    SuperUsed: Boolean;   { поки тримали Super, натиснули ще щось: сам Super тоді не спрацьовує }
    HeldKey: LongInt;     { клавіша, що зараз повторюється (остання натиснута з тих, що повторюються), або 0 }
    HeldCode: LongInt;    { її код Linux }
    HeldSince: Int64;     { момент натискання, мс }
    HeldSent: LongInt;    { скільки повторів уже віддано }
    RemX, RemY: LongInt;  { залишок від дробової швидкості вказівника }
    ChordUsed: Boolean;   { поки тримали Alt+Shift, натиснули ще щось: перемикання розкладки не спрацьовує }
  end;

{ Код клавіші Linux (linux/input-event-codes.h) у ідентифікатор vy_events;
  0, якщо клавіша не підтримана. Модифікатори сюди не потрапляють. }
function LinuxKeyToKey(Code: LongInt): LongInt;
{ Модифікатор за кодом Linux (shift/ctrl/alt, ліві й праві) або 0. }
function LinuxModifier(Code: LongInt): LongInt;
{ Змінює modifier для конкретного fd; повертає агреговані біти I.Mods. }
function LinuxModifierUpdate(var I: TInput; Device, Code: LongInt; Pressed: Boolean): LongInt;
{ Замінює повну modifier-маску одного fd (знімок EVIOCGKEY або resync). }
function LinuxModifierSetDevice(var I: TInput; Device: LongInt; Mask: Byte): LongInt;
{ Після втрати історії приглушує синтетичні дії всіх активних chord. }
procedure LinuxModifierHistoryLost(var I: TInput);
{ Повертає kSuper або kLayout лише на завершальному відпусканні відповідного chord. }
function LinuxModifierReleaseKey(ModsBefore, ModsAfter, Code: LongInt;
  SuperUsed, ChordUsed: Boolean): LongInt;

{ Повертає кількість відкритих пристроїв. }
function OpenInput(var I: TInput; AWidth, AHeight: LongInt): LongInt;
{ Одне вже відкрите джерело подій замість /dev/input: так вікно X11 віддає клавіші
  й мишу тим самим шляхом. Fd неблокуючий; координати абсолютні, в межах AWidth x AHeight. }
procedure OpenInputFrom(var I: TInput; Fd, AWidth, AHeight: LongInt);
{ Пише одну подію Linux (тип, код, значення) у канал такого джерела. }
procedure InputWrite(Fd, Typ, Code, Value: LongInt);
{ Читає все, що накопичилось. Повертає кількість подій у Ev. }
function PollInput(var I: TInput; var Ev: array of TInEvent): LongInt;
procedure CloseInput(var I: TInput);

implementation

{$IFDEF LINUX}
uses
  BaseUnix, SysUtils, vy_events;
{$ENDIF}

function LinuxKeyToKey(Code: LongInt): LongInt;
const
  Row1 = 'qwertyuiop';   { коди 16..25 }
  Row2 = 'asdfghjkl';    { коди 30..38 }
  Row3 = 'zxcvbnm';      { коди 44..50 }
begin
  LinuxKeyToKey := 0;
  case Code of
    1: LinuxKeyToKey := 27;      { Esc }
    2..10: LinuxKeyToKey := Ord('1') + Code - 2;
    11: LinuxKeyToKey := Ord('0');
    12: LinuxKeyToKey := 300;    { - }
    13: LinuxKeyToKey := 301;    { = }
    14: LinuxKeyToKey := 8;      { Backspace }
    15: LinuxKeyToKey := 9;      { Tab }
    16..25: LinuxKeyToKey := Ord(Row1[Code - 15]);
    26: LinuxKeyToKey := 302;    { [ }
    27: LinuxKeyToKey := 303;    { ] }
    28: LinuxKeyToKey := 13;     { Enter }
    30..38: LinuxKeyToKey := Ord(Row2[Code - 29]);
    39: LinuxKeyToKey := 304;    { ; }
    40: LinuxKeyToKey := 305;    { ' }
    41: LinuxKeyToKey := 306;    { ` }
    43: LinuxKeyToKey := 307;    { \ }
    44..50: LinuxKeyToKey := Ord(Row3[Code - 43]);
    51: LinuxKeyToKey := 308;    { , }
    52: LinuxKeyToKey := 309;    { . }
    53: LinuxKeyToKey := 310;    { / }
    57: LinuxKeyToKey := 32;     { Space }
    59..68: LinuxKeyToKey := 270 + Code - 59;   { F1..F10 }
    87: LinuxKeyToKey := 280;    { F11 }
    88: LinuxKeyToKey := 281;    { F12 }
    102: LinuxKeyToKey := 260;   { Home }
    103: LinuxKeyToKey := 258;   { Up }
    104: LinuxKeyToKey := 262;   { PgUp }
    105: LinuxKeyToKey := 256;   { Left }
    106: LinuxKeyToKey := 257;   { Right }
    107: LinuxKeyToKey := 261;   { End }
    108: LinuxKeyToKey := 259;   { Down }
    109: LinuxKeyToKey := 263;   { PgDn }
    110: LinuxKeyToKey := 265;   { Ins }
    111: LinuxKeyToKey := 264;   { Del }
    125, 126: LinuxKeyToKey := 290;   { Super (Meta), "вишня" }
  end;
end;

function LinuxModifier(Code: LongInt): LongInt;
begin
  case Code of
    42, 54: LinuxModifier := 1;     { Shift }
    29, 97: LinuxModifier := 2;     { Ctrl }
    56, 100: LinuxModifier := 4;    { Alt }
    125, 126: LinuxModifier := 8;   { Super }
  else
    LinuxModifier := 0;
  end;
end;

function LinuxModifierIndex(Code: LongInt): LongInt;
begin
  case Code of
    42: LinuxModifierIndex := 0;   { left Shift }
    54: LinuxModifierIndex := 1;   { right Shift }
    29: LinuxModifierIndex := 2;   { left Ctrl }
    97: LinuxModifierIndex := 3;   { right Ctrl }
    56: LinuxModifierIndex := 4;   { left Alt }
    100: LinuxModifierIndex := 5;  { right Alt }
    125: LinuxModifierIndex := 6;  { left Super }
    126: LinuxModifierIndex := 7;  { right Super }
  else
    LinuxModifierIndex := -1;
  end;
end;

function LinuxModifierAggregate(var I: TInput; ResetChord: Boolean): LongInt;
var
  D, ModsBefore: LongInt;
  Held: Byte;
begin
  ModsBefore := I.Mods;
  Held := 0;
  for D := 0 to High(I.ModifierDown) do
    Held := Held or I.ModifierDown[D];
  I.Mods := 0;
  if (Held and $03) <> 0 then I.Mods := I.Mods or 1;
  if (Held and $0C) <> 0 then I.Mods := I.Mods or 2;
  if (Held and $30) <> 0 then I.Mods := I.Mods or 4;
  if (Held and $C0) <> 0 then I.Mods := I.Mods or 8;
  if ResetChord and ((ModsBefore and 5) <> 5) and ((I.Mods and 5) = 5) then
    I.ChordUsed := False;
  LinuxModifierAggregate := I.Mods;
end;

function LinuxModifierUpdate(var I: TInput; Device, Code: LongInt; Pressed: Boolean): LongInt;
var
  N, ModsBefore: LongInt;
  Bit: Byte;
begin
  if (Device < 0) or (Device > High(I.ModifierDown)) then Exit(I.Mods);
  N := LinuxModifierIndex(Code);
  if N < 0 then Exit(I.Mods);
  Bit := Byte(1 shl N);
  ModsBefore := I.Mods;
  if Pressed then
    I.ModifierDown[Device] := I.ModifierDown[Device] or Bit
  else if (I.ModifierDown[Device] and Bit) <> 0 then
    I.ModifierDown[Device] := I.ModifierDown[Device] - Bit;
  LinuxModifierUpdate := LinuxModifierAggregate(I, True);
  { A new Super chord starts a clean action lifetime after the previous release. }
  if Pressed and ((Bit and $C0) <> 0) and ((ModsBefore and 8) = 0) and
     ((LinuxModifierUpdate and 8) <> 0) then
    I.SuperUsed := False;
end;

function LinuxModifierSetDevice(var I: TInput; Device: LongInt; Mask: Byte): LongInt;
begin
  if (Device < 0) or (Device > High(I.ModifierDown)) then Exit(I.Mods);
  I.ModifierDown[Device] := Mask;
  LinuxModifierSetDevice := LinuxModifierAggregate(I, False);
end;

procedure LinuxModifierHistoryLost(var I: TInput);
begin
  if (I.Mods and 5) = 5 then
    I.ChordUsed := True;
  if (I.Mods and 8) <> 0 then
    I.SuperUsed := True;
end;

function LinuxModifierReleaseKey(ModsBefore, ModsAfter, Code: LongInt;
  SuperUsed, ChordUsed: Boolean): LongInt;
begin
  LinuxModifierReleaseKey := 0;
  if (LinuxModifier(Code) = 8) and ((ModsBefore and 8) <> 0) and
     ((ModsAfter and 8) = 0) and (not SuperUsed) then
    Exit(290);  { kSuper: лише коли відпущено останній лівий/правий Super }
  if ((ModsBefore and 5) = 5) and ((ModsAfter and 5) <> 5) and (not ChordUsed) then
    Exit(291);  { kLayout: Alt+Shift справді перестав бути натиснутим }
end;

{$IFDEF LINUX}
{$PACKRECORDS C}
type
  TRawEvent = record
    Sec, USec: Int64;
    Typ, Code: Word;
    Value: LongInt;
  end;
  TAbsInfo = record
    Value, Minimum, Maximum, Fuzz, Flat, Resolution: LongInt;
  end;
{$PACKRECORDS DEFAULT}

const
  EV_SYN = 0; EV_KEY = 1; EV_REL = 2; EV_ABS = 3;
  SYN_REPORT = 0; SYN_DROPPED = 3;
  BTN_LEFT = $110; BTN_RIGHT = $111; BTN_TOUCH = $14A;
  EVIOCGKEY96 = $80604518; { EVIOCGKEY(96): 768 key bits through KEY_MAX 0x2ff }
  EVIOCGABS0 = $80184540;
  EVIOCGRAB = $40044590;

procedure SyncModifierDevice(var I: TInput; Device: LongInt);
const
  ModifierCodes: array[0..7] of LongInt = (42, 54, 29, 97, 56, 100, 125, 126);
var
  Keys: array[0..95] of Byte;
  Mask: Byte;
  J, Code: LongInt;
begin
  if (Device < 0) or (Device > High(I.Fds)) or (I.Fds[Device] < 0) then Exit;
  Mask := 0;
  FillChar(Keys, SizeOf(Keys), 0);
  if fpIoctl(I.Fds[Device], EVIOCGKEY96, @Keys[0]) = 0 then
    for J := Low(ModifierCodes) to High(ModifierCodes) do
    begin
      Code := ModifierCodes[J];
      if (Keys[Code div 8] and Byte(1 shl (Code and 7))) <> 0 then
        Mask := Mask or Byte(1 shl J);
    end;
  LinuxModifierSetDevice(I, Device, Mask);
  { Before opening/resync, event history is unknown: suppress synthetic actions. }
  if (I.Mods and 5) = 5 then I.ChordUsed := True;
  if (I.Mods and 8) <> 0 then I.SuperUsed := True;
end;

procedure DropInputDevice(var I: TInput; Device: LongInt);
begin
  if (Device < 0) or (Device > High(I.Fds)) then Exit;
  if I.Fds[Device] >= 0 then
  begin
    fpClose(I.Fds[Device]);
    I.Fds[Device] := -1;
  end;
  LinuxModifierHistoryLost(I);
  LinuxModifierSetDevice(I, Device, 0);
  I.DiscardUntilSync[Device] := False;
  if I.HeldDevice = Device then begin I.HeldKey := 0; I.HeldDevice := -1; end;
end;

procedure InputReset(var I: TInput; AWidth, AHeight: LongInt);
var
  K: LongInt;
begin
  I.N := 0;
  I.W := AWidth; I.H := AHeight;
  I.MinX := 0; I.MaxX := AWidth - 1;
  I.MinY := 0; I.MaxY := AHeight - 1;
  I.PX := AWidth div 2; I.PY := AHeight div 2;
  I.Mods := 0;
  FillChar(I.ModifierDown, SizeOf(I.ModifierDown), 0);
  FillChar(I.DiscardUntilSync, SizeOf(I.DiscardUntilSync), 0);
  I.SuperUsed := False;
  I.ChordUsed := False;
  I.RemX := 0;
  I.RemY := 0;
  I.HeldKey := 0;
  I.HeldDevice := -1;
  for K := 0 to 31 do
  begin
    I.Fds[K] := -1;
    I.DiscardUntilSync[K] := False;
  end;
end;

procedure OpenInputFrom(var I: TInput; Fd, AWidth, AHeight: LongInt);
begin
  InputReset(I, AWidth, AHeight);
  I.Fds[0] := Fd;
  I.IsAbs[0] := True;
  I.AbsMaxX[0] := AWidth - 1;
  I.AbsMaxY[0] := AHeight - 1;
  I.N := 1;
end;

procedure InputWrite(Fd, Typ, Code, Value: LongInt);
var
  E: TRawEvent;
begin
  FillChar(E, SizeOf(E), 0);
  E.Typ := Typ;
  E.Code := Code;
  E.Value := Value;
  fpWrite(Fd, E, SizeOf(E));
end;

function OpenInput(var I: TInput; AWidth, AHeight: LongInt): LongInt;
var
  K, Fd: LongInt;
  Info: TAbsInfo;
begin
  InputReset(I, AWidth, AHeight);
  for K := 0 to 31 do
  begin
    Fd := fpOpen('/dev/input/event' + IntToStr(K), O_RDONLY or O_NONBLOCK);
    if Fd < 0 then
      Continue;
    { ексклюзивне володіння: натиснення не мають потрапляти ще й у консоль входу
      (getty на tty1 відлунював би їх на екран поверх нашого кадру) }
    fpIoctl(Fd, EVIOCGRAB, Pointer(PtrUInt(1)));
    I.Fds[I.N] := Fd;
    I.DiscardUntilSync[I.N] := False;
    I.IsAbs[I.N] := False;
    I.AbsMaxX[I.N] := 1; I.AbsMaxY[I.N] := 1;
    if fpIoctl(Fd, EVIOCGABS0, @Info) = 0 then
    begin
      I.IsAbs[I.N] := True;
      I.AbsMaxX[I.N] := Info.Maximum;
      if fpIoctl(Fd, EVIOCGABS0 + 1, @Info) = 0 then
        I.AbsMaxY[I.N] := Info.Maximum;
      if I.AbsMaxX[I.N] < 1 then I.AbsMaxX[I.N] := 1;
      if I.AbsMaxY[I.N] < 1 then I.AbsMaxY[I.N] := 1;
    end;
    Inc(I.N);
    SyncModifierDevice(I, I.N - 1);
  end;
  OpenInput := I.N;
end;

function Clamp(V, Lo, Hi: LongInt): LongInt;
begin
  if V < Lo then V := Lo;
  if V > Hi then V := Hi;
  Clamp := V;
end;

function PollInput(var I: TInput; var Ev: array of TInEvent): LongInt;
var
  D, K, Cnt, Num, ModsBefore, Delta, ReleaseKey, ErrNo: LongInt;
  Buf: array[0..31] of TRawEvent;
  Moved: Boolean;

  procedure Emit(Kind: LongInt);
  begin
    if PollInput <= High(Ev) then
    begin
      Ev[PollInput].Kind := Kind;
      Ev[PollInput].X := I.PX;
      Ev[PollInput].Y := I.PY;
      Ev[PollInput].Key := 0;
      Ev[PollInput].Mods := 0;
      Inc(PollInput);
    end;
  end;

  procedure EmitKey(Key: LongInt);
  begin
    if PollInput <= High(Ev) then
    begin
      Ev[PollInput].Kind := 3;
      Ev[PollInput].X := I.PX;
      Ev[PollInput].Y := I.PY;
      Ev[PollInput].Key := Key;
      Ev[PollInput].Mods := I.Mods;
      Inc(PollInput);
    end;
  end;

begin
  PollInput := 0;
  for D := 0 to I.N - 1 do
    if I.Fds[D] >= 0 then
    repeat
      Cnt := fpRead(I.Fds[D], @Buf[0], SizeOf(Buf));
      if Cnt < 0 then
      begin
        ErrNo := fpgeterrno;
        if (ErrNo <> ESysEAGAIN) and (ErrNo <> ESysEINTR) then DropInputDevice(I, D);
        Break;
      end;
      if Cnt = 0 then
      begin
        DropInputDevice(I, D);
        Break;
      end;
      Num := Cnt div SizeOf(TRawEvent);
      Moved := False;
      for K := 0 to Num - 1 do
      begin
        if I.DiscardUntilSync[D] then
        begin
          if (Buf[K].Typ = EV_SYN) and (Buf[K].Code = SYN_REPORT) then
          begin
            I.DiscardUntilSync[D] := False;
            SyncModifierDevice(I, D);
          end;
          Continue;
        end;
        if (Buf[K].Typ = EV_SYN) and (Buf[K].Code = SYN_DROPPED) then
        begin
          LinuxModifierHistoryLost(I);
          LinuxModifierSetDevice(I, D, 0);
          I.DiscardUntilSync[D] := True;
          if I.HeldDevice = D then begin I.HeldKey := 0; I.HeldDevice := -1; end;
          Moved := False;
          Continue;
        end;
        case Buf[K].Typ of
          EV_REL:
            begin
              if Buf[K].Code = 0 then
              begin
                { швидкість вказівника: множимо на Num/Den, дріб переносимо в наступну подію }
                Delta := Buf[K].Value * PtrNumTab[PtrSel] + I.RemX;
                I.PX := I.PX + Delta div PtrDenTab[PtrSel];
                I.RemX := Delta mod PtrDenTab[PtrSel];
              end
              else if Buf[K].Code = 1 then
              begin
                Delta := Buf[K].Value * PtrNumTab[PtrSel] + I.RemY;
                I.PY := I.PY + Delta div PtrDenTab[PtrSel];
                I.RemY := Delta mod PtrDenTab[PtrSel];
              end
              else Continue;
              I.PX := Clamp(I.PX, I.MinX, I.MaxX);
              I.PY := Clamp(I.PY, I.MinY, I.MaxY);
              Moved := True;
            end;
          EV_ABS:
            begin
              if Buf[K].Code = 0 then
                I.PX := Buf[K].Value * (I.W - 1) div I.AbsMaxX[D]
              else if Buf[K].Code = 1 then
                I.PY := Buf[K].Value * (I.H - 1) div I.AbsMaxY[D]
              else Continue;
              I.PX := Clamp(I.PX, I.MinX, I.MaxX);
              I.PY := Clamp(I.PY, I.MinY, I.MaxY);
              Moved := True;
            end;
          EV_KEY:
            if (Buf[K].Code = BTN_LEFT) or (Buf[K].Code = BTN_TOUCH) then
            begin
              if Moved then begin Emit(0); Moved := False; end;
              if Buf[K].Value = 1 then Emit(1)
              else if Buf[K].Value = 0 then Emit(2);
            end
            else if Buf[K].Code = BTN_RIGHT then
            begin
              { права кнопка: натискання відкриває зорю (подія 5), відпускання це звичайне "відпущено" }
              if Moved then begin Emit(0); Moved := False; end;
              if Buf[K].Value = 1 then Emit(5)
              else if Buf[K].Value = 0 then Emit(2);
            end
            else if LinuxModifier(Buf[K].Code) <> 0 then
            begin
              { модифікатор: пам'ятаємо стан, подією не віддаємо; сам Super (як клавіша
                "Пуск" у Windows) спрацьовує при відпусканні, якщо з ним нічого не натискали }
              if Buf[K].Value = 0 then
              begin
                ModsBefore := I.Mods;
                I.Mods := LinuxModifierUpdate(I, D, Buf[K].Code, False);
                ReleaseKey := LinuxModifierReleaseKey(ModsBefore, I.Mods, Buf[K].Code,
                  I.SuperUsed, I.ChordUsed);
                if ReleaseKey <> 0 then
                  EmitKey(ReleaseKey);
              end
              else if Buf[K].Value = 1 then
                I.Mods := LinuxModifierUpdate(I, D, Buf[K].Code, True);
            end
            else if Buf[K].Value = 0 then
            begin
              if (D = I.HeldDevice) and (Buf[K].Code = I.HeldCode) then begin I.HeldKey := 0; I.HeldDevice := -1; end;       { відпустили клавішу, що повторювалась }
            end
            else if Buf[K].Value = 1 then   { 2 це автоповтор ядра: повторюємо самі, за параболою }
              if LinuxKeyToKey(Buf[K].Code) <> 0 then
              begin
                if Moved then begin Emit(0); Moved := False; end;
                if (I.Mods and 8) <> 0 then
                  I.SuperUsed := True;
                I.ChordUsed := True;
                EmitKey(LinuxKeyToKey(Buf[K].Code));
                if KeyRepeats(LinuxKeyToKey(Buf[K].Code)) then
                begin
                  I.HeldKey := LinuxKeyToKey(Buf[K].Code);
                  I.HeldCode := Buf[K].Code;
                  I.HeldDevice := D;
                  I.HeldSince := Int64(GetTickCount64);
                  I.HeldSent := 1;
                end
                else
                begin
                  I.HeldKey := 0;
                  I.HeldDevice := -1;
                end;
              end;
          EV_SYN:
            if Moved then begin Emit(0); Moved := False; end;
        end;
      end;
      if Moved then
        Emit(0);
    until Cnt < SizeOf(Buf);
  { автоповтор за параболою: скільки повторів належить на цей момент }
  if I.HeldKey <> 0 then
  begin
    ModsBefore := RepeatCount(LongInt(GetTickCount64 - QWord(I.HeldSince)));
    while (I.HeldSent < ModsBefore) and (PollInput <= High(Ev)) do
    begin
      EmitKey(I.HeldKey);
      Inc(I.HeldSent);
    end;
  end;
end;

procedure CloseInput(var I: TInput);
var
  K: LongInt;
begin
  for K := 0 to I.N - 1 do
    DropInputDevice(I, K);
  I.N := 0;
  I.Mods := 0;
  FillChar(I.ModifierDown, SizeOf(I.ModifierDown), 0);
  FillChar(I.DiscardUntilSync, SizeOf(I.DiscardUntilSync), 0);
end;
{$ELSE}
function OpenInput(var I: TInput; AWidth, AHeight: LongInt): LongInt;
begin
  I.N := 0;
  I.Mods := 0;
  FillChar(I.ModifierDown, SizeOf(I.ModifierDown), 0);
  FillChar(I.DiscardUntilSync, SizeOf(I.DiscardUntilSync), 0);
  I.SuperUsed := False;
  I.ChordUsed := False;
  I.HeldKey := 0;
  I.HeldDevice := -1;
  OpenInput := 0;
end;

procedure OpenInputFrom(var I: TInput; Fd, AWidth, AHeight: LongInt);
begin
  OpenInput(I, AWidth, AHeight);
end;

procedure InputWrite(Fd, Typ, Code, Value: LongInt);
begin
end;

function PollInput(var I: TInput; var Ev: array of TInEvent): LongInt;
begin
  PollInput := 0;
end;

procedure CloseInput(var I: TInput);
begin
end;
{$ENDIF}

end.
