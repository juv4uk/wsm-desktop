{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самотест xHCI HID на імітації контролера: регістри, порти, кільця команд,
  передач і подій, дескриптори трьох пристроїв (клавіатура HS, накопичувач,
  миша FS з EP0 на 64 байти) і дерево хабів: швидкий хаб із транслятором, повний хаб за ним,
  хаб USB 3. Імітація перевіряє те, що на залізі перевіряв би
  контролер: біти циклу, Link TRB, напрямки стадій, стан портів.

  Це не доказ роботи на залізі чи в QEMU: доказ у QEMU це kernel/qemu-usb.sh.
}
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H-}{$J-}{$Q-}{$R-}{$CODEPAGE UTF8}
program wsm_xhci_hid_selftest;

uses
  wsm_xhci,
  wsm_xhci_hid;

const
  Base = QWord($FEB00000);
  PhysBase = QWord($00400000);
  CapLen = $40;
  Dboff = $2000;
  Rtsoff = $1000;
  OpPorts = CapLen + $400;
  PortCount = 4;

type
  PDW = ^TDW;
  TDW = array[0..1023] of LongWord;

  TEpState = record
    Dequeue: QWord;
    Cycle: LongWord;
  end;

  TSlot = record
    Used: Boolean;
    Port: Byte;
    Dev: LongInt;           { 2 клавіатура, 3 накопичувач, 4 миша, 10 і 11 хаби }
    Route, Tt: LongWord;
    HubBit: Boolean;
    HubPorts, Think: LongWord;
    Ep0: TEpState;
    Int_: TEpState;
    IntDci: Byte;
    Int2: TEpState;          { другий interrupt IN складеного пристрою }
    Int2Dci: Byte;
    Pending2: Boolean;
    Trb2, Buffer2: QWord;
    Length2: LongWord;
    Idles: LongInt;          { скільки разів прийшов SET_IDLE 0 }
    IntInterval: Byte;
    Mps0: LongWord;
    Configured: Byte;       { значення SET_CONFIGURATION }
    Protocol: LongInt;      { -1 поки SET_PROTOCOL не було }
    Pending: Boolean;       { є TRB interrupt IN, який чекає звіту }
    PendingTrb: QWord;
    PendingBuffer: QWord;
    PendingLength: LongWord;
    BulkIn, BulkOut: TEpState;       { накопичувач }
    InDci, OutDci: Byte;
  end;

var
  PageStore: array[0..(XhciHidPages + 1) * 4096 - 1] of Byte;
  Pages: TXhciPages;
  UsbCmd, Config, Crcr, CrcrHi, DcbaapLo, DcbaapHi: LongWord;
  ErstSz, ErstBaLo: LongWord;
  Ports: array[1..PortCount] of LongWord;
  Slots: array[1..16] of TSlot;
  HubMode: LongInt;        { 0 нема хабів, 1 дерево USB 2, 2 хаб USB 3 }
  Powered, PortOn, PortReset: array[10..11, 1..4] of Boolean;
  Settled: array[2..11] of Boolean;   { порт хаба перед пристроєм скинуто }
  HubDepth, NoResetPort, HubResets: LongInt;
  Combo, StallIdle: Boolean;   { у порту 2 приймач ~клавіатура й миша~ }
  CmdState: TEpState;
  EvIndex, EvCycle: LongWord;
  DisabledSlots, Evaluated, Fences: LongInt;
  BadThings: LongInt;       { порушення протоколу, помічені імітацією }
  NotReady, Deaf: Boolean;
  Stale: Boolean;          { перед кожною відповіддю чужа, з помилкою }
  StorageWrites, StorageReads: LongInt;
  Checks, Failures: LongInt;
  { Накопичувач: диск із відомим вмістом і стан Bulk-Only. }
  Stage: LongInt;           { 0 чекаємо CBW, 1 дані, 2 CSW }
  Tag, Residue: LongWord;
  CswStatus: Byte;
  Reply: array[0..511] of Byte;
  ReplyCount: LongWord;
  Attention: LongInt;       { скільки разів TEST UNIT READY відмовить }
  NoMedium, StallData, KeyDuringRead, PhaseError: Boolean;
  SectorBytes: LongWord;
  ReadCommands, BulkDoorbells: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Bad(const Why: string);
begin
  Inc(BadThings);
  WriteLn('MODEL ', Why);
end;

function Virt(Phys: QWord): PByte;
var
  I: LongInt;
begin
  for I := 0 to XhciHidPages - 1 do
    if (Phys >= Pages[I].Phys) and (Phys < Pages[I].Phys + 4096) then
      Exit(Pages[I].Virt + (Phys - Pages[I].Phys));
  Bad('DMA поза виданими сторінками');
  Halt(2);
end;

procedure PostEvent(Lo, Hi, Status, Control: LongWord);
var
  Erst, Ring: PDW;
  Seg: QWord;
  Size: LongWord;
begin
  Erst := PDW(Virt(ErstBaLo));
  Seg := Erst^[0] or (QWord(Erst^[1]) shl 32);
  Size := Erst^[2];
  Ring := PDW(Virt(Seg + QWord(EvIndex) * 16));
  Ring^[0] := Lo;
  Ring^[1] := Hi;
  Ring^[2] := Status;
  Ring^[3] := (Control and not LongWord(1)) or EvCycle;
  Inc(EvIndex);
  if EvIndex = Size then
  begin
    EvIndex := 0;
    EvCycle := EvCycle xor 1;
  end;
end;

{ Наступний TRB кільця виробника, якщо він є; Link проходиться сам. }
function Fetch(var Ep: TEpState; out At_: QWord; out Trb: TDW): Boolean;
var
  P: PDW;
  I: LongInt;
begin
  for I := 0 to 1 do
  begin
    P := PDW(Virt(Ep.Dequeue));
    if (P^[3] and 1) <> Ep.Cycle then
      Exit(False);
    if ((P^[3] shr 10) and $3F) = 6 then
    begin
      if (P^[3] and 2) <> 0 then
        Ep.Cycle := Ep.Cycle xor 1;
      Ep.Dequeue := P^[0] or (QWord(P^[1]) shl 32);
      Continue;
    end;
    Move(P^, Trb, 16);
    At_ := Ep.Dequeue;
    Ep.Dequeue := Ep.Dequeue + 16;
    Exit(True);
  end;
  Result := False;
end;

function Ctx(Phys: QWord; Index: LongWord): PDW;
begin
  Result := PDW(Virt(Phys + QWord(Index) * 32));
end;

function DeviceAt(Port, Route: LongWord): LongInt;
begin
  if HubMode = 0 then
    Exit(Port);
  Result := 0;
  if Port <> 1 then
    Exit;
  case Route of
    0: Result := 10;
    $1: Result := 11;
    $2: if HubMode = 1 then Result := 4 else Result := 3;
    $3: Result := 3;
    $31: Result := 2;
  end;
end;

{ Що ввімкнено в порт хаба. Bits: біти швидкості в стані порту USB 2. }
function Child(Hub: LongInt; Port: LongWord; out Bits: LongWord): LongInt;
begin
  Result := 0;
  Bits := 0;
  if HubMode = 2 then
  begin
    if (Hub = 10) and (Port = 2) then
      Result := 3;
    Exit;
  end;
  if Hub = 10 then
    case Port of
      1: Result := 11;                          { повний хаб }
      2: begin Result := 4; Bits := $200; end;   { повільна миша }
      3: begin Result := 3; Bits := $400; end;   { швидкий накопичувач }
    end
  else if Port = 3 then
  begin
    Result := 2;
    Bits := $200;
  end;
end;

procedure DoCommands;
var
  At_, Input, Output: QWord;
  Trb: TDW;
  Kind, Slot, Code, I, Flags: LongWord;
  P: PDW;
