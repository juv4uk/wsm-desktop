{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: сп╕льна основа для проб зал╕за в ядр╕ (VirtIO, AHCI): доступ до PCI, карта пам'ят╕
  завантажувача, доведена DMA-стор╕нка й власне в╕кно MMIO для BAR.

  Виокремлено з wsm.kernel_virtio, щоб друга проба (AHCI) не коп╕ювала т╕ сам╕ стор╕нки
  таблиць ╕ не створювала друге в╕кно. В╕кно MMIO народжу╓ться при першому в╕дображенн╕:
  на машин╕, де жоден пристр╕й не просить BAR, таблиц╕ стор╕нок лишаються такими, якими
  ╖х залишив завантажувач.

  Н╕чого не друку╓: виклик поверта╓ причину в╕дмови, а маркер ставить викликач.
}
unit wsm.kernel_hw;

{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
  { Один екземпляр на ядро; ус╕ колбеки отримують його як Context. }
  Hw: THw;

{ Готу╓ основу. Поверта╓ nil при усп╕ху, ╕накше коротку причину для маркера.
  Повторний виклик поверта╓ той самий результат. }
function WsmHwSetup(BootInfo: Pointer): PAnsiChar;

{ Колбеки п╕д сигнатури модул╕в kernel/wsm_*.pas. Context це @Hw. }
function WsmHwPciRead32(Context: Pointer; const Bdf: TPCIBdf; Offset: Word;
  out Value: LongWord): Boolean; cdecl;
function WsmHwPciWrite32(Context: Pointer; const Bdf: TPCIBdf; Offset: Word;
  Value: LongWord): Boolean; cdecl;
function WsmHwMmioRead(Context: Pointer; Physical: QWord; Width: Byte;
  out Value: LongWord): Boolean; cdecl;
function WsmHwMmioWrite(Context: Pointer; Physical: QWord; Width: Byte;
  Value: LongWord): Boolean; cdecl;
function WsmHwEnsureMapped(Context: Pointer; Physical, Length: QWord): Boolean; cdecl;
procedure WsmHwFence(Context: Pointer);

{ Стор╕нка, вир╕вняна на 4096 усередин╕ буфера. }
function WsmHwAlignedPage(Base: PByte): PByte;

{ Вмика╓ memory space ╕ bus mastering (б╕ти 1 ╕ 2 команди PCI) ╕ забороня╓ INTx (б╕т 10),
  бо драйвери працюють опитуванням. Пише слово команди+статусу з нульовою старшою половиною
  (там статус ╕з б╕тами ~записати одиницю, щоб скинути~). Чита╓ назад ╕ поверта╓ True лише
  якщо обидва б╕ти стали. Зм╕ню╓ стан пристрою: викликати лише у в╕ртуальн╕й машин╕ або за
  р╕шенням власника. }
function WsmHwEnablePci(Bus, Dev, Func: Byte): Boolean;
{ Текст ~BB:DD.F~ (мал╕ hex) ╕ десяткове число для назв диск╕в у в╕кн╕. }
function WsmHwBdfName(Bus, Dev, Func: Byte): ShortString;
function WsmHwDecName(N: LongWord): ShortString;

implementation

uses
  wsm.bootinfo,
  wsm.memmap,
  wsm_virtio_x86_64;

var
  { Три стор╕нки таблиць в╕кна MMIO (PDPT, PD, PT) ╕ запас на вир╕внювання. }
  TablePool: array[0..4 * 4096 - 1] of Byte;

function WsmHwAlignedPage(Base: PByte): PByte;
begin
  Result := PByte((PtrUInt(Base) + 4095) and not PtrUInt(4095));
end;

function WsmHwPciRead32(Context: Pointer; const Bdf: TPCIBdf; Offset: Word;
  out Value: LongWord): Boolean; cdecl;
begin
  Result := WsmPciMechanism1Read32(@PHw(Context)^.Pci, Bdf, Offset, Value);
end;

function WsmHwPciWrite32(Context: Pointer; const Bdf: TPCIBdf; Offset: Word;
  Value: LongWord): Boolean; cdecl;
begin
  Result := WsmPciMechanism1Write32(@PHw(Context)^.Pci, Bdf, Offset, Value);
end;

function WsmHwMmioRead(Context: Pointer; Physical: QWord; Width: Byte;
  out Value: LongWord): Boolean; cdecl;
begin
  Result := WsmVirtioX86MmioRead(@PHw(Context)^.Window, Physical, Width, Value);
end;

function WsmHwMmioWrite(Context: Pointer; Physical: QWord; Width: Byte;
  Value: LongWord): Boolean; cdecl;
begin
  Result := WsmVirtioX86MmioWrite(@PHw(Context)^.Window, Physical, Width, Value);
end;

{ Д╕апазон придатний для читання через пряме в╕дображення лише якщо його ц╕лком покрива╓
  карта пам'ят╕ завантажувача: завантажувач в╕добража╓ все до к╕нця карти. }
function CbReadable(Context: Pointer; Physical, Length: QWord): Boolean; cdecl;
var
  Ov, Cov: Boolean;
begin
  Result := WsmMemMapRange(PHw(Context)^.Regions, PHw(Context)^.RegionCount,
    Physical, Length, Ov, Cov) and Cov;
end;

{ ОЗП (в╕льна чи зайнята завантажувачем) в╕дображати як MMIO не можна. Нев╕доме це в╕дмова. }
function CbIsRam(Context: Pointer; Physical, Length: QWord): Boolean; cdecl;
var
  Ov, Cov: Boolean;
begin
  if not WsmMemMapRange(PHw(Context)^.Regions, PHw(Context)^.RegionCount,
    Physical, Length, Ov, Cov) then
    Exit(True);
  Result := Ov;
end;

{ В╕кно MMIO народжу╓ться при першому в╕дображенн╕. }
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
  Result := True;
end;

function WsmHwEnsureMapped(Context: Pointer; Physical, Length: QWord): Boolean; cdecl;
begin
  if not EnsureWindow then
    Exit(False);
  Result := WsmVirtioX86EnsureMapped(@Hw.Window, Physical, Length);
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
  Result := (Cmd and $06) = $06;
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
  Result := nil;
end;

function HexDigitChar(N: LongWord): Char;
begin
  if N < 10 then Result := Chr(Ord('0') + N)
  else Result := Chr(Ord('a') + N - 10);
end;

function WsmHwBdfName(Bus, Dev, Func: Byte): ShortString;
begin
  Result := HexDigitChar(Bus shr 4) + HexDigitChar(Bus and 15) + ':' +
    HexDigitChar(Dev shr 4) + HexDigitChar(Dev and 15) + '.' + HexDigitChar(Func and 7);
end;

function WsmHwDecName(N: LongWord): ShortString;
begin
  if N = 0 then
    Exit('0');
  Result := '';
  while N > 0 do
  begin
    Result := Chr(Ord('0') + N mod 10) + Result;
    N := N div 10;
  end;
end;

end.