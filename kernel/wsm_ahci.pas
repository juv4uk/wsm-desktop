{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: AHCI (SATA), freestanding FPC-зріз.

  Навіщо: на машині власника (Gigabyte H170) SATA-диски сидять за контролером PCH із
  класом PCI 01:06:01. Модуль відповідає за клас і за можливості, які контролер сам
  оголошує (регістри CAP, PI, VS), а не за вендора: окремі виробники й моделі тут не
  вгадуються. Усе, чого контролер не пообіцяв, відхиляється, а не обходиться.

  Два рівні, щоб на справжньому залізі нічого не змінювати без потреби:
    1. Огляд (WsmAhciInventory): ЛИШЕ читання регістрів HBA. Нічого не вмикає, не пише й
       не чіпає PCI-команду. Каже, скільки портів, що за пристрій на кожному (за
       сигнатурою) і чи PHY на зв'язку.
    2. Робота з портом (WsmAhciPortOpen): зупиняє двигун порту, ставить свої буфери,
       запускає порт, виконує IDENTIFY і читання секторів. Це змінює стан контролера,
       тому ядро викликає її лише у віртуальній машині; на фізичному залізі це справа
       власника з чеклістом.

  Запис лише з явного дозволу: порт після відкриття читає, а пише тільки після
  WsmAhciAllowWrite (ядро дає його лише у віртуальній машині для власного тому Комори).
  Команд рівно чотири: IDENTIFY DEVICE ($EC), READ DMA EXT ($25), WRITE DMA EXT ($35)
  і FLUSH CACHE EXT ($EA). Скидання HBA, COMRESET і спроби відновити зависле
  обладнання не робляться: збій зупиняє двигун порту й повертає код помилки.

  Не доведено цим модулем: поведінка справжнього PCH, 4Kn-диски (відхиляються),
  диски без LBA48 (відхиляються), порт-мультиплікатори, NCQ, переривання (опитування).

  Походження: специфікації Serial ATA AHCI 1.3.1 (регістри, структури команди) і
  ATA8-ACS (IDENTIFY, READ DMA EXT). Код новий на FPC, нічого не перенесено;
  wsm-os-lisp AHCI не має.

  Модуль без SysUtils, Classes і купи. Доступ до заліза через явні callback-и.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}

unit wsm_ahci;

interface

uses
  wsm_block;

const
  WSM_AHCI_MAX_PORTS = 32;
  WSM_AHCI_DMA_BYTES = 4096;      { одна сторінка: CLB, FIS, таблиця команди, 2 буфери }
  WSM_AHCI_HBA_BYTES = $1100;     { регістри HBA й 32 порти по $80 }

  WSM_AHCI_SIG_ATA   = $00000101;
  WSM_AHCI_SIG_ATAPI = $EB140101;
  WSM_AHCI_SIG_SEMB  = $C33C0101;
  WSM_AHCI_SIG_PM    = $96690101;