begin
  while Fetch(CmdState, At_, Trb) do
  begin
    if Deaf then
      Continue;
    Kind := (Trb[3] shr 10) and $3F;
    Slot := Trb[3] shr 24;
    Code := 1;
    Input := Trb[0] or (QWord(Trb[1]) shl 32);
    Output := 0;
    if (Slot >= 1) and (Slot <= 16) then
      Output := PQWord(Virt(DcbaapLo + Slot * 8))^;
    case Kind of
      9:
        begin
          Slot := 0;
          for I := 1 to 16 do
            if not Slots[I].Used then
            begin
              Slot := I;
              Break;
            end;
          if Slot = 0 then
            Code := 9
          else
          begin
            FillChar(Slots[Slot], SizeOf(Slots[Slot]), 0);
            Slots[Slot].Used := True;
            Slots[Slot].Protocol := -1;
          end;
        end;
      10:
        begin
          Slots[Slot].Used := False;
          Inc(DisabledSlots);
        end;
      11:
        begin
          if Ctx(Input, 0)^[1] <> 3 then
            Bad('Address Device: прапорці не A0|A1');
          Slots[Slot].Port := (Ctx(Input, 1)^[1] shr 16) and $FF;
          Slots[Slot].Route := Ctx(Input, 1)^[0] and $FFFFF;
          Slots[Slot].Tt := Ctx(Input, 1)^[2] and $FFFF;
          Slots[Slot].Dev := DeviceAt(Slots[Slot].Port, Slots[Slot].Route);
          if Slots[Slot].Dev = 0 then
            Bad('адреса пристрою, якого нема');
          if (Slots[Slot].Route <> 0) and (Slots[Slot].Dev <> 0) then
          begin
            if not Settled[Slots[Slot].Dev] then
              Bad('адреса без скидання порту хаба');
            Settled[Slots[Slot].Dev] := False;
          end;
          P := Ctx(Input, 2);
          if ((P^[1] shr 3) and 7) <> 4 then
            Bad('EP0 не керівний');
          Slots[Slot].Mps0 := P^[1] shr 16;
          Slots[Slot].Ep0.Cycle := P^[2] and 1;
          Slots[Slot].Ep0.Dequeue := (P^[2] and $FFFFFFF0) or (QWord(P^[3]) shl 32);
          if Output = 0 then
            Bad('DCBAA без контексту пристрою')
          else
          begin
            Move(Ctx(Input, 1)^, Ctx(Output, 0)^, 32);
            Ctx(Output, 0)^[3] := Slot;      { адреса пристрою }
          end;
        end;
      12:
        begin
          Flags := Ctx(Input, 0)^[1];
          if Slots[Slot].Dev >= 10 then
          begin
            if Flags <> 1 then
              Bad('хаб: лише контекст слота');
            Slots[Slot].HubBit := (Ctx(Input, 1)^[0] and (LongWord(1) shl 26)) <> 0;
            Slots[Slot].HubPorts := Ctx(Input, 1)^[1] shr 24;
            Slots[Slot].Think := (Ctx(Input, 1)^[2] shr 16) and 3;
          end
          else if Slots[Slot].Dev = 3 then
          begin
            for I := 2 to 31 do
              if (Flags and (LongWord(1) shl I)) <> 0 then
              begin
                P := Ctx(Input, I + 1);
                if (P^[1] shr 16) <> 512 then
                  Bad('bulk: не той розмір пакета');
                case (P^[1] shr 3) and 7 of
                  6:
                    begin
                      Slots[Slot].InDci := I;
                      Slots[Slot].BulkIn.Cycle := P^[2] and 1;
                      Slots[Slot].BulkIn.Dequeue := (P^[2] and $FFFFFFF0) or (QWord(P^[3]) shl 32);
                    end;
                  2:
                    begin
                      Slots[Slot].OutDci := I;
                      Slots[Slot].BulkOut.Cycle := P^[2] and 1;
                      Slots[Slot].BulkOut.Dequeue := (P^[2] and $FFFFFFF0) or (QWord(P^[3]) shl 32);
                    end;
                else
                  Bad('накопичувач: не bulk');
                end;
              end;
            if (Ctx(Input, 1)^[0] shr 27) <> Slots[Slot].OutDci then
              Bad('накопичувач: число записів контексту');
          end
          else
          begin
          for I := 2 to 31 do
            if (Flags and (LongWord(1) shl I)) <> 0 then
            begin
              P := Ctx(Input, I + 1);
              if ((P^[1] shr 3) and 7) <> 7 then
                Bad('не Interrupt IN');
              if Slots[Slot].IntDci = 0 then
              begin
                Slots[Slot].IntDci := I;
                Slots[Slot].IntInterval := (P^[0] shr 16) and $FF;
                Slots[Slot].Int_.Cycle := P^[2] and 1;
                Slots[Slot].Int_.Dequeue := (P^[2] and $FFFFFFF0) or (QWord(P^[3]) shl 32);
              end
              else
              begin
                Slots[Slot].Int2Dci := I;
                Slots[Slot].Int2.Cycle := P^[2] and 1;
                Slots[Slot].Int2.Dequeue := (P^[2] and $FFFFFFF0) or (QWord(P^[3]) shl 32);
              end;
            end;
          I := Slots[Slot].IntDci;
          if Slots[Slot].Int2Dci > I then
            I := Slots[Slot].Int2Dci;
          if ((Ctx(Input, 1)^[0] shr 27) <> I) or
             ((Ctx(Input, 1)^[1] shr 16) <> Slots[Slot].Port) or
             ((Ctx(Input, 1)^[0] and $FFFFF) <> Slots[Slot].Route) then
            Bad('контекст слота не скопійовано');
          end;
        end;
      13:
        begin
          Slots[Slot].Mps0 := Ctx(Input, 2)^[1] shr 16;
          Inc(Evaluated);
        end;
    else
      Bad('невідома команда');
    end;
    if Stale then     { запізніла відповідь на іншу команду }
      PostEvent(LongWord(At_) - 16, 0, LongWord(5) shl 24, (LongWord(33) shl 10) or (Slot shl 24));
    PostEvent(LongWord(At_), 0, Code shl 24, (LongWord(33) shl 10) or (Slot shl 24));
  end;
end;

procedure PutBytes(Phys: QWord; const Data: array of Byte; Count: LongInt);
var
  I: LongInt;
begin
  if Count > Length(Data) then
    Count := Length(Data);
  for I := 0 to Count - 1 do
    Virt(Phys)[I] := Data[I];
end;

procedure Descriptor(Dev: LongInt; Kind, Len: LongWord; Phys: QWord);
const
  Keyboard: array[0..33] of Byte = (
    9, 2, 34, 0, 1, 1, 0, $A0, 50,
    9, 4, 0, 0, 1, 3, 1, 1, 0,
    9, $21, $11, 1, 0, 1, $22, 63, 0,
    7, 5, $81, 3, 8, 0, 7);
  Storage: array[0..31] of Byte = (
    9, 2, 32, 0, 1, 1, 0, $80, 50,
    9, 4, 0, 0, 2, 8, 6, $50, 0,
    7, 5, $81, 2, 0, 2, 0,
    7, 5, $02, 2, 0, 2, 0);
  Mouse: array[0..33] of Byte = (
    9, 2, 34, 0, 1, 1, 0, $A0, 50,
    9, 4, 0, 0, 1, 3, 1, 2, 0,
    9, $21, $11, 1, 0, 1, $22, 52, 0,
    7, 5, $81, 3, 4, 0, 10);
  Hub: array[0..24] of Byte = (
    9, 2, 25, 0, 1, 1, 0, $E0, 50,
    9, 4, 0, 0, 1, 9, 0, 0, 0,
    7, 5, $81, 3, 1, 0, 12);
  { Приймач: інтерфейс 0 клавіатура, інтерфейс 1 миша. }
  Receiver: array[0..58] of Byte = (
    9, 2, 59, 0, 2, 1, 0, $A0, 50,
    9, 4, 0, 0, 1, 3, 1, 1, 0,
    9, $21, $11, 1, 0, 1, $22, 63, 0,
    7, 5, $81, 3, 8, 0, 7,
    9, 4, 1, 0, 1, 3, 1, 2, 0,
    9, $21, $11, 1, 0, 1, $22, 52, 0,
    7, 5, $82, 3, 8, 0, 7);
