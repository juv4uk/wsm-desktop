{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ HECI: запит версії прошивки Intel ME. Чистий шар без заліза: регістри читаються
  й пишуться через колбеки, тому протокол перевіряє самотест із підставним ME.

  Надсилається рівно одне повідомлення: MKHI GET_FW_VERSION (група $FF, команда 2)
  на фіксовану адресу клієнта 7, як це робить прошивка плати. Іншої команди з
  цього модуля надіслати не можна. Прошивка ME не змінюється.

  Джерела: дослідження власника у wsm-os (hardware/HECI-TRANSPORT-MODEL.md) і
  відкритий опис регістрів у coreboot (soc/intel/common/block/cse). }
unit wsm.heci;
{$mode objfpc}{$J-}{$CODEPAGE UTF8}

interface

const
  WsmHeciRegHostWindow = $00;   { H_CB_WW }
  WsmHeciRegHostCsr = $04;
  WsmHeciRegMeWindow = $08;     { ME_CB_RW }
  WsmHeciRegMeCsr = $0C;

  WsmHeciCsrStatus = LongWord(1) shl 1;
  WsmHeciCsrInterrupt = LongWord(1) shl 2;
  WsmHeciCsrReady = LongWord(1) shl 3;
  WsmHeciCsrReset = LongWord(1) shl 4;

type
  TWsmHeciRead = function(Context: Pointer; Offset: LongWord): LongWord;
  TWsmHeciWrite = procedure(Context: Pointer; Offset, Value: LongWord);
  TWsmHeciPause = procedure(Context: Pointer);

  TWsmHeciIo = record
    Context: Pointer;
    Read: TWsmHeciRead;
    Write: TWsmHeciWrite;
    Pause: TWsmHeciPause;
    Polls: LongWord;            { скільки разів чекати на ME, перш ніж здатися }
  end;

  TWsmMeVersion = record
    Major, Minor, Hotfix, Build: Word;
  end;

  TWsmHeciStatus = (heciOk, heciNotReady, heciNoRoom, heciNoAnswer, heciBadAnswer);

  { Регістр стану HFSTS1 із конфігураційного простору PCI (зсув $40). }
  TWsmMeState = record
    WorkingState: Byte;         { 5 = звичайна робота }
    ManufacturingMode: Boolean; { True: регіон прошивки не захищений від запису }
    OperationMode: Byte;        { 0 = звичайний }
  end;

function WsmHeciState(Hfsts1: LongWord): TWsmMeState;
function WsmHeciFirmwareVersion(const Io: TWsmHeciIo; out Version: TWsmMeVersion): TWsmHeciStatus;

implementation

const
  { адреса клієнта 7, адреса господаря 0, довжина 4, повідомлення повне }
  RequestHeader = LongWord($80040007);
  RequestBody = LongWord($000002FF);   { група $FF, команда 2 }
  ResponseBody = LongWord($000082FF);  { те саме з ознакою відповіді }
  MaxResponseDwords = 16;

function WsmHeciState(Hfsts1: LongWord): TWsmMeState;
begin
  Result.WorkingState := Hfsts1 and $F;
  Result.ManufacturingMode := (Hfsts1 and (1 shl 4)) <> 0;
  Result.OperationMode := (Hfsts1 shr 16) and $F;
end;

{ Скільки 32-бітних слотів буфера зайнято: різниця вказівників запису й читання. }
function Filled(Csr: LongWord): LongWord;
begin
  Result := Byte(LongInt((Csr shr 16) and $FF) - LongInt((Csr shr 8) and $FF));
end;

function Rd(const Io: TWsmHeciIo; Offset: LongWord): LongWord;
begin
  Result := Io.Read(Io.Context, Offset);
end;

procedure Wr(const Io: TWsmHeciIo; Offset, Value: LongWord);
begin
  Io.Write(Io.Context, Offset, Value);
end;