type
  TAhciError = (
    aeNone,
    aeBadArgument,       { порожній callback, нульова або невирівняна база, переповнення }
    aeMmio,              { callback відмовив у читанні чи записі регістра }
    aeNotAhci,           { VS/CAP/GHC читаються як 0 або всі одиниці, чи PI суперечить CAP }
    aeNoPorts,           { PI = 0 }
    aeNotEnabled,        { GHC.AE не ввімкнено }
    aeBadPort,           { порт поза 0..31 або не реалізований у PI }
    aeNoDevice,          { PHY без пристрою (DET <> 3) }
    aePhyNotReady,       { пристрій є, але канал не активний (IPM <> 1) }
    aePortNotSata,       { сигнатура не ATA: ATAPI, SEMB, порт-мультиплікатор, невідома }
    aeNoDma64,           { арена вище 4 ГіБ, а HBA не вміє 64-бітні адреси }
    aeBadArena,          { арена порожня, невирівняна або переповнюється }
    aeEngineStuck,       { CR або FR не зникли за бюджет }
    aeDeviceBusy,        { BSY чи DRQ до команди }
    aeNotOpen,           { порт не відкрито або вже в стані збою }
    aeCommandTimeout,    { PxCI не обнулився за бюджет }
    aeTaskFile,          { TFES у PxIS або ERR у PxTFD }
    aeSataError,         { фатальні біти PxSERR або помилка шини в PxIS }
    aeShortTransfer,     { PRDBC не 512 }
    aeIdentifyBad,       { IDENTIFY порожній, ATAPI або без коректних слів }
    aeNoLba48,           { пристрій без LBA48 }
    aeSectorSize,        { логічний сектор не 512 байтів }
    aeEmptyDevice,       { ємність 0 }
    aeOutOfRange,        { LBA за межами ємності }
    aeReadOnly           { запис без дозволу WsmAhciAllowWrite }
  );

  TAhciMmioRead = function(Context: Pointer; Physical: QWord; Width: Byte;
    var Value: LongWord): Boolean; cdecl;
  TAhciMmioWrite = function(Context: Pointer; Physical: QWord; Width: Byte;
    Value: LongWord): Boolean; cdecl;
  TAhciFence = procedure(Context: Pointer);

  TAhciEnv = record
    Context: Pointer;
    MmioRead: TAhciMmioRead;
    MmioWrite: TAhciMmioWrite;
    Fence: TAhciFence;
  end;

  TAhciPortKind = (apkNone, apkSata, apkAtapi, apkOther);

  TAhciPortInfo = record
    Implemented: Boolean;
    Det, Ipm: Byte;
    Sig: LongWord;
    Kind: TAhciPortKind;
  end;

  TAhciHba = record
    Env: TAhciEnv;
    Base: QWord;
    Cap, Ghc, Pi, Vs: LongWord;
    PortLimit: LongWord;        { NP + 1 з CAP }
    SlotCount: LongWord;        { NCS + 1 з CAP }
    Addr64: Boolean;            { CAP.S64A }
    AhciEnabled: Boolean;       { GHC.AE на момент огляду }
    Inventoried: Boolean;
    SataCount: LongWord;        { портів із живим SATA-диском }
    Ports: array[0..WSM_AHCI_MAX_PORTS - 1] of TAhciPortInfo;
  end;
  PAhciHba = ^TAhciHba;

  PAhciDisk = ^TAhciDisk;

  TAhciDisk = record
    Hba: PAhciHba;
    Port: LongWord;
    Mem: PByte;                 { вказівник на арену, WSM_AHCI_DMA_BYTES }
    MemPhys: QWord;             { її фізична адреса, доведена DMA-доказом }
    Budget: LongWord;           { скільки разів опитувати регістр до таймауту }
    Opened: Boolean;
    Failed: Boolean;
    Writable: Boolean;          { лише після WsmAhciAllowWrite }
    Sectors: QWord;
    Model: string[40];
    LastError: TAhciError;
  end;

{ Лише читання. Заповнює H даними контролера й портів. Base це фізична адреса ABAR. }
function WsmAhciInventory(var H: TAhciHba; const Env: TAhciEnv; Base: QWord;
  var Error: TAhciError): Boolean;

{ Ввімкнути GHC.AE, якщо його вимкнено (змінює стан контролера). Лише для віртуальних машин
  або за рішенням власника. }
function WsmAhciEnableAhci(var H: TAhciHba; var Error: TAhciError): Boolean;

{ Відкрити порт: зупинити, поставити буфери, запустити, зробити IDENTIFY. Змінює стан порту. }
function WsmAhciPortOpen(var H: TAhciHba; Port: LongWord; Mem: PByte; MemPhys: QWord;
  Budget: LongWord; var D: TAhciDisk; var Error: TAhciError): Boolean;

{ Прочитати один сектор (512 байтів) за LBA48. Порт має бути відкритий. }
function WsmAhciReadSector(var D: TAhciDisk; Lba: QWord; var Buffer: TBlockBuffer;
  var Error: TAhciError): Boolean;

{ Дозволити запис на вже відкритому порту. Без цього запис відмовляє з aeReadOnly. }
procedure WsmAhciAllowWrite(var D: TAhciDisk);

{ Записати один сектор (512 байтів) за LBA48. }
function WsmAhciWriteSector(var D: TAhciDisk; Lba: QWord; const Buffer: TBlockBuffer;
  var Error: TAhciError): Boolean;

{ Виштовхнути кеш диска на носій. Лише з дозволом на запис. }
function WsmAhciFlush(var D: TAhciDisk; var Error: TAhciError): Boolean;

{ Зупинити двигун порту й лишити його тихим. Безпечно викликати двічі. }
procedure WsmAhciPortClose(var D: TAhciDisk);

{ Блоковий пристрій. WriteBlock і Flush порожні, доки запис не дозволено. }
procedure WsmAhciAsBlockDevice(var D: TAhciDisk; var Dev: TBlockDevice);

implementation