var
  Device: array[0..17] of Byte;
begin
  if Kind = 1 then
  begin
    FillChar(Device, SizeOf(Device), 0);
    Device[0] := 18;
    Device[1] := 1;
    Device[7] := 64;
    if Dev >= 10 then
    begin
      Device[4] := 9;
      Device[6] := 1;
    end;
    PutBytes(Phys, Device, Len);
  end
  else if Kind = 2 then
    case Dev of
      10, 11: PutBytes(Phys, Hub, Len);
      2: if Combo then
           PutBytes(Phys, Receiver, Len)
         else
           PutBytes(Phys, Keyboard, Len);
      3: PutBytes(Phys, Storage, Len);
      4: PutBytes(Phys, Mouse, Len);
    else
      Bad('дескриптор для порожнього порту');
    end
  else
    Bad('невідомий дескриптор');
end;

{ Запити класу хаба. False: не наш запит. }
function HubRequest(Dev: LongInt; RequestType, Request, Value, Index, Len: LongWord;
  Phys: QWord): Boolean;
const
  Hub2: array[0..8] of Byte = (9, $29, 4, $40, 0, 50, 100, 0, $FF);
  Hub3: array[0..11] of Byte = (12, $2A, 4, 0, 0, 50, 0, 0, 0, 0, 0, 0);
var
  Reply4: array[0..3] of Byte;
  Status, Change, Bits: LongWord;
  Kid: LongInt;
begin
  Result := True;
  if (RequestType = $A0) and (Request = 6) then
  begin
    if (Value = $2900) and (HubMode = 1) then
      PutBytes(Phys, Hub2, Len)
    else if (Value = $2A00) and (HubMode = 2) then
      PutBytes(Phys, Hub3, Len)
    else
      Bad('дескриптор хаба не того виду');
    Exit;
  end;
  if (RequestType = $20) and (Request = 12) then
  begin
    HubDepth := Value;
    Exit;
  end;
  if (RequestType <> $23) and (RequestType <> $A3) then
    Exit(False);
  if (Index < 1) or (Index > 4) then
  begin
    Bad('порту хаба нема');
    Exit;
  end;
  Kid := Child(Dev, Index, Bits);
  if (RequestType = $23) and (Request = 3) and (Value = 8) then
    Powered[Dev, Index] := True
  else if (RequestType = $23) and (Request = 3) and (Value = 4) then
  begin
    Inc(HubResets);
    if Powered[Dev, Index] and (Kid <> 0) and (LongInt(Index) <> NoResetPort) then
    begin
      PortOn[Dev, Index] := True;
      PortReset[Dev, Index] := True;
      Settled[Kid] := True;
    end;
  end
  else if (RequestType = $23) and (Request = 1) then
  begin
    if Value = 20 then
      PortReset[Dev, Index] := False;
  end
  else if (RequestType = $A3) and (Request = 0) and (Len = 4) then
  begin
    Status := 0;
    Change := 0;
    if Powered[Dev, Index] then
    begin
      Status := $100;
      if Kid <> 0 then
        Status := Status or 1 or Bits;
      if PortOn[Dev, Index] then
        Status := Status or 2;
      if PortReset[Dev, Index] then
        Change := $10;
    end;
    Reply4[0] := Byte(Status);
    Reply4[1] := Byte(Status shr 8);
    Reply4[2] := Byte(Change);
    Reply4[3] := Byte(Change shr 8);
    PutBytes(Phys, Reply4, 4);
  end
  else
    Bad('невідомий запит хабу');
end;

procedure DoControl(Slot: LongWord);
var
  At_, DataPhys: QWord;
  Setup, Trb: TDW;
  RequestType, Request, Value, Len, Kind: LongWord;
begin
  while Fetch(Slots[Slot].Ep0, At_, Setup) do
  begin
    if (((Setup[3] shr 10) and $3F) <> 2) or ((Setup[3] and $40) = 0) then
      Bad('перший TRB не Setup з IDT');
    RequestType := Setup[0] and $FF;
    Request := (Setup[0] shr 8) and $FF;
    Value := Setup[0] shr 16;
    Len := Setup[1] shr 16;
    if not Fetch(Slots[Slot].Ep0, At_, Trb) then
      Bad('нема наступної стадії');
    Kind := (Trb[3] shr 10) and $3F;
    DataPhys := 0;
    if Len > 0 then
    begin
      if Kind <> 3 then
        Bad('нема стадії даних');
      DataPhys := Trb[0] or (QWord(Trb[1]) shl 32);
      if ((Trb[3] and $10000) <> 0) <> ((RequestType and $80) <> 0) then
        Bad('напрямок даних');
      if not Fetch(Slots[Slot].Ep0, At_, Trb) then
        Bad('нема стадії статусу');
      Kind := (Trb[3] shr 10) and $3F;
    end;
    if (Kind <> 4) or ((Trb[3] and $20) = 0) then
      Bad('статус без IOC');
    if ((Trb[3] and $10000) <> 0) = ((Len > 0) and ((RequestType and $80) <> 0)) then
      Bad('напрямок статусу');

    { Накопичувачу дозволено лише читання дескрипторів. }
    if Slots[Slot].Dev = 3 then
      if ((RequestType = $80) and (Request = 6)) or ((RequestType = 0) and (Request = 9)) then
        Inc(StorageReads)
      else
        Inc(StorageWrites);

    if (RequestType = $80) and (Request = 6) then
      Descriptor(Slots[Slot].Dev, Value shr 8, Len, DataPhys)
    else if (RequestType = 0) and (Request = 9) then
      Slots[Slot].Configured := Value
    else if (RequestType = $21) and (Request = $0B) then
      Slots[Slot].Protocol := Value
    else if (RequestType = $21) and (Request = $0A) and (Value = 0) then
    begin
      Inc(Slots[Slot].Idles);
      if StallIdle then
      begin
        PostEvent(LongWord(At_), 0, LongWord(6) shl 24, (LongWord(32) shl 10) or (Slot shl 24) or (1 shl 16));
        Continue;
      end;
    end
    else if (Slots[Slot].Dev < 10) or
       (not HubRequest(Slots[Slot].Dev, RequestType, Request, Value, Setup[1] and $FFFF, Len,
       DataPhys)) then
      Bad('неочікуваний запит');
    if Stale then     { чужий слот }
      PostEvent(LongWord(At_), 0, LongWord(6) shl 24, (LongWord(32) shl 10) or ((Slot + 1) shl 24) or (1 shl 16));
    PostEvent(LongWord(At_), 0, LongWord(1) shl 24,
      (LongWord(32) shl 10) or (Slot shl 24) or (1 shl 16));
  end;
end;

procedure ArmInterrupt(Slot: LongWord);
var
  At_: QWord;
  Trb: TDW;
begin
  if Fetch(Slots[Slot].Int_, At_, Trb) then
  begin
    if Slots[Slot].Pending then
      Bad('два TRB interrupt у польоті');
    if ((Trb[3] shr 10) and $3F) <> 1 then
      Bad('interrupt TRB не Normal');
    Slots[Slot].Pending := True;
    Slots[Slot].PendingTrb := At_;
    Slots[Slot].PendingBuffer := Trb[0] or (QWord(Trb[1]) shl 32);
    Slots[Slot].PendingLength := Trb[2] and $1FFFF;
  end;
end;

procedure ArmSecond(Slot: LongWord);
var
  At_: QWord;
  Trb: TDW;
