{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Купа ядра: класи розмірів у степенях двійки, вільні блоки в списку свого класу.
  Виділення й звільнення за сталий час; блоки не зливаються й не міняють класу,
  чого UI досить (розміри повторюються).

  Навіщо власна: heapmgr із embedded RTL на 64 біти псує пам'ять (найменший блок 16
  байтів, а службовий запис вільного блока займає 24).

  Без потоків і без замків: з переривань не викликати.
}
unit wsm.kheap;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

{ Арена належить викликачеві й живе стільки, скільки купа. }
procedure KHeapInit(Arena: Pointer; Bytes: PtrUInt);
{ nil, якщо місця немає. Вирівнювання 16. }
function KGetMem(Size: PtrUInt): Pointer;
{ Повертає розмір звільненого блока; 0 для nil, чужого чи вже звільненого. }
function KFreeMem(P: Pointer): PtrUInt;
function KMemSize(P: Pointer): PtrUInt;
function KReAllocMem(var P: Pointer; Size: PtrUInt): Pointer;
{ Робить цю купу диспетчером пам'яті RTL. }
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
  { Один біт на кожні 16 байтів арени. Карта зберігається в її початку,
    поза областю, яку може отримати викликач через KGetMem. }
  BlockMap: PByte;
  BlockMapBytes, HeapStart, Cursor, Limit: PtrUInt;

function BlockHeaderAt(Address: PtrUInt; var B: PBlock): Boolean; inline;
var
  Delta, BitIndex, ByteIndex, BlockBytes: PtrUInt;
  Mask: Byte;
begin
  BlockHeaderAt := False;
  B := nil;

  if (BlockMap = nil) or (Address < HeapStart) or (Address >= Cursor) then
    Exit;

  Delta := Address - HeapStart;
  if (Delta and PtrUInt(15)) <> 0 then
    Exit;

  BitIndex := Delta shr 4;
  ByteIndex := BitIndex shr 3;
  if ByteIndex >= BlockMapBytes then
    Exit;

  Mask := Byte(1 shl (BitIndex and 7));
  if (BlockMap[ByteIndex] and Mask) = 0 then
    Exit;

  { До читання заголовка вже доведено, що Address - межа блока в цій арені. }
  B := PBlock(Address);
  if (B^.Shift < MinShift) or (B^.Shift > MaxShift) then
  begin
    B := nil;
    Exit;
  end;

  BlockBytes := PtrUInt(1) shl B^.Shift;
  if (BlockBytes > Cursor - Address) or (BlockBytes > Limit - Address) then
  begin
    B := nil;
    Exit;
  end;

  BlockHeaderAt := True;
end;

function BlockFor(P: Pointer; var B: PBlock): Boolean; inline;
var
  Address: PtrUInt;
begin
  B := nil;
  if P = nil then
    Exit(False);

  Address := PtrUInt(P);
  if Address < HeaderBytes then
    Exit(False);

  BlockFor := BlockHeaderAt(Address - HeaderBytes, B);
end;

procedure KHeapInit(Arena: Pointer; Bytes: PtrUInt);
var
  S: LongInt;
  Base, RawLimit, AlignedBase, Available: PtrUInt;
  MapEnd, DataStart, MapBytes: PtrUInt;
begin
  for S := MinShift to MaxShift do
    FreeList[S] := nil;

  { Спочатку робимо купу неактивною: будь-яка помилка ініціалізації
    залишає безпечний стан, у якому KGetMem повертає nil. }
  BlockMap := nil;
  BlockMapBytes := 0;
  HeapStart := 0;
  Cursor := 0;
  Limit := 0;

  if Arena = nil then
    Exit;

  Base := PtrUInt(Arena);
  if Bytes > High(PtrUInt) - Base then
    Exit;
  RawLimit := Base + Bytes;

  if Base > High(PtrUInt) - 15 then
    Exit;
  AlignedBase := (Base + 15) and not PtrUInt(15);
  if AlignedBase >= RawLimit then
    Exit;

  Available := RawLimit - AlignedBase;

  { Кожен біт описує один 16-байтовий слот, отже карта займає
    приблизно 1/128 обсягу арени. }
  MapBytes := Available div 128;
  if (Available mod 128) <> 0 then
    Inc(MapBytes);

  if (MapBytes = 0) or (MapBytes > PtrUInt(High(SizeInt))) then
    Exit;
  if MapBytes > High(PtrUInt) - AlignedBase then
    Exit;
  MapEnd := AlignedBase + MapBytes;
  if MapEnd > High(PtrUInt) - 15 then
    Exit;

  DataStart := (MapEnd + 15) and not PtrUInt(15);
  if (DataStart > RawLimit) or
     (RawLimit - DataStart < (PtrUInt(1) shl MinShift)) then
    Exit;

  BlockMap := PByte(AlignedBase);
  BlockMapBytes := MapBytes;
  FillChar(BlockMap^, SizeInt(BlockMapBytes), 0);

  HeapStart := DataStart;
  Cursor := DataStart;
  Limit := RawLimit;
end;

function ShiftFor(Size: PtrUInt): LongInt;
begin
  ShiftFor := MinShift;
  while (ShiftFor <= MaxShift) and ((PtrUInt(1) shl ShiftFor) - HeaderBytes < Size) do
    Inc(ShiftFor);
end;

function KGetMem(Size: PtrUInt): Pointer;
var
  S: LongInt;
  B, Verified: PBlock;
  BlockBytes, BitIndex, ByteIndex: PtrUInt;
  Mask: Byte;
begin
  KGetMem := nil;
  if Size > (PtrUInt(1) shl MaxShift) - HeaderBytes then
    Exit;

  S := ShiftFor(Size);
  if (S < MinShift) or (S > MaxShift) then
    Exit;

  B := FreeList[S];
  if B <> nil then
  begin
    { Не розіменовуємо адресу зі списку вільних блоків, поки карта
      не підтвердить, що це заголовок блока саме цієї арени. }
    if BlockHeaderAt(PtrUInt(B), Verified) then
      if (Verified^.Mark = FreeMark) and (Verified^.Shift = LongWord(S)) then
      begin
        FreeList[S] := Verified^.Next;
        Verified^.Mark := LiveMark;
        Verified^.Next := nil;
        KGetMem := Pointer(PtrUInt(Verified) + HeaderBytes);
        Exit;
      end;

    { Пошкоджений вузол не повинен спричинити читання довільної пам'яті. }
    FreeList[S] := nil;
  end;

  BlockBytes := PtrUInt(1) shl S;
  if (Cursor > Limit) or (Limit - Cursor < BlockBytes) then
    Exit;

  B := PBlock(Cursor);
  Inc(Cursor, BlockBytes);
  B^.Shift := LongWord(S);
  B^.Mark := LiveMark;
  B^.Next := nil;

  BitIndex := (PtrUInt(B) - HeapStart) shr 4;
  ByteIndex := BitIndex shr 3;
  Mask := Byte(1 shl (BitIndex and 7));
  BlockMap[ByteIndex] := BlockMap[ByteIndex] or Mask;

  KGetMem := Pointer(PtrUInt(B) + HeaderBytes);
end;

function KMemSize(P: Pointer): PtrUInt;
var
  B: PBlock;
begin
  KMemSize := 0;
  if not BlockFor(P, B) then
    Exit;
  if B^.Mark = LiveMark then
    KMemSize := (PtrUInt(1) shl B^.Shift) - HeaderBytes;
end;

function KFreeMem(P: Pointer): PtrUInt;
var
  B: PBlock;
begin
  KFreeMem := 0;
  if not BlockFor(P, B) then
    Exit;
  if B^.Mark <> LiveMark then
    Exit;

  KFreeMem := (PtrUInt(1) shl B^.Shift) - HeaderBytes;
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
        if Old > 0 then
          Move(P^, Fresh^, Old);
        KFreeMem(P);
        { P міняємо лише після успіху. Інакше викликувач втрачав
          старий блок: KReAllocMem(var P) записував у нього nil, і
          ні старих даних, ні способу їх звільнити не лишалось. }
        P := Fresh;
      end;
      { Fresh = nil: купа не дала пам'яті - лишаємо P як був.
        Викликувач бачить невдачу за KReAllocMem = P і не втрачає блок. }
    end;
  end;
  KReAllocMem := P;
end;

function MmGetMem(Size: PtrUInt): Pointer;
begin
  MmGetMem := KGetMem(Size);
  if MmGetMem = nil then
    RunError(203);
end;

function MmFreeMem(P: Pointer): PtrUInt;
begin
  MmFreeMem := KFreeMem(P);
end;

function MmFreeMemSize(P: Pointer; Size: PtrUInt): PtrUInt;
begin
  MmFreeMemSize := KFreeMem(P);
end;

function MmAllocMem(Size: PtrUInt): Pointer;
begin
  MmAllocMem := MmGetMem(Size);
  FillChar(MmAllocMem^, Size, 0);
end;

{ Нова частина блока після збільшення не занулюється: RTL занулює її сам. }
function MmReAllocMem(var P: Pointer; Size: PtrUInt): Pointer;
begin
  MmReAllocMem := KReAllocMem(P, Size);
  if (MmReAllocMem = nil) and (Size <> 0) then
    RunError(203);
end;

function MmMemSize(P: Pointer): PtrUInt;
begin
  MmMemSize := KMemSize(P);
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
