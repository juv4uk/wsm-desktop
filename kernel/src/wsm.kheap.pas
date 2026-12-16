{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Купа ядра: класи розмірів у степенях двійки, вільні блоки в списку свого класу.
  Виділення й звільнення за сталий час; блоки не зливаються й не міняють класу,
  чого UI досить (розміри повторюються).

  Навіщо власна: heapmgr із embedded RTL на 64 біти псує память (найменший блок 16
  байтів, а службовий запис вільного блока займає 24).

  Без потоків і без замків: з переривань не викликати.
}
unit wsm.kheap;

{$mode objfpc}{$J-}

interface

{ Арена належить викликачеві й живе стільки, скільки купа. }
procedure KHeapInit(Arena: Pointer; Bytes: PtrUInt);
{ nil, якщо місця немає. Вирівнювання 16. }
function KGetMem(Size: PtrUInt): Pointer;
{ Повертає розмір звільненого блока; 0 для nil, чужого чи вже звільненого. }
function KFreeMem(P: Pointer): PtrUInt;
function KMemSize(P: Pointer): PtrUInt;
function KReAllocMem(var P: Pointer; Size: PtrUInt): Pointer;
{ Робить цю купу диспетчером памяті RTL. }
procedure KHeapInstall;

implementation

const
  HeaderBytes = 16;
  MinShift = 5;           { 32 байти разом із заголовком }
  MaxShift = 30;
  LiveMark = $57534D31;   { 'WSM1' }
  FreeMark = $57534D30;

type
  PBlock = ^TBlock;
  TBlock = record
    Mark: LongWord;
    Shift: LongWord;
    Next: PBlock;         { лише для вільного; у живого це запас до 16 байтів }
  end;

var
  FreeList: array[MinShift..MaxShift] of PBlock;
  Cursor, Limit: PtrUInt;

procedure KHeapInit(Arena: Pointer; Bytes: PtrUInt);
var
  S: LongInt;
begin
  for S := MinShift to MaxShift do
    FreeList[S] := nil;
  Cursor := (PtrUInt(Arena) + 15) and not PtrUInt(15);
  Limit := PtrUInt(Arena) + Bytes;
end;

function ShiftFor(Size: PtrUInt): LongInt;
begin
  Result := MinShift;
  while (Result <= MaxShift) and ((PtrUInt(1) shl Result) - HeaderBytes < Size) do
    Inc(Result);
end;

function BlockOf(P: Pointer): PBlock; inline;
begin
  Result := PBlock(PtrUInt(P) - HeaderBytes);
end;

function KGetMem(Size: PtrUInt): Pointer;
var
  S: LongInt;
  B: PBlock;
begin
  Result := nil;
  if Size > (PtrUInt(1) shl MaxShift) - HeaderBytes then
    Exit;
  S := ShiftFor(Size);
  B := FreeList[S];
  if B <> nil then
    FreeList[S] := B^.Next
  else
  begin
    if (Cursor > Limit) or (Limit - Cursor < (PtrUInt(1) shl S)) then
      Exit;
    B := PBlock(Cursor);
    Inc(Cursor, PtrUInt(1) shl S);
    B^.Shift := S;
  end;
  B^.Mark := LiveMark;
  B^.Next := nil;
  Result := Pointer(PtrUInt(B) + HeaderBytes);
end;

function KMemSize(P: Pointer): PtrUInt;
begin
  Result := 0;
  if (P <> nil) and (BlockOf(P)^.Mark = LiveMark) then
    Result := (PtrUInt(1) shl BlockOf(P)^.Shift) - HeaderBytes;
end;

function KFreeMem(P: Pointer): PtrUInt;
var
  B: PBlock;
begin
  Result := KMemSize(P);
  if Result = 0 then
    Exit;
  B := BlockOf(P);
  B^.Mark := FreeMark;
  B^.Next := FreeList[B^.Shift];
  FreeList[B^.Shift] := B;
end;

function KReAllocMem(var P: Pointer; Size: PtrUInt): Pointer;
var
  Fresh: Pointer;
  Old: PtrUInt;
begin
  if Size = 0 then
  begin
    KFreeMem(P);
    P := nil;
  end
  else if P = nil then
    P := KGetMem(Size)
  else
  begin
    Old := KMemSize(P);
    if Size > Old then
    begin
      Fresh := KGetMem(Size);
      if Fresh <> nil then
      begin
        Move(P^, Fresh^, Old);
        KFreeMem(P);
      end;
      P := Fresh;
    end;
  end;
  Result := P;
end;

function MmGetMem(Size: PtrUInt): Pointer;
begin
  Result := KGetMem(Size);
  if Result = nil then
    RunError(203);
end;

function MmFreeMem(P: Pointer): PtrUInt;
begin
  Result := KFreeMem(P);
end;

function MmFreeMemSize(P: Pointer; Size: PtrUInt): PtrUInt;
begin
  Result := KFreeMem(P);
end;

function MmAllocMem(Size: PtrUInt): Pointer;
begin
  Result := MmGetMem(Size);
  FillChar(Result^, Size, 0);
end;

{ Нова частина блока після збільшення не занулюється: RTL занулює її сам. }
function MmReAllocMem(var P: Pointer; Size: PtrUInt): Pointer;
begin
  Result := KReAllocMem(P, Size);
  if (Result = nil) and (Size <> 0) then
    RunError(203);
end;

function MmMemSize(P: Pointer): PtrUInt;
begin
  Result := KMemSize(P);
end;

procedure KHeapInstall;
var
  MM: TMemoryManager;
begin
  GetMemoryManager(MM);
  MM.NeedLock := False;
  MM.GetMem := @MmGetMem;
  MM.FreeMem := @MmFreeMem;
  MM.FreeMemSize := @MmFreeMemSize;
  MM.AllocMem := @MmAllocMem;
  MM.ReAllocMem := @MmReAllocMem;
  MM.MemSize := @MmMemSize;
  SetMemoryManager(MM);
end;

end.
