{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `cdecl` на скалярному підписі: System V - аргумент i у rdi, rsi, rdx, rcx,
  r8, r9, повернення в rax. Саме такі заголовки стоять у ядрі
  (`wsm.bootinfo`, `wsm.kernel_ahci`), тому Кісточка мусить їх приймати. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_cdecl;

type
  TStatus = type Byte;

const
  ST_OK = 0;

var
  Sum, Lo, Hi: LongWord;
  Total: LongInt;

function AddCdecl(A, B: LongInt): LongInt; cdecl;
begin
  AddCdecl := A + B;
end;

function ReadPair(Src: Pointer; out ALo, AHi: LongWord): TStatus; cdecl;
begin
  if Src = nil then
  begin
    ALo := 3;
    AHi := 4;
    ReadPair := ST_OK;
  end
  else
    ReadPair := 1;
end;

procedure Bump(var V: LongInt; By: LongInt); cdecl;
begin
  V := V + By;
end;

begin
  Lo := 0;
  Hi := 0;
  Sum := 0;
  if AddCdecl(2, 3) <> 5 then Inc(Sum, 1);
  if AddCdecl(-4, 1) <> -3 then Inc(Sum, 2);
  if ReadPair(nil, Lo, Hi) <> ST_OK then Inc(Sum, 4);
  if Lo + Hi <> 7 then Inc(Sum, 8);
  Total := 10;
  Bump(Total, 32);
  if Total <> 42 then Inc(Sum, 16);
  Halt(Sum);
end.