begin
  if Fetch(Slots[Slot].Int2, At_, Trb) then
  begin
    if Slots[Slot].Pending2 then
      Bad('два TRB другого interrupt у польоті');
    Slots[Slot].Pending2 := True;
    Slots[Slot].Trb2 := At_;
    Slots[Slot].Buffer2 := Trb[0] or (QWord(Trb[1]) shl 32);
    Slots[Slot].Length2 := Trb[2] and $1FFFF;
  end;
end;

{ Звіт із другого інтерфейсу. }
function Inject2(Slot: LongWord; const Data: array of Byte; Code: LongWord): Boolean;
var
  Count: LongWord;
begin
  if not Slots[Slot].Pending2 then
    Exit(False);
  Count := Length(Data);
  if Count > Slots[Slot].Length2 then
    Count := Slots[Slot].Length2;
  PutBytes(Slots[Slot].Buffer2, Data, Count);
  Slots[Slot].Pending2 := False;
  if (Code = 1) and (Count < Slots[Slot].Length2) then
    Code := 13;
  PostEvent(LongWord(Slots[Slot].Trb2), 0, (Code shl 24) or (Slots[Slot].Length2 - Count),
    (LongWord(32) shl 10) or (Slot shl 24) or (LongWord(Slots[Slot].Int2Dci) shl 16));
  Result := True;
end;

{ Пристрій прислав звіт. False, якщо драйвер не чекає. }
function Inject(Slot: LongWord; const Data: array of Byte; Code: LongWord): Boolean;
var
  Count, Cc: LongWord;
begin
  if not Slots[Slot].Pending then
    Exit(False);
  Count := Length(Data);
  if Count > Slots[Slot].PendingLength then
    Count := Slots[Slot].PendingLength;
  PutBytes(Slots[Slot].PendingBuffer, Data, Count);
  Cc := Code;
  if (Cc = 1) and (Count < Slots[Slot].PendingLength) then
    Cc := 13;
  Slots[Slot].Pending := False;
  PostEvent(LongWord(Slots[Slot].PendingTrb), 0,
    (Cc shl 24) or (Slots[Slot].PendingLength - Count),
    (LongWord(32) shl 10) or (Slot shl 24) or (LongWord(Slots[Slot].IntDci) shl 16));
  Result := True;
end;

procedure BulkEvent(Slot, Dci: LongWord; At_: QWord; Code, Left: LongWord);
begin
  PostEvent(LongWord(At_), 0, (Code shl 24) or Left, (LongWord(32) shl 10) or (Slot shl 24) or (Dci shl 16));
end;

function Pattern(Lba, Offset: LongWord): Byte;
begin
  Result := Byte(Lba * 7 + Offset * 3 + (Lba shr 8));
end;

{ Відповідь накопичувача на команду з CBW. }
procedure Scsi(const Cbw: array of Byte);
const
  Inquiry: array[0..35] of Byte = (
    0, $80, 6, 2, 31, 0, 0, 0,
    Ord('W'), Ord('S'), Ord('M'), 32, 32, 32, 32, 32,
    Ord('T'), Ord('E'), Ord('S'), Ord('T'), 32, Ord('S'), Ord('T'), Ord('I'), Ord('C'), Ord('K'), 32, 32, 32, 32, 32, 32,
    Ord('1'), Ord('.'), Ord('0'), 32);
var
  Op: Byte;
  Lba, I, Asked: LongWord;
begin
  Op := Cbw[15];
  Asked := Cbw[8] or (LongWord(Cbw[9]) shl 8) or (LongWord(Cbw[10]) shl 16);
  CswStatus := 0;
  ReplyCount := 0;
  FillChar(Reply, SizeOf(Reply), 0);
  case Op of
    $00:
      if NoMedium or (Attention > 0) then
      begin
        CswStatus := 1;
        if Attention > 0 then
          Dec(Attention);
      end;
    $03: ReplyCount := 18;
    $12:
      begin
        ReplyCount := 36;
        Move(Inquiry, Reply, 36);
      end;
    $25:
      if NoMedium then
        CswStatus := 1
      else
      begin
        ReplyCount := 8;
        Reply[2] := $07;                 { останній сектор 2047 }
        Reply[3] := $FF;
        Reply[6] := Byte(SectorBytes shr 8);
        Reply[7] := Byte(SectorBytes);
      end;
    $28:
      begin
        Inc(ReadCommands);
        Lba := (LongWord(Cbw[17]) shl 24) or (LongWord(Cbw[18]) shl 16) or
          (LongWord(Cbw[19]) shl 8) or Cbw[20];
        if (Cbw[22] <> 0) or (Cbw[23] <> 1) or (Asked <> SectorBytes) or ((Cbw[12] and $80) = 0) then
          Bad('READ(10) не на один сектор');
        ReplyCount := 512;
        for I := 0 to 511 do
          Reply[I] := Pattern(Lba, I);
        if PhaseError then
          CswStatus := 2;
      end;
  else
    Bad('команда накопичувачу, якої не може бути (запис?)');
  end;
  if ReplyCount > Asked then
    ReplyCount := Asked;
  Residue := Asked - ReplyCount;
  if Asked > 0 then
    Stage := 1
  else
    Stage := 2;
end;

procedure BulkOutDoorbell(Slot: LongWord);
var
  At_: QWord;
  Trb: TDW;
  Cbw: array[0..30] of Byte;
  Data: array[0..7] of Byte;
begin
  Inc(BulkDoorbells);
  if not Fetch(Slots[Slot].BulkOut, At_, Trb) then
  begin
    Bad('дзвінок bulk OUT без TRB');
    Exit;
  end;
  if (Stage <> 0) or ((Trb[2] and $1FFFF) <> 31) then
    Bad('CBW не вчасно або не тієї довжини');
  Move(Virt(Trb[0])^, Cbw, 31);
  if (Cbw[0] <> Ord('U')) or (Cbw[3] <> Ord('C')) or (Cbw[13] <> 0) then
    Bad('зіпсований CBW');
  Tag := Cbw[4] or (LongWord(Cbw[5]) shl 8) or (LongWord(Cbw[6]) shl 16) or (LongWord(Cbw[7]) shl 24);
  Scsi(Cbw);
  { Людина натиснула клавішу, поки диск читався. }
  if KeyDuringRead and (Cbw[15] = $28) then
  begin
    FillChar(Data, SizeOf(Data), 0);
    Data[2] := $1D;
    Inject(1, Data, 1);
  end;
  BulkEvent(Slot, Slots[Slot].OutDci, At_, 1, 0);
end;

procedure BulkInDoorbell(Slot: LongWord);
var
  At_: QWord;
  Trb: TDW;
  Len, Count: LongWord;
  P: PByte;
begin
  Inc(BulkDoorbells);
  if not Fetch(Slots[Slot].BulkIn, At_, Trb) then
  begin
    Bad('дзвінок bulk IN без TRB');
    Exit;
  end;
  Len := Trb[2] and $1FFFF;
  P := Virt(Trb[0]);
  if Stage = 1 then
  begin
    if StallData then
    begin
      BulkEvent(Slot, Slots[Slot].InDci, At_, 6, Len);
      Exit;
    end;
    Count := ReplyCount;
    if Count > Len then
      Count := Len;
    Move(Reply, P^, Count);
    Stage := 2;
    if Count < Len then
      BulkEvent(Slot, Slots[Slot].InDci, At_, 13, Len - Count)
    else
      BulkEvent(Slot, Slots[Slot].InDci, At_, 1, 0);
  end
  else if (Stage = 2) and (Len = 13) then
  begin
    P[0] := Ord('U');
    P[1] := Ord('S');
    P[2] := Ord('B');
    P[3] := Ord('S');
    PLongWord(P + 4)^ := Tag;
    PLongWord(P + 8)^ := Residue;
    P[12] := CswStatus;
    Stage := 0;
    BulkEvent(Slot, Slots[Slot].InDci, At_, 1, 0);
  end
  else
    Bad('bulk IN не вчасно');
end;

const
  XecpDwords = $2000;                 { список розширених можливостей: Base + $8000 }
  ExtOff = XecpDwords * 4;

