{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Завантажувач «Вишні» (UEFI, x86-64), свій замість bootloader-x86_64-uefi.

  Читає kernel-x86_64 з кореня того ж тому, кладе його сегменти у верхню
  половину адрес, відображає всю фізичну пам'ять (не менше 4 ГіБ) зі зсувом,
  лишає поточний режим екрана прошивки, складає BootInfo
  у тих зсувах, які читає wsm.bootinfo / wsm.memmap, і передає керування ядру
  з вказівником на BootInfo в RDI.

  Ні RTL, ні купи: лише служби прошивки. Ініціалізація модулів не викликається.
}
program wsm_loader;

{$mode objfpc}{$H-}{$POINTERMATH ON}{$Q-}{$R-}{$asmMode intel}{$CODEPAGE UTF8}

uses
  {$IFDEF WSM_USB_PHYSICAL}wsm.pci, wsm.heci,{$ENDIF}
  wsm.edid;

const
  PhysOffset = QWord($FFFF800000000000);
  PageBytes = 4096;
  LargeBytes = QWord(2) * 1024 * 1024;
  Gib = QWord(1) shl 30;
  Present = 1;
  Writable = 2;
  Large = $80;
  AddressMask = QWord($000FFFFFFFFFF000);
  MapBytes = 64 * 1024;
  MaxRegions = 256;

  TypeLoaderCode = 1;
  TypeLoaderData = 2;
  TypeBootCode = 3;
  TypeBootData = 4;
  TypeConventional = 7;

