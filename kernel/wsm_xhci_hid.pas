{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6 (#1329): функціональний xHCI для HID-клавіатури й миші у Boot Protocol.

  Що є: зупинка й скидання контролера, кільця команд і подій, скидання портів,
  USB-хаби (живлення й скидання їхніх портів, маршрут і транслятор у контексті слота),
  слот і адреса пристрою, дескриптори, SET_CONFIGURATION, SET_PROTOCOL і SET_IDLE,
  interrupt IN ендпоінт і приймання звітів опитуванням. Перед скиданням
  контролер забирається від BIOS (USB Legacy Support, xHCI 4.22.1 і 7.1).

  Гаряче підключення в кореневих портах: подія зміни порту позначає порт, а
  WsmXhciHidPoll звільняє слоти вийнятого й налаштовує вставлене. Вийнята
  клавіатура чи миша спершу віддає порожній звіт, щоб клавіші й кнопки не
  лишилися натиснутими.

  Чого нема (межі, а не вади):
    * переривань xHCI: кільце подій опитується з головного циклу;
    * гарячого підключення за хабом: порти хаба оглядаються, коли вмикається сам хаб;
    * накопичувача, вставленого після запуску: вийнятий перестає читатися, новий не з'являється;
    * власного стану на кожну клавіатуру: дві, натиснуті водночас, ділять один стан у ядрі;
    * відновлення після stall: ендпоінт із помилкою більше не опитується.

  Модуль не знає ні про PCI, ні про таблиці сторінок: MMIO і DMA-сторінки дає
  викликач, тому все перевіряється на хості з імітацією контролера.
  Специфікація: xHCI 1.2, розділи 4 (операції), 5 (регістри), 6 (структури).
}
{$mode fpc}{$H-}{$J-}{$Q-}{$R-}{$CODEPAGE UTF8}
unit wsm_xhci_hid;

interface

uses
  wsm_xhci;

const
  XhciMaxHid = 6;            { скільки boot-інтерфейсів обслуговуємо; приймач ~клавіатура й
                               миша~ це два }
  XhciMaxHubs = 4;           { скільки USB-хабів оглядаємо }
  XhciMaxHubPorts = 15;      { стільки вміщає один рівень маршруту }
  XhciMaxDepth = 5;          { стільки хабів поспіль дозволяє маршрут (USB 3.x 8.9) }
  XhciMaxSlots = 16;         { CONFIG.MaxSlotsEn }
  XhciMaxScratch = 128;      { сторінок scratchpad, не більше: справжні контролери просять десятки }
  XhciPagesPerHid = 4;       { контекст пристрою, кільце EP0, кільце INT, буфер }
  XhciFixedPages = 6;        { DCBAA, команди, події, ERST, масив scratchpad, вхідний контекст }
  XhciStoragePages = 5;      { контекст, EP0, bulk OUT, bulk IN, буфер }
  { Набір із XhciPagesPerHid сторінок дістає кожен налаштований пристрій і кожен хаб. }
  XhciDeviceSets = XhciMaxHid + XhciMaxHubs;
  XhciHidPages = XhciFixedPages + XhciMaxScratch + XhciPagesPerHid * XhciDeviceSets +
    XhciStoragePages;
  XhciRingTrbs = 256;        { сторінка: 256 TRB, останній у кільці виробника це Link }
  XhciReportMax = 8;

  XhciKindKeyboard = 1;
  XhciKindMouse = 2;

type
  TXhciPage = record
    Virt: PByte;
    Phys: QWord;
  end;
  TXhciPages = array[0..XhciHidPages - 1] of TXhciPage;

  TXhciMmioWrite = function(Context: Pointer; Physical: QWord; Width: Byte;
    Value: LongWord): Boolean; cdecl;

  { Пауза. Емулятор відповідає миттєво, залізо за мілісекунди: без пауз
    очікування лічили б лише швидкість процесора. }
  TXhciStall = procedure(Context: Pointer; Microseconds: LongWord); cdecl;

  { Чим скінчилося передавання від BIOS. }
  TXhciLegacy = (
    xlNone,          { контролер не має USB Legacy Support }
    xlFree,          { BIOS ним не володів }
    xlReleased,      { BIOS віддав на прохання }
    xlForced         { BIOS не відпустив за відведений час, забрано силоміць }
  );

  TXhciHidEnv = record
    Context: Pointer;
    MmioRead: TXhciMmioRead;
    MmioWrite: TXhciMmioWrite;
    Fence: TXhciFence;
    PollBudget: LongWord;    { опитувань до таймауту; між ними пауза PauseUs, якщо є Stall }
    Stall: TXhciStall;       { необов'язковий }
    ReadStorage: Boolean;    { читати USB-накопичувач; інакше лише дескриптори }
  end;

  TXhciHidError = (
    xhNone,
    xhBadArgument,
    xhMmio,
    xhNotReady,       { USBSTS.CNR не згас }
    xhHaltTimeout,
    xhResetTimeout,
    xhPageSize,       { контролер не приймає 4К }
    xhScratchpad,     { просить більше сторінок, ніж є }
    xhRunTimeout,
    xhCommandTimeout,
    xhCommandFailed,
    xhTransferTimeout,
    xhTransferFailed,
    xhPortReset,
    xhBadDescriptor,
    xhHandoff        { список BIOS не прочитано: контролер не чіпаємо }
  );

  TXhciRing = record
    Page: TXhciPage;
    Index: LongWord;
    Cycle: LongWord;
  end;

  { Де пристрій: кореневий порт і дорога крізь хаби (xHCI 8.9). Транслятор (TtSlot, TtPort) це
    швидкий хаб, за яким стоїть повільний пристрій (USB 2.0 11.14). }
  TXhciPath = record
    RootPort: Byte;
    Speed: Byte;
    Depth: Byte;             { 0: прямо в кореневому порту }
    Route: LongWord;         { по 4 біти на кожен хаб дорогою }
    TtSlot, TtPort: Byte;
    Hub: Byte;               { індекс хаба, у порт якого ввімкнено (коли Depth > 0) }
    HubPort: Byte;
  end;

  TXhciHub = record
    Slot: Byte;
    Ports: Byte;
    Path: TXhciPath;
    Ring: TXhciRing;         { кільце EP0: потрібне, доки налаштовуються пристрої за хабом }
    Buffer: TXhciPage;
    PageSet: Byte;           { який набір сторінок зайнятий }
  end;

  TXhciHidDevice = record
    Kind: Byte;              { XhciKindKeyboard / XhciKindMouse }
    Slot: Byte;
    Port: Byte;
    Speed: Byte;
    Route: LongWord;         { 0: прямо в кореневому порту }
    Dci: Byte;               { номер interrupt IN у контексті пристрою }
    RequestBytes: Word;
    Ring: TXhciRing;         { кільце interrupt IN }
    Buffer: TXhciPage;
    Alive: Boolean;
    PageSet: Byte;           { який набір сторінок зайнятий }
  end;

  { USB-накопичувач (Bulk-Only, SCSI). Лише читання. }
  TXhciStorage = record
    Port: Byte;              { кореневий порт; 0: накопичувача нема }
    Path: TXhciPath;
    Slot: Byte;
    DciIn, DciOut: Byte;
    Ready: Boolean;          { місткість і нульовий сектор прочитано }
    Sectors: QWord;
    SectorBytes: LongWord;
    BootSignature: Boolean;  { нульовий сектор закінчується на 55 AA }
    Tag: LongWord;
    RingIn, RingOut: TXhciRing;
    Buffer: TXhciPage;
  end;

  TXhciTrb = record
    Lo, Hi, Status, Control: LongWord;
  end;

  TXhciHid = record
    Env: TXhciHidEnv;
    Cap: TXhciController;
    Pages: TXhciPages;
    Command: TXhciRing;
    Event: TXhciRing;
    Ep0: TXhciRing;          { кільце EP0 пристрою, який зараз налаштовується }
    DeviceCount: LongInt;
    Devices: array[0..XhciMaxHid - 1] of TXhciHidDevice;
    Storage: TXhciStorage;
    HubCount: LongInt;
    Hubs: array[0..XhciMaxHubs - 1] of TXhciHub;
    SetMask: LongWord;       { біт на зайнятий набір сторінок пристрою чи хаба }
    PortDirty: set of Byte;  { кореневі порти, про які прийшла подія зміни }
    ReleaseKeyboard: Boolean; { вийняли: треба віддати порожній звіт }
    ReleaseMouse: Boolean;
    Plugged, Unplugged: LongInt;  { скільки разів після старту щось вставили й вийняли }
    ChangedPort: Byte;       { порт останньої такої зміни }
    { Звіти клавіатури й миші, що прийшли, поки чекали на накопичувач. На пристрій у польоті
      лише один запит, тож більше їх не буде. }
    Deferred: array[0..XhciMaxHid - 1] of TXhciTrb;
    DeferredCount: LongInt;
    Skipped: LongInt;        { пристрої на портах, які не є boot HID }
    PortFailures: LongInt;   { порти з пристроєм, який не вдалося налаштувати }
    TransferErrors: LongInt; { помилки interrupt IN після старту }
    LastError: TXhciHidError;
    LastCompletion: Byte;    { код завершення xHCI останньої відмови }
    Running: Boolean;
    Legacy: TXhciLegacy;
    Touched: Boolean;        { драйвер уже писав у контролер }
  end;

  TXhciReport = record
    Kind: Byte;
    Length: Byte;
    Data: array[0..XhciReportMax - 1] of Byte;
  end;

{ Запускає контролер, огляданий WsmXhciInventory, і налаштовує boot HID на портах.
  Pages: XhciHidPages обнулених 4К-сторінок із доведеними фізичними адресами.
  True, якщо контролер працює (пристроїв може бути й нуль). }
function WsmXhciHidStart(var H: TXhciHid; const Env: TXhciHidEnv;
  const Controller: TXhciController; const Pages: TXhciPages): Boolean;

{ Один звіт, якщо він прийшов. Не чекає: порожнє кільце подій це False. }
function WsmXhciHidPoll(var H: TXhciHid; var Report: TXhciReport): Boolean;

{ Читає один сектор (512 байтів) накопичувача в Dest. False, якщо накопичувача нема, сектор
  за межами чи читання не вдалося. Нічого не пише. }
function WsmXhciStorageRead(var H: TXhciHid; Lba: QWord; Dest: PByte): Boolean;

{ Скільки байт MMIO треба відобразити від BAR, щоб дістати всі регістри. }
function WsmXhciHidMapBytes(const Controller: TXhciController): QWord;

implementation

const
  { Операційні регістри (від Base + CAPLENGTH). }
  OpUsbCmd = $00;
  OpUsbSts = $04;
  OpPageSize = $08;
  OpCrcr = $18;
  OpDcbaap = $30;
  OpConfig = $38;
  OpPorts = $400;

  CmdRun = $00000001;
  CmdReset = $00000002;
  StsHalted = $00000001;
  StsNotReady = $00000800;

  PortConnected = $00000001;
  PortEnabled = $00000002;
  PortResetBit = $00000010;
  PortPower = $00000200;
  PortResetChange = $00200000;
  PortChanges = $00FE0000;
  { Біти PORTSC, які можна безпечно записати назад: RO і RWS. Решта це RW1C
    (зокрема PED: одиниця вимикає порт) і RW1S. }
  PortNeutral = LongWord($4E00FFE9);

  { Регістри переривача 0 (від Base + RTSOFF). }
  RtErstSz = $28;
  RtErstBa = $30;
  RtErdp = $38;
  ErdpBusy = $08;

  TrbNormal = 1;
  TrbSetup = 2;
  TrbData = 3;
  TrbStatus = 4;
  TrbLink = 6;
  TrbEnableSlot = 9;
  TrbDisableSlot = 10;
  TrbAddressDevice = 11;
  TrbConfigureEndpoint = 12;
  TrbEvaluateContext = 13;
  TrbTransferEvent = 32;
  TrbCommandEvent = 33;
  TrbPortEvent = 34;

  PortConnectChange = $00020000;
  PlugSettleMs = 100;          { брязкіт контактів після вставляння }

  TrbCycle = $00000001;
  TrbToggle = $00000002;
  TrbShortPacket = $00000004;
  TrbInterrupt = $00000020;
  TrbImmediate = $00000040;
  TrbDirIn = $00010000;

  CcSuccess = 1;
  CcShortPacket = 13;

  PauseUs = 100;
  { USB Legacy Support (xHCI 7.1). }
  ExtCapLimit = 64;
  ExtCapLegacy = 1;
  LegacyBiosOwned = $00010000;
  LegacyOsOwned = $01000000;
  LegacySmiKeep = $000E1FEE;    { USBLEGCTLSTS: зберігаємо лише RsvdP, усі дозволи SMI гасимо }
  LegacySmiClear = LongWord($E0000000);   { RW1C: скинути зафіксовані події }

  SpeedFull = 1;
  SpeedLow = 2;
  SpeedHigh = 3;
  SpeedSuper = 4;

  DeviceClassHub = 9;
  { Запити класу хаба (USB 2.0 11.24, USB 3.x 10.16). }
  HubReqGetStatus = 0;
  HubReqClearFeature = 1;
  HubReqSetFeature = 3;
  HubReqGetDescriptor = 6;
  HubReqSetDepth = 12;
  HubPortResetFeature = 4;
  HubPortPowerFeature = 8;
  HubCPortConnection = 16;
  HubCPortReset = 20;
  HubStatusConnected = $0001;
  HubStatusEnabled = $0002;
  HubStatusLowSpeed = $0200;
  HubStatusHighSpeed = $0400;
  HubChangeReset = $0010;
  HubResetPolls = 50;          { по 10 мс }

  { Індекси сторінок. }
  PgDcbaa = 0;
  PgCommand = 1;
  PgEvent = 2;
  PgErst = 3;
  PgScratchList = 4;
  PgInput = 5;
  PgScratch = XhciFixedPages;
  PgDevices = XhciFixedPages + XhciMaxScratch;

type
  TBootIface = record
    Kind, Iface, Address, BInterval: Byte;
    MaxPacket: Word;
  end;
  TBootList = array[0..XhciMaxHid - 1] of TBootIface;

  PDWords = ^TDWords;
  TDWords = array[0..1023] of LongWord;

  TTrb = TXhciTrb;

function WsmXhciHidMapBytes(const Controller: TXhciController): QWord;
var
  A, B: QWord;
begin
  { Порти, регістри переривача 0, дзвінки, розширені можливості. }
  WsmXhciHidMapBytes := QWord(Controller.CapLength) + OpPorts + QWord(Controller.MaxPorts) * 16;
  A := QWord(Controller.Rtsoff) + $40;
  B := QWord(Controller.Dboff) + (QWord(Controller.MaxSlots) + 1) * 4;
  if A > WsmXhciHidMapBytes then
    WsmXhciHidMapBytes := A;
  if B > WsmXhciHidMapBytes then
    WsmXhciHidMapBytes := B;
  { Ланцюжок розширених можливостей починається тут; сторінки досить. }
  A := QWord(Controller.HccParams1 shr 16) * 4;
  if (A <> 0) and (A + 4096 > WsmXhciHidMapBytes) then
    WsmXhciHidMapBytes := A + 4096;
end;

procedure ZeroPage(const Page: TXhciPage);
begin
  FillChar(Page.Virt^, 4096, 0);
end;

procedure Fence(var H: TXhciHid);
begin
  if Assigned(H.Env.Fence) then
    H.Env.Fence(H.Env.Context);
end;

function Fail(var H: TXhciHid; Error: TXhciHidError): Boolean;
begin
  H.LastError := Error;
  Fail := False;
end;

function Rd(var H: TXhciHid; Offset: QWord; var Value: LongWord): Boolean;
begin
  Value := 0;
  Rd := H.Env.MmioRead(H.Env.Context, H.Cap.Base + Offset, 4, Value);
end;

function Wr(var H: TXhciHid; Offset: QWord; Value: LongWord): Boolean;
begin
  Wr := H.Env.MmioWrite(H.Env.Context, H.Cap.Base + Offset, 4, Value);
end;

function RdOp(var H: TXhciHid; Offset: LongWord; var Value: LongWord): Boolean;
begin
  RdOp := Rd(H, QWord(H.Cap.CapLength) + Offset, Value);
end;

function WrOp(var H: TXhciHid; Offset, Value: LongWord): Boolean;
begin
  WrOp := Wr(H, QWord(H.Cap.CapLength) + Offset, Value);
end;

{ 64-бітні регістри пишуться двома половинами: спершу молодша. }
function WrOp64(var H: TXhciHid; Offset: LongWord; Value: QWord): Boolean;
begin
  WrOp64 := WrOp(H, Offset, LongWord(Value and $FFFFFFFF)) and
    WrOp(H, Offset + 4, LongWord(Value shr 32));
end;

function WrRt64(var H: TXhciHid; Offset: LongWord; Value: QWord): Boolean;
begin
  WrRt64 := Wr(H, QWord(H.Cap.Rtsoff) + Offset, LongWord(Value and $FFFFFFFF)) and
    Wr(H, QWord(H.Cap.Rtsoff) + Offset + 4, LongWord(Value shr 32));
end;

procedure Pause(var H: TXhciHid);
begin
  if Assigned(H.Env.Stall) then
    H.Env.Stall(H.Env.Context, PauseUs);
end;

{ Обов'язкові за стандартом витримки (USB 2.0 7.1.7): без Stall їх нема. }
procedure DelayMs(var H: TXhciHid; Ms: LongWord);
var
  I: LongWord;
begin
  if Assigned(H.Env.Stall) then
    for I := 1 to Ms do
      H.Env.Stall(H.Env.Context, 1000);
end;

{ Чекає, доки (регістр and Mask) = Want. }
function WaitOp(var H: TXhciHid; Offset, Mask, Want: LongWord): Boolean;
var
  I, V: LongWord;
begin
  I := 0;
  repeat
    if not RdOp(H, Offset, V) then
      Exit(False);
    if (V and Mask) = Want then
      Exit(True);
    Pause(H);
    Inc(I);
  until I >= H.Env.PollBudget;
  WaitOp := False;
end;

procedure RingInit(var Ring: TXhciRing; const Page: TXhciPage);
begin
  Ring.Page := Page;
  Ring.Index := 0;
  Ring.Cycle := 1;
  ZeroPage(Page);
end;

{ Додає TRB у кільце виробника. Біт циклу пишеться останнім: до того
  контролер вважає комірку порожньою. }
procedure RingPut(var H: TXhciHid; var Ring: TXhciRing; Lo, Hi, Status, Control: LongWord);
var
  P: PDWords;
  Link: LongWord;
begin
  P := PDWords(Ring.Page.Virt + Ring.Index * 16);
  P^[0] := Lo;
  P^[1] := Hi;
  P^[2] := Status;
  Fence(H);
  P^[3] := (Control and not LongWord(TrbCycle)) or Ring.Cycle;
  Inc(Ring.Index);
  if Ring.Index = XhciRingTrbs - 1 then
  begin
    P := PDWords(Ring.Page.Virt + Ring.Index * 16);
    P^[0] := LongWord(Ring.Page.Phys and $FFFFFFFF);
    P^[1] := LongWord(Ring.Page.Phys shr 32);
    P^[2] := 0;
    Link := (LongWord(TrbLink) shl 10) or TrbToggle or Ring.Cycle;
    Fence(H);
    P^[3] := Link;
    Ring.Index := 0;
    Ring.Cycle := Ring.Cycle xor 1;
  end;
  Fence(H);
end;

function Doorbell(var H: TXhciHid; Slot, Target: LongWord): Boolean;
begin
  Fence(H);
  Doorbell := Wr(H, QWord(H.Cap.Dboff) + Slot * 4, Target);
end;

{ Бере одну подію з кільця, якщо вона є, і повідомляє контролеру нову позицію. }
function NextEvent(var H: TXhciHid; var Trb: TTrb): Boolean;
var
  P: PDWords;
begin
  Fence(H);
  P := PDWords(H.Event.Page.Virt + H.Event.Index * 16);
  Trb.Control := P^[3];
  if (Trb.Control and TrbCycle) <> H.Event.Cycle then
    Exit(False);
  Fence(H);
  Trb.Lo := P^[0];
  Trb.Hi := P^[1];
  Trb.Status := P^[2];
  Inc(H.Event.Index);
  if H.Event.Index = XhciRingTrbs then
  begin
    H.Event.Index := 0;
    H.Event.Cycle := H.Event.Cycle xor 1;
  end;
  WrRt64(H, RtErdp, (H.Event.Page.Phys + QWord(H.Event.Index) * 16) or ErdpBusy);
  { Зміну порту запам'ятовуємо тут: подію міг з'їсти будь-хто, хто чекав своєї. Старший байт
    першого слова це номер порту. }
  if ((Trb.Control shr 10) and $3F) = TrbPortEvent then
    Include(H.PortDirty, Byte(Trb.Lo shr 24));
  NextEvent := True;
end;

function TrbType(const Trb: TTrb): LongWord;
begin
  TrbType := (Trb.Control shr 10) and $3F;
end;

{ Подія клавіатури чи миші, поки чекаємо іншу передачу: відкласти для WsmXhciHidPoll, а не
  загубити, інакше на цей пристрій більше не попросять звіту. }
procedure DeferReport(var H: TXhciHid; const Trb: TTrb);
var
  I: LongInt;
begin
  if H.DeferredCount >= XhciMaxHid then
    Exit;
  for I := 0 to H.DeviceCount - 1 do
    if (H.Devices[I].Slot = (Trb.Control shr 24)) and
       (H.Devices[I].Dci = ((Trb.Control shr 16) and $1F)) then
    begin
      H.Deferred[H.DeferredCount] := Trb;
      Inc(H.DeferredCount);
      Exit;
    end;
end;

{ Чекає відповідь саме на свій запит: для команди за адресою її TRB, для
  передачі за слотом і ендпоінтом. Інші події (зміни портів, запізнілі відповіді після
  таймауту) пропускає, щоб чужу не зарахувати собі. }
function WaitEvent(var H: TXhciHid; Kind: LongWord; CommandTrb: QWord; Slot, Dci: LongWord;
  var Trb: TTrb): Boolean;
var
  I: LongWord;
begin
  I := 0;
  repeat
    if NextEvent(H, Trb) then
    begin
      if TrbType(Trb) = Kind then
        if Kind = TrbCommandEvent then
        begin
          if (Trb.Lo = LongWord(CommandTrb and $FFFFFFFF)) and
             (Trb.Hi = LongWord(CommandTrb shr 32)) then
            Exit(True);
        end
        else if ((Trb.Control shr 24) = Slot) and (((Trb.Control shr 16) and $1F) = Dci) then
          Exit(True)
        else
          DeferReport(H, Trb);
    end
    else
      Pause(H);
    Inc(I);
  until I >= H.Env.PollBudget;
  WaitEvent := False;
end;

function Command(var H: TXhciHid; Kind: LongWord; Pointer_: QWord; Slot: LongWord;
  var SlotOut: LongWord): Boolean;
var
  Trb: TTrb;
  At_: QWord;
begin
  SlotOut := 0;
  At_ := H.Command.Page.Phys + QWord(H.Command.Index) * 16;
  RingPut(H, H.Command, LongWord(Pointer_ and $FFFFFFFF), LongWord(Pointer_ shr 32), 0,
    (Kind shl 10) or (Slot shl 24));
  if not Doorbell(H, 0, 0) then
    Exit(Fail(H, xhMmio));
  if not WaitEvent(H, TrbCommandEvent, At_, 0, 0, Trb) then
    Exit(Fail(H, xhCommandTimeout));
  H.LastCompletion := Byte(Trb.Status shr 24);
  if H.LastCompletion <> CcSuccess then
    Exit(Fail(H, xhCommandFailed));
  SlotOut := Trb.Control shr 24;
  Command := True;
end;

{ Керівна передача по EP0. Length = 0 це запит без стадії даних. }
function ControlTransfer(var H: TXhciHid; Slot: LongWord; const Buffer: TXhciPage;
  RequestType, Request: Byte; Value, Index, Length_: Word): Boolean;
var
  Trb: TTrb;
  Trt, Status: LongWord;
  DirIn: Boolean;
  Ring: ^TXhciRing;
  I: LongInt;
begin
  Ring := @H.Ep0;
  for I := 0 to H.HubCount - 1 do
    if H.Hubs[I].Slot = Slot then
      Ring := @H.Hubs[I].Ring;
  DirIn := (RequestType and $80) <> 0;
  if Length_ = 0 then
    Trt := 0
  else if DirIn then
    Trt := 3
  else
    Trt := 2;
  RingPut(H, Ring^,
    LongWord(RequestType) or (LongWord(Request) shl 8) or (LongWord(Value) shl 16),
    LongWord(Index) or (LongWord(Length_) shl 16),
    8, (LongWord(TrbSetup) shl 10) or TrbImmediate or (Trt shl 16));
  if Length_ > 0 then
  begin
    Status := (LongWord(TrbData) shl 10);
    if DirIn then
      Status := Status or TrbDirIn;
    RingPut(H, Ring^, LongWord(Buffer.Phys and $FFFFFFFF), LongWord(Buffer.Phys shr 32),
      Length_, Status);
  end;
  { Стадія статусу йде назустріч даним; без даних вона вхідна. }
  Status := (LongWord(TrbStatus) shl 10) or TrbInterrupt;
  if (Length_ = 0) or (not DirIn) then
    Status := Status or TrbDirIn;
  RingPut(H, Ring^, 0, 0, 0, Status);
  if not Doorbell(H, Slot, 1) then
    Exit(Fail(H, xhMmio));
  if not WaitEvent(H, TrbTransferEvent, 0, Slot, 1, Trb) then
    Exit(Fail(H, xhTransferTimeout));
  H.LastCompletion := Byte(Trb.Status shr 24);
  if (H.LastCompletion <> CcSuccess) and (H.LastCompletion <> CcShortPacket) then
    Exit(Fail(H, xhTransferFailed));
  ControlTransfer := True;
end;

{ Слово контексту: Index 0 це вхідний керівний контекст (лише у вхідному). }
function Context(var H: TXhciHid; const Page: TXhciPage; Index: LongWord): PDWords;
var
  Size: LongWord;
begin
  Size := 32;
  if H.Cap.ContextSize64 then
    Size := 64;
  Context := PDWords(Page.Virt + Index * Size);
end;

procedure FillEndpoint(P: PDWords; EpType, MaxPacket, Interval, AvgLength, Esit: LongWord;
  const Ring: TXhciRing);
var
  Dequeue: QWord;
begin
  Dequeue := Ring.Page.Phys + QWord(Ring.Index) * 16;
  P^[0] := Interval shl 16;
  P^[1] := (3 shl 1) or (EpType shl 3) or (MaxPacket shl 16);
  P^[2] := LongWord(Dequeue and $FFFFFFFF) or Ring.Cycle;
  P^[3] := LongWord(Dequeue shr 32);
  P^[4] := AvgLength or (Esit shl 16);
end;

{ bInterval ендпоінта в показник xHCI (період 125 мкс * 2^Interval). }
function EndpointInterval(Speed: Byte; BInterval: LongWord): LongWord;
var
  V: LongWord;
begin
  if BInterval = 0 then
    BInterval := 1;
  if (Speed = SpeedFull) or (Speed = SpeedLow) then
  begin
    EndpointInterval := 3;
    V := BInterval;
    while (V > 1) and (EndpointInterval < 10) do
    begin
      V := V shr 1;
      Inc(EndpointInterval);
    end;
  end
  else
  begin
    EndpointInterval := BInterval - 1;
    if EndpointInterval > 15 then
      EndpointInterval := 15;
  end;
end;

{ Скидання порту. USB3-порт уже ввімкнений після підключення. }
function ResetPort(var H: TXhciHid; Port: LongWord; var Speed: Byte): Boolean;
var
  Offset, V, I: LongWord;
begin
  Speed := 0;
  Offset := OpPorts + (Port - 1) * 16;
  if not RdOp(H, Offset, V) then
    Exit(Fail(H, xhMmio));
  if (V and PortEnabled) = 0 then
  begin
    if not WrOp(H, Offset, (V and PortNeutral) or PortResetBit) then
      Exit(Fail(H, xhMmio));
    I := 0;
    repeat
      if not RdOp(H, Offset, V) then
        Exit(Fail(H, xhMmio));
      if (V and PortResetChange) = 0 then
        Pause(H);
      Inc(I);
    until ((V and PortResetChange) <> 0) or (I >= H.Env.PollBudget);
    if (V and PortResetChange) = 0 then
      Exit(Fail(H, xhPortReset));
  end;
  WrOp(H, Offset, (V and PortNeutral) or (V and PortChanges));
  if not RdOp(H, Offset, V) then
    Exit(Fail(H, xhMmio));
  if (V and PortEnabled) = 0 then
    Exit(Fail(H, xhPortReset));
  Speed := Byte((V shr 10) and $F);
  DelayMs(H, 10);   { відновлення пристрою після скидання }
  ResetPort := True;
end;

{ Усі boot-інтерфейси з interrupt IN: у приймача клавіатури з мишею їх два. Повертає, скільки
  знайдено, не більше XhciMaxHid. }
function FindBootInterfaces(P: PByte; Total: LongWord; var List: TBootList): LongInt;
var
  Off, Len, DescType: LongWord;
  Current, Iface, Address: Byte;
  MaxPacket: Word;
  I: LongInt;
  Taken: Boolean;
begin
  FindBootInterfaces := 0;
  FillChar(List, SizeOf(List), 0);
  Current := 0;
  Iface := 0;
  Off := 0;
  while (Off + 2 <= Total) and (FindBootInterfaces < XhciMaxHid) do
  begin
    Len := P[Off];
    DescType := P[Off + 1];
    if (Len < 2) or (Off + Len > Total) then
      Exit;
    if (DescType = 4) and (Len >= 9) then
    begin
      Current := 0;
      if (P[Off + 3] = 0) and (P[Off + 5] = 3) and (P[Off + 6] = 1) and
         ((P[Off + 7] = XhciKindKeyboard) or (P[Off + 7] = XhciKindMouse)) then
      begin
        Current := P[Off + 7];
        Iface := P[Off + 2];
      end;
    end
    else if (DescType = 5) and (Len >= 7) and (Current <> 0) and
      ((P[Off + 2] and $80) <> 0) and ((P[Off + 3] and 3) = 3) then
    begin
      Address := P[Off + 2];
      MaxPacket := (Word(P[Off + 4]) or (Word(P[Off + 5]) shl 8)) and $7FF;
      { Двом інтерфейсам один ендпоінт не належить: зіпсований дескриптор. }
      Taken := False;
      for I := 0 to FindBootInterfaces - 1 do
        if (List[I].Address and $0F) = (Address and $0F) then
          Taken := True;
      if (MaxPacket > 0) and ((Address and $0F) <> 0) and (not Taken) then
      begin
        List[FindBootInterfaces].Kind := Current;
        List[FindBootInterfaces].Iface := Iface;
        List[FindBootInterfaces].Address := Address;
        List[FindBootInterfaces].MaxPacket := MaxPacket;
        List[FindBootInterfaces].BInterval := P[Off + 6];
        Inc(FindBootInterfaces);
        Current := 0;
      end;
    end;
    Inc(Off, Len);
  end;
end;

{ Інтерфейс накопичувача: клас 8, підклас 6 (SCSI), протокол $50 (Bulk-Only)
  і пара bulk-ендпоінтів. }
function FindStorageInterface(P: PByte; Total: LongWord; var AddrIn, AddrOut: Byte;
  var PacketIn, PacketOut: Word): Boolean;
var
  Off, Len: LongWord;
  Ours: Boolean;
begin
  FindStorageInterface := False;
  AddrIn := 0;
  AddrOut := 0;
  PacketIn := 0;
  PacketOut := 0;
  Ours := False;
  Off := 0;
  while Off + 2 <= Total do
  begin
    Len := P[Off];
    if (Len < 2) or (Off + Len > Total) then
      Exit;
    if (P[Off + 1] = 4) and (Len >= 9) then
      Ours := (P[Off + 3] = 0) and (P[Off + 5] = 8) and (P[Off + 6] = 6) and
        (P[Off + 7] = $50)
    else if Ours and (P[Off + 1] = 5) and (Len >= 7) and ((P[Off + 3] and 3) = 2) then
    begin
      if (P[Off + 2] and $80) <> 0 then
      begin
        AddrIn := P[Off + 2];
        PacketIn := (Word(P[Off + 4]) or (Word(P[Off + 5]) shl 8)) and $7FF;
      end
      else
      begin
        AddrOut := P[Off + 2];
        PacketOut := (Word(P[Off + 4]) or (Word(P[Off + 5]) shl 8)) and $7FF;
      end;
      if (PacketIn > 0) and (PacketOut > 0) then
        Exit(True);
    end;
    Inc(Off, Len);
  end;
end;

{ Дає увімкненому пристрою адресу й читає його конфігурацію в Buffer. }
function DescribeDevice(var H: TXhciHid; Slot: LongWord; const Path: TXhciPath;
  const Output, Ep0Page, Input, Buffer: TXhciPage; var Total: LongWord;
  var Config, DevClass: Byte): Boolean;
var
  SlotCtx: PDWords;
  Mps, Dummy: LongWord;
begin
  DescribeDevice := False;
  Total := 0;
  Config := 0;
  DevClass := 0;
  ZeroPage(Output);
  ZeroPage(Buffer);
  RingInit(H.Ep0, Ep0Page);

  case Path.Speed of
    SpeedLow, SpeedFull: Mps := 8;
    SpeedHigh: Mps := 64;
  else
    Mps := 512;
  end;

  PQWord(H.Pages[PgDcbaa].Virt + Slot * 8)^ := Output.Phys;

  ZeroPage(Input);
  Context(H, Input, 0)^[1] := $3;                  { слот і EP0 }
  SlotCtx := Context(H, Input, 1);
  SlotCtx^[0] := Path.Route or (LongWord(Path.Speed) shl 20) or (1 shl 27);
  SlotCtx^[1] := LongWord(Path.RootPort) shl 16;
  SlotCtx^[2] := LongWord(Path.TtSlot) or (LongWord(Path.TtPort) shl 8);
  FillEndpoint(Context(H, Input, 2), 4, Mps, 0, 8, 0, H.Ep0);
  if not Command(H, TrbAddressDevice, Input.Phys, Slot, Dummy) then
    Exit;
  DelayMs(H, 10);   { пристрій приймає нову адресу }

  { Перші 8 байт дескриптора пристрою кажуть справжній розмір пакета EP0. }
  if not ControlTransfer(H, Slot, Buffer, $80, 6, $0100, 0, 8) then
    Exit;
  DevClass := Buffer.Virt[4];
  if (Path.Speed = SpeedFull) and (Buffer.Virt[7] <> Mps) and
     ((Buffer.Virt[7] = 16) or (Buffer.Virt[7] = 32) or (Buffer.Virt[7] = 64)) then
  begin
    Mps := Buffer.Virt[7];
    ZeroPage(Input);
    Context(H, Input, 0)^[1] := $2;
    FillEndpoint(Context(H, Input, 2), 4, Mps, 0, 8, 0, H.Ep0);
    if not Command(H, TrbEvaluateContext, Input.Phys, Slot, Dummy) then
      Exit;
  end;

  if not ControlTransfer(H, Slot, Buffer, $80, 6, $0200, 0, 9) then
    Exit;
  if (Buffer.Virt[1] <> 2) or (Buffer.Virt[0] < 9) then
    Exit(Fail(H, xhBadDescriptor));
  Total := LongWord(Buffer.Virt[2]) or (LongWord(Buffer.Virt[3]) shl 8);
  Config := Buffer.Virt[5];
  if Total < 9 then
    Exit(Fail(H, xhBadDescriptor));
  if Total > 1024 then
    Total := 1024;
  if not ControlTransfer(H, Slot, Buffer, $80, 6, $0200, 0, Word(Total)) then
    Exit;
  DescribeDevice := True;
end;

function HubPortStatus(var H: TXhciHid; Index, Port: LongWord; var Status, Change: Word): Boolean;
var
  P: PByte;
begin
  Status := 0;
  Change := 0;
  P := H.Hubs[Index].Buffer.Virt;
  PLongWord(P)^ := 0;
  if not ControlTransfer(H, H.Hubs[Index].Slot, H.Hubs[Index].Buffer, $A3, HubReqGetStatus, 0,
     Word(Port), 4) then
    Exit(False);
  Status := Word(P[0]) or (Word(P[1]) shl 8);
  Change := Word(P[2]) or (Word(P[3]) shl 8);
  HubPortStatus := True;
end;

function HubPortFeature(var H: TXhciHid; Index, Port: LongWord; Request: Byte;
  Feature: Word): Boolean;
begin
  HubPortFeature := ControlTransfer(H, H.Hubs[Index].Slot, H.Hubs[Index].Buffer, $23, Request, Feature,
    Word(Port), 0);
end;

{ Скидання порту хаба: після нього пристрій чекає адресу, а швидкість відома. }
function HubResetPort(var H: TXhciHid; Index, Port: LongWord; var Speed: Byte): Boolean;
var
  Status, Change: Word;
  I: LongInt;
begin
  Speed := 0;
  if not HubPortFeature(H, Index, Port, HubReqSetFeature, HubPortResetFeature) then
    Exit(False);
  I := 0;
  repeat
    DelayMs(H, 10);
    if not HubPortStatus(H, Index, Port, Status, Change) then
      Exit(False);
    Inc(I);
  until ((Change and HubChangeReset) <> 0) or (I >= HubResetPolls);
  if (Change and HubChangeReset) = 0 then
    Exit(Fail(H, xhPortReset));
  HubPortFeature(H, Index, Port, HubReqClearFeature, HubCPortReset);
  HubPortFeature(H, Index, Port, HubReqClearFeature, HubCPortConnection);
  if (Status and HubStatusEnabled) = 0 then
    Exit(Fail(H, xhPortReset));
  if H.Hubs[Index].Path.Speed >= SpeedSuper then
    Speed := SpeedSuper              { хаб USB 3 несе лише SuperSpeed }
  else if (Status and HubStatusLowSpeed) <> 0 then
    Speed := SpeedLow
  else if (Status and HubStatusHighSpeed) <> 0 then
    Speed := SpeedHigh
  else
    Speed := SpeedFull;
  DelayMs(H, 10);
  HubResetPort := True;
end;

{ Налаштовує хаб: конфігурація, його дескриптор і біти хаба в контексті слота. Порти вмикає
  й обходить ScanHub. }
function ConfigureHub(var H: TXhciHid; Slot: LongWord; const Path: TXhciPath; Config: Byte;
  const Output, Input, Buffer: TXhciPage; var PowerMs: LongWord): Boolean;
var
  Hub: ^TXhciHub;
  Ctl, SlotCtx: PDWords;
  Dummy, Ports, Kind, Len, Think: LongWord;
begin
  ConfigureHub := False;
  PowerMs := 0;
  if not ControlTransfer(H, Slot, Buffer, $00, 9, Config, 0, 0) then
    Exit;
  Kind := $29;
  Len := 9;
  if Path.Speed >= SpeedSuper then
  begin
    Kind := $2A;
    Len := 12;
  end;
  ZeroPage(Buffer);
  if not ControlTransfer(H, Slot, Buffer, $A0, HubReqGetDescriptor, Word(Kind shl 8), 0,
     Word(Len)) then
    Exit;
  Ports := Buffer.Virt[2];
  if (Buffer.Virt[1] <> Kind) or (Ports = 0) then
    Exit(Fail(H, xhBadDescriptor));
  if Ports > XhciMaxHubPorts then
    Ports := XhciMaxHubPorts;
  Think := (LongWord(Buffer.Virt[3]) shr 5) and 3;
  PowerMs := LongWord(Buffer.Virt[5]) * 2 + 100;   { bPwrOn2PwrGood і брязкіт контактів }
  if (Path.Speed >= SpeedSuper) and
     (not ControlTransfer(H, Slot, Buffer, $20, HubReqSetDepth, Path.Depth, 0, 0)) then
    Exit;

  ZeroPage(Input);
  Ctl := Context(H, Input, 0);
  Ctl^[1] := 1;                                    { лише контекст слота }
  SlotCtx := Context(H, Input, 1);
  Move(Context(H, Output, 0)^, SlotCtx^, 16);
  SlotCtx^[0] := SlotCtx^[0] or (LongWord(1) shl 26);
  SlotCtx^[1] := (SlotCtx^[1] and $00FFFFFF) or (Ports shl 24);
  if Path.Speed = SpeedHigh then
    SlotCtx^[2] := SlotCtx^[2] or (Think shl 16);
  if not Command(H, TrbConfigureEndpoint, Input.Phys, Slot, Dummy) then
    Exit;

  Hub := @H.Hubs[H.HubCount];
  Hub^.Slot := Byte(Slot);
  Hub^.Ports := Byte(Ports);
  Hub^.Path := Path;
  Hub^.Ring := H.Ep0;
  Hub^.Buffer := Buffer;
  Inc(H.HubCount);
  ConfigureHub := True;
end;

{ Найменший вільний набір сторінок; -1, коли всі зайняті. }
function FreeSet(Mask: LongWord): LongInt;
var
  I: LongInt;
begin
  for I := 0 to XhciDeviceSets - 1 do
    if (Mask and (LongWord(1) shl I)) = 0 then
      Exit(I);
  FreeSet := -1;
end;

{ Увесь шлях від увімкненого порту до готового пристрою. HidCount це скільки boot-інтерфейсів
  налаштовано (у Devices, починаючи з DeviceCount). Нуль і не хаб без помилки означає «пристрій
  є, але він не boot-клавіатура, не миша й не хаб». }
function ConfigureDevice(var H: TXhciHid; Slot: LongWord; const Path: TXhciPath;
  var HidCount: LongInt; var IsHub: Boolean; var PowerMs: LongWord): Boolean;
var
  D: ^TXhciHidDevice;
  Base: LongWord;
  Output, Input, Buffer: TXhciPage;
  Ctl, SlotCtx: PDWords;
  Total, Dummy, Flags, Top, Dci: LongWord;
  Config, DevClass, AddrIn, AddrOut: Byte;
  PacketIn, PacketOut: Word;
  List: TBootList;
  Found, I, First: LongInt;
  Mask: LongWord;
begin
  ConfigureDevice := False;
  HidCount := 0;
  IsHub := False;
  PowerMs := 0;
  First := FreeSet(H.SetMask);
  if First < 0 then
    Exit(True);
  Base := PgDevices + LongWord(First) * XhciPagesPerHid;
  Output := H.Pages[Base];
  Input := H.Pages[PgInput];
  Buffer := H.Pages[Base + 3];
  if not DescribeDevice(H, Slot, Path, Output, H.Pages[Base + 1], Input, Buffer, Total,
    Config, DevClass) then
    Exit;

  if DevClass = DeviceClassHub then
  begin
    if H.HubCount >= XhciMaxHubs then
      Exit(True);
    if not ConfigureHub(H, Slot, Path, Config, Output, Input, Buffer, PowerMs) then
      Exit;
    H.Hubs[H.HubCount - 1].PageSet := Byte(First);
    IsHub := True;
    Exit(True);
  end;

  Found := FindBootInterfaces(Buffer.Virt, Total, List);
  if Found = 0 then
  begin
    { Накопичувач налаштовуємо окремо, після HID: у нього свої сторінки. }
    if (H.Storage.Port = 0) and
       FindStorageInterface(Buffer.Virt, Total, AddrIn, AddrOut, PacketIn, PacketOut) then
    begin
      H.Storage.Port := Path.RootPort;
      H.Storage.Path := Path;
    end;
    Exit(True);
  end;
  { Кожен інтерфейс займає місце пристрою й набір сторінок. }
  if Found > XhciMaxHid - H.DeviceCount then
    Found := XhciMaxHid - H.DeviceCount;
  { Набір на кожен інтерфейс; перший із них тримає й контекст пристрою. }
  Mask := H.SetMask;
  I := 0;
  while (I < Found) and (FreeSet(Mask) >= 0) do
  begin
    H.Devices[H.DeviceCount + I].PageSet := Byte(FreeSet(Mask));
    Mask := Mask or (LongWord(1) shl FreeSet(Mask));
    Inc(I);
  end;
  Found := I;
  if Found <= 0 then
    Exit(True);

  if not ControlTransfer(H, Slot, Buffer, $00, 9, Config, 0, 0) then
    Exit;
  { SET_PROTOCOL: boot (0). Без цього пристрій шле власний формат звіту. }
  for I := 0 to Found - 1 do
    if not ControlTransfer(H, Slot, Buffer, $21, $0B, 0, List[I].Iface, 0) then
      Exit;

  ZeroPage(Input);
  Flags := 1;
  Top := 0;
  for I := 0 to Found - 1 do
  begin
    D := @H.Devices[H.DeviceCount + I];
    Base := PgDevices + LongWord(D^.PageSet) * XhciPagesPerHid;
    RingInit(D^.Ring, H.Pages[Base + 2]);
    D^.Kind := List[I].Kind;
    D^.Slot := Byte(Slot);
    D^.Port := Path.RootPort;
    D^.Route := Path.Route;
    D^.Speed := Path.Speed;
    Dci := (List[I].Address and $0F) * 2 + 1;
    D^.Dci := Byte(Dci);
    D^.RequestBytes := List[I].MaxPacket;
    if D^.RequestBytes > 64 then
      D^.RequestBytes := 64;
    D^.Buffer := H.Pages[Base + 3];
    Flags := Flags or (LongWord(1) shl Dci);
    if Dci > Top then
      Top := Dci;
    FillEndpoint(Context(H, Input, Dci + 1), 7, List[I].MaxPacket,
      EndpointInterval(Path.Speed, List[I].BInterval), List[I].MaxPacket, List[I].MaxPacket,
      D^.Ring);
  end;
  Ctl := Context(H, Input, 0);
  Ctl^[1] := Flags;
  SlotCtx := Context(H, Input, 1);
  { Слот копіюється з вихідного контексту; змінюється лише число записів. }
  Move(Context(H, Output, 0)^, SlotCtx^, 16);
  SlotCtx^[0] := (SlotCtx^[0] and $07FFFFFF) or (Top shl 27);
  if not Command(H, TrbConfigureEndpoint, Input.Phys, Slot, Dummy) then
    Exit;

  { SET_IDLE 0: клавіатура шле звіт лише на зміну. Інакше та, що мовчить, повторює порожній звіт
    і «відпускає» клавіші іншої. Запит необов'язковий: відмову не рахуємо, і він останній, бо
    після STALL ендпоінт 0 цього пристрою вже не працює. }
  for I := 0 to Found - 1 do
    if List[I].Kind = XhciKindKeyboard then
      if not ControlTransfer(H, Slot, Buffer, $21, $0A, 0, List[I].Iface, 0) then
        Break;
  H.LastError := xhNone;

  HidCount := Found;
  ConfigureDevice := True;
end;

procedure QueueReport(var H: TXhciHid; var D: TXhciHidDevice);
begin
  RingPut(H, D.Ring, LongWord(D.Buffer.Phys and $FFFFFFFF), LongWord(D.Buffer.Phys shr 32),
    D.RequestBytes, (LongWord(TrbNormal) shl 10) or TrbInterrupt or TrbShortPacket);
  Doorbell(H, D.Slot, D.Dci);
end;

function ScanHub(var H: TXhciHid; Index: LongWord): Boolean; forward;

{ Пристрій у порту, вже скинутому: слот, адреса, налаштування; хаб обходимо далі.
  False: контролер оглух, решту портів не мучимо. }
function AttachDevice(var H: TXhciHid; const Path: TXhciPath): Boolean;
var
  Slot, Dummy, PowerMs: LongWord;
  IsHub: Boolean;
  HidCount, I: LongInt;
begin
  AttachDevice := True;
  if FreeSet(H.SetMask) < 0 then
    Exit;
  if not Command(H, TrbEnableSlot, 0, 0, Slot) then
  begin
    Inc(H.PortFailures);
    Exit(H.LastError <> xhCommandTimeout);
  end;
  if (Slot = 0) or (Slot > XhciMaxSlots) then
  begin
    Inc(H.PortFailures);
    Exit;
  end;
  if ConfigureDevice(H, Slot, Path, HidCount, IsHub, PowerMs) and ((HidCount > 0) or IsHub) then
  begin
    if HidCount > 0 then
    begin
      for I := 0 to HidCount - 1 do
      begin
        H.Devices[H.DeviceCount + I].Alive := True;
        H.SetMask := H.SetMask or (LongWord(1) shl H.Devices[H.DeviceCount + I].PageSet);
      end;
      Inc(H.DeviceCount, HidCount);
      Exit;
    end;
    H.SetMask := H.SetMask or (LongWord(1) shl H.Hubs[H.HubCount - 1].PageSet);
    { Живлення всім портам хаба одразу, потім одна пауза. }
    for Dummy := 1 to H.Hubs[H.HubCount - 1].Ports do
      HubPortFeature(H, H.HubCount - 1, Dummy, HubReqSetFeature, HubPortPowerFeature);
    DelayMs(H, PowerMs);
    Exit(ScanHub(H, H.HubCount - 1));
  end;
  if H.LastError <> xhNone then
    Inc(H.PortFailures)
  else
    Inc(H.Skipped);
  if H.LastError = xhCommandTimeout then
    Exit(False);
  { Слот звільняється, бо його сторінки дістануться наступному порту. }
  Command(H, TrbDisableSlot, 0, Slot, Dummy);
  PQWord(H.Pages[PgDcbaa].Virt + Slot * 8)^ := 0;
end;

function ScanHub(var H: TXhciHid; Index: LongWord): Boolean;
var
  Port: LongWord;
  Status, Change: Word;
  Parent, Child: TXhciPath;
  Speed: Byte;
begin
  ScanHub := True;
  Parent := H.Hubs[Index].Path;
  if Parent.Depth >= XhciMaxDepth then
    Exit;
  for Port := 1 to H.Hubs[Index].Ports do
  begin
    { Відмова попереднього порту не має рахуватися цьому. }
    H.LastError := xhNone;
    if not HubPortStatus(H, Index, Port, Status, Change) then
    begin
      Inc(H.PortFailures);
      Exit(H.LastError <> xhCommandTimeout);   { хаб не відповідає }
    end;
    if (Status and HubStatusConnected) = 0 then
      Continue;
    if not HubResetPort(H, Index, Port, Speed) then
    begin
      Inc(H.PortFailures);
      Continue;
    end;
    Child := Parent;
    Child.Speed := Speed;
    Child.Depth := Parent.Depth + 1;
    Child.Route := Parent.Route or (Port shl (4 * Parent.Depth));
    Child.Hub := Byte(Index);
    Child.HubPort := Byte(Port);
    if (Speed <> SpeedLow) and (Speed <> SpeedFull) then
    begin
      Child.TtSlot := 0;
      Child.TtPort := 0;
    end
    else if Parent.Speed = SpeedHigh then
    begin
      Child.TtSlot := H.Hubs[Index].Slot;
      Child.TtPort := Byte(Port);
    end;                   { інакше транслятор той самий, що в повного хаба над пристроєм }
    if not AttachDevice(H, Child) then
      Exit(False);
  end;
end;

procedure ScanPorts(var H: TXhciHid);
var
  Port, V: LongWord;
  Path: TXhciPath;
begin
  for Port := 1 to H.Cap.MaxPorts do
  begin
    if FreeSet(H.SetMask) < 0 then
      Break;
    if not RdOp(H, OpPorts + (Port - 1) * 16, V) then
      Break;
    if (V and PortConnected) = 0 then
      Continue;
    { Відмова попереднього порту не має рахуватися цьому. }
    H.LastError := xhNone;
    FillChar(Path, SizeOf(Path), 0);
    Path.RootPort := Byte(Port);
    if not ResetPort(H, Port, Path.Speed) then
    begin
      Inc(H.PortFailures);
      Continue;
    end;
    if not AttachDevice(H, Path) then
      Break;
  end;
end;

{ Звільняє все, що висіло на кореневому порту: пристрої, хаби за ним і накопичувач. Спершу
  прибираємо зі списків, щоб запізніла подія вийнятого не зарахувалася новому з тим самим
  номером слота. }
procedure RemovePort(var H: TXhciHid; Port: LongWord);
var
  Slots: set of Byte;
  I, Kept: LongInt;
  Slot, Dummy: LongWord;
begin
  Slots := [];
  Kept := 0;
  for I := 0 to H.DeviceCount - 1 do
    if H.Devices[I].Port = Port then
    begin
      Include(Slots, H.Devices[I].Slot);
      H.SetMask := H.SetMask and not (LongWord(1) shl H.Devices[I].PageSet);
      if H.Devices[I].Kind = XhciKindKeyboard then
        H.ReleaseKeyboard := True
      else
        H.ReleaseMouse := True;
    end
    else
    begin
      H.Devices[Kept] := H.Devices[I];
      Inc(Kept);
    end;
  H.DeviceCount := Kept;
  Kept := 0;
  for I := 0 to H.HubCount - 1 do
    if H.Hubs[I].Path.RootPort = Port then
    begin
      Include(Slots, H.Hubs[I].Slot);
      H.SetMask := H.SetMask and not (LongWord(1) shl H.Hubs[I].PageSet);
    end
    else
    begin
      H.Hubs[Kept] := H.Hubs[I];
      Inc(Kept);
    end;
  H.HubCount := Kept;
  if (H.Storage.Port = Port) and (H.Storage.Slot <> 0) then
  begin
    Include(Slots, H.Storage.Slot);
    H.Storage.Ready := False;
    H.Storage.Slot := 0;
  end;
  if Slots = [] then
    Exit;
  Kept := 0;
  for I := 0 to H.DeferredCount - 1 do
    if not (Byte(H.Deferred[I].Control shr 24) in Slots) then
    begin
      H.Deferred[Kept] := H.Deferred[I];
      Inc(Kept);
    end;
  H.DeferredCount := Kept;
  for Slot := 1 to XhciMaxSlots do
    if Byte(Slot) in Slots then
    begin
      Command(H, TrbDisableSlot, 0, Slot, Dummy);
      PQWord(H.Pages[PgDcbaa].Virt + Slot * 8)^ := 0;
    end;
  Inc(H.Unplugged);
  H.ChangedPort := Byte(Port);
end;

{ Порт, про який прийшла подія. Нас цікавить лише зміна підключення: скидання порту теж шле
  події, і вже налаштований пристрій вони не мають чіпати. }
procedure PortChanged(var H: TXhciHid; Port: LongWord);
var
  Offset, V: LongWord;
  Path: TXhciPath;
  I, Devices, Hubs: LongInt;
begin
  if (Port = 0) or (Port > H.Cap.MaxPorts) then
    Exit;
  Offset := OpPorts + (Port - 1) * 16;
  if not RdOp(H, Offset, V) then
    Exit;
  WrOp(H, Offset, (V and PortNeutral) or (V and PortChanges));
  if (V and PortConnectChange) = 0 then
    Exit;
  { Навіть коли щось знову ввімкнуто, це вже інший пристрій: старий прибираємо. }
  RemovePort(H, Port);
  if ((V and PortConnected) = 0) or (FreeSet(H.SetMask) < 0) then
    Exit;
  DelayMs(H, PlugSettleMs);
  if (not RdOp(H, Offset, V)) or ((V and PortConnected) = 0) then
    Exit;
  H.LastError := xhNone;
  FillChar(Path, SizeOf(Path), 0);
  Path.RootPort := Byte(Port);
  if not ResetPort(H, Port, Path.Speed) then
  begin
    Inc(H.PortFailures);
    Exit;
  end;
  Devices := H.DeviceCount;
  Hubs := H.HubCount;
  AttachDevice(H, Path);
  for I := Devices to H.DeviceCount - 1 do
    QueueReport(H, H.Devices[I]);
  if (H.DeviceCount > Devices) or (H.HubCount > Hubs) then
  begin
    Inc(H.Plugged);
    H.ChangedPort := Byte(Port);
  end;
end;

{ Одна bulk-передача; чекає саме на свій ендпоінт. }
function BulkTransfer(var H: TXhciHid; var Ring: TXhciRing; Dci: LongWord;
  Physical: QWord; Length_: LongWord): Boolean;
var
  Trb: TTrb;
begin
  RingPut(H, Ring, LongWord(Physical and $FFFFFFFF), LongWord(Physical shr 32),
    Length_, (LongWord(TrbNormal) shl 10) or TrbInterrupt or TrbShortPacket);
  if not Doorbell(H, H.Storage.Slot, Dci) then
    Exit(Fail(H, xhMmio));
  if not WaitEvent(H, TrbTransferEvent, 0, H.Storage.Slot, Dci, Trb) then
    Exit(Fail(H, xhTransferTimeout));
  H.LastCompletion := Byte(Trb.Status shr 24);
  if (H.LastCompletion <> CcSuccess) and (H.LastCompletion <> CcShortPacket) then
    Exit(Fail(H, xhTransferFailed));
  BulkTransfer := True;
end;

{ Команда SCSI за протоколом Bulk-Only: обгортка (31 байт), дані всередину,
  статус (13 байт). Status 0 це успіх. }
function ScsiIn(var H: TXhciHid; const Cdb: array of Byte; DataLen: LongWord;
  var Status: Byte): Boolean;
const
  CswAt = 64;
  DataAt = 1024;
var
  P: PByte;
  I: LongInt;
begin
  ScsiIn := False;
  Status := $FF;
  P := H.Storage.Buffer.Virt;
  ZeroPage(H.Storage.Buffer);
  Inc(H.Storage.Tag);
  PLongWord(P)^ := $43425355;             { "USBC" }
  PLongWord(P + 4)^ := H.Storage.Tag;
  PLongWord(P + 8)^ := DataLen;
  P[12] := $80;                           { дані від пристрою }
  P[14] := Length(Cdb);
  for I := 0 to High(Cdb) do
    P[15 + I] := Cdb[I];
  Fence(H);
  if not BulkTransfer(H, H.Storage.RingOut, H.Storage.DciOut,
    H.Storage.Buffer.Phys, 31) then
    Exit;
  if (DataLen > 0) and not BulkTransfer(H, H.Storage.RingIn, H.Storage.DciIn,
    H.Storage.Buffer.Phys + DataAt, DataLen) then
    Exit;
  if not BulkTransfer(H, H.Storage.RingIn, H.Storage.DciIn,
    H.Storage.Buffer.Phys + CswAt, 13) then
    Exit;
  Fence(H);
  if (PLongWord(P + CswAt)^ <> $53425355) or
     (PLongWord(P + CswAt + 4)^ <> H.Storage.Tag) then
    Exit(Fail(H, xhBadDescriptor));
  Status := P[CswAt + 12];
  ScsiIn := True;
end;

function BigEndian(P: PByte): LongWord;
begin
  BigEndian := (LongWord(P[0]) shl 24) or (LongWord(P[1]) shl 16) or
    (LongWord(P[2]) shl 8) or P[3];
end;

{ Налаштовує накопичувач і читає місткість та нульовий сектор. Нічого не пише.
  Невдача не зачіпає клавіатуру й мишу. }
function StartStorage(var H: TXhciHid): Boolean;
var
  Base, Slot, Total, Dummy, Last: LongWord;
  Path: TXhciPath;
  DevClass: Byte;
  Output, Input: TXhciPage;
  Ctl, SlotCtx: PDWords;
  Speed, Config, AddrIn, AddrOut, Status, Top: Byte;
  PacketIn, PacketOut: Word;
  Attempt: LongInt;
  P: PByte;
begin
  StartStorage := False;
  Path := H.Storage.Path;
  Base := PgDevices + XhciDeviceSets * XhciPagesPerHid;
  Output := H.Pages[Base];
  Input := H.Pages[PgInput];
  H.Storage.Buffer := H.Pages[Base + 4];
  RingInit(H.Storage.RingOut, H.Pages[Base + 2]);
  RingInit(H.Storage.RingIn, H.Pages[Base + 3]);

  if Path.Depth = 0 then
  begin
    if not ResetPort(H, Path.RootPort, Speed) then
      Exit;
  end
  else if not HubResetPort(H, Path.Hub, Path.HubPort, Speed) then
    Exit;
  Path.Speed := Speed;
  if not Command(H, TrbEnableSlot, 0, 0, Slot) then
    Exit;
  if (Slot = 0) or (Slot > XhciMaxSlots) then
    Exit;
  H.Storage.Slot := Byte(Slot);
  if not DescribeDevice(H, Slot, Path, Output, H.Pages[Base + 1], Input,
    H.Storage.Buffer, Total, Config, DevClass) then
    Exit;
  if not FindStorageInterface(H.Storage.Buffer.Virt, Total, AddrIn, AddrOut,
    PacketIn, PacketOut) then
    Exit;
  if not ControlTransfer(H, Slot, H.Storage.Buffer, $00, 9, Config, 0, 0) then
    Exit;

  H.Storage.DciIn := Byte((AddrIn and $0F) * 2 + 1);
  H.Storage.DciOut := Byte((AddrOut and $0F) * 2);
  Top := H.Storage.DciIn;
  if H.Storage.DciOut > Top then
    Top := H.Storage.DciOut;
  ZeroPage(Input);
  Ctl := Context(H, Input, 0);
  Ctl^[1] := 1 or (LongWord(1) shl H.Storage.DciIn) or (LongWord(1) shl H.Storage.DciOut);
  SlotCtx := Context(H, Input, 1);
  Move(Context(H, Output, 0)^, SlotCtx^, 16);
  SlotCtx^[0] := (SlotCtx^[0] and $07FFFFFF) or (LongWord(Top) shl 27);
  FillEndpoint(Context(H, Input, LongWord(H.Storage.DciOut) + 1), 2, PacketOut, 0,
    512, 0, H.Storage.RingOut);
  FillEndpoint(Context(H, Input, LongWord(H.Storage.DciIn) + 1), 6, PacketIn, 0,
    512, 0, H.Storage.RingIn);
  if not Command(H, TrbConfigureEndpoint, Input.Phys, Slot, Dummy) then
    Exit;

  { TEST UNIT READY: перший раз носій може відповісти "увага, мене скинули". }
  for Attempt := 1 to 5 do
  begin
    if not ScsiIn(H, [$00, 0, 0, 0, 0, 0], 0, Status) then
      Exit;
    if Status = 0 then
      Break;
    DelayMs(H, 100);
  end;
  { READ CAPACITY(10) }
  if not ScsiIn(H, [$25, 0, 0, 0, 0, 0, 0, 0, 0, 0], 8, Status) or (Status <> 0) then
    Exit;
  P := H.Storage.Buffer.Virt + 1024;
  Last := BigEndian(P);
  H.Storage.SectorBytes := BigEndian(P + 4);
  H.Storage.Sectors := QWord(Last) + 1;
  if (H.Storage.SectorBytes < 512) or (H.Storage.SectorBytes > 3072) then
    Exit;
  { READ(10), один сектор з адреси 0 }
  if not ScsiIn(H, [$28, 0, 0, 0, 0, 0, 0, 0, 1, 0], H.Storage.SectorBytes, Status) or
     (Status <> 0) then
    Exit;
  P := H.Storage.Buffer.Virt + 1024;
  H.Storage.BootSignature := (P[510] = $55) and (P[511] = $AA);
  H.Storage.Ready := True;
  StartStorage := True;
end;

{ Забирає контролер від BIOS (xHCI 4.22.1). Старту не зупиняє: чим скінчилося,
  видно в H.Legacy. Після цього емуляція клавіатури прошивкою більше не працює. }
function TakeFromBios(var H: TXhciHid): Boolean;
var
  Offset: QWord;
  V, Next, N, I: LongWord;
  Found: Boolean;
begin
  H.Legacy := xlNone;
  TakeFromBios := True;            { нема чого забирати }
  Offset := QWord(H.Cap.HccParams1 shr 16) * 4;
  if Offset = 0 then
    Exit;
  Found := False;
  for N := 1 to ExtCapLimit do
  begin
    { Не прочиталося це не ~нема~: BIOS може досі володіти контролером. }
    if (not Rd(H, Offset, V)) or (V = LongWord($FFFFFFFF)) then
      Exit(False);
    if (V and $FF) = ExtCapLegacy then
    begin
      Found := True;
      Break;
    end;
    Next := (V shr 8) and $FF;
    if Next = 0 then
      Exit;
    Inc(Offset, QWord(Next) * 4);
  end;
  if not Found then
    Exit(N < ExtCapLimit);   { ланцюжок без кінця теж не відповідь }

  if (V and LegacyBiosOwned) = 0 then
  begin
    H.Legacy := xlFree;
    Wr(H, Offset, V or LegacyOsOwned);
  end
  else
  begin
    H.Legacy := xlReleased;
    Wr(H, Offset, V or LegacyOsOwned);
    I := 0;
    repeat
      if (not Rd(H, Offset, V)) or (V = LongWord($FFFFFFFF)) then
        Exit(False);
      if (V and LegacyBiosOwned) = 0 then
        Break;
      Pause(H);
      Inc(I);
    until I >= H.Env.PollBudget;
    if (V and LegacyBiosOwned) <> 0 then
    begin
      H.Legacy := xlForced;
      Wr(H, Offset, (V or LegacyOsOwned) and not LongWord(LegacyBiosOwned));
    end;
  end;

  { Жодних SMI прошивці від цього контролера. }
  if Rd(H, Offset + 4, V) then
    Wr(H, Offset + 4, (V and LegacySmiKeep) or LegacySmiClear);
end;

function StartController(var H: TXhciHid; const Env: TXhciHidEnv;
  const Controller: TXhciController; const Pages: TXhciPages): Boolean;
var
  I, V, Slots, Scratch, PortV: LongWord;
  Erst: PDWords;
begin
  FillChar(H, SizeOf(H), 0);
  H.Env := Env;
  H.Cap := Controller;
  H.Pages := Pages;
  if (not Assigned(Env.MmioRead)) or (not Assigned(Env.MmioWrite)) or
     (Env.PollBudget = 0) or (not Controller.Inventoried) then
    Exit(Fail(H, xhBadArgument));
  for I := 0 to XhciHidPages - 1 do
  begin
    if (Pages[I].Virt = nil) or (Pages[I].Phys = 0) or ((Pages[I].Phys and $FFF) <> 0) then
      Exit(Fail(H, xhBadArgument));
    { Без 64-бітної адресації контролер не побачить сторінки вище 4 ГіБ. }
    if (not Controller.Address64) and ((Pages[I].Phys shr 32) <> 0) then
      Exit(Fail(H, xhBadArgument));
  end;

  if not TakeFromBios(H) then
    Exit(Fail(H, xhHandoff));   { нічого не скинуто: клавіатура BIOS лишається }
  H.Touched := True;

  { Готовність, зупинка, скидання (xHCI 4.2). }
  if not WaitOp(H, OpUsbSts, StsNotReady, 0) then
    Exit(Fail(H, xhNotReady));
  if not RdOp(H, OpUsbCmd, V) then
    Exit(Fail(H, xhMmio));
  WrOp(H, OpUsbCmd, V and not LongWord(CmdRun));
  if not WaitOp(H, OpUsbSts, StsHalted, StsHalted) then
    Exit(Fail(H, xhHaltTimeout));
  WrOp(H, OpUsbCmd, CmdReset);
  DelayMs(H, 1);   { контролери Intel не відповідають на регістри одразу після скидання }
  if not WaitOp(H, OpUsbCmd, CmdReset, 0) then
    Exit(Fail(H, xhResetTimeout));
  if not WaitOp(H, OpUsbSts, StsNotReady, 0) then
    Exit(Fail(H, xhNotReady));

  if (not RdOp(H, OpPageSize, V)) or ((V and 1) = 0) then
    Exit(Fail(H, xhPageSize));

  for I := 0 to XhciFixedPages + XhciMaxScratch - 1 do
    ZeroPage(Pages[I]);

  Slots := Controller.MaxSlots;
  if Slots > XhciMaxSlots then
    Slots := XhciMaxSlots;
  WrOp(H, OpConfig, Slots);

  Scratch := (((Controller.HcsParams2 shr 21) and $1F) shl 5) or
    ((Controller.HcsParams2 shr 27) and $1F);
  if Scratch > XhciMaxScratch then
    Exit(Fail(H, xhScratchpad));
  if Scratch > 0 then
  begin
    for I := 0 to Scratch - 1 do
      PQWord(Pages[PgScratchList].Virt + I * 8)^ := Pages[PgScratch + I].Phys;
    PQWord(Pages[PgDcbaa].Virt)^ := Pages[PgScratchList].Phys;
  end;

  RingInit(H.Command, Pages[PgCommand]);
  RingInit(H.Event, Pages[PgEvent]);
  Erst := PDWords(Pages[PgErst].Virt);
  Erst^[0] := LongWord(Pages[PgEvent].Phys and $FFFFFFFF);
  Erst^[1] := LongWord(Pages[PgEvent].Phys shr 32);
  Erst^[2] := XhciRingTrbs;
  Fence(H);

  WrOp64(H, OpDcbaap, Pages[PgDcbaa].Phys);
  WrOp64(H, OpCrcr, Pages[PgCommand].Phys or 1);
  Wr(H, QWord(Controller.Rtsoff) + RtErstSz, 1);
  WrRt64(H, RtErdp, Pages[PgEvent].Phys);
  WrRt64(H, RtErstBa, Pages[PgErst].Phys);

  WrOp(H, OpUsbCmd, CmdRun);
  if not WaitOp(H, OpUsbSts, StsHalted, 0) then
    Exit(Fail(H, xhRunTimeout));
  H.Running := True;

  { Живлення портів, якщо контролер керує ним сам. }
  for I := 1 to Controller.MaxPorts do
    if RdOp(H, OpPorts + (I - 1) * 16, PortV) and ((PortV and PortPower) = 0) then
      WrOp(H, OpPorts + (I - 1) * 16, (PortV and PortNeutral) or PortPower);

  { Живлення й брязкіт контактів: після скидання пристрої з'являються не одразу. }
  DelayMs(H, 200);

  ScanPorts(H);
  { Контролер перестав відповідати на команди, і нічого не налаштовано. }
  if (H.DeviceCount = 0) and (H.LastError = xhCommandTimeout) then
    Exit(Fail(H, xhCommandTimeout));

  { Накопичувач читаємо до того, як попросити звіти HID, щоб події не змішались.
    Його відмова не робить відмовою весь контролер. }
  if H.Env.ReadStorage and (H.Storage.Port <> 0) then
  begin
    I := Ord(H.LastError);
    V := H.LastCompletion;
    StartStorage(H);
    H.LastError := TXhciHidError(I);
    H.LastCompletion := Byte(V);
  end;

  { Звіти просимо лише тепер: під час налаштування наступного пристрою чекання
    керівних передач не має з'їсти чужу клавішу. }
  if H.DeviceCount > 0 then
    for I := 0 to H.DeviceCount - 1 do
      QueueReport(H, H.Devices[I]);
  StartController := True;
end;

function WsmXhciHidStart(var H: TXhciHid; const Env: TXhciHidEnv;
  const Controller: TXhciController; const Pages: TXhciPages): Boolean;
begin
  WsmXhciHidStart := StartController(H, Env, Controller, Pages);
  { Відступ: хто не піднявся, того зупиняємо, щоб контролер не працював без нагляду. }
  if (not WsmXhciHidStart) and H.Touched then
  begin
    WrOp(H, OpUsbCmd, 0);
    H.Running := False;
  end;
end;

{ Подія передачі клавіатури чи миші. True, якщо з неї вийшов звіт. }
function HandleTransfer(var H: TXhciHid; const Trb: TTrb; var Report: TXhciReport): Boolean;
var
  Slot, Dci, Code, Residual, Got, Want, V: LongWord;
  I: LongInt;
begin
  HandleTransfer := False;
  Slot := Trb.Control shr 24;
  Dci := (Trb.Control shr 16) and $1F;
  Code := Trb.Status shr 24;
  for I := 0 to H.DeviceCount - 1 do
    if H.Devices[I].Alive and (H.Devices[I].Slot = Slot) and (H.Devices[I].Dci = Dci) then
    begin
      if (Code <> CcSuccess) and (Code <> CcShortPacket) then
      begin
        H.Devices[I].Alive := False;
        { Пристрій уже вийняли: це не помилка обміну, а порт прибере його сам. }
        if RdOp(H, OpPorts + LongWord(H.Devices[I].Port - 1) * 16, V) and
           ((V and PortConnected) = 0) then
        begin
          Include(H.PortDirty, H.Devices[I].Port);
          Exit;
        end;
        H.LastCompletion := Byte(Code);
        Inc(H.TransferErrors);
        Exit;
      end;
      Residual := Trb.Status and $FFFFFF;
      Got := 0;
      if Residual < H.Devices[I].RequestBytes then
        Got := H.Devices[I].RequestBytes - Residual;
      { Boot-звіт має сталий початок: 8 байт клавіатури, 3 байти миші. Далі
        пристрій може слати своє (колесо), і це не частина boot-формату. }
      if H.Devices[I].Kind = XhciKindKeyboard then
        Want := 8
      else
        Want := 3;
      if Got >= Want then
      begin
        Report.Kind := H.Devices[I].Kind;
        Report.Length := Byte(Want);
        Move(H.Devices[I].Buffer.Virt^, Report.Data[0], Want);
        HandleTransfer := True;
      end;
      QueueReport(H, H.Devices[I]);
      Exit;
    end;
end;

{ Порожній звіт за вийнятий пристрій, щоб усе натиснуте відпустилося. }
function TakeRelease(var H: TXhciHid; var Report: TXhciReport): Boolean;
begin
  TakeRelease := H.ReleaseKeyboard or H.ReleaseMouse;
  if not TakeRelease then
    Exit;
  FillChar(Report, SizeOf(Report), 0);
  if H.ReleaseKeyboard then
  begin
    H.ReleaseKeyboard := False;
    Report.Kind := XhciKindKeyboard;
    Report.Length := 8;
  end
  else
  begin
    H.ReleaseMouse := False;
    Report.Kind := XhciKindMouse;
    Report.Length := 3;
  end;
end;

function WsmXhciHidPoll(var H: TXhciHid; var Report: TXhciReport): Boolean;
var
  Trb: TTrb;
  I, Seen: LongInt;
  Port: LongWord;
begin
  WsmXhciHidPoll := False;
  FillChar(Report, SizeOf(Report), 0);
  if not H.Running then
    Exit;
  if TakeRelease(H, Report) then
    Exit(True);
  { Спершу те, що прийшло під час читання накопичувача. }
  while H.DeferredCount > 0 do
  begin
    Trb := H.Deferred[0];
    Dec(H.DeferredCount);
    for I := 0 to H.DeferredCount - 1 do
      H.Deferred[I] := H.Deferred[I + 1];
    if HandleTransfer(H, Trb, Report) then
      Exit(True);
  end;
  Seen := 0;
  { Обмеження: за один виклик не більше кільця подій. }
  while (Seen < XhciRingTrbs) and NextEvent(H, Trb) do
  begin
    Inc(Seen);
    if (TrbType(Trb) = TrbTransferEvent) and HandleTransfer(H, Trb, Report) then
      Exit(True);
  end;
  { Змінені порти, коли звітів нема: по одному за виклик, бо налаштування триває. }
  if H.PortDirty <> [] then
    for Port := 1 to 255 do
      if Byte(Port) in H.PortDirty then
      begin
        Exclude(H.PortDirty, Byte(Port));
        PortChanged(H, Port);
        Exit(TakeRelease(H, Report));
      end;
end;

function WsmXhciStorageRead(var H: TXhciHid; Lba: QWord; Dest: PByte): Boolean;
const
  CswAt = 64;
  DataAt = 1024;
var
  Cdb: array[0..9] of Byte;
  Status: Byte;
  Block: LongWord;
begin
  WsmXhciStorageRead := False;
  if (not H.Running) or (not H.Storage.Ready) or (H.Storage.SectorBytes <> 512) or
     (Dest = nil) or (Lba >= H.Storage.Sectors) or (Lba > QWord($FFFFFFFF)) then
    Exit;
  Block := LongWord(Lba);
  FillChar(Cdb, SizeOf(Cdb), 0);
  Cdb[0] := $28;                          { READ(10), один сектор }
  Cdb[2] := Byte(Block shr 24);
  Cdb[3] := Byte(Block shr 16);
  Cdb[4] := Byte(Block shr 8);
  Cdb[5] := Byte(Block);
  Cdb[8] := 1;
  if not ScsiIn(H, Cdb, 512, Status) then
  begin
    { Обмін зламався: стан кілець і накопичувача невідомий, відновлення нема. }
    H.Storage.Ready := False;
    Exit;
  end;
  { 2 це phase error: за Bulk-Only потрібне скидання накопичувача, а його тут нема. }
  if Status > 1 then
  begin
    H.Storage.Ready := False;
    Exit;
  end;
  { Лишок у статусі не нуль: прийшов не весь сектор. }
  if (Status <> 0) or (PLongWord(H.Storage.Buffer.Virt + CswAt + 8)^ <> 0) then
    Exit;
  Move((H.Storage.Buffer.Virt + DataAt)^, Dest^, 512);
  WsmXhciStorageRead := True;
end;

end.