const
  { Регістри HBA. }
  R_CAP = $00; R_GHC = $04; R_VS = $10; R_PI = $0C;
  { Регістри порту, зміщення від $100 + порт * $80. }
  P_CLB = $00; P_CLBU = $04; P_FB = $08; P_FBU = $0C; P_IS = $10; P_IE = $14;
  P_CMD = $18; P_TFD = $20; P_SIG = $24; P_SSTS = $28; P_SERR = $30; P_CI = $38;

  CAP_S64A = LongWord($80000000);
  GHC_AE = LongWord($80000000);
  CMD_ST = $00000001; CMD_FRE = $00000010; CMD_FR = $00004000; CMD_CR = $00008000;
  TFD_ERR = $01; TFD_DRQ = $08; TFD_BSY = $80;
  IS_TFES = LongWord($40000000);
  { HBFS 29, HBDS 28, IFS 27, INFS 26, OFS 24 }
  IS_BUS_ERRORS = LongWord($3D000000);
  SERR_FATAL = $00000F00;

  { Розкладка арени. Усе в одній сторінці. }
  O_CLB = 0;        { 32 слоти по 32 байти = 1024, вирівняно на 1024 }
  O_FIS = 1024;     { приймач FIS 256 байтів, вирівняно на 256 }
  O_CT = 1280;      { таблиця команди: 128 байтів заголовка + PRDT, вирівняно на 128 }
  O_IDENT = 2048;   { буфер IDENTIFY, 512 }
  O_DATA = 2560;    { буфер даних, 512 }

  ATA_IDENTIFY = $EC;
  ATA_READ_DMA_EXT = $25;
  ATA_WRITE_DMA_EXT = $35;
  ATA_FLUSH_EXT = $EA;

function Rd(const H: TAhciHba; Off: LongWord; var V: LongWord): Boolean;
begin
  V := 0;
  if not Assigned(H.Env.MmioRead) then
    begin Rd := False; Exit; end;
  Rd := H.Env.MmioRead(H.Env.Context, H.Base + Off, 4, V);
end;

function Wr(const H: TAhciHba; Off, V: LongWord): Boolean;
begin
  if not Assigned(H.Env.MmioWrite) then
    begin Wr := False; Exit; end;
  Wr := H.Env.MmioWrite(H.Env.Context, H.Base + Off, 4, V);
end;

function PortOff(Port, Reg: LongWord): LongWord;
begin
  PortOff := $100 + Port * $80 + Reg;
end;

function RdP(const H: TAhciHba; Port, Reg: LongWord; var V: LongWord): Boolean;
begin
  RdP := Rd(H, PortOff(Port, Reg), V);
end;

function WrP(const H: TAhciHba; Port, Reg, V: LongWord): Boolean;
begin
  WrP := Wr(H, PortOff(Port, Reg), V);
end;

procedure Fence(const H: TAhciHba);
begin
  if Assigned(H.Env.Fence) then
    H.Env.Fence(H.Env.Context);
end;

function PopCount(V: LongWord): LongWord;
begin
  PopCount := 0;
  while V <> 0 do
  begin
    Inc(PopCount, V and 1);
    V := V shr 1;
  end;
end;

{ ---- огляд ---- }

function WsmAhciInventory(var H: TAhciHba; const Env: TAhciEnv; Base: QWord;
  var Error: TAhciError): Boolean;
var
  I: LongWord;
  Ssts, Sig: LongWord;
  P: ^TAhciPortInfo;
