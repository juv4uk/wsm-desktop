{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K6: AHCI (SATA) лише для читання, freestanding FPC-зр[U+2555]з.

  Нав[U+2555]що: на машин[U+2555] власника (Gigabyte H170) SATA-диски сидять за контролером PCH [U+2555]з
  класом PCI 01:06:01. Модуль в[U+2555]дпов[U+2555]да[U+2553] за клас [U+2555] за можливост[U+2555], як[U+2555] контролер сам
  оголошу[U+2553] (рег[U+2555]стри CAP, PI, VS), а не за вендора: окрем[U+2555] виробники й модел[U+2555] тут не
  вгадуються. Усе, чого контролер не пооб[U+2555]цяв, в[U+2555]дхиля[U+2553]ться, а не обходиться.

  Два р[U+2555]вн[U+2555], щоб на справжньому зал[U+2555]з[U+2555] н[U+2555]чого не зм[U+2555]нювати без потреби:
    1. Огляд (WsmAhciInventory): ЛИШЕ читання рег[U+2555]стр[U+2555]в HBA. Н[U+2555]чого не вмика[U+2553], не пише й
       не ч[U+2555]па[U+2553] PCI-команду. Каже, ск[U+2555]льки порт[U+2555]в, що за пристр[U+2555]й на кожному (за
       сигнатурою) [U+2555] чи PHY на зв'язку.
    2. Робота з портом (WsmAhciPortOpen): зупиня[U+2553] двигун порту, ставить сво[U+2556] буфери,
       запуска[U+2553] порт, викону[U+2553] IDENTIFY [U+2555] читання сектор[U+2555]в. Це зм[U+2555]ню[U+2553] стан контролера,
       тому ядро виклика[U+2553] [U+2556][U+2556] лише у в[U+2555]ртуальн[U+2555]й машин[U+2555]; на ф[U+2555]зичному зал[U+2555]з[U+2555] це справа
       власника з чекл[U+2555]стом.

  Лише читання за побудовою: у модул[U+2555] нема[U+2553] жодно[U+2556] команди запису. Команди р[U+2555]вно дв[U+2555]:
  IDENTIFY DEVICE ($EC) [U+2555] READ DMA EXT ($25). Скидання HBA, COMRESET [U+2555] спроби в[U+2555]дновити
  зависле обладнання не робляться: зб[U+2555]й зупиня[U+2553] двигун порту й поверта[U+2553] код помилки.

  Не доведено цим модулем: повед[U+2555]нка справжнього PCH, 4Kn-диски (в[U+2555]дхиляються),
  диски без LBA48 (в[U+2555]дхиляються), порт-мультипл[U+2555]катори, NCQ, переривання (опитування).

  Походження: специф[U+2555]кац[U+2555][U+2556] Serial ATA AHCI 1.3.1 (рег[U+2555]стри, структури команди) [U+2555]
  ATA8-ACS (IDENTIFY, READ DMA EXT). Код новий на FPC, н[U+2555]чого не перенесено;
  wsm-os-lisp AHCI не ма[U+2553].

  Модуль без SysUtils, Classes [U+2555] купи. Доступ до зал[U+2555]за через явн[U+2555] callback-и.
}
{$mode objfpc}{$H+}{$Q-}{$R-}
{$codepage 21866}

unit wsm_ahci;

interface

uses
  wsm_block;

const
  WSM_AHCI_MAX_PORTS = 32;
  WSM_AHCI_DMA_BYTES = 4096;      { одна стор[U+2555]нка: CLB, FIS, таблиця команди, 2 буфери }
  WSM_AHCI_HBA_BYTES = $1100;     { рег[U+2555]стри HBA й 32 порти по $80 }

  WSM_AHCI_SIG_ATA   = $00000101;
  WSM_AHCI_SIG_ATAPI = $EB140101;
  WSM_AHCI_SIG_SEMB  = $C33C0101;
  WSM_AHCI_SIG_PM    = $96690101;

