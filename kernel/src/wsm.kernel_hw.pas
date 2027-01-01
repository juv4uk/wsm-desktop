{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: спільна основа для проб заліза в ядрі (VirtIO, AHCI): доступ до PCI, карта пам'яті
  завантажувача, доведена DMA-сторінка й власне вікно MMIO для BAR.

  Виокремлено з wsm.kernel_virtio, щоб друга проба (AHCI) не копіювала ті самі сторінки
  таблиць і не створювала друге вікно. Вікно MMIO народжується при першому відображенні:
  на машині, де жоден пристрій не просить BAR, таблиці сторінок лишаються такими, якими
  їх залишив завантажувач.

  Нічого не друкує: виклик повертає причину відмови, а маркер ставить викликач.
}
unit wsm.kernel_hw;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm_dma,
  wsm_dma_x86_64,
  wsm_pci_mech1,
  wsm_pci_x86_64,
  wsm_virtio_pci,
  wsm_mmio_map;

type
  PHw = ^THw;
  THw = record
    Pci: TPciMechanism1Context;
    PciCpu: TPciX86CriticalState;
    PciLock: LongWord;
    DmaMap: TDmaX86MemoryMap;
    Regions: PByte;
    RegionCount: QWord;
    PhysOffset: QWord;
    Window: TMmioWindow;
    WindowReady: Boolean;
    WindowFailed: Boolean;
    SetupDone: Boolean;
    SetupReason: PAnsiChar;     { nil, якщо основа готова }
  end;

var
  { Один екземпляр на ядро; усі колбеки отримують його як Context. }
  Hw: THw;

{ Готує основу. Повертає nil при успіху, інакше коротку причину для маркера.
  Повторний виклик повертає той самий результат. }
function WsmHwSetup(BootInfo: Pointer): PAnsiChar;

{ Колбеки під сигнатури модулів kernel/wsm_*.pas. Context це @Hw. }
function WsmHwPciRead32(Context: Pointer; const Bdf: TPCIBdf; Offset: Word;
  var Value: LongWord): Boolean; cdecl;
function WsmHwPciWrite32(Context: Pointer; const Bdf: TPCIBdf; Offset: Word;
  Value: LongWord): Boolean; cdecl;
function WsmHwMmioRead(Context: Pointer; Physical: QWord; Width: Byte;
  var Value: LongWord): Boolean; cdecl;
function WsmHwMmioWrite(Context: Pointer; Physical: QWord; Width: Byte;
  Value: LongWord): Boolean; cdecl;
function WsmHwEnsureMapped(Context: Pointer; Physical, Length: QWord): Boolean; cdecl;
procedure WsmHwFence(Context: Pointer);

{ Сторінка, вирівняна на 4096 усередині буфера. }
function WsmHwAlignedPage(Base: PByte): PByte;

{ Вмикає memory space і bus mastering (біти 1 і 2 команди PCI) і забороняє INTx (біт 10),
  бо драйвери працюють опитуванням. Пише слово команди+статусу з нульовою старшою половиною
  (там статус із бітами ~записати одиницю, щоб скинути~). Читає назад і повертає True лише
  якщо обидва біти стали. Змінює стан пристрою: викликати лише у віртуальній машині або за
  рішенням власника. }
function WsmHwEnablePci(Bus, Dev, Func: Byte): Boolean;
{ Текст ~BB:DD.F~ (малі hex) і десяткове число для назв дисків у вікні. }
function WsmHwBdfName(Bus, Dev, Func: Byte): ShortString;
function WsmHwDecName(N: LongWord): ShortString;

implementation

uses
  wsm.bootinfo,
  wsm.memmap,
  wsm_virtio_x86_64;

var
  { Три сторінки таблиць вікна MMIO (PDPT, PD, PT) і запас на вирівнювання. }
  TablePool: array[0..4 * 4096 - 1] of Byte;

function WsmHwAlignedPage(Base: PByte): PByte;
begin
  WsmHwAlignedPage := PByte((PtrUInt(Base) + 4095) and not PtrUInt(4095));
end;

function WsmHwPciRead32(Context: Pointer; const Bdf: TPCIBdf; Offset: Word;
  var Value: LongWord): Boolean; cdecl;
begin
  WsmHwPciRead32 := WsmPciMechanism1Read32(@PHw(Context)^.Pci, Bdf, Offset, Value);
end;

function WsmHwPciWrite32(Context: Pointer; const Bdf: TPCIBdf; Offset: Word;
  Value: LongWord): Boolean; cdecl;
begin
  WsmHwPciWrite32 := WsmPciMechanism1Write32(@PHw(Context)^.Pci, Bdf, Offset, Value);
end;

function WsmHwMmioRead(Context: Pointer; Physical: QWord; Width: Byte;
  var Value: LongWord): Boolean; cdecl;
begin
  WsmHwMmioRead := WsmVirtioX86MmioRead(@PHw(Context)^.Window, Physical, Width, Value);
end;

function WsmHwMmioWrite(Context: Pointer; Physical: QWord; Width: Byte;
  Value: LongWord): Boolean; cdecl;
begin
  WsmHwMmioWrite := WsmVirtioX86MmioWrite(@PHw(Context)^.Window, Physical, Width, Value);
end;