begin
  WsmAhciInventory := False;
  Error := aeNone;
  FillChar(H, SizeOf(H), 0);
  if (not Assigned(Env.MmioRead)) or (Base = 0) or ((Base and 3) <> 0) or
    (Base > High(QWord) - WSM_AHCI_HBA_BYTES) then
  begin
    Error := aeBadArgument;
    Exit;
  end;
  H.Env := Env;
  H.Base := Base;
  if (not Rd(H, R_VS, H.Vs)) or (not Rd(H, R_CAP, H.Cap)) or
    (not Rd(H, R_GHC, H.Ghc)) or (not Rd(H, R_PI, H.Pi)) then
  begin
    Error := aeMmio;
    Exit;
  end;
  { Знятий із шини пристрій читається як одиниці; невмикнений BAR як нулі. }
  if (H.Vs = 0) or (H.Vs = $FFFFFFFF) or (H.Cap = $FFFFFFFF) or (H.Ghc = $FFFFFFFF) or
    (H.Pi = $FFFFFFFF) then
  begin
    Error := aeNotAhci;
    Exit;
  end;
  H.PortLimit := (H.Cap and $1F) + 1;
  H.SlotCount := ((H.Cap shr 8) and $1F) + 1;
  H.Addr64 := (H.Cap and CAP_S64A) <> 0;
  H.AhciEnabled := (H.Ghc and GHC_AE) <> 0;
  if H.Pi = 0 then
  begin
    Error := aeNoPorts;
    Exit;
  end;
  { Реалізованих портів не може бути більше, ніж оголошено в CAP.NP. }
  if PopCount(H.Pi) > H.PortLimit then
  begin
    Error := aeNotAhci;
    Exit;
  end;
  for I := 0 to WSM_AHCI_MAX_PORTS - 1 do
  begin
    P := @H.Ports[I];
    P^.Implemented := ((H.Pi shr I) and 1) <> 0;
    if not P^.Implemented then
      Continue;
    if (not RdP(H, I, P_SSTS, Ssts)) or (not RdP(H, I, P_SIG, Sig)) then
    begin
      Error := aeMmio;
      Exit;
    end;
    P^.Det := Byte(Ssts and $F);
    P^.Ipm := Byte((Ssts shr 8) and $F);
    P^.Sig := Sig;
    P^.Kind := apkNone;
    if P^.Det = 3 then
    begin
      if Sig = WSM_AHCI_SIG_ATA then
      begin
        P^.Kind := apkSata;
        Inc(H.SataCount);
      end
      else if Sig = WSM_AHCI_SIG_ATAPI then
        P^.Kind := apkAtapi
      else
        P^.Kind := apkOther;
    end;
  end;
  H.Inventoried := True;
  WsmAhciInventory := True;
end;

function WsmAhciEnableAhci(var H: TAhciHba; var Error: TAhciError): Boolean;
var
  V: LongWord;
begin
  WsmAhciEnableAhci := False;
  Error := aeNone;
  if not H.Inventoried then
  begin
    Error := aeBadArgument;
    Exit;
  end;
  if not Rd(H, R_GHC, V) then
  begin
    Error := aeMmio;
    Exit;
  end;
  if (V and GHC_AE) = 0 then
  begin
    if not Wr(H, R_GHC, V or GHC_AE) then
    begin
      Error := aeMmio;
      Exit;
    end;
    if not Rd(H, R_GHC, V) then
    begin
      Error := aeMmio;
      Exit;
    end;
    if (V and GHC_AE) = 0 then
    begin
      Error := aeNotEnabled;
      Exit;
    end;
  end;
  H.Ghc := V;
  H.AhciEnabled := True;
  WsmAhciEnableAhci := True;
end;

{ ---- двигун порту ---- }

{ Опитує регістр, поки (значення and Mask) не стане рівним Want. }
function PollBits(const H: TAhciHba; Port, Reg, Mask, Want, Budget: LongWord;
  var Mmio: Boolean): Boolean;
var
  N, V: LongWord;
begin
  Mmio := True;
  N := 0;
  while N < Budget do
  begin
    if not RdP(H, Port, Reg, V) then
    begin
      Mmio := False;
      PollBits := False; Exit;
    end;
    if (V and Mask) = Want then
      begin PollBits := True; Exit; end;
    Inc(N);
  end;
  PollBits := False;
end;

function StopEngine(const H: TAhciHba; Port, Budget: LongWord; var Error: TAhciError): Boolean;
var
  Cmd: LongWord;
  Ok: Boolean;
begin
  StopEngine := False;
  Error := aeNone;
  if not RdP(H, Port, P_CMD, Cmd) then
  begin
    Error := aeMmio;
    Exit;
  end;
  if (Cmd and (CMD_ST or CMD_CR or CMD_FRE or CMD_FR)) = 0 then
    begin StopEngine := True; Exit; end;
  if (Cmd and CMD_ST) <> 0 then
  begin
    if not WrP(H, Port, P_CMD, Cmd and not CMD_ST) then
    begin
      Error := aeMmio;
      Exit;
    end;
  end;
  if not PollBits(H, Port, P_CMD, CMD_CR, 0, Budget, Ok) then
  begin
    if Ok then Error := aeEngineStuck else Error := aeMmio;
    Exit;
  end;
  if not RdP(H, Port, P_CMD, Cmd) then
  begin
    Error := aeMmio;
    Exit;
  end;
  if (Cmd and CMD_FRE) <> 0 then
  begin
    if not WrP(H, Port, P_CMD, Cmd and not CMD_FRE) then
    begin
      Error := aeMmio;
      Exit;
    end;
  end;
  if not PollBits(H, Port, P_CMD, CMD_FR, 0, Budget, Ok) then
  begin
    if Ok then Error := aeEngineStuck else Error := aeMmio;
    Exit;
  end;
  StopEngine := True;