type
  TAhciError = (
    aeNone,
    aeBadArgument,       { порожн[U+2555]й callback, нульова або невир[U+2555]вняна база, переповнення }
    aeMmio,              { callback в[U+2555]дмовив у читанн[U+2555] чи запис[U+2555] рег[U+2555]стра }
    aeNotAhci,           { VS/CAP/GHC читаються як 0 або вс[U+2555] одиниц[U+2555], чи PI суперечить CAP }
    aeNoPorts,           { PI = 0 }
    aeNotEnabled,        { GHC.AE не вв[U+2555]мкнено }
    aeBadPort,           { порт поза 0..31 або не реал[U+2555]зований у PI }
    aeNoDevice,          { PHY без пристрою (DET <> 3) }
    aePhyNotReady,       { пристр[U+2555]й [U+2553], але канал не активний (IPM <> 1) }
    aePortNotSata,       { сигнатура не ATA: ATAPI, SEMB, порт-мультипл[U+2555]катор, нев[U+2555]дома }
    aeNoDma64,           { арена вище 4 Г[U+2555]Б, а HBA не вм[U+2555][U+2553] 64-б[U+2555]тн[U+2555] адреси }
    aeBadArena,          { арена порожня, невир[U+2555]вняна або переповню[U+2553]ться }
    aeEngineStuck,       { CR або FR не зникли за бюджет }
    aeDeviceBusy,        { BSY чи DRQ до команди }
    aeNotOpen,           { порт не в[U+2555]дкрито або вже в стан[U+2555] збою }
    aeCommandTimeout,    { PxCI не обнулився за бюджет }
    aeTaskFile,          { TFES у PxIS або ERR у PxTFD }
    aeSataError,         { фатальн[U+2555] б[U+2555]ти PxSERR або помилка шини в PxIS }
    aeShortTransfer,     { PRDBC не 512 }
    aeIdentifyBad,       { IDENTIFY порожн[U+2555]й, ATAPI або без коректних сл[U+2555]в }
    aeNoLba48,           { пристр[U+2555]й без LBA48 }
    aeSectorSize,        { лог[U+2555]чний сектор не 512 байт[U+2555]в }
    aeEmptyDevice,       { [U+2553]мн[U+2555]сть 0 }
    aeOutOfRange         { LBA за межами [U+2553]мност[U+2555] }
  );

  TAhciMmioRead = function(Context: Pointer; Physical: QWord; Width: Byte;
    out Value: LongWord): Boolean; cdecl;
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
    SataCount: LongWord;        { порт[U+2555]в [U+2555]з живим SATA-диском }
    Ports: array[0..WSM_AHCI_MAX_PORTS - 1] of TAhciPortInfo;
  end;
  PAhciHba = ^TAhciHba;

  PAhciDisk = ^TAhciDisk;

  TAhciDisk = record
    Hba: PAhciHba;
    Port: LongWord;
    Mem: PByte;                 { вказ[U+2555]вник на арену, WSM_AHCI_DMA_BYTES }
    MemPhys: QWord;             { [U+2556][U+2556] ф[U+2555]зична адреса, доведена DMA-доказом }
    Budget: LongWord;           { ск[U+2555]льки раз[U+2555]в опитувати рег[U+2555]стр до таймауту }
    Opened: Boolean;
    Failed: Boolean;
    Sectors: QWord;
    Model: string[40];
    LastError: TAhciError;
  end;

{ Лише читання. Заповню[U+2553] H даними контролера й порт[U+2555]в. Base це ф[U+2555]зична адреса ABAR. }
function WsmAhciInventory(var H: TAhciHba; const Env: TAhciEnv; Base: QWord;
  out Error: TAhciError): Boolean;

{ Вв[U+2555]мкнути GHC.AE, якщо його вимкнено (зм[U+2555]ню[U+2553] стан контролера). Лише для в[U+2555]ртуальних машин
  або за р[U+2555]шенням власника. }
