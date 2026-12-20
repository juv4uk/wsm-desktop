{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Купа ядра: класи розм╕р╕в у степенях дв╕йки, в╕льн╕ блоки в списку свого класу.
  Вид╕лення й зв╕льнення за сталий час; блоки не зливаються й не м╕няють класу,
  чого UI досить (розм╕ри повторюються).

  Нав╕що власна: heapmgr ╕з embedded RTL на 64 б╕ти псу╓ пам'ять (найменший блок 16
  байт╕в, а службовий запис в╕льного блока займа╓ 24).

  Без поток╕в ╕ без замк╕в: з переривань не викликати.
}
unit wsm.kheap;

{$mode objfpc}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

{ Арена належить викликачев╕ й живе ст╕льки, ск╕льки купа. }
procedure KHeapInit(Arena: Pointer; Bytes: PtrUInt);
{ nil, якщо м╕сця нема╓. Вир╕внювання 16. }
function KGetMem(Size: PtrUInt): Pointer;
{ Поверта╓ розм╕р зв╕льненого блока; 0 для nil, чужого чи вже зв╕льненого. }
function KFreeMem(P: Pointer): PtrUInt;
function KMemSize(P: Pointer): PtrUInt;
function KReAllocMem(var P: Pointer; Size: PtrUInt): Pointer;
{ Робить цю купу диспетчером пам'ят╕ RTL. }
procedure KHeapInstall;

implementation

const
  HeaderBytes = 16;
  MinShift = 5;           { 32 байти разом ╕з заголовком }
  MaxShift = 30;
  LiveMark = $57534D31;   { 'WSM1' }
  FreeMark = $57534D30;

type
  PBlock = ^TBlock;
  TBlock = record
    Mark: LongWord;
    Shift: LongWord;
    Next: PBlock;         { лише для в╕льного; у живого це запас до 16 байт╕в }
  end;

var
  FreeList: array[MinShift..MaxShift] of PBlock;
  { Один б╕т на кожн╕ 16 байт╕в арени. Карта збер╕га╓ться в ╖╖ початку,
    поза областю, яку може отримати викликач через KGetMem. }
  BlockMap: PByte;
  BlockMapBytes, HeapStart, Cursor, Limit: PtrUInt;

function BlockHeaderAt(Address: PtrUInt; out B: PBlock): Boolean; inline;
var
  Delta, BitIndex, ByteIndex, BlockBytes: PtrUInt;
  Mask: Byte;
begin
  Result := False;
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

  { До читання заголовка вже доведено, що Address - межа блока в ц╕й арен╕. }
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

  Result := True;
end;

function BlockFor(P: Pointer; out B: PBlock): Boolean; inline;
var
  Address: PtrUInt;
begin
  B := nil;
  if P = nil then
    Exit(False);

  Address := PtrUInt(P);
  if Address < HeaderBytes then
    Exit(False);

  Result := BlockHeaderAt(Address - HeaderBytes, B);
end;

procedure KHeapInit(Arena: Pointer; Bytes: PtrUInt);
var
  S: LongInt;
  Base, RawLimit, AlignedBase, Available: PtrUInt;
  MapEnd, DataStart, MapBytes: PtrUInt;
begin
  for S := MinShift to MaxShift do
    FreeList[S] := nil;

  { Спочатку робимо купу неактивною: будь-яка помилка ╕н╕ц╕ал╕зац╕╖
    залиша╓ безпечний стан, у якому KGetMem поверта╓ nil. }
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

  { Кожен б╕т опису╓ один 16-байтовий слот, отже карта займа╓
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
  Result := MinShift;
  while (Result <= MaxShift) and ((PtrUInt(1) shl Result) - HeaderBytes < Size) do
    Inc(Result);
end;

function KGetMem(Size: PtrUInt): Pointer;
var
  S: LongInt;
  B, Verified: PBlock;
  BlockBytes, BitIndex, ByteIndex: PtrUInt;
  Mask: Byte;
begin
  Result := nil;
  if Size > (PtrUInt(1) shl MaxShift) - HeaderBytes then
    Exit;

  S := ShiftFor(Size);
  if (S < MinShift) or (S > MaxShift) then
    Exit;

  B := FreeList[S];
  if B <> nil then
  begin
    { Не роз╕менову╓мо адресу з╕ списку в╕льних блок╕в, поки карта
      не п╕дтвердить, що це заголовок блока саме ц╕╓╖ арени. }
    if BlockHeaderAt(PtrUInt(B), Verified) then
      if (Verified^.Mark = FreeMark) and (Verified^.Shift = LongWord(S)) then
      begin
        FreeList[S] := Verified^.Next;
        Verified^.Mark := LiveMark;
        Verified^.Next := nil;
        Result := Pointer(PtrUInt(Verified) + HeaderBytes);
        Exit;
      end;

    { Пошкоджений вузол не повинен спричинити читання дов╕льно╖ пам'ят╕. }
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

  Result := Pointer(PtrUInt(B) + HeaderBytes);
end;

function KMemSize(P: Pointer): PtrUInt;
var
  B: PBlock;
begin
  Result := 0;
  if not BlockFor(P, B) then
    Exit;
  if B^.Mark = LiveMark then
    Result := (PtrUInt(1) shl B^.Shift) - HeaderBytes;
end;

function KFreeMem(P: Pointer): PtrUInt;
var
  B: PBlock;
begin
  Result := 0;
  if not BlockFor(P, B) then
    Exit;
  if B^.Mark <> LiveMark then
    Exit;

  Result := (PtrUInt(1) shl B^.Shift) - HeaderBytes;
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
        { P м╕ня╓мо лише п╕сля усп╕ху. ╤накше викликувач втрачав
          старий блок: KReAllocMem(var P) записував у нього nil, ╕
          н╕ старих даних, н╕ способу ╖х зв╕льнити не лишалось. }
        P := Fresh;
      end;
      { Fresh = nil: купа не дала пам'ят╕ - лиша╓мо P як був.
        Викликувач бачить невдачу за Result = P ╕ не втрача╓ блок. }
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

{ Нова частина блока п╕сля зб╕льшення не занулю╓ться: RTL занулю╓ ╖╖ сам. }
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