end;

procedure WsmAhciPortClose(var D: TAhciDisk);
var
  E: TAhciError;
begin
  if D.Hba = nil then
    Exit;
  StopEngine(D.Hba^, D.Port, D.Budget, E);
  D.Opened := False;
end;

{ Збій: двигун зупиняється, порт більше не приймає команд. }
procedure Poison(var D: TAhciDisk; E: TAhciError);
var
  Ignore: TAhciError;
begin
  D.LastError := E;
  D.Failed := True;
  D.Opened := False;
  if D.Hba <> nil then
    StopEngine(D.Hba^, D.Port, D.Budget, Ignore);
end;

{ ---- команди ---- }

procedure Put32(P: PByte; Off, V: LongWord);
begin
  P[Off] := Byte(V and $FF);
  P[Off + 1] := Byte((V shr 8) and $FF);
  P[Off + 2] := Byte((V shr 16) and $FF);
  P[Off + 3] := Byte((V shr 24) and $FF);
end;

function Get16(P: PByte; Off: LongWord): Word;
begin
  Get16 := Word(P[Off]) or (Word(P[Off + 1]) shl 8);
end;

{ Виконує одну команду в слоті 0: один PRDT на DataOff (512 байтів), FLUSH без даних. }
function RunCommand(var D: TAhciDisk; Cmd: Byte; Lba: QWord; Count: Word;
  DataOff: LongWord; var Error: TAhciError): Boolean;
var
  H: PAhciHba;
  Ct, Fis: PByte;
  CtPhys, DataPhys: QWord;
  V, Tfd, Isr, N, Flags, Bytes: LongWord;