type
  TStatus = PtrUInt;

  TGuid_ = record
    A: LongWord;
    B, C: Word;
    D: array[0..7] of Byte;
  end;

  TInputKey = record
    Scan: Word;
    Unicode_: WideChar;
  end;
  TInputReset = function(This: Pointer; Extended: Byte): TStatus; ms_abi_default;
  TReadKey = function(This: Pointer; var Key: TInputKey): TStatus; ms_abi_default;
  PTextInput = ^TTextInput;
  TTextInput = record
    Reset: TInputReset;
    ReadKeyStroke: TReadKey;
  end;
  TStall = function(Microseconds: PtrUInt): TStatus; ms_abi_default;

  TOutputString = function(This: Pointer; Text: PWideChar): TStatus; ms_abi_default;
  PTextOutput = ^TTextOutput;
  TTextOutput = record
    Reset: Pointer;
    OutputString: TOutputString;
  end;

  TAllocatePages = function(AllocateType, MemoryType: LongWord; Pages: PtrUInt;
    var Address: QWord): TStatus; ms_abi_default;
  TGetMemoryMap = function(var Size: PtrUInt; Map: Pointer; var Key, DescriptorSize: PtrUInt;
    var Version: LongWord): TStatus; ms_abi_default;
  THandleProtocol = function(Handle: Pointer; const Guid: TGuid_; var Iface: Pointer): TStatus; ms_abi_default;
  TExitBootServices = function(Image: Pointer; Key: PtrUInt): TStatus; ms_abi_default;
  TSetWatchdog = function(Timeout: PtrUInt; Code: QWord; Size: PtrUInt; Data: Pointer): TStatus; ms_abi_default;
  TLocateProtocol = function(const Guid: TGuid_; Registration: Pointer; var Iface: Pointer): TStatus; ms_abi_default;

  PBootServices = ^TBootServices;
  TBootServices = record
    Header: array[0..2] of QWord;
    RaiseTpl, RestoreTpl: Pointer;
    AllocatePages: TAllocatePages;
    FreePages: Pointer;
    GetMemoryMap: TGetMemoryMap;
    AllocatePool, FreePool: Pointer;
    Events: array[0..5] of Pointer;
    InstallProtocol, ReinstallProtocol, UninstallProtocol: Pointer;
    HandleProtocol: THandleProtocol;
    Reserved, RegisterNotify, LocateHandle, LocateDevicePath, InstallTable: Pointer;
    LoadImage, StartImage, Exit_, UnloadImage: Pointer;
    ExitBootServices: TExitBootServices;
    MonotonicCount: Pointer;
    Stall: TStall;
    SetWatchdogTimer: TSetWatchdog;
    Connect, Disconnect, OpenProtocol, CloseProtocol, ProtocolInformation,
    ProtocolsPerHandle, LocateHandleBuffer: Pointer;
    LocateProtocol: TLocateProtocol;
  end;

  TConfigEntry = record
    Guid: TGuid_;
    Table: Pointer;
  end;

  PSystemTable = ^TSystemTable;
  TSystemTable = record
    Header: array[0..2] of QWord;
    FirmwareVendor: PWideChar;
    FirmwareRevision: QWord;
    ConsoleInHandle, ConIn, ConsoleOutHandle: Pointer;
    ConOut: PTextOutput;
    StdErrHandle, StdErr, RuntimeServices: Pointer;
    BootServices: PBootServices;
    TableEntries: PtrUInt;
    Config: ^TConfigEntry;
  end;

  TLoadedImage = record
    Revision: QWord;
    Parent, SystemTable, Device: Pointer;
  end;

  PFile = ^TFile;
  TFileOpen = function(This: PFile; var New: PFile; Name: PWideChar; Mode, Attributes: QWord): TStatus; ms_abi_default;
  TFileRead = function(This: PFile; var Size: PtrUInt; Buffer: Pointer): TStatus; ms_abi_default;
  TFileSeek = function(This: PFile; Position: QWord): TStatus; ms_abi_default;
  TFile = record
    Revision: QWord;
    Open: TFileOpen;
    Close, Delete: Pointer;
    Read: TFileRead;
    Write, GetPosition: Pointer;
    SetPosition: TFileSeek;
  end;

  TOpenVolume = function(This: Pointer; var Root: PFile): TStatus; ms_abi_default;
  TSimpleFs = record
    Revision: QWord;
    OpenVolume: TOpenVolume;
  end;

  PModeInfo = ^TModeInfo;
  TModeInfo = record
    Version, Width, Height, PixelFormat: LongWord;
    Masks: array[0..3] of LongWord;
    PixelsPerScanLine: LongWord;
  end;
  TMode = record
    MaxMode, Mode: LongWord;
    Info: PModeInfo;
    InfoSize: PtrUInt;
    FrameBase: QWord;
    FrameSize: PtrUInt;
  end;
  TQueryMode = function(This: Pointer; Number: LongWord; var InfoSize: PtrUInt; var Info: PModeInfo): TStatus; ms_abi_default;
  TSetMode = function(This: Pointer; Number: LongWord): TStatus; ms_abi_default;
  TGop = record
    QueryMode: TQueryMode;
    SetMode: TSetMode;
    Blt: Pointer;
    Mode: ^TMode;
  end;

  TElfHeader = record
    Ident: array[0..15] of Byte;
    Kind, Machine: Word;
    Version: LongWord;
    Entry, PhOff, ShOff: QWord;
    Flags: LongWord;
    EhSize, PhEntSize, PhNum, ShEntSize, ShNum, ShStrNdx: Word;
  end;
  TProgramHeader = record
    Kind, Flags: LongWord;
    Offset, VAddr, PAddr, FileSize, MemSize, Align: QWord;
  end;

  TRegion = record
    Start, Stop: QWord;
    Kind, Pad: LongWord;
  end;

const
  GuidLoadedImage: TGuid_ = (A: $5B1B31A1; B: $9562; C: $11D2; D: ($8E, $3F, $00, $A0, $C9, $69, $72, $3B));
  GuidSimpleFs: TGuid_ = (A: $964E5B22; B: $6459; C: $11D2; D: ($8E, $39, $00, $A0, $C9, $69, $72, $3B));
  GuidGop: TGuid_ = (A: $9042A9DE; B: $23DC; C: $4A38; D: ($96, $FB, $7A, $DE, $D0, $80, $51, $6A));
  { EDID активного монітора (UEFI 12.9). }
  GuidEdidActive: TGuid_ = (A: $BD8C1056; B: $9F36; C: $44EC; D: ($92, $A8, $A6, $33, $7F, $81, $79, $86));
  GuidAcpi20: TGuid_ = (A: $8868E871; B: $E4F1; C: $11D3; D: ($BC, $22, $00, $80, $C7, $3C, $88, $81));
  { Таблиці SMBIOS: 64-бітна точка входу і стара 32-бітна. }
  GuidSmbios3: TGuid_ = (A: $F2FD1544; B: $9794; C: $4A2C; D: ($99, $2E, $E5, $BB, $CF, $20, $E3, $94));
  GuidSmbios: TGuid_ = (A: $EB9D2D31; B: $2D88; C: $11D3; D: ($9A, $16, $00, $90, $27, $3F, $C1, $4D));