function WsmAhciEnableAhci(var H: TAhciHba; out Error: TAhciError): Boolean;

{ В[U+2555]дкрити порт: зупинити, поставити буфери, запустити, зробити IDENTIFY. Зм[U+2555]ню[U+2553] стан порту. }
function WsmAhciPortOpen(var H: TAhciHba; Port: LongWord; Mem: PByte; MemPhys: QWord;
  Budget: LongWord; var D: TAhciDisk; out Error: TAhciError): Boolean;

{ Прочитати один сектор (512 байт[U+2555]в) за LBA48. Порт ма[U+2553] бути в[U+2555]дкритий. }
function WsmAhciReadSector(var D: TAhciDisk; Lba: QWord; var Buffer: TBlockBuffer;
  out Error: TAhciError): Boolean;

{ Зупинити двигун порту й лишити його тихим. Безпечно викликати дв[U+2555]ч[U+2555]. }
procedure WsmAhciPortClose(var D: TAhciDisk);

{ Блоковий пристр[U+2555]й лише для читання: WriteBlock [U+2555] Flush порожн[U+2555]. }
procedure WsmAhciAsBlockDevice(var D: TAhciDisk; out Dev: TBlockDevice);

implementation

const
  { Рег[U+2555]стри HBA. }
  R_CAP = $00; R_GHC = $04; R_VS = $10; R_PI = $0C;
  { Рег[U+2555]стри порту, зм[U+2555]щення в[U+2555]д $100 + порт * $80. }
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

  { Розкладка арени. Усе в одн[U+2555]й стор[U+2555]нц[U+2555]. }
  O_CLB = 0;        { 32 слоти по 32 байти = 1024, вир[U+2555]вняно на 1024 }
  O_FIS = 1024;     { приймач FIS 256 байт[U+2555]в, вир[U+2555]вняно на 256 }
  O_CT = 1280;      { таблиця команди: 128 байт[U+2555]в заголовка + PRDT, вир[U+2555]вняно на 128 }
  O_IDENT = 2048;   { буфер IDENTIFY, 512 }
  O_DATA = 2560;    { буфер даних, 512 }

  ATA_IDENTIFY = $EC;
  ATA_READ_DMA_EXT = $25;

function Rd(const H: TAhciHba; Off: LongWord; out V: LongWord): Boolean;
begin
  V := 0;
  if not Assigned(H.Env.MmioRead) then
    Exit(False);
  Result := H.Env.MmioRead(H.Env.Context, H.Base + Off, 4, V);
end;

function Wr(const H: TAhciHba; Off, V: LongWord): Boolean;
begin
  if not Assigned(H.Env.MmioWrite) then
    Exit(False);
  Result := H.Env.MmioWrite(H.Env.Context, H.Base + Off, 4, V);
end;

function PortOff(Port, Reg: LongWord): LongWord;
begin
  Result := $100 + Port * $80 + Reg;
end;

function RdP(const H: TAhciHba; Port, Reg: LongWord; out V: LongWord): Boolean;
begin
  Result := Rd(H, PortOff(Port, Reg), V);
end;

function WrP(const H: TAhciHba; Port, Reg, V: LongWord): Boolean;
begin
  Result := Wr(H, PortOff(Port, Reg), V);
end;

procedure Fence(const H: TAhciHba);
begin
  if Assigned(H.Env.Fence) then
    H.Env.Fence(H.Env.Context);
end;

function PopCount(V: LongWord): LongWord;
begin
  Result := 0;
  while V <> 0 do
  begin
    Inc(Result, V and 1);
    V := V shr 1;
  end;
end;

{ ---- огляд ---- }

function WsmAhciInventory(var H: TAhciHba; const Env: TAhciEnv; Base: QWord;
  out Error: TAhciError): Boolean;
var
  I: LongWord;
  Ssts, Sig: LongWord;
  P: ^TAhciPortInfo;