var
  LegSup, LegCtl: LongWord;
  LegReleaseAfter: LongInt;            { через скільки читань BIOS віддає; -1 ніколи }
  LegOsAsked: Boolean;
  LegBroken: Boolean;                  { список читається як FFFFFFFF }
  StallUs: QWord;

procedure ModelStall(Context: Pointer; Microseconds: LongWord); cdecl;
begin
  Inc(StallUs, Microseconds);
end;

function MmioRead(Context: Pointer; Physical: QWord; Width: Byte;
  out Value: LongWord): Boolean; cdecl;
var
  Off: QWord;
begin
  Off := Physical - Base;
  Value := 0;
  Result := Width = 4;
  if LegBroken and (Off = ExtOff) then
    Value := LongWord($FFFFFFFF)
  else if Off = ExtOff then
    Value := $0402                      { інша можливість, наступна через 4 слова }
  else if Off = ExtOff + $10 then
  begin
    if LegOsAsked and (LegReleaseAfter > 0) then
    begin
      Dec(LegReleaseAfter);
      if LegReleaseAfter = 0 then
        LegSup := LegSup and not LongWord($00010000);
    end;
    Value := LegSup;
  end
  else if Off = ExtOff + $14 then
    Value := LegCtl
  else if Off = CapLen + $00 then
    Value := UsbCmd
  else if Off = CapLen + $04 then
  begin
    if (UsbCmd and 1) = 0 then
      Value := 1;
    if NotReady then
      Value := Value or $800;
  end
  else if Off = CapLen + $08 then
    Value := 1
  else if (Off >= OpPorts) and (Off < OpPorts + PortCount * 16) and ((Off - OpPorts) mod 16 = 0) then
    Value := Ports[(Off - OpPorts) div 16 + 1]
  else
  begin
    Bad('читання невідомого регістра');
    Result := False;
  end;
end;

function MmioWrite(Context: Pointer; Physical: QWord; Width: Byte;
  Value: LongWord): Boolean; cdecl;
var
  Off: QWord;
  Port, Slot: LongWord;
  V: LongWord;
begin
  Off := Physical - Base;
  Result := Width = 4;
  if Off = ExtOff + $10 then
  begin
    LegSup := Value;
    LegOsAsked := (Value and $01000000) <> 0;
  end
  else if Off = ExtOff + $14 then
    LegCtl := Value
  else if Off = CapLen + $00 then
  begin
    if (Value and 2) <> 0 then
    begin
      UsbCmd := 0;
      EvIndex := 0;
      EvCycle := 1;
    end
    else
      UsbCmd := Value;
  end
  else if Off = CapLen + $18 then
    Crcr := Value
  else if Off = CapLen + $1C then
  begin
    CrcrHi := Value;
    CmdState.Dequeue := (Crcr and $FFFFFFC0) or (QWord(CrcrHi) shl 32);
    CmdState.Cycle := Crcr and 1;
  end
  else if Off = CapLen + $30 then
    DcbaapLo := Value
  else if Off = CapLen + $34 then
    DcbaapHi := Value
  else if Off = CapLen + $38 then
    Config := Value
  else if (Off >= OpPorts) and (Off < OpPorts + PortCount * 16) then
  begin
    Port := (Off - OpPorts) div 16 + 1;
    V := Ports[Port];
    if (Value and 2) <> 0 then
    begin
      Bad('запис PED=1 вимикає порт');
      V := V and not LongWord(2);
    end;
    V := V and not (Value and $00FE0000);        { RW1C }
    if (Value and $10) <> 0 then                 { скидання порту }
      V := V or 2 or $00200000;
    Ports[Port] := V;
  end
  else if Off = Rtsoff + $28 then
    ErstSz := Value
  else if Off = Rtsoff + $30 then
    ErstBaLo := Value
  else if (Off = Rtsoff + $34) or (Off = Rtsoff + $38) or (Off = Rtsoff + $3C) then
    { позиція читача подій: імітації не потрібна }
  else if (Off >= Dboff) and (Off < Dboff + 17 * 4) then
  begin
    Slot := (Off - Dboff) div 4;
    if Slot = 0 then
      DoCommands
    else if not Slots[Slot].Used then
      Bad('дзвінок вільному слоту')
    else if Value = 1 then
      DoControl(Slot)
    else if (Value = Slots[Slot].OutDci) and (Slots[Slot].Dev = 3) then
      BulkOutDoorbell(Slot)
    else if (Value = Slots[Slot].InDci) and (Slots[Slot].Dev = 3) then
      BulkInDoorbell(Slot)
    else if Value = Slots[Slot].IntDci then
      ArmInterrupt(Slot)
    else if (Value = Slots[Slot].Int2Dci) and (Slots[Slot].Int2Dci <> 0) then
      ArmSecond(Slot)
    else
      Bad('дзвінок невідомому ендпоінту');
  end
  else
  begin
    Bad('запис невідомого регістра');
    Result := False;
  end;
end;

procedure ModelFence(Context: Pointer);
begin
  Inc(Fences);
end;

var
  H: TXhciHid;
  Env: TXhciHidEnv;
  Cap: TXhciController;
  R: TXhciReport;

{ Єдиний кореневий пристрій: хаб у порту 1. }
procedure HubTree(Mode: LongInt; Speed: LongWord);
begin
  HubMode := Mode;
  Ports[1] := $200 or 1 or (Speed shl 10) or $00020000;
  Ports[2] := $200;
  Ports[3] := $200;
  Ports[4] := $200;
end;

procedure Reset_;
var
  I: LongInt;
  First: PtrUInt;
begin
  FillChar(PageStore, SizeOf(PageStore), $AA);   { драйвер сам чистить сторінки }
  First := (PtrUInt(@PageStore[0]) + 4095) and not PtrUInt(4095);
  for I := 0 to XhciHidPages - 1 do
  begin
    Pages[I].Virt := PByte(First + PtrUInt(I) * 4096);
    Pages[I].Phys := PhysBase + QWord(I) * 4096;
  end;
  UsbCmd := 0;
  FillChar(Slots, SizeOf(Slots), 0);
  Ports[1] := $200;                                { порожній }
  Ports[2] := $200 or 1 or (3 shl 10) or $00020000; { клавіатура HS }
  Ports[3] := $200 or 1 or (3 shl 10) or $00020000; { накопичувач }
  Ports[4] := $200 or 1 or (1 shl 10) or $00020000; { миша FS }
  EvIndex := 0;
  EvCycle := 1;
  DisabledSlots := 0;
  Evaluated := 0;
  NotReady := False;
  Deaf := False;
  Stale := False;
  LegBroken := False;
  StorageWrites := 0;
  StorageReads := 0;
  HubMode := 0;
  Combo := False;
  StallIdle := False;
  HubDepth := -1;
  NoResetPort := 0;
  HubResets := 0;
  FillChar(Powered, SizeOf(Powered), 0);
  FillChar(PortOn, SizeOf(PortOn), 0);
  FillChar(PortReset, SizeOf(PortReset), 0);
  FillChar(Settled, SizeOf(Settled), 0);
  Stage := 0;
  Attention := 1;
  NoMedium := False;
  StallData := False;
  PhaseError := False;
  KeyDuringRead := False;
  SectorBytes := 512;
  ReadCommands := 0;
  BulkDoorbells := 0;
  LegSup := $00010001;                 { id 1, володіє BIOS }
  LegCtl := $0000E011;
  LegReleaseAfter := 3;
  LegOsAsked := False;
  StallUs := 0;
  FillChar(Cap, SizeOf(Cap), 0);
  Cap.Base := Base;
  Cap.MapBytes := $4000;
  Cap.CapLength := CapLen;
  Cap.MaxSlots := 64;
  Cap.MaxPorts := PortCount;
  Cap.MaxInterrupters := 1;
  Cap.HcsParams2 := LongWord(2) shl 27;            { два scratchpad }
  Cap.Dboff := Dboff;
  Cap.Rtsoff := Rtsoff;
  Cap.Inventoried := True;
  FillChar(Env, SizeOf(Env), 0);
  Env.MmioRead := @MmioRead;
  Env.MmioWrite := @MmioWrite;
  Env.Fence := @ModelFence;
  Env.PollBudget := 1000;