function WaitMeReady(const Io: TWsmHeciIo): Boolean;
var
  I: LongWord;
begin
  for I := 1 to Io.Polls do
  begin
    if (Rd(Io, WsmHeciRegMeCsr) and WsmHeciCsrReady) <> 0 then
      Exit(True);
    Io.Pause(Io.Context);
  end;
  Result := False;
end;

function WaitFilled(const Io: TWsmHeciIo; Slots: LongWord): Boolean;
var
  I: LongWord;
begin
  for I := 1 to Io.Polls do
  begin
    if Filled(Rd(Io, WsmHeciRegMeCsr)) >= Slots then
      Exit(True);
    Io.Pause(Io.Context);
  end;
  Result := False;
end;

{ Скидання інтерфейсу господаря (не самого ME): так починає кожна ОС. Воно
  очищує буфери, тож старе повідомлення не приймемо за відповідь. }
function ResetLink(const Io: TWsmHeciIo): Boolean;
var
  Csr: LongWord;
begin
  Wr(Io, WsmHeciRegHostCsr, Rd(Io, WsmHeciRegHostCsr) or WsmHeciCsrReset or WsmHeciCsrInterrupt);
  if not WaitMeReady(Io) then
    Exit(False);
  Csr := Rd(Io, WsmHeciRegHostCsr) and not WsmHeciCsrReset;
  Wr(Io, WsmHeciRegHostCsr, Csr or WsmHeciCsrInterrupt or WsmHeciCsrReady);
  Result := True;
end;

function WsmHeciFirmwareVersion(const Io: TWsmHeciIo; out Version: TWsmMeVersion): TWsmHeciStatus;
var
  Csr, Header, Count, I: LongWord;
  Data: array[0..MaxResponseDwords - 1] of LongWord;
begin
  Version.Major := 0;
  Version.Minor := 0;
  Version.Hotfix := 0;
  Version.Build := 0;
  if not ResetLink(Io) then
    Exit(heciNotReady);
  Csr := Rd(Io, WsmHeciRegHostCsr);
  if LongInt(Csr shr 24) - LongInt(Filled(Csr)) < 2 then
    Exit(heciNoRoom);
  Wr(Io, WsmHeciRegHostCsr, Csr or WsmHeciCsrStatus);
  Wr(Io, WsmHeciRegHostWindow, RequestHeader);
  Wr(Io, WsmHeciRegHostWindow, RequestBody);
  Wr(Io, WsmHeciRegHostCsr, Rd(Io, WsmHeciRegHostCsr) or WsmHeciCsrInterrupt);

  if not WaitFilled(Io, 1) then
    Exit(heciNoAnswer);
  Header := Rd(Io, WsmHeciRegMeWindow);
  { Клієнт 7, господар 0, повне повідомлення. }
  if ((Header and $FFFF) <> 7) or ((Header and $80000000) = 0) then
    Exit(heciBadAnswer);
  Count := (((Header shr 16) and $1FF) + 3) div 4;
  { Заголовок MKHI і щонайменше версія коду: три слоти. }
  if (Count < 3) or (Count > MaxResponseDwords) then
    Exit(heciBadAnswer);
  if not WaitFilled(Io, Count) then
    Exit(heciNoAnswer);
  for I := 0 to Count - 1 do
    Data[I] := Rd(Io, WsmHeciRegMeWindow);
  Wr(Io, WsmHeciRegHostCsr, Rd(Io, WsmHeciRegHostCsr) or WsmHeciCsrInterrupt);
  { Старший байт заголовка MKHI це результат: 0 означає успіх. }
  if Data[0] <> ResponseBody then
    Exit(heciBadAnswer);
  Version.Minor := Data[1] and $FFFF;
  Version.Major := Data[1] shr 16;
  Version.Build := Data[2] and $FFFF;
  Version.Hotfix := Data[2] shr 16;
  Result := heciOk;
end;

end.