begin
  RunCommand := False;
  Error := aeNone;
  H := D.Hba;
  if (H = nil) or (not D.Opened) or D.Failed then
  begin
    Error := aeNotOpen;
    Exit;
  end;
  if not RdP(H^, D.Port, P_TFD, Tfd) then
  begin
    Poison(D, aeMmio);
    Error := aeMmio;
    Exit;
  end;
  if (Tfd and (TFD_BSY or TFD_DRQ)) <> 0 then
  begin
    Poison(D, aeDeviceBusy);
    Error := aeDeviceBusy;
    Exit;
  end;
  CtPhys := D.MemPhys + O_CT;
  DataPhys := D.MemPhys + DataOff;
  { Заголовок команди, слот 0: CFL = 5 слів, біт W для запису, число записів PRDT. }
  Flags := 5;
  Bytes := 512;
  if Cmd = ATA_WRITE_DMA_EXT then
    Flags := Flags or (1 shl 6);
  if Cmd = ATA_FLUSH_EXT then
    Bytes := 0
  else
    Flags := Flags or (1 shl 16);
  Put32(D.Mem, O_CLB + 0, Flags);
  Put32(D.Mem, O_CLB + 4, 0);
  Put32(D.Mem, O_CLB + 8, LongWord(CtPhys and $FFFFFFFF));
  Put32(D.Mem, O_CLB + 12, LongWord(CtPhys shr 32));
  { Таблиця команди: 64 байти CFIS, 16 ACMD, 48 резерв, далі PRDT. }
  Ct := D.Mem + O_CT;
  FillChar(Ct^, 144, 0);
  Fis := Ct;
  Fis[0] := $27;                          { H2D register FIS }
  Fis[1] := $80;                          { C = 1: це команда }
  Fis[2] := Cmd;
  Fis[4] := Byte(Lba and $FF);
  Fis[5] := Byte((Lba shr 8) and $FF);
  Fis[6] := Byte((Lba shr 16) and $FF);
  if (Cmd = ATA_READ_DMA_EXT) or (Cmd = ATA_WRITE_DMA_EXT) then
    Fis[7] := $40;                        { режим LBA }
  Fis[8] := Byte((Lba shr 24) and $FF);
  Fis[9] := Byte((Lba shr 32) and $FF);
  Fis[10] := Byte((Lba shr 40) and $FF);
  Fis[12] := Byte(Count and $FF);
  Fis[13] := Byte(Count shr 8);
  Put32(Ct, 128 + 0, LongWord(DataPhys and $FFFFFFFF));
  Put32(Ct, 128 + 4, LongWord(DataPhys shr 32));
  Put32(Ct, 128 + 8, 0);
  Put32(Ct, 128 + 12, 511);               { DBC = байтів - 1, без переривання }
  { Буфер запису вже заповнив той, хто викликав; решта команд чекає дані від диска. }
  if (Cmd = ATA_READ_DMA_EXT) or (Cmd = ATA_IDENTIFY) then
    FillChar((D.Mem + DataOff)^, 512, 0);
  Fence(H^);
  if (not WrP(H^, D.Port, P_IS, $FFFFFFFF)) or (not WrP(H^, D.Port, P_SERR, $FFFFFFFF)) or
    (not WrP(H^, D.Port, P_CI, 1)) then
  begin
    Poison(D, aeMmio);
    Error := aeMmio;
    Exit;
  end;
  N := 0;
  while True do
  begin
    if not RdP(H^, D.Port, P_CI, V) then
    begin
      Poison(D, aeMmio);
      Error := aeMmio;
      Exit;
    end;
    if (V and 1) = 0 then
      Break;
    if not RdP(H^, D.Port, P_IS, Isr) then
    begin
      Poison(D, aeMmio);
      Error := aeMmio;
      Exit;
    end;
    if (Isr and IS_TFES) <> 0 then
    begin
      Poison(D, aeTaskFile);
      Error := aeTaskFile;
      Exit;
    end;
    if (Isr and IS_BUS_ERRORS) <> 0 then
    begin
      Poison(D, aeSataError);
      Error := aeSataError;
      Exit;
    end;
    Inc(N);
    if N >= D.Budget then
    begin
      Poison(D, aeCommandTimeout);
      Error := aeCommandTimeout;
      Exit;
    end;
  end;
  Fence(H^);
  if (not RdP(H^, D.Port, P_IS, Isr)) or (not RdP(H^, D.Port, P_TFD, Tfd)) or
    (not RdP(H^, D.Port, P_SERR, V)) then
  begin
    Poison(D, aeMmio);
    Error := aeMmio;
    Exit;
  end;
  if ((Isr and IS_TFES) <> 0) or ((Tfd and TFD_ERR) <> 0) then
  begin
    Poison(D, aeTaskFile);
    Error := aeTaskFile;
    Exit;
  end;
  if ((Isr and IS_BUS_ERRORS) <> 0) or ((V and SERR_FATAL) <> 0) then
  begin
    Poison(D, aeSataError);
    Error := aeSataError;
    Exit;
  end;
  { Пристрій мав передати рівно сектор, а FLUSH нічого. }
  if (LongWord(D.Mem[O_CLB + 4]) or (LongWord(D.Mem[O_CLB + 5]) shl 8) or
    (LongWord(D.Mem[O_CLB + 6]) shl 16) or (LongWord(D.Mem[O_CLB + 7]) shl 24)) <> Bytes then
  begin
    Poison(D, aeShortTransfer);
    Error := aeShortTransfer;
    Exit;
  end;
  RunCommand := True;
end;

{ ---- IDENTIFY ---- }

function ParseIdentify(var D: TAhciDisk; var Error: TAhciError): Boolean;
var
  Id: PByte;
  I, K: LongInt;
  W0, W83, W106, Ws: Word;
  AllZero, AllOnes: Boolean;
  Ch: Byte;
  Len: LongInt;
begin
  ParseIdentify := False;
  Error := aeIdentifyBad;
  Id := D.Mem + O_IDENT;
  AllZero := True;
  AllOnes := True;
  for I := 0 to 511 do
  begin
    if Id[I] <> 0 then AllZero := False;
    if Id[I] <> $FF then AllOnes := False;
  end;
  if AllZero or AllOnes then
    Exit;
  W0 := Get16(Id, 0);
  if (W0 and $8000) <> 0 then          { ATAPI чи інше, не диск ATA }
    Exit;
  W83 := Get16(Id, 83 * 2);
  { Слово 83 дійсне, лише коли біт 14 = 1 і біт 15 = 0. }
  if ((W83 and $C000) <> $4000) or ((W83 and $0400) = 0) then
  begin
    Error := aeNoLba48;
    Exit;
  end;
  D.Sectors := QWord(Get16(Id, 100 * 2)) or (QWord(Get16(Id, 101 * 2)) shl 16) or
    (QWord(Get16(Id, 102 * 2)) shl 32) or (QWord(Get16(Id, 103 * 2)) shl 48);
  if D.Sectors = 0 then
  begin
    Error := aeEmptyDevice;
    Exit;
  end;
  if D.Sectors >= (QWord(1) shl 48) then
    Exit;                              { LBA48 має 48 біт: більше це сміття }
  W106 := Get16(Id, 106 * 2);
  if ((W106 and $C000) = $4000) and ((W106 and $1000) <> 0) then
  begin
    { Логічний сектор довший за 256 слів. 512 байтів це рівно 256 слів. }
    Ws := Get16(Id, 117 * 2);
    if (Ws <> 256) or (Get16(Id, 118 * 2) <> 0) then
    begin
      Error := aeSectorSize;
      Exit;
    end;
  end;
  { Модель: слова 27..46, у кожному слові перший символ у старшому байті. }
  Len := 0;
  for K := 0 to 19 do
    for I := 0 to 1 do
    begin
      if I = 0 then Ch := Id[(27 + K) * 2 + 1] else Ch := Id[(27 + K) * 2];
      if (Ch < 32) or (Ch > 126) then
        Ch := Ord('?');
      Inc(Len);
      D.Model[Len] := AnsiChar(Ch);
    end;
  D.Model[0] := AnsiChar(Len);
  while (Length(D.Model) > 0) and ((D.Model[Length(D.Model)] = ' ') or
    (D.Model[Length(D.Model)] = '?')) do
    D.Model[0] := AnsiChar(Length(D.Model) - 1);
  Error := aeNone;
  ParseIdentify := True;