end;

{ Пристрій вставили в порт або вийняли з нього: стан порту й подія зміни. }
procedure PortEvent(Port: LongWord);
begin
  PostEvent(Port shl 24, 0, LongWord(1) shl 24, LongWord(34) shl 10);
end;

procedure Plug(Port, Speed: LongWord);
begin
  Ports[Port] := $200 or 1 or (Speed shl 10) or $00020000;
  PortEvent(Port);
end;

procedure Unplug(Port: LongWord);
begin
  Ports[Port] := $200 or $00020000;
  PortEvent(Port);
end;

{ Один виклик опитування: що він віддав. }
function Polled(Kind: LongWord): Boolean;
begin
  Result := WsmXhciHidPoll(H, R) and (R.Kind = Kind);
end;

function Zeroes: Boolean;
var
  I: LongInt;
begin
  Result := True;
  for I := 0 to XhciReportMax - 1 do
    if R.Data[I] <> 0 then
      Result := False;
end;

function KeyReport(Code: Byte): Boolean;
var
  Data: array[0..7] of Byte;
begin
  FillChar(Data, SizeOf(Data), 0);
  Data[2] := Code;
  Result := Inject(H.Devices[0].Slot, Data, 1) and WsmXhciHidPoll(H, R) and
    (R.Kind = XhciKindKeyboard) and (R.Length = 8) and (R.Data[2] = Code) and (R.Data[0] = 0);
end;

function SectorOk(Lba: LongWord): Boolean;
var
  Data: array[0..511] of Byte;
  I: LongInt;
begin
  FillChar(Data, SizeOf(Data), $5A);
  Result := WsmXhciStorageRead(H, Lba, @Data[0]);
  if Result then
    for I := 0 to 511 do
      if Data[I] <> Pattern(Lba, I) then
        Exit(False);
end;