begin
  Result := False;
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
  { Знятий [U+2555]з шини пристр[U+2555]й чита[U+2553]ться як одиниц[U+2555]; невмикнений BAR як нул[U+2555]. }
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
  { Реал[U+2555]зованих порт[U+2555]в не може бути б[U+2555]льше, н[U+2555]ж оголошено в CAP.NP. }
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
  Result := True;
end;

function WsmAhciEnableAhci(var H: TAhciHba; out Error: TAhciError): Boolean;
var
  V: LongWord;
begin
  Result := False;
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
  Result := True;
end;

{ ---- двигун порту ---- }

{ Опиту[U+2553] рег[U+2555]стр, поки (значення and Mask) не стане р[U+2555]вним Want. }
function PollBits(const H: TAhciHba; Port, Reg, Mask, Want, Budget: LongWord;
  out Mmio: Boolean): Boolean;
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
      Exit(False);
    end;
    if (V and Mask) = Want then
      Exit(True);
    Inc(N);
  end;
  Result := False;
end;

function StopEngine(const H: TAhciHba; Port, Budget: LongWord; out Error: TAhciError): Boolean;
var
  Cmd: LongWord;
  Ok: Boolean;
begin
  Result := False;
  Error := aeNone;
  if not RdP(H, Port, P_CMD, Cmd) then
  begin
    Error := aeMmio;
    Exit;
  end;
  if (Cmd and (CMD_ST or CMD_CR or CMD_FRE or CMD_FR)) = 0 then
    Exit(True);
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
  Result := True;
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

{ Зб[U+2555]й: двигун зупиня[U+2553]ться, порт б[U+2555]льше не прийма[U+2553] команд. }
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
  Result := Word(P[Off]) or (Word(P[Off + 1]) shl 8);
end;

{ Викону[U+2553] одну команду в слот[U+2555] 0 з одним PRDT на DataOff (512 байт[U+2555]в). }
function RunCommand(var D: TAhciDisk; Cmd: Byte; Lba: QWord; Count: Word;
  DataOff: LongWord; out Error: TAhciError): Boolean;
var
  H: PAhciHba;
  Ct, Fis: PByte;
  CtPhys, DataPhys: QWord;
  V, Tfd, Isr, N: LongWord;
begin
  Result := False;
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
  { Заголовок команди, слот 0: CFL = 5 сл[U+2555]в, читання (W = 0), один запис PRDT. }
  Put32(D.Mem, O_CLB + 0, 5 or (1 shl 16));
  Put32(D.Mem, O_CLB + 4, 0);
  Put32(D.Mem, O_CLB + 8, LongWord(CtPhys and $FFFFFFFF));
  Put32(D.Mem, O_CLB + 12, LongWord(CtPhys shr 32));
  { Таблиця команди: 64 байти CFIS, 16 ACMD, 48 резерв, дал[U+2555] PRDT. }
  Ct := D.Mem + O_CT;
  FillChar(Ct^, 144, 0);
  Fis := Ct;
  Fis[0] := $27;                          { H2D register FIS }
  Fis[1] := $80;                          { C = 1: це команда }
  Fis[2] := Cmd;
  Fis[4] := Byte(Lba and $FF);
  Fis[5] := Byte((Lba shr 8) and $FF);
  Fis[6] := Byte((Lba shr 16) and $FF);
  if Cmd = ATA_READ_DMA_EXT then
    Fis[7] := $40;                        { режим LBA }
  Fis[8] := Byte((Lba shr 24) and $FF);
  Fis[9] := Byte((Lba shr 32) and $FF);
  Fis[10] := Byte((Lba shr 40) and $FF);
  Fis[12] := Byte(Count and $FF);
  Fis[13] := Byte(Count shr 8);
  Put32(Ct, 128 + 0, LongWord(DataPhys and $FFFFFFFF));
  Put32(Ct, 128 + 4, LongWord(DataPhys shr 32));
  Put32(Ct, 128 + 8, 0);
  Put32(Ct, 128 + 12, 511);               { DBC = байт[U+2555]в - 1, без переривання }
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
  { Пристр[U+2555]й мав передати р[U+2555]вно сектор. }
  if (LongWord(D.Mem[O_CLB + 4]) or (LongWord(D.Mem[O_CLB + 5]) shl 8) or
    (LongWord(D.Mem[O_CLB + 6]) shl 16) or (LongWord(D.Mem[O_CLB + 7]) shl 24)) <> 512 then
  begin
    Poison(D, aeShortTransfer);
    Error := aeShortTransfer;
    Exit;
  end;
  Result := True;