end;

{ ---- відкриття порту ---- }

function WsmAhciPortOpen(var H: TAhciHba; Port: LongWord; Mem: PByte; MemPhys: QWord;
  Budget: LongWord; var D: TAhciDisk; var Error: TAhciError): Boolean;
var
  Pt: TAhciPortInfo;
  Ghc, Cmd: LongWord;
  Clb, Fis: QWord;
  Mm: Boolean;
begin
  WsmAhciPortOpen := False;
  Error := aeNone;
  FillChar(D, SizeOf(D), 0);
  if (not H.Inventoried) or (Budget = 0) then
  begin
    Error := aeBadArgument;
    Exit;
  end;
  if (Port >= WSM_AHCI_MAX_PORTS) or (not H.Ports[Port].Implemented) then
  begin
    Error := aeBadPort;
    Exit;
  end;
  Pt := H.Ports[Port];
  if Pt.Det <> 3 then
  begin
    Error := aeNoDevice;
    Exit;
  end;
  if Pt.Kind <> apkSata then
  begin
    Error := aePortNotSata;
    Exit;
  end;
  if Pt.Ipm <> 1 then
  begin
    Error := aePhyNotReady;
    Exit;
  end;
  if (Mem = nil) or (MemPhys = 0) or ((MemPhys and (WSM_AHCI_DMA_BYTES - 1)) <> 0) or
    (MemPhys > High(QWord) - WSM_AHCI_DMA_BYTES) then
  begin
    Error := aeBadArena;
    Exit;
  end;
  if (not H.Addr64) and (MemPhys + WSM_AHCI_DMA_BYTES - 1 > $FFFFFFFF) then
  begin
    Error := aeNoDma64;
    Exit;
  end;
  if not Rd(H, R_GHC, Ghc) then
  begin
    Error := aeMmio;
    Exit;
  end;
  if (Ghc and GHC_AE) = 0 then
  begin
    Error := aeNotEnabled;
    Exit;
  end;
  D.Hba := @H;
  D.Port := Port;
  D.Mem := Mem;
  D.MemPhys := MemPhys;
  D.Budget := Budget;
  D.Model := '';
  FillChar(Mem^, WSM_AHCI_DMA_BYTES, 0);
  { Двигун зупиняємо, перш ніж міняти його адреси. Якщо не зупиняється, більше нічого не чіпаємо. }
  if not StopEngine(H, Port, Budget, Error) then
  begin
    D.Failed := True;
    D.LastError := Error;
    Exit;
  end;
  Clb := MemPhys + O_CLB;
  Fis := MemPhys + O_FIS;
  if (not WrP(H, Port, P_CLB, LongWord(Clb and $FFFFFFFF))) or
    (not WrP(H, Port, P_CLBU, LongWord(Clb shr 32))) or
    (not WrP(H, Port, P_FB, LongWord(Fis and $FFFFFFFF))) or
    (not WrP(H, Port, P_FBU, LongWord(Fis shr 32))) or
    (not WrP(H, Port, P_IE, 0)) or
    (not WrP(H, Port, P_SERR, $FFFFFFFF)) or
    (not WrP(H, Port, P_IS, $FFFFFFFF)) or
    (not RdP(H, Port, P_CMD, Cmd)) or
    (not WrP(H, Port, P_CMD, Cmd or CMD_FRE)) then
  begin
    Poison(D, aeMmio);
    Error := aeMmio;
    Exit;
  end;
  { Двигун стартує лише з готовим пристроєм; скидання (COMRESET) не робимо. }
  if not PollBits(H, Port, P_TFD, TFD_BSY or TFD_DRQ, 0, Budget, Mm) then
  begin
    if Mm then Error := aeDeviceBusy else Error := aeMmio;
    Poison(D, Error);
    Exit;
  end;
  if (not RdP(H, Port, P_CMD, Cmd)) or (not WrP(H, Port, P_CMD, Cmd or CMD_ST)) then
  begin
    Poison(D, aeMmio);
    Error := aeMmio;
    Exit;
  end;
  D.Opened := True;
  if not RunCommand(D, ATA_IDENTIFY, 0, 0, O_IDENT, Error) then
    Exit;
  if not ParseIdentify(D, Error) then
  begin
    Poison(D, Error);
    Exit;
  end;
  WsmAhciPortOpen := True;
