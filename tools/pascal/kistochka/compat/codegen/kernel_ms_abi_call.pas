{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Конвенція Microsoft x64 (`ms_abi_default`): перші чотири аргументи в
  rcx, rdx, r8, r9, п'ятий на стеку за тіньовим блоком 32 байти; результат
  у rax. Так UEFI RuntimeServices кличе свої функції (GetVariable).

  Стіна: kernel/src/wsm.efivars.pas:29 TGetVariable - процедурний тип із
  ms_abi_default.

  Що перевіряється: виклик через змінну процедурного типу (2 аргументи),
  п'ять аргументів (п'ятий зі стека), виклик через поле запису
  (Runtime^.GetVariable), адреса ms_abi-підпрограми як процедурне значення;
  усе порівнюється з FPC побайтно (stdout і код виходу). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_ms_abi_call;

type
  TAdd = function(A, B: LongInt): LongInt; ms_abi_default;
  TFn = function(A, B, C, D, E: PtrUInt): PtrUInt; ms_abi_default;
  TGet = function(Name, Guid: Pointer; Attr: LongWord; var Size: PtrUInt;
    Data: Pointer): PtrUInt; ms_abi_default;
  TRuntime = record
    Header: array[0..23] of Byte;
    GetVariable: TGet;
  end;

var
  F: TAdd;
  G: TFn;
  RT: TRuntime;
  Name: array[0..3] of Word;
  Guid: array[0..15] of Byte;
  Size: PtrUInt;
  Data: array[0..7] of Byte;

function Add(A, B: LongInt): LongInt; ms_abi_default;
begin
  Add := A + B;
end;

function Five(A, B, C, D, E: PtrUInt): PtrUInt; ms_abi_default;
begin
  Five := A + B * 10 + C * 100 + D * 1000 + E * 10000;
end;

function FakeGet(Name, Guid: Pointer; Attr: LongWord; var Size: PtrUInt;
  Data: Pointer): PtrUInt; ms_abi_default;
var
  P: ^Byte;
  I: LongInt;
begin
  P := Data;
  for I := 0 to 3 do
    P[I] := Byte(Size + Attr + I);
  Size := 4;
  FakeGet := 0;
end;

begin
  F := @Add;
  WriteLn(F(3, 4));
  G := @Five;
  WriteLn(G(1, 2, 3, 4, 5));
  RT.GetVariable := @FakeGet;
  Name[0] := 65;
  Guid[0] := 1;
  Size := 10;
  if RT.GetVariable(@Name, @Guid, 7, Size, @Data) = 0 then
    WriteLn('ok ', Size, ' ', Data[0], ' ', Data[1], ' ', Data[2], ' ', Data[3])
  else
    WriteLn('fail');
end.
