{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Змінні прошивки UEFI з власного ядра. Прошивку кличемо лише з вікна, коли
  людина сама відкрила "Наступний запуск"; пишемо лише BootNext.
  Ми не викликали SetVirtualAddressMap, тому служби лишаються у фізичних
  адресах, а тотожне вікно завантажувача їх відображає. }
unit wsm.efivars;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
{$ASMMODE INTEL}

interface

{ Підставляє читання й запис у vy_bootlist, якщо завантажувач передав служби. }
procedure WsmEfiVarsInit(BootInfo: Pointer);

implementation

uses
  vy_bootlist;

const
  RuntimeOffset = $98;        { сюди завантажувач кладе адресу RuntimeServices }
  GlobalGuid: array[0..15] of Byte =
    ($61, $DF, $E4, $8B, $CA, $93, $D2, $11, $AA, $0D, $00, $E0, $98, $03, $2B, $8C);
  AttrBootNext = 7;           { незмінна пам'ять, доступна з системи }

type
  TGetVariable = function(Name, Guid, Attributes: Pointer; var Size: PtrUInt;
    Data: Pointer): PtrUInt; ms_abi_default;
  TSetVariable = function(Name, Guid: Pointer; Attributes: LongWord; Size: PtrUInt;
    Data: Pointer): PtrUInt; ms_abi_default;
  TRuntime = record
    Header: array[0..23] of Byte;
    Time: array[0..3] of Pointer;
    Virtual_: array[0..1] of Pointer;
    GetVariable: TGetVariable;
    GetNextVariableName: Pointer;
    SetVariable: TSetVariable;
  end;

var
  Runtime: ^TRuntime = nil;

type
  TWideName = array[0..31] of Word;

procedure Widen(const Name: string; out W: TWideName);
var
  I: LongInt;
begin
  FillChar(W, SizeOf(W), 0);
  for I := 1 to Length(Name) do
    if I <= High(W) then
      W[I - 1] := Ord(Name[I]);
end;

{ Прошивка не розрахована на наші переривання посеред виклику. }
function InterruptsOff: QWord; assembler; nostackframe;
asm
  pushfq
  pop rax
  cli
end;

procedure InterruptsBack(Flags: QWord);
begin
  if (Flags and $200) <> 0 then
    asm sti end;
end;

function EfiGet(const Name: string; Buf: PByte; var Size: LongInt): Boolean;
var
  W: TWideName;
  Length_: PtrUInt;
  Flags: QWord;
  Status: PtrUInt;
begin
  Widen(Name, W);
  Length_ := Size;
  Flags := InterruptsOff;
  Status := Runtime^.GetVariable(@W, @GlobalGuid, nil, Length_, Buf);
  InterruptsBack(Flags);
  Result := (Status = 0) and (Length_ <= PtrUInt(Size));
  if Result then
    Size := Length_;
end;

function EfiSet(const Name: string; Buf: PByte; Size: LongInt): Boolean;
var
  W: TWideName;
  Flags: QWord;
  Status: PtrUInt;
begin
  { з системи пишемо лише вибір наступного запуску }
  if Name <> 'BootNext' then
    Exit(False);
  Widen(Name, W);
  Flags := InterruptsOff;
  Status := Runtime^.SetVariable(@W, @GlobalGuid, AttrBootNext, Size, Buf);
  InterruptsBack(Flags);
  Result := Status = 0;
end;

procedure WsmEfiVarsInit(BootInfo: Pointer);
var
  Address: QWord;
begin
  if BootInfo = nil then
    Exit;
  Address := PQWord(PtrUInt(BootInfo) + RuntimeOffset)^;
  if Address = 0 then
    Exit;
  Runtime := Pointer(PtrUInt(Address));
  BootGet := @EfiGet;
  BootSet := @EfiSet;
end;

end.