end;

function WsmAhciReadSector(var D: TAhciDisk; Lba: QWord; var Buffer: TBlockBuffer;
  var Error: TAhciError): Boolean;
begin
  WsmAhciReadSector := False;
  Error := aeNone;
  if (D.Hba = nil) or (not D.Opened) or D.Failed then
  begin
    Error := aeNotOpen;
    Exit;
  end;
  if Lba >= D.Sectors then
  begin
    Error := aeOutOfRange;
    Exit;
  end;
  if not RunCommand(D, ATA_READ_DMA_EXT, Lba, 1, O_DATA, Error) then
    Exit;
  Move((D.Mem + O_DATA)^, Buffer[0], WSM_BLOCK_SIZE);
  WsmAhciReadSector := True;
end;

procedure WsmAhciAllowWrite(var D: TAhciDisk);
begin
  D.Writable := D.Opened and not D.Failed;
end;

{ Спільні умови запису й FLUSH: відкритий здоровий порт і дозвіл. }
function MayWrite(const D: TAhciDisk; var Error: TAhciError): Boolean;
begin
  Error := aeNone;
  if (D.Hba = nil) or (not D.Opened) or D.Failed then
    Error := aeNotOpen
  else if not D.Writable then
    Error := aeReadOnly;
  MayWrite := Error = aeNone;
end;

function WsmAhciWriteSector(var D: TAhciDisk; Lba: QWord; const Buffer: TBlockBuffer;
  var Error: TAhciError): Boolean;
begin
  WsmAhciWriteSector := False;
  if not MayWrite(D, Error) then
    Exit;
  if Lba >= D.Sectors then
  begin
    Error := aeOutOfRange;
    Exit;
  end;
  Move(Buffer[0], (D.Mem + O_DATA)^, WSM_BLOCK_SIZE);
  WsmAhciWriteSector := RunCommand(D, ATA_WRITE_DMA_EXT, Lba, 1, O_DATA, Error);
end;

function WsmAhciFlush(var D: TAhciDisk; var Error: TAhciError): Boolean;
begin
  WsmAhciFlush := False;
  if not MayWrite(D, Error) then
    Exit;
  WsmAhciFlush := RunCommand(D, ATA_FLUSH_EXT, 0, 0, O_DATA, Error);
end;

function BlockWrite(Context: Pointer; Index: QWord; const Buffer: TBlockBuffer): Boolean;
var
  E: TAhciError;
begin
  BlockWrite := WsmAhciWriteSector(PAhciDisk(Context)^, Index, Buffer, E);
end;

function BlockFlush(Context: Pointer): Boolean;
var
  E: TAhciError;
begin
  BlockFlush := WsmAhciFlush(PAhciDisk(Context)^, E);
end;

function BlockRead(Context: Pointer; Index: QWord; var Buffer: TBlockBuffer): Boolean;
var
  E: TAhciError;
begin
  BlockRead := WsmAhciReadSector(PAhciDisk(Context)^, Index, Buffer, E);
end;

procedure WsmAhciAsBlockDevice(var D: TAhciDisk; var Dev: TBlockDevice);
begin
  FillChar(Dev, SizeOf(Dev), 0);
  Dev.BlockCount := D.Sectors;
  Dev.BlockSize := WSM_BLOCK_SIZE;
  Dev.Context := @D;
  Dev.ReadBlock := @BlockRead;
  if D.Writable then
  begin
    Dev.WriteBlock := @BlockWrite;
    Dev.Flush := @BlockFlush;
  end;
end;

end.