var
  System_: PSystemTable;
  Boot: PBootServices;
  MapBuffer: PByte;
  Root4: PQWord;
  NoExecute: QWord = 0;   { біт NX для записів таблиць; 0, коли процесор його не має }

{ Повідомлення ASCII через консоль прошивки. }
procedure Say(Text: PAnsiChar);
var
  Wide: array[0..127] of WideChar;
  I: LongInt;
begin
  I := 0;
  while (Text[I] <> #0) and (I < 125) do
  begin
    Wide[I] := WideChar(Ord(Text[I]));
    Inc(I);
  end;
  Wide[I] := #13;
  Wide[I + 1] := #10;
  Wide[I + 2] := #0;
  System_^.ConOut^.OutputString(System_^.ConOut, @Wide[0]);
end;

procedure Halt_(Text: PAnsiChar);
begin
  Say(Text);
  while True do
    asm
      hlt
    end;
end;

procedure Zero(P: PByte; N: PtrUInt);
var
  I: PtrUInt;
begin
  I := 0;
  while I < N do
  begin
    P[I] := 0;
    Inc(I);
  end;
end;

{ Обнулені сторінки типу LoaderData: ядро вважає їх зайнятими. }
function Pages(Count: PtrUInt): QWord;
var
  Address: QWord;
begin
  { нижче 4 ГіБ: стільки покриває тотожне вікно EPT пробного гостя }
  Address := $FFFFFFFF;
  if Boot^.AllocatePages(1, TypeLoaderData, Count, Address) <> 0 then
    Halt_('WSM-LOADER FAIL: no memory');
  Zero(PByte(PtrUInt(Address)), Count * PageBytes);
  Result := Address;
end;

{ Таблиця наступного рівня за записом Index; створює її, якщо нема. }
function Next(Table: PQWord; Index: PtrUInt): PQWord;
begin
  if (Table[Index] and Present) = 0 then
    Table[Index] := Pages(1) or Present or Writable;
  Result := PQWord(PtrUInt(Table[Index] and AddressMask));
end;

{ Заборона виконання: якщо процесор її вміє, вмикає EFER.NXE і віддає біт NX
  для записів таблиць, інакше 0 (тоді біт був би зарезервованим і дав би #PF). }
function EnableNoExecute: QWord; assembler; nostackframe;
asm
  push rbx
  mov eax, $80000001
  cpuid
  xor rax, rax
  bt edx, 20
  jnc @done
  mov ecx, $C0000080
  rdmsr
  bts eax, 11
  wrmsr
  xor rax, rax
  bts rax, 63
@done:
  pop rbx
end;

procedure Map4K(Virt, Phys, Flags: QWord);
var
  T: PQWord;
begin
  T := Next(Root4, (Virt shr 39) and 511);
  T := Next(T, (Virt shr 30) and 511);
  T := Next(T, (Virt shr 21) and 511);
  T[(Virt shr 12) and 511] := Phys or Flags or Present;
end;

{ Уся пам'ять [0, Limit) двічі: тотожно (щоб пережити зміну CR3) і зі зсувом
  PhysOffset. Обидва вікна ділять ті самі таблиці. }
procedure MapPhysical(Limit: QWord);
var
  Pdpt, Pd: PQWord;
  G, I, Index4: PtrUInt;
begin
  Pdpt := nil;
  Index4 := (PhysOffset shr 39) and 511;
  G := 0;
  while QWord(G) * Gib < Limit do
  begin
    if (G and 511) = 0 then
    begin
      Pdpt := PQWord(PtrUInt(Pages(1)));
      Root4[G shr 9] := QWord(PtrUInt(Pdpt)) or Present or Writable;
      { вікно фізичної пам'яті це дані: виконувати з нього нічого }
      Root4[Index4 + (G shr 9)] := Root4[G shr 9] or NoExecute;
    end;
    Pd := PQWord(PtrUInt(Pages(1)));
    for I := 0 to 511 do
      Pd[I] := (QWord(G) * Gib + QWord(I) * LargeBytes) or Present or Writable or Large;
    Pdpt[G and 511] := QWord(PtrUInt(Pd)) or Present or Writable;
    Inc(G);
  end;
end;

{ Сторінка за адресою 0 не відображається: запис чи читання через nil стає #PF з
  екраном аварії, а не мовчазним псуванням пам'яті. Тотожне вікно дістає власні копії
  таблиць першого гігабайта; вікно PhysOffset лишається цілим і бачить усю пам'ять. }
procedure GuardNullPage;
var
  Shared, Pdpt, Pd, Pt: PQWord;
  I: PtrUInt;
begin
  Shared := PQWord(PtrUInt(Root4[0] and AddressMask));
  Pdpt := PQWord(PtrUInt(Pages(1)));
  for I := 0 to 511 do
    Pdpt[I] := Shared[I];
  Shared := PQWord(PtrUInt(Shared[0] and AddressMask));
  Pd := PQWord(PtrUInt(Pages(1)));
  for I := 0 to 511 do
    Pd[I] := Shared[I];
  Pt := PQWord(PtrUInt(Pages(1)));                   { Pt[0] лишається нулем }
  for I := 1 to 511 do
    Pt[I] := QWord(I) * PageBytes or Present or Writable;
  Pd[0] := QWord(PtrUInt(Pt)) or Present or Writable;
  Pdpt[0] := QWord(PtrUInt(Pd)) or Present or Writable;
  Root4[0] := QWord(PtrUInt(Pdpt)) or Present or Writable;
end;

procedure ReadAt(F: PFile; Position: QWord; Buffer: Pointer; Size: PtrUInt);
var
  Got: PtrUInt;
begin
  Got := Size;
  if (F^.SetPosition(F, Position) <> 0) or (F^.Read(F, Got, Buffer) <> 0) or (Got <> Size) then
    Halt_('WSM-LOADER FAIL: kernel read');
end;

function OpenKernel(Image: Pointer): PFile;
var
  Loaded: ^TLoadedImage;
  Fs: ^TSimpleFs;
  Volume, F: PFile;
  Iface: Pointer;
  Name: array[0..13] of WideChar;
  I: LongInt;
const
  Ascii: PAnsiChar = 'kernel-x86_64';
begin
  Iface := nil;
  if Boot^.HandleProtocol(Image, GuidLoadedImage, Iface) <> 0 then
    Halt_('WSM-LOADER FAIL: loaded image');
  Loaded := Iface;
  if Boot^.HandleProtocol(Loaded^.Device, GuidSimpleFs, Iface) <> 0 then
    Halt_('WSM-LOADER FAIL: file system');
  Fs := Iface;
  Volume := nil;
  if Fs^.OpenVolume(Fs, Volume) <> 0 then
    Halt_('WSM-LOADER FAIL: volume');
  for I := 0 to 13 do
    Name[I] := WideChar(Ord(Ascii[I]));
  F := nil;
  if Volume^.Open(Volume, F, @Name[0], 1, 0) <> 0 then
    Halt_('WSM-LOADER FAIL: no kernel-x86_64');
  Result := F;
end;

{ Кладе PT_LOAD ядра в суцільний кусок пам'яті й відображає за їх адресами. }
function LoadKernel(Image: Pointer): QWord;
var
  F: PFile;
  Header: TElfHeader;
  Segments: array[0..7] of TProgramHeader;
  I: LongInt;
  Low_, High_, Phys, At, PageFlags: QWord;
begin
  F := OpenKernel(Image);
  ReadAt(F, 0, @Header, SizeOf(Header));
  if (Header.Ident[0] <> $7F) or (Header.Ident[1] <> Ord('E')) or (Header.Ident[4] <> 2) or
     (Header.Machine <> 62) or (Header.PhEntSize <> SizeOf(TProgramHeader)) or
     (Header.PhNum = 0) or (Header.PhNum > 8) then
    Halt_('WSM-LOADER FAIL: bad kernel ELF');
  ReadAt(F, Header.PhOff, @Segments, Header.PhNum * SizeOf(TProgramHeader));
  Low_ := High(QWord);
  High_ := 0;
  for I := 0 to Header.PhNum - 1 do
    with Segments[I] do
      if Kind = 1 then
      begin
        if ((VAddr and (PageBytes - 1)) <> 0) or (VAddr < PhysOffset) or (FileSize > MemSize) then
          Halt_('WSM-LOADER FAIL: bad segment');
        if VAddr < Low_ then Low_ := VAddr;
        if VAddr + MemSize > High_ then High_ := VAddr + MemSize;
      end;
  if High_ <= Low_ then
    Halt_('WSM-LOADER FAIL: empty kernel');
  Phys := Pages((High_ - Low_ + PageBytes - 1) div PageBytes);
  for I := 0 to Header.PhNum - 1 do
    with Segments[I] do
      if Kind = 1 then
        if FileSize > 0 then
          ReadAt(F, Offset, Pointer(PtrUInt(Phys + (VAddr - Low_))), FileSize);
  for I := 0 to Header.PhNum - 1 do
    if Segments[I].Kind = 1 then
    begin
      { Права сторінок за сегментом: запис лише даним, виконання лише коду.
        Без with: поле Flags сегмента (32 біти) затуляло б однойменну змінну
        й обрізало біт NX. }
      PageFlags := 0;
      if (Segments[I].Flags and 2) <> 0 then
        PageFlags := Writable;
      if (Segments[I].Flags and 1) = 0 then
        PageFlags := PageFlags or NoExecute;
      At := Segments[I].VAddr;
      while At < Segments[I].VAddr + Segments[I].MemSize do
      begin
        Map4K(At, Phys + (At - Low_), PageFlags);
        Inc(At, PageBytes);
      end;
    end;
  Result := Header.Entry;
end;

{ Ставить режим GOP заданої роздільності. False: такого режиму в переліку нема.
  Відмова прошивки не зупиняє завантаження. }
function UseMode(Gop: Pointer; W, H: LongWord): Boolean;
type
  PGop = ^TGop;
var
  G: PGop;
  Info: PModeInfo;
  InfoSize: PtrUInt;
  Number: LongWord;
begin
  G := PGop(Gop);
  if (G^.Mode^.Info^.Width = W) and (G^.Mode^.Info^.Height = H) then
    Exit(True);
  Number := 0;
  while Number < G^.Mode^.MaxMode do
  begin
    Info := nil;
    if (G^.QueryMode(Gop, Number, InfoSize, Info) = 0) and (Info <> nil) and
      (Info^.Width = W) and (Info^.Height = H) and (Info^.PixelFormat <= 1) then
    begin
      Result := G^.SetMode(Gop, Number) = 0;
      if Result then
        Say('WSM-LOADER screen: mode set')
      else
        Say('WSM-LOADER screen: mode refused');
      Exit;
    end;
    Inc(Number);
  end;
  Result := False;
end;

{ Рідна роздільність монітора за EDID. False: EDID нема. }
function NativeSize(out W, H: LongWord): Boolean;
type
  PEdid = ^TEdid;
  TEdid = record
    Size: LongWord;
    Data: PByte;
  end;
var
  Iface: Pointer;
begin
  W := 0;
  H := 0;
  Iface := nil;
  Result := (Boot^.LocateProtocol(GuidEdidActive, nil, Iface) = 0) and (Iface <> nil) and
    EdidNative(PEdid(Iface)^.Data, PEdid(Iface)^.Size, W, H);
end;

{ Рідна роздільність монітора; у пробній USB-збірці для заліза спершу Full HD.
  Без EDID і без такого режиму лишаємо все як є. }
procedure PreferNative(Gop: Pointer);
var
  W, H: LongWord;
begin
{$IFDEF WSM_USB_PHYSICAL}
  if UseMode(Gop, 1920, 1080) then
    Exit;
{$ENDIF}
  if NativeSize(W, H) then
    UseMode(Gop, W, H);
end;

{ Заповнює поля екрана в BootInfo. }
procedure SetScreen(Info: PByte; out FrameEnd: QWord);
var
  Gop: ^TGop;
  Iface: Pointer;
  Mode: PModeInfo;
begin
  Iface := nil;
  if Boot^.LocateProtocol(GuidGop, nil, Iface) <> 0 then
    Halt_('WSM-LOADER FAIL: no GOP');
  Gop := Iface;
  PreferNative(Iface);
  Mode := Gop^.Mode^.Info;
  if Mode^.PixelFormat > 1 then
    Halt_('WSM-LOADER FAIL: pixel format');
  PLongWord(Info + $18)^ := 0;                       { екран є }
  PQWord(Info + $20)^ := PhysOffset + Gop^.Mode^.FrameBase;
  PQWord(Info + $28)^ := Gop^.Mode^.FrameSize;
  PQWord(Info + $30)^ := Mode^.Width;
  PQWord(Info + $38)^ := Mode^.Height;
  PLongWord(Info + $40)^ := Mode^.PixelFormat;       { 0 RGB, 1 BGR }
  PQWord(Info + $48)^ := 4;
  PQWord(Info + $50)^ := Mode^.PixelsPerScanLine;
  FrameEnd := Gop^.Mode^.FrameBase + Gop^.Mode^.FrameSize;
end;

function KindOf(MemoryType: LongWord): LongWord;
begin
  case MemoryType of
    TypeConventional, TypeBootCode, TypeBootData: Result := 0;   { вільна }
    TypeLoaderCode, TypeLoaderData: Result := 1;                 { зайнята нами }
  else
    Result := 2;
  end;
end;

{ Мапа прошивки -> 24-байтові області; сусідні одного виду зливаються. }
function Regions(Out_: PByte; MapSize, DescriptorSize: PtrUInt): PtrUInt;
var
  List: ^TRegion;
  At: PtrUInt;
  Start, Stop: QWord;
  Kind: LongWord;
begin
  List := Pointer(Out_);
  Result := 0;
  At := 0;
  while At + DescriptorSize <= MapSize do
  begin
    Kind := KindOf(PLongWord(MapBuffer + At)^);
    Start := PQWord(MapBuffer + At + 8)^;
    Stop := Start + PQWord(MapBuffer + At + 24)^ * PageBytes;
    Inc(At, DescriptorSize);
    if Start = 0 then
      Start := PageBytes;                            { нульовий кадр не віддаємо }
    if Stop <= Start then
      Continue;
    if (Result > 0) and (List[Result - 1].Kind = Kind) and (List[Result - 1].Stop = Start) then
      List[Result - 1].Stop := Stop
    else
    begin
      if Result = MaxRegions then
        Break;
      List[Result].Start := Start;
      List[Result].Stop := Stop;
      List[Result].Kind := Kind;
      List[Result].Pad := 0;
      Inc(Result);
    end;
  end;
end;

{ Найвища адреса пам'яті за мапою прошивки. }
function TopOfMemory: QWord;
var
  Size, Key, DescriptorSize, At: PtrUInt;
  Version: LongWord;
  Stop: QWord;
  Kind: LongWord;
begin
  Size := MapBytes;
  if Boot^.GetMemoryMap(Size, MapBuffer, Key, DescriptorSize, Version) <> 0 then
    Halt_('WSM-LOADER FAIL: memory map');
  Result := 4 * Gib;
  At := 0;
  while At + DescriptorSize <= Size do
  begin
    Kind := PLongWord(MapBuffer + At)^;
    Stop := PQWord(MapBuffer + At + 8)^ + PQWord(MapBuffer + At + 24)^ * PageBytes;
    { лише справжня пам'ять: вікна пристроїв бувають за терабайти }
    if (Kind <> 11) and (Kind <> 12) and (Kind <> 0) and (Stop > Result) then
      Result := Stop;
    Inc(At, DescriptorSize);
  end;
end;

{$I wsm_disks.inc}

{$IFDEF WSM_USB_PHYSICAL}
{$I wsm_zond.inc}

{ Пробна збірка: керувати USB ~Вишня~ буде лише після натискання U. Питаємо тут,
  бо клавіатурою ще керує прошивка. Мовчання, інша клавіша чи відсутня консоль
  означають ~лише огляд~. Текст латиницею: шрифт прошивки кирилиці не має. }
function AskUsbDrive: Boolean;
var
  Input_: PTextInput;
  Key: TInputKey;
  I: LongInt;
begin
  Result := False;
  Input_ := PTextInput(System_^.ConIn);
  if Input_ = nil then
    Exit;
  Input_^.Reset(Input_, 0);                      { старі натискання не рахуються }
  Say('USB TRIAL: press U to let Vyshnia drive USB. Waiting 10 seconds.');
  for I := 1 to 100 do
  begin
    if Input_^.ReadKeyStroke(Input_, Key) = 0 then
    begin
      Result := (Key.Unicode_ = WideChar(Ord('u'))) or (Key.Unicode_ = WideChar(Ord('U')));
      Break;
    end;
    Boot^.Stall(100000);
  end;
  if Result then
    Say('USB TRIAL: Vyshnia will drive USB')
  else
    Say('USB TRIAL: inspect only');
end;
{$ENDIF}

{$IFDEF WSM_HYPERVISOR}
{ Пробний вхід у VMX на залізі: лише за окремим натиском V. }
function AskVmx: Boolean;
var
  Input_: PTextInput;
  Key: TInputKey;
  I: LongInt;
begin
  Result := False;
  Input_ := PTextInput(System_^.ConIn);
  if Input_ = nil then
    Exit;
  Input_^.Reset(Input_, 0);
  Say('VMX TRIAL: press V to enter VMX once. Waiting 10 seconds.');
  for I := 1 to 100 do
  begin
    if Input_^.ReadKeyStroke(Input_, Key) = 0 then
    begin
      Result := (Key.Unicode_ = WideChar(Ord('v'))) or (Key.Unicode_ = WideChar(Ord('V')));
      Break;
    end;
    Boot^.Stall(100000);
  end;
  if Result then
    Say('VMX TRIAL: will run. If the screen stops here, power off.')
  else
    Say('VMX TRIAL: skipped');
end;
{$ENDIF}

{ Нова таблиця сторінок, свій GDT і стрибок у ядро. Після зміни CR3 код і стек
  доступні через тотожне вікно. }
procedure Enter(Cr3Value, GdtPointer, BootInfo, Entry: QWord); ms_abi_default; assembler; nostackframe;
asm
  cli
  cld
  mov cr3, rcx
  mov rax, cr0             // WP: ядро теж не пише в сторінки лише для читання
  bts rax, 16
  mov cr0, rax
  lgdt [rdx]
  mov eax, 16
  mov ds, eax
  mov es, eax
  mov ss, eax
  mov fs, eax
  mov gs, eax
  mov rdi, r8
  push 8
  lea rax, [rip + @here]
  push rax
  db $48, $CB              // lretq: перезавантажити CS
@here:
  jmp r9
end;

function EfiMain(Image: Pointer; Table: PSystemTable): TStatus; ms_abi_default; public name '_start';
var
  InfoPhys, ListPhys, GdtPhys, Entry, Limit, FrameEnd, Rsdp, Smbios, Smbios3: QWord;
  Info, Gdt: PByte;
  Size, Key, DescriptorSize, I: PtrUInt;
  Version: LongWord;
  Attempt: LongInt;
begin
  System_ := Table;
  Boot := Table^.BootServices;
  Boot^.SetWatchdogTimer(0, 0, 0, nil);
  Say('WSM-LOADER START');

  MapBuffer := PByte(PtrUInt(Pages(MapBytes div PageBytes)));
  Root4 := PQWord(PtrUInt(Pages(1)));
  InfoPhys := Pages(1);
  ListPhys := Pages(2);                              { 256 * 24 байти }
  GdtPhys := Pages(1);
  Info := PByte(PtrUInt(InfoPhys));

  NoExecute := EnableNoExecute;                      { до першого запису таблиць }
  Entry := LoadKernel(Image);
  SetScreen(Info, FrameEnd);
  Limit := TopOfMemory;
  if FrameEnd > Limit then
    Limit := FrameEnd;
  MapPhysical(Limit);
  GuardNullPage;

  Rsdp := 0;
  Smbios := 0;
  Smbios3 := 0;
  I := 0;
  while I < Table^.TableEntries do
  begin
    if (Table^.Config[I].Guid.A = GuidAcpi20.A) and (Table^.Config[I].Guid.B = GuidAcpi20.B) and
       (Table^.Config[I].Guid.C = GuidAcpi20.C) then
      Rsdp := QWord(PtrUInt(Table^.Config[I].Table));
    if (Table^.Config[I].Guid.A = GuidSmbios3.A) and (Table^.Config[I].Guid.B = GuidSmbios3.B) and
       (Table^.Config[I].Guid.C = GuidSmbios3.C) then
      Smbios3 := QWord(PtrUInt(Table^.Config[I].Table));
    if (Table^.Config[I].Guid.A = GuidSmbios.A) and (Table^.Config[I].Guid.B = GuidSmbios.B) and
       (Table^.Config[I].Guid.C = GuidSmbios.C) then
      Smbios := QWord(PtrUInt(Table^.Config[I].Table));
    Inc(I);
  end;

  Info[$58] := 0;
  PQWord(Info + $60)^ := PhysOffset;
  Info[$70] := Ord(Rsdp = 0);                        { 0 є, 1 нема }
  PQWord(Info + $78)^ := Rsdp;
  if Smbios3 <> 0 then
    Smbios := Smbios3;
  Info[$88] := Ord(Smbios = 0);                      { 0 є, 1 нема }
  PQWord(Info + $90)^ := Smbios;

  { null, код ядра, дані; за ними вказівник для LGDT }
  Gdt := PByte(PtrUInt(GdtPhys));
  PQWord(Gdt + 8)^ := QWord($00AF9A000000FFFF);
  PQWord(Gdt + 16)^ := QWord($00CF92000000FFFF);
  PWord(Gdt + 64)^ := 23;
  PQWord(Gdt + 66)^ := PhysOffset + GdtPhys;

{$IFNDEF WSM_USB_PHYSICAL}
  CollectDisks(Info);
{$ENDIF}
  Say('WSM-LOADER KERNEL');
{$IFDEF WSM_USB_PHYSICAL}
  if AskUsbDrive then
    Info[$80] := $55;                             { читає wsm.bootinfo }
  CollectDisks(Info);
  WriteZondJournal(Image, Info, Limit, Info[$80] = $55);
{$IFDEF WSM_HYPERVISOR}
  if AskVmx then
    Info[$81] := $56;                             { читає wsm.vmx }
{$ENDIF}
{$ENDIF}
  { Ключ мапи міг застаріти: тоді беремо її ще раз. Після першої спроби
    консоллю користуватися вже не можна. }
  for Attempt := 1 to 3 do
  begin
    Size := MapBytes;
    if Boot^.GetMemoryMap(Size, MapBuffer, Key, DescriptorSize, Version) <> 0 then
      Break;
    if Boot^.ExitBootServices(Image, Key) = 0 then
    begin
      PQWord(Info + $08)^ := PhysOffset + ListPhys;
      PQWord(Info + $10)^ := Regions(PByte(PtrUInt(ListPhys)), Size, DescriptorSize);
      Enter(QWord(PtrUInt(Root4)), GdtPhys + 64, PhysOffset + InfoPhys, Entry);
    end;
  end;
  Halt_('WSM-LOADER FAIL: exit boot services');
  Result := 0;
end;

begin
end.