end;

{ ---- IDENTIFY ---- }

function ParseIdentify(var D: TAhciDisk; out Error: TAhciError): Boolean;
var
  Id: PByte;
  I, K: LongInt;
  W0, W83, W106, Ws: Word;
  AllZero, AllOnes: Boolean;
  Ch: Byte;
  Len: LongInt;
begin
  Result := False;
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
  if (W0 and $8000) <> 0 then          { ATAPI чи [U+2555]нше, не диск ATA }
    Exit;
  W83 := Get16(Id, 83 * 2);
  { Слово 83 д[U+2555]йсне, лише коли б[U+2555]т 14 = 1 [U+2555] б[U+2555]т 15 = 0. }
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
    Exit;                              { LBA48 ма[U+2553] 48 б[U+2555]т: б[U+2555]льше це см[U+2555]ття }
  W106 := Get16(Id, 106 * 2);
  if ((W106 and $C000) = $4000) and ((W106 and $1000) <> 0) then
  begin
    { Лог[U+2555]чний сектор довший за 256 сл[U+2555]в. 512 байт[U+2555]в це р[U+2555]вно 256 сл[U+2555]в. }
    Ws := Get16(Id, 117 * 2);
    if (Ws <> 256) or (Get16(Id, 118 * 2) <> 0) then
    begin
      Error := aeSectorSize;
      Exit;
    end;
  end;
  { Модель: слова 27..46, у кожному слов[U+2555] перший символ у старшому байт[U+2555]. }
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
  Result := True;
end;

{ ---- в[U+2555]дкриття порту ---- }

function WsmAhciPortOpen(var H: TAhciHba; Port: LongWord; Mem: PByte; MemPhys: QWord;
  Budget: LongWord; var D: TAhciDisk; out Error: TAhciError): Boolean;
var
  Pt: TAhciPortInfo;
  Ghc, Cmd: LongWord;
  Clb, Fis: QWord;
  Mm: Boolean;
begin
  Result := False;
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
  { Двигун зупиня[U+2553]мо, перш н[U+2555]ж м[U+2555]няти його адреси. Якщо не зупиня[U+2553]ться, б[U+2555]льше н[U+2555]чого не ч[U+2555]па[U+2553]мо. }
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
  { Двигун старту[U+2553] лише з готовим пристро[U+2553]м; скидання (COMRESET) не робимо. }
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
  Result := True;
end;

function WsmAhciReadSector(var D: TAhciDisk; Lba: QWord; var Buffer: TBlockBuffer;
  out Error: TAhciError): Boolean;
begin
  Result := False;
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
  Result := True;
end;

function BlockRead(Context: Pointer; Index: QWord; var Buffer: TBlockBuffer): Boolean;
var
  E: TAhciError;
begin
  Result := WsmAhciReadSector(PAhciDisk(Context)^, Index, Buffer, E);
end;

procedure WsmAhciAsBlockDevice(var D: TAhciDisk; out Dev: TBlockDevice);
begin
  FillChar(Dev, SizeOf(Dev), 0);
  Dev.BlockCount := D.Sectors;
  Dev.BlockSize := WSM_BLOCK_SIZE;
  Dev.Context := @D;
  Dev.ReadBlock := @BlockRead;
  Dev.WriteBlock := nil;
  Dev.Flush := nil;
end;

end.