{ Слот, у якому налаштовано пристрій Dev; 0, якщо такого нема. }
function SlotOf(Dev: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 1 to 16 do
    if Slots[I].Used and (Slots[I].Dev = Dev) then
      Exit(I);
end;

function KeyFrom(Index: LongInt; Code: Byte): Boolean;
var
  Data: array[0..7] of Byte;
begin
  FillChar(Data, SizeOf(Data), 0);
  Data[2] := Code;
  Result := Inject(H.Devices[Index].Slot, Data, 1) and WsmXhciHidPoll(H, R) and
    (R.Kind = XhciKindKeyboard) and (R.Data[2] = Code);
end;

var
  A: LongWord;
  I, Good: LongInt;
  Scratch: PQWord;
  Sector: array[0..511] of Byte;
  Before: LongInt;
begin
  Reset_;
  Check('запуск', WsmXhciHidStart(H, Env, Cap, Pages));
  Check('контролер працює', H.Running and ((UsbCmd and 1) = 1) and (Config = 16));
  Check('два HID, один сторонній', (H.DeviceCount = 2) and (H.Skipped = 1) and (H.PortFailures = 0));
  Scratch := PQWord(Virt(PQWord(Virt(DcbaapLo))^));
  Check('scratchpad у DCBAA[0]', (Scratch[0] <> 0) and (Scratch[1] <> 0) and (Scratch[2] = 0));
  Check('клавіатура', (H.Devices[0].Kind = XhciKindKeyboard) and (H.Devices[0].Port = 2) and
    (H.Devices[0].Dci = 3));
  Check('миша', (H.Devices[1].Kind = XhciKindMouse) and (H.Devices[1].Port = 4));
  Check('інтервал HS: bInterval 7 -> 6', Slots[H.Devices[0].Slot].IntInterval = 6);
  Check('інтервал FS: 10 мс -> 6', Slots[H.Devices[1].Slot].IntInterval = 6);
  Check('EP0 FS переоцінено на 64', (Evaluated = 1) and (Slots[H.Devices[1].Slot].Mps0 = 64));
  Check('SET_CONFIGURATION і boot-протокол',
    (Slots[H.Devices[0].Slot].Configured = 1) and (Slots[H.Devices[0].Slot].Protocol = 0) and
    (Slots[H.Devices[1].Slot].Configured = 1) and (Slots[H.Devices[1].Slot].Protocol = 0));
  Check('слот накопичувача звільнено й зайнято мишею',
    (DisabledSlots = 1) and (H.Devices[1].Slot = 2));
  Check('накопичувачу лише читання дескрипторів', (StorageReads > 0) and (StorageWrites = 0));
  Check('обидва interrupt у польоті',
    Slots[H.Devices[0].Slot].Pending and Slots[H.Devices[1].Slot].Pending);
  Check('порожнє кільце це False', not WsmXhciHidPoll(H, R));

  Check('натискання', KeyReport($04));
  Check('знову порожньо', not WsmXhciHidPoll(H, R));
  Check('миша: з 4 байт беруться 3',
    Inject(H.Devices[1].Slot, [1, 5, $FD, 2], 1) and WsmXhciHidPoll(H, R) and
    (R.Kind = XhciKindMouse) and (R.Length = 3) and (R.Data[0] = 1) and (R.Data[1] = 5) and
    (R.Data[2] = $FD));
  Check('куций звіт відкинуто', Inject(H.Devices[0].Slot, [0, 0], 1) and
    not WsmXhciHidPoll(H, R));
  Check('після куцого звіт знову чекають', KeyReport($05));

  { Два кола кілець: interrupt (255 TRB) і подій (256 TRB). }
  Good := 0;
  for I := 1 to 700 do
    if KeyReport(Byte(4 + (I mod 26))) then
      Inc(Good);
  Check('700 звітів через обертання кілець', Good = 700);

  Check('помилка передачі вимикає лише мишу',
    Inject(H.Devices[1].Slot, [0, 0, 0], 6) and not WsmXhciHidPoll(H, R) and
    (H.TransferErrors = 1) and (not H.Devices[1].Alive) and
    (not Slots[H.Devices[1].Slot].Pending));
  Check('клавіатура працює далі', KeyReport($06));
  Check('імітація не бачила порушень', BadThings = 0);

  Reset_;
  Check('без розширених можливостей', WsmXhciHidStart(H, Env, Cap, Pages) and
    (H.Legacy = xlNone) and (LegSup = $00010001));

  { Справжнє залізо: контролером володіє BIOS. }
  Reset_;
  Cap.HccParams1 := LongWord(XecpDwords) shl 16;
  Check('BIOS віддає на прохання', WsmXhciHidStart(H, Env, Cap, Pages) and
    (H.Legacy = xlReleased) and ((LegSup and $01010000) = $01000000) and (H.DeviceCount = 2));
  Check('SMI вимкнено, події скинуто', LegCtl = (($0000E011 and $000E1FEE) or LongWord($E0000000)));

  Reset_;
  Cap.HccParams1 := LongWord(XecpDwords) shl 16;
  LegReleaseAfter := -1;
  Env.Stall := @ModelStall;
  Check('BIOS не відпускає: забрано силоміць, старт триває',
    WsmXhciHidStart(H, Env, Cap, Pages) and (H.Legacy = xlForced) and
    ((LegSup and $01010000) = $01000000) and (H.DeviceCount = 2));
  Check('чекали на BIOS і на порти паузами', StallUs >= 1000 * 100 + 200000);

  Reset_;
  Cap.HccParams1 := LongWord(XecpDwords) shl 16;
  LegSup := $00000001;
  Check('BIOS не володів', WsmXhciHidStart(H, Env, Cap, Pages) and (H.Legacy = xlFree) and
    ((LegSup and $01000000) <> 0));
  Check('межі MMIO з розширеними можливостями', WsmXhciHidMapBytes(Cap) = ExtOff + 4096);

  Reset_;
  Cap.HccParams1 := LongWord(XecpDwords) shl 16;
  LegBroken := True;
  UsbCmd := 1;                         { контролером ще керує BIOS }
  Check('список BIOS не читається: контролер не чіпаємо',
    (not WsmXhciHidStart(H, Env, Cap, Pages)) and (H.LastError = xhHandoff) and
    (not H.Touched) and (UsbCmd = 1) and (LegSup = $00010001));

  Reset_;
  Stale := True;
  Check('чужі й запізнілі події не зараховуються',
    WsmXhciHidStart(H, Env, Cap, Pages) and (H.DeviceCount = 2) and (H.PortFailures = 0));

  Reset_;
  Cap.HcsParams2 := (LongWord(1) shl 21) or (LongWord(8) shl 27);
  Check('40 scratchpad, як у справжніх контролерів', WsmXhciHidStart(H, Env, Cap, Pages));

  Reset_;
  NotReady := True;
  Check('CNR не гасне', (not WsmXhciHidStart(H, Env, Cap, Pages)) and
    (H.LastError = xhNotReady) and not H.Running);

  Reset_;
  Deaf := True;
  Check('мовчазний контролер: відступ після першої команди',
    (not WsmXhciHidStart(H, Env, Cap, Pages)) and (H.DeviceCount = 0) and (H.PortFailures = 1) and
    (H.LastError = xhCommandTimeout));
  Check('після відступу контролер зупинено', (not H.Running) and ((UsbCmd and 1) = 0));

  Reset_;
  Cap.HcsParams2 := LongWord(5) shl 21;            { 160, більше за запас }
  Check('забагато scratchpad', (not WsmXhciHidStart(H, Env, Cap, Pages)) and
    (H.LastError = xhScratchpad));

  Reset_;
  Pages[3].Phys := 0;
  Check('сторінка без адреси', (not WsmXhciHidStart(H, Env, Cap, Pages)) and
    (H.LastError = xhBadArgument));

  Check('межі MMIO', WsmXhciHidMapBytes(Cap) = Dboff + 65 * 4);

  { Накопичувач: читання за замовчуванням вимкнене, тут його вмикаємо. }
  Reset_;
  Env.ReadStorage := True;
  Check('накопичувач прочитано на старті', WsmXhciHidStart(H, Env, Cap, Pages) and
    H.Storage.Ready and (H.Storage.Port = 3) and (H.Storage.Sectors = 2048) and
    (H.Storage.SectorBytes = 512) and (H.DeviceCount = 2) and (H.PortFailures = 0));
  Check('перша відмова TEST UNIT READY не зупинила', Attention = 0);
  Check('накопичувачу лише дескриптори й SET_CONFIGURATION', StorageWrites = 0);
  Check('клавіатура поряд із накопичувачем', KeyReport($04));
  Check('сектор читається', SectorOk(5));
  Check('останній сектор', SectorOk(2047));
  Before := BulkDoorbells;
  Check('за межами диска не читаємо', (not WsmXhciStorageRead(H, 2048, @Sector[0])) and
    (BulkDoorbells = Before));
  Good := 0;
  for I := 1 to 600 do
    if SectorOk(I) then
      Inc(Good);
  Check('600 секторів через обертання кілець', Good = 600);
  KeyDuringRead := True;
  Check('читання під час натискання', SectorOk(9));
  KeyDuringRead := False;
  Check('клавіша, натиснута під час читання, не загубилась',
    WsmXhciHidPoll(H, R) and (R.Kind = XhciKindKeyboard) and (R.Data[2] = $1D));
  Check('і клавіатура далі чекає', KeyReport($07));
  StallData := True;
  Check('збій передачі це невдача', not WsmXhciStorageRead(H, 1, @Sector[0]));
  StallData := False;
  Before := BulkDoorbells;
  Check('після збою накопичувач не чіпаємо', (not H.Storage.Ready) and
    (not WsmXhciStorageRead(H, 1, @Sector[0])) and (BulkDoorbells = Before));
  Check('клавіатура після збою накопичувача жива', KeyReport($08));
  Check('імітація не бачила порушень', BadThings = 0);

  Reset_;
  Env.ReadStorage := True;
  Check('до phase error сектор читається', WsmXhciHidStart(H, Env, Cap, Pages) and SectorOk(3));
  PhaseError := True;
  Check('phase error не дає даних', not WsmXhciStorageRead(H, 1, @Sector[0]));
  PhaseError := False;
  Before := BulkDoorbells;
  Check('після phase error накопичувач не чіпаємо', (not H.Storage.Ready) and
    (not WsmXhciStorageRead(H, 1, @Sector[0])) and (BulkDoorbells = Before));
  Check('клавіатура після phase error жива', KeyReport($0A));

  Reset_;
  Env.ReadStorage := True;
  NoMedium := True;
  Check('без носія: не диск, клавіатура працює', WsmXhciHidStart(H, Env, Cap, Pages) and
    (not H.Storage.Ready) and (not WsmXhciStorageRead(H, 0, @Sector[0])) and KeyReport($09));

  Reset_;
  Env.ReadStorage := True;
  SectorBytes := 2048;
  Check('сектори не по 512 диском не читаємо', WsmXhciHidStart(H, Env, Cap, Pages) and
    (not WsmXhciStorageRead(H, 0, @Sector[0])));
  Env.ReadStorage := False;

  { Швидкий хаб, за ним повний хаб із повільною клавіатурою, повільна миша й накопичувач. }
  Reset_;
  HubTree(1, 3);
  Env.ReadStorage := True;
  Check('хаби: запуск', WsmXhciHidStart(H, Env, Cap, Pages));
  Check('хаби: два хаби, клавіатура, миша й накопичувач', (H.HubCount = 2) and
    (H.DeviceCount = 2) and (H.Skipped = 1) and (H.PortFailures = 0));
  A := SlotOf(10);
  Check('хаби: біти хаба в контексті слота', (A <> 0) and Slots[A].HubBit and
    (Slots[A].HubPorts = 4) and (Slots[A].Think = 2) and Slots[SlotOf(11)].HubBit and
    (Slots[SlotOf(11)].Think = 0));
  Check('хаби: маршрут клавіатури крізь два хаби', (H.Devices[0].Kind = XhciKindKeyboard) and
    (H.Devices[0].Route = $31) and (H.Devices[0].Port = 1) and (H.Devices[0].Speed = 2));
  Check('хаби: миша в другому порту хаба', (H.Devices[1].Kind = XhciKindMouse) and
    (H.Devices[1].Route = 2));
  Check('хаби: транслятор швидкого хаба для повільних', (Slots[SlotOf(4)].Tt = A or (2 shl 8))
    and (Slots[SlotOf(11)].Tt = A or (1 shl 8)));
  Check('хаби: клавіатура за повним хабом успадкувала транслятор',
    Slots[SlotOf(2)].Tt = A or (1 shl 8));
  Check('хаби: накопичувач швидкий, без транслятора', H.Storage.Ready and
    (Slots[H.Storage.Slot].Tt = 0) and (Slots[H.Storage.Slot].Route = 3) and SectorOk(11));
  Check('хаби: натискання крізь хаби', KeyFrom(0, $0B));
  Check('хаби: імітація не бачила порушень', BadThings = 0);

  { Порт, що не скидається, губить лише свій пристрій. }
  Reset_;
  HubTree(1, 3);
  NoResetPort := 2;
  Env.ReadStorage := False;
  Check('хаби: збій скидання порту', WsmXhciHidStart(H, Env, Cap, Pages) and
    (H.PortFailures = 1) and (H.DeviceCount = 1) and (H.Devices[0].Route = $31) and
    (H.Storage.Port = 1) and KeyFrom(0, $0C));
  Check('хаби: після збою порушень нема', BadThings = 0);

  Reset_;
  HubTree(2, 4);
  Env.ReadStorage := True;
  Check('хаб USB 3: запуск', WsmXhciHidStart(H, Env, Cap, Pages) and (H.HubCount = 1) and
    (H.PortFailures = 0));
  Check('хаб USB 3: задано глибину, накопичувач читається', (HubDepth = 0) and
    H.Storage.Ready and (H.Storage.Path.Speed = 4) and (Slots[H.Storage.Slot].Tt = 0) and
    SectorOk(12));
  Check('хаб USB 3: порушень нема', BadThings = 0);
  Env.ReadStorage := False;

  { Приймач ~клавіатура й миша~: обидва інтерфейси одного пристрою. }
  Reset_;
  Combo := True;
  Check('приймач: запуск', WsmXhciHidStart(H, Env, Cap, Pages));
  Check('приймач: клавіатура, його миша й окрема миша', (H.DeviceCount = 3) and
    (H.PortFailures = 0) and (H.Devices[0].Kind = XhciKindKeyboard) and
    (H.Devices[1].Kind = XhciKindMouse) and (H.Devices[1].Slot = H.Devices[0].Slot) and
    (H.Devices[0].Dci = 3) and (H.Devices[1].Dci = 5) and (H.Devices[2].Port = 4));
  Check('приймач: SET_IDLE 0 лише клавіатурі', (Slots[H.Devices[0].Slot].Idles = 1) and
    (Slots[H.Devices[2].Slot].Idles = 0));
  Check('приймач: клавіша', KeyFrom(0, $0D));
  Check('приймач: рух миші з другого інтерфейсу',
    Inject2(H.Devices[1].Slot, [0, 7, $FE], 1) and WsmXhciHidPoll(H, R) and
    (R.Kind = XhciKindMouse) and (R.Data[1] = 7) and (R.Data[2] = $FE));
  Check('приймач: збій миші не чіпає клавіатуру',
    Inject2(H.Devices[1].Slot, [0, 0, 0], 6) and (not WsmXhciHidPoll(H, R)) and
    (not H.Devices[1].Alive) and H.Devices[0].Alive and KeyFrom(0, $0E));
  Check('приймач: порушень нема', BadThings = 0);

  Reset_;
  Combo := True;
  StallIdle := True;
  Check('відмова SET_IDLE не рахується', WsmXhciHidStart(H, Env, Cap, Pages) and
    (H.DeviceCount = 3) and (H.PortFailures = 0) and KeyFrom(0, $0F));
  Check('відмова SET_IDLE: порушень нема', BadThings = 0);

  { Гаряче підключення. Спершу події про вже налаштовані порти: вони нічого не міняють. }
  Reset_;
  Check('гаряче: запуск', WsmXhciHidStart(H, Env, Cap, Pages) and (H.DeviceCount = 2));
  Before := DisabledSlots;
  PortEvent(2);
  PortEvent(4);
  Check('гаряче: стартові події порту нічого не чіпають', (not WsmXhciHidPoll(H, R)) and
    (not WsmXhciHidPoll(H, R)) and (H.DeviceCount = 2) and (H.Plugged = 0) and
    (H.Unplugged = 0) and (DisabledSlots = Before));

  { Вийняли клавіатуру з натиснутою клавішею. }
  Check('гаряче: клавіша натиснута', KeyFrom(0, $04));
  A := H.Devices[0].Slot;
  Inject(A, [0, 0, 0, 0, 0, 0, 0, 0], 4);   { помилка обміну, яку дає виймання }
  Unplug(2);
  Check('гаряче: вийняту клавіатуру відпущено порожнім звітом',
    Polled(XhciKindKeyboard) and (R.Length = 8) and Zeroes);
  Check('гаряче: вийняту прибрано, миша лишилась', (H.DeviceCount = 1) and
    (H.Devices[0].Kind = XhciKindMouse) and (H.Unplugged = 1) and (H.ChangedPort = 2) and
    (H.TransferErrors = 0));
  Check('гаряче: слот вийнятої звільнено', (DisabledSlots = Before + 1) and
    (not Slots[A].Used) and (PQWord(Virt(DcbaapLo + A * 8))^ = 0));
  Check('гаряче: миша працює далі', Inject(H.Devices[0].Slot, [0, 5, 6], 1) and
    Polled(XhciKindMouse) and (R.Data[1] = 5));

  Plug(2, 3);
  WsmXhciHidPoll(H, R);
  Check('гаряче: вставлену назад налаштовано', (H.DeviceCount = 2) and (H.Plugged = 1) and
    (H.Devices[1].Kind = XhciKindKeyboard) and (H.Devices[1].Port = 2) and
    H.Devices[1].Alive);
  Check('гаряче: і вона друкує', KeyFrom(1, $05));

  { Багато разів поспіль: слоти й набори сторінок мають повертатися. }
  Good := 0;
  for I := 1 to 3 * XhciDeviceSets do
  begin
    Unplug(4);
    if not Polled(XhciKindMouse) then
      Break;
    Plug(4, 1);
    WsmXhciHidPoll(H, R);
    if (H.DeviceCount <> 2) or (H.Devices[1].Kind <> XhciKindMouse) then
      Break;
    Inc(Good);
  end;
  Check('гаряче: тридцять виймань поспіль нічого не витікає', (Good = 3 * XhciDeviceSets) and
    (H.PortFailures = 0) and KeyFrom(0, $06) and
    Inject(H.Devices[1].Slot, [1, 0, 0], 1) and Polled(XhciKindMouse) and (R.Data[0] = 1));

  { Порожній порт, у який уперше вставляють приймач. }
  Reset_;
  Ports[2] := $200;
  Ports[4] := $200;
  Check('гаряче: запуск без клавіатури й миші', WsmXhciHidStart(H, Env, Cap, Pages) and
    (H.DeviceCount = 0));
  Combo := True;
  Plug(2, 3);
  WsmXhciHidPoll(H, R);
  Check('гаряче: вставлений приймач дає обидва інтерфейси', (H.DeviceCount = 2) and
    KeyFrom(0, $07) and Inject2(H.Devices[1].Slot, [0, 2, 0], 1) and
    Polled(XhciKindMouse));
  Unplug(2);
  Check('гаряче: вийнятий приймач відпускає і клавіші, і кнопки',
    Polled(XhciKindKeyboard) and Zeroes and Polled(XhciKindMouse) and (R.Length = 3) and
    Zeroes and (H.DeviceCount = 0) and (not WsmXhciHidPoll(H, R)));
  Check('гаряче: порушень нема', BadThings = 0);

  { Хаб із пристроями за ним вийняли цілим і вставили назад. }
  Reset_;
  HubTree(1, 3);
  Check('гаряче хаб: запуск', WsmXhciHidStart(H, Env, Cap, Pages) and (H.HubCount = 2) and
    (H.DeviceCount = 2));
  Before := DisabledSlots;
  Unplug(1);
  WsmXhciHidPoll(H, R);
  Check('гаряче хаб: прибрано все дерево', (H.HubCount = 0) and (H.DeviceCount = 0) and
    (not H.Storage.Ready) and (DisabledSlots >= Before + 4) and
    (not WsmXhciStorageRead(H, 0, @Sector[0])));
  while WsmXhciHidPoll(H, R) do;
  FillChar(Powered, SizeOf(Powered), 0);
  FillChar(PortOn, SizeOf(PortOn), 0);
  FillChar(PortReset, SizeOf(PortReset), 0);
  FillChar(Settled, SizeOf(Settled), 0);
  Plug(1, 3);
  WsmXhciHidPoll(H, R);
  Check('гаряче хаб: вставлений назад обходиться знову', (H.HubCount = 2) and
    (H.DeviceCount = 2) and KeyFrom(0, $08));

  WriteLn('wsm_xhci_hid: checks=', Checks, ' failures=', Failures);
  if Failures > 0 then
    Halt(1);
end.
