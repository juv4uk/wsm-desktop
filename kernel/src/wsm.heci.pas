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
{$mode fpc}{$J-}{$CODEPAGE UTF8}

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
function WsmHeciFirmwareVersion(const Io: TWsmHeciIo; var Version: TWsmMeVersion): TWsmHeciStatus;
{ Далі лише запити на читання, і лише після вдалого запиту версії: інтерфейс уже
  скинуто й ME відповідає. }
{ Прапорці можливостей прошивки (MKHI FWCAPS, правило 0). }
function WsmHeciSku(const Io: TWsmHeciIo; var Sku: LongWord): TWsmHeciStatus;
{ Чи може комп'ютер писати в ME-частину прошивки: 0 ні, 1 замкнено, 2 так. }
function WsmHeciFlashAccess(const Io: TWsmHeciIo; var Access_: Byte): TWsmHeciStatus;
{ Біт 2 прапорців: віддалене керування (AMT). }
function WsmHeciManageability(Sku: LongWord): Boolean;

implementation

const
  MaxResponseDwords = 16;

type
  TResponse = array[0..MaxResponseDwords - 1] of LongWord;

function WsmHeciState(Hfsts1: LongWord): TWsmMeState;
begin
  WsmHeciState.WorkingState := Hfsts1 and $F;
  WsmHeciState.ManufacturingMode := (Hfsts1 and (1 shl 4)) <> 0;
  WsmHeciState.OperationMode := (Hfsts1 shr 16) and $F;
end;

{ Скільки 32-бітних слотів буфера зайнято: різниця вказівників запису й читання. }
function Filled(Csr: LongWord): LongWord;
begin
  Filled := Byte(LongInt((Csr shr 16) and $FF) - LongInt((Csr shr 8) and $FF));
end;

function Rd(const Io: TWsmHeciIo; Offset: LongWord): LongWord;
begin
  Rd := Io.Read(Io.Context, Offset);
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
  WaitMeReady := False;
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
  WaitFilled := False;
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
  ResetLink := True;
end;

{ Один запит MKHI і відповідь на нього. Bytes: довжина повідомлення ME. }
{ Words: скільки слів у запиті, 1 або 2. Без відкритих масивів: цей модуль
  збирає й Кісточка. }
function Exchange(const Io: TWsmHeciIo; First, Second, Words: LongWord;
  var Data: TResponse; var Bytes: LongWord): TWsmHeciStatus;
var
  Csr, Header, Count, N: LongWord;
begin
  FillChar(Data, SizeOf(Data), 0);
  Bytes := 0;
  Csr := Rd(Io, WsmHeciRegHostCsr);
  if LongInt(Csr shr 24) - LongInt(Filled(Csr)) < LongInt(Words) + 1 then
    Exit(heciNoRoom);
  Wr(Io, WsmHeciRegHostCsr, Csr or WsmHeciCsrStatus);
  { адреса клієнта 7, адреса господаря 0, довжина, повідомлення повне }
  Wr(Io, WsmHeciRegHostWindow, LongWord($80000007) or ((Words * 4) shl 16));
  Wr(Io, WsmHeciRegHostWindow, First);
  if Words = 2 then
    Wr(Io, WsmHeciRegHostWindow, Second);
  Wr(Io, WsmHeciRegHostCsr, Rd(Io, WsmHeciRegHostCsr) or WsmHeciCsrInterrupt);

  if not WaitFilled(Io, 1) then
    Exit(heciNoAnswer);
  Header := Rd(Io, WsmHeciRegMeWindow);
  { Клієнт 7, господар 0, повне повідомлення. }
  if ((Header and $FFFF) <> 7) or ((Header and $80000000) = 0) then
    Exit(heciBadAnswer);
  Bytes := (Header shr 16) and $1FF;
  Count := (Bytes + 3) div 4;
  if (Count < 1) or (Count > MaxResponseDwords) then
    Exit(heciBadAnswer);
  if not WaitFilled(Io, Count) then
    Exit(heciNoAnswer);
  for N := 0 to Count - 1 do
    Data[N] := Rd(Io, WsmHeciRegMeWindow);
  Wr(Io, WsmHeciRegHostCsr, Rd(Io, WsmHeciRegHostCsr) or WsmHeciCsrInterrupt);
  Exchange := heciOk;
end;

function WsmHeciFirmwareVersion(const Io: TWsmHeciIo; var Version: TWsmMeVersion): TWsmHeciStatus;
var
  Data: TResponse;
  Bytes: LongWord;
begin
  Version.Major := 0;
  Version.Minor := 0;
  Version.Hotfix := 0;
  Version.Build := 0;
  if not ResetLink(Io) then
    Exit(heciNotReady);
  WsmHeciFirmwareVersion := Exchange(Io, $000002FF, 0, 1, Data, Bytes);
  if WsmHeciFirmwareVersion <> heciOk then
    Exit;
  { Заголовок MKHI і щонайменше версія коду: три слоти. Старший байт заголовка
    це результат: 0 означає успіх. }
  if (Bytes < 12) or (Data[0] <> $000082FF) then
    Exit(heciBadAnswer);
  Version.Minor := Data[1] and $FFFF;
  Version.Major := Data[1] shr 16;
  Version.Build := Data[2] and $FFFF;
  Version.Hotfix := Data[2] shr 16;
end;

function WsmHeciSku(const Io: TWsmHeciIo; var Sku: LongWord): TWsmHeciStatus;
var
  Data: TResponse;
  Bytes: LongWord;
begin
  Sku := 0;
  WsmHeciSku := Exchange(Io, $00000203, 0, 2, Data, Bytes);
  if WsmHeciSku <> heciOk then
    Exit;
  { заголовок, номер правила, довжина 4 і самі чотири байти, не вирівняні }
  if (Bytes < 13) or (Data[0] <> $00008203) or (Data[1] <> 0) or ((Data[2] and $FF) <> 4) then
    Exit(heciBadAnswer);
  Sku := (Data[2] shr 8) or (Data[3] shl 24);
end;

function WsmHeciFlashAccess(const Io: TWsmHeciIo; var Access_: Byte): TWsmHeciStatus;
var
  Data: TResponse;
  Bytes: LongWord;
begin
  Access_ := 0;
  { група HMRFPO 5, команда 3: стан. Команду 1 (увімкнути) «Вишня» не знає. }
  WsmHeciFlashAccess := Exchange(Io, $00000305, 0, 1, Data, Bytes);
  if WsmHeciFlashAccess <> heciOk then
    Exit;
  if (Bytes < 8) or (Data[0] <> $00008305) or ((Data[1] and $FF) > 2) then
    Exit(heciBadAnswer);
  Access_ := Data[1] and $FF;
end;

function WsmHeciManageability(Sku: LongWord): Boolean;
begin
  WsmHeciManageability := (Sku and 4) <> 0;
end;

end.