{ Діапазон придатний для читання через пряме відображення лише якщо його цілком покриває
  карта пам'яті завантажувача: завантажувач відображає все до кінця карти. }
function CbReadable(Context: Pointer; Physical, Length: QWord): Boolean; cdecl;
var
  Ov, Cov: Boolean;
begin
  CbReadable := WsmMemMapRange(PHw(Context)^.Regions, PHw(Context)^.RegionCount,
    Physical, Length, Ov, Cov) and Cov;
end;

{ ОЗП (вільна чи зайнята завантажувачем) відображати як MMIO не можна. Невідоме це відмова. }
function CbIsRam(Context: Pointer; Physical, Length: QWord): Boolean; cdecl;
var
  Ov, Cov: Boolean;
begin
  if not WsmMemMapRange(PHw(Context)^.Regions, PHw(Context)^.RegionCount,
    Physical, Length, Ov, Cov) then
    Exit(True);
  CbIsRam := Ov;
end;

{ Вікно MMIO народжується при першому відображенні. }
function EnsureWindow: Boolean;
var
  Cr3, Pml4Phys, Phys1, Phys2, Phys3: QWord;
  Tables: PByte;
  Err: TDmaError;
  MErr: TMmioError;
begin
  if Hw.WindowReady then
    Exit(True);
  if Hw.WindowFailed then
    Exit(False);
  Hw.WindowFailed := True;
  Cr3 := WsmPciX86ReadCr3;
  Pml4Phys := Cr3 and QWord($000FFFFFFFFFF000);
  if not CbReadable(@Hw, Pml4Phys, 4096) then
    Exit(False);
  Tables := WsmHwAlignedPage(@TablePool[0]);
  if not WsmDmaTranslateVirtual(Cr3, QWord(PtrUInt(Tables)), @Hw.DmaMap,
    @WsmDmaX86ReadPhysical64, Phys1, Err) then
    Exit(False);
  if not WsmDmaTranslateVirtual(Cr3, QWord(PtrUInt(Tables)) + 4096, @Hw.DmaMap,
    @WsmDmaX86ReadPhysical64, Phys2, Err) then
    Exit(False);
  if not WsmDmaTranslateVirtual(Cr3, QWord(PtrUInt(Tables)) + 8192, @Hw.DmaMap,
    @WsmDmaX86ReadPhysical64, Phys3, Err) then
    Exit(False);
  if not WsmMmioWindowInit(Hw.Window, PQWord(PtrUInt(Hw.PhysOffset + Pml4Phys)),
    PQWord(Tables), PQWord(Tables + 4096), PQWord(Tables + 8192),
    Phys1, Phys2, Phys3, @Hw, @CbIsRam, MErr) then
    Exit(False);
  Hw.WindowReady := True;
  Hw.WindowFailed := False;
  EnsureWindow := True;
end;

function WsmHwEnsureMapped(Context: Pointer; Physical, Length: QWord): Boolean; cdecl;
begin
  if not EnsureWindow then
    Exit(False);
  WsmHwEnsureMapped := WsmVirtioX86EnsureMapped(@Hw.Window, Physical, Length);
end;

procedure WsmHwFence(Context: Pointer);
begin
  WsmVirtioX86Fence(nil);
end;

function WsmHwEnablePci(Bus, Dev, Func: Byte): Boolean;
var
  Bdf: TPCIBdf;
  Cmd: LongWord;
begin
  Bdf.Bus := Bus;
  Bdf.Device := Dev;
  Bdf.Func := Func;
  if not WsmHwPciRead32(@Hw, Bdf, $04, Cmd) then
    Exit(False);
  if (Cmd and $06) <> $06 then
  begin
    if not WsmHwPciWrite32(@Hw, Bdf, $04, (Cmd and $0000FFFF) or $0406) then
      Exit(False);
    if not WsmHwPciRead32(@Hw, Bdf, $04, Cmd) then
      Exit(False);
  end;
  WsmHwEnablePci := (Cmd and $06) = $06;
end;

function WsmHwSetup(BootInfo: Pointer): PAnsiChar;
var
  Diag: QWord;
begin
  if Hw.SetupDone then
    Exit(Hw.SetupReason);
  FillChar(Hw, SizeOf(Hw), 0);
  Hw.SetupDone := True;
  Hw.SetupReason := 'no-physical-offset';
  if WsmBootInfoReadPhysicalMemoryOffset(BootInfo, Hw.PhysOffset, Diag) <>
    WSM_BOOTINFO_STATUS_OK then
    Exit(Hw.SetupReason);
  Hw.SetupReason := 'no-memory-map';
  if not WsmMemMapRegionsFromBootInfo(PByte(BootInfo), Hw.Regions, Hw.RegionCount) then
    Exit(Hw.SetupReason);
  Hw.SetupReason := 'bad-direct-map';
  if not WsmDmaX86Init(Hw.DmaMap, Hw.PhysOffset, @Hw, @CbReadable) then
    Exit(Hw.SetupReason);
  Hw.SetupReason := 'pci-bind';
  if not WsmPciMechanism1BindX86(Hw.Pci, @Hw.PciLock, @Hw.PciCpu) then
    Exit(Hw.SetupReason);
  Hw.SetupReason := nil;
  WsmHwSetup := nil;
end;

function HexDigitChar(N: LongWord): Char;
begin
  if N < 10 then HexDigitChar := Chr(Ord('0') + N)
  else HexDigitChar := Chr(Ord('a') + N - 10);
end;

function WsmHwBdfName(Bus, Dev, Func: Byte): ShortString;
begin
  WsmHwBdfName := HexDigitChar(Bus shr 4) + HexDigitChar(Bus and 15) + ':' +
    HexDigitChar(Dev shr 4) + HexDigitChar(Dev and 15) + '.' + HexDigitChar(Func and 7);
end;

function WsmHwDecName(N: LongWord): ShortString;
var
  Buf: ShortString;
begin
  if N = 0 then
    Exit('0');
  Buf := '';
  while N > 0 do
  begin
    Buf := Chr(Ord('0') + N mod 10) + Buf;
    N := N div 10;
  end;
  WsmHwDecName := Buf;
end;

end.