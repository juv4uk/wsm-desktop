{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Bounded first-fit heap for freestanding x86_64 bring-up.

  The caller owns and maps the supplied RAM region for the entire heap lifetime.
  This unit does not discover physical memory, call firmware, allocate memory
  recursively, or install itself as the FPC memory manager.
}
unit wsm.heap;

{$mode objfpc}{$H+}{$J-}

interface

type
  TWsmHeapBlock = ^TWsmHeapBlockHeader;
  TWsmHeapBlockHeader = packed record
    Magic: QWord;
    PayloadBytes: QWord;
    PrevPhysical: TWsmHeapBlock;
    NextPhysical: TWsmHeapBlock;
    PrevFree: TWsmHeapBlock;
    NextFree: TWsmHeapBlock;
    Flags: QWord;
    Reserved: QWord;
  end;

  TWsmHeap = record
    Base: PByte;
    Bytes: PtrUInt;
    FirstBlock: TWsmHeapBlock;
    FreeHead: TWsmHeapBlock;
    Cookie: QWord;
    Initialized: Boolean;
  end;

const
  WSM_HEAP_ALIGNMENT = 16;
  WSM_HEAP_HEADER_BYTES = 64;
  WSM_HEAP_MIN_PAYLOAD = 16;
  WSM_HEAP_BLOCK_FREE = 0;
  WSM_HEAP_BLOCK_ALLOCATED = 1;

{ Memory must be caller-owned, writable, mapped and 16-byte aligned.
  The usable size is rounded down to a multiple of 16. }
function WsmHeapInit(var Heap: TWsmHeap; Memory: Pointer;
  MemoryBytes: PtrUInt): Boolean;

{ Returns a 16-byte-aligned payload, or nil on zero size, exhaustion,
  invalid heap state, metadata corruption or arithmetic overflow. }
function WsmHeapAlloc(var Heap: TWsmHeap; Bytes: PtrUInt): Pointer;

{ Only the exact pointer returned by WsmHeapAlloc is accepted.
  Foreign/interior pointers and double frees are rejected. }
function WsmHeapFree(var Heap: TWsmHeap; Memory: Pointer): Boolean;

{ Full structural and free-list verification. Safe to use as a debug gate. }
function WsmHeapValidate(const Heap: TWsmHeap): Boolean;

{ Sum of currently free payload bytes. Returns zero for an invalid heap. }
function WsmHeapAvailable(const Heap: TWsmHeap): QWord;

{ Number of physical blocks; zero indicates an invalid heap. }
function WsmHeapBlockCount(const Heap: TWsmHeap): QWord;

{ Exact allocated payload size for an owned pointer. False for invalid pointers. }
function WsmHeapPayloadSize(const Heap: TWsmHeap; Memory: Pointer;
  out Bytes: QWord): Boolean;

implementation

const
  HEAP_COOKIE_SEED: QWord = $57534D4845415031;
  HEAP_BLOCK_SEED: QWord = $4B31424C4F434B31;

procedure ZeroBytes(Memory: Pointer; Count: PtrUInt);
var
  I: PtrUInt;
  BaseAddress: PtrUInt;
begin
  if (Memory = nil) or (Count = 0) then
    Exit;
  BaseAddress := PtrUInt(Memory);
  for I := 0 to Count - 1 do
    PByte(BaseAddress + I)^ := 0;
end;

function AddressInHeap(const Heap: TWsmHeap;
  Block: TWsmHeapBlock): Boolean;
var
  StartAddress, EndAddress, BlockAddress: PtrUInt;
begin
  Result := False;
  if (not Heap.Initialized) or (Heap.Base = nil) or (Block = nil) then
    Exit;
  if Heap.Bytes < WSM_HEAP_HEADER_BYTES then
    Exit;

  StartAddress := PtrUInt(Heap.Base);
  if StartAddress > High(PtrUInt) - Heap.Bytes then
    Exit;
  EndAddress := StartAddress + Heap.Bytes;
  BlockAddress := PtrUInt(Block);

  if (BlockAddress < StartAddress) or
     (BlockAddress > EndAddress - WSM_HEAP_HEADER_BYTES) then
    Exit;
  if ((BlockAddress - StartAddress) and (WSM_HEAP_ALIGNMENT - 1)) <> 0 then
    Exit;
  Result := True;
end;

function ExpectedBlockMagic(const Heap: TWsmHeap;
  Block: TWsmHeapBlock): QWord;
begin
  Result := HEAP_BLOCK_SEED xor Heap.Cookie xor
    QWord(PtrUInt(Block)) xor Block.PayloadBytes xor Block.Flags xor
    QWord(PtrUInt(Block.PrevPhysical)) xor
    QWord(PtrUInt(Block.NextPhysical));
end;

procedure RefreshBlock(const Heap: TWsmHeap; Block: TWsmHeapBlock);
begin
  Block.Reserved := 0;
  Block.Magic := ExpectedBlockMagic(Heap, Block);
end;

procedure InitBlock(const Heap: TWsmHeap; Block: TWsmHeapBlock;
  PayloadBytes: QWord; PrevPhysical, NextPhysical: TWsmHeapBlock;
  Allocated: Boolean);
begin
  ZeroBytes(Block, SizeOf(Block^));
  Block.PayloadBytes := PayloadBytes;
  Block.PrevPhysical := PrevPhysical;
  Block.NextPhysical := NextPhysical;
  if Allocated then
    Block.Flags := WSM_HEAP_BLOCK_ALLOCATED
  else
    Block.Flags := WSM_HEAP_BLOCK_FREE;
  RefreshBlock(Heap, Block);
end;

function BlockValid(const Heap: TWsmHeap;
  Block: TWsmHeapBlock): Boolean;
var
  StartAddress, EndAddress, BlockAddress, ExpectedNext: PtrUInt;
begin
  Result := False;
  if not AddressInHeap(Heap, Block) then
    Exit;

  StartAddress := PtrUInt(Heap.Base);
  EndAddress := StartAddress + Heap.Bytes;
  BlockAddress := PtrUInt(Block);

  if (Block.Flags <> WSM_HEAP_BLOCK_FREE) and
     (Block.Flags <> WSM_HEAP_BLOCK_ALLOCATED) then
    Exit;
  if Block.Reserved <> 0 then
    Exit;
  if (Block.PayloadBytes < WSM_HEAP_MIN_PAYLOAD) or
     ((Block.PayloadBytes and (WSM_HEAP_ALIGNMENT - 1)) <> 0) then
    Exit;
  if Block.PayloadBytes > EndAddress - BlockAddress -
    WSM_HEAP_HEADER_BYTES then
    Exit;

  ExpectedNext := BlockAddress + WSM_HEAP_HEADER_BYTES +
    PtrUInt(Block.PayloadBytes);
  if ExpectedNext = EndAddress then
  begin
    if Block.NextPhysical <> nil then
      Exit;
  end
  else
  begin
    if (Block.NextPhysical = nil) or
       (PtrUInt(Block.NextPhysical) <> ExpectedNext) then
      Exit;
  end;

  if Block.Magic <> ExpectedBlockMagic(Heap, Block) then
    Exit;
  Result := True;
end;

procedure RemoveFree(var Heap: TWsmHeap; Block: TWsmHeapBlock);
begin
  if Block.PrevFree = nil then
    Heap.FreeHead := Block.NextFree
  else
    Block.PrevFree.NextFree := Block.NextFree;

  if Block.NextFree <> nil then
    Block.NextFree.PrevFree := Block.PrevFree;

  Block.PrevFree := nil;
  Block.NextFree := nil;
end;

procedure InsertFree(var Heap: TWsmHeap; Block: TWsmHeapBlock);
begin
  Block.PrevFree := nil;
  Block.NextFree := Heap.FreeHead;
  if Heap.FreeHead <> nil then
    Heap.FreeHead.PrevFree := Block;
  Heap.FreeHead := Block;
end;

function WsmHeapInit(var Heap: TWsmHeap; Memory: Pointer;
  MemoryBytes: PtrUInt): Boolean;
var
  StartAddress, UsableBytes: PtrUInt;
  First: TWsmHeapBlock;
begin
  ZeroBytes(@Heap, SizeOf(Heap));
  Result := False;

  if (Memory = nil) or
     (SizeOf(TWsmHeapBlockHeader) <> WSM_HEAP_HEADER_BYTES) then
    Exit;

  StartAddress := PtrUInt(Memory);
  if (StartAddress and (WSM_HEAP_ALIGNMENT - 1)) <> 0 then
    Exit;
  if StartAddress > High(PtrUInt) - MemoryBytes then
    Exit;

  UsableBytes := MemoryBytes and not PtrUInt(WSM_HEAP_ALIGNMENT - 1);
  if UsableBytes < WSM_HEAP_HEADER_BYTES + WSM_HEAP_MIN_PAYLOAD then
    Exit;

  Heap.Base := PByte(Memory);
  Heap.Bytes := UsableBytes;
  Heap.Cookie := HEAP_COOKIE_SEED xor QWord(StartAddress) xor QWord(UsableBytes);
  First := TWsmHeapBlock(Memory);
  Heap.FirstBlock := First;
  Heap.FreeHead := First;
  Heap.Initialized := True;

  InitBlock(Heap, First, UsableBytes - WSM_HEAP_HEADER_BYTES,
    nil, nil, False);
  Result := WsmHeapValidate(Heap);
  if not Result then
    ZeroBytes(@Heap, SizeOf(Heap));
end;

function WsmHeapValidate(const Heap: TWsmHeap): Boolean;
var
  Cursor, Previous, FreeCursor, PreviousFree, SearchFree: TWsmHeapBlock;
  StartAddress, EndAddress, ExpectedAddress: PtrUInt;
  PhysicalCount, FreeCount, SeenFree, Matches: QWord;
  MaxBlocks: QWord;
begin
  Result := False;
  if (not Heap.Initialized) or (Heap.Base = nil) or
     (Heap.FirstBlock = nil) then
    Exit;
  if (SizeOf(TWsmHeapBlockHeader) <> WSM_HEAP_HEADER_BYTES) or
     ((PtrUInt(Heap.Base) and (WSM_HEAP_ALIGNMENT - 1)) <> 0) or
     ((Heap.Bytes and (WSM_HEAP_ALIGNMENT - 1)) <> 0) or
     (Heap.Bytes < WSM_HEAP_HEADER_BYTES + WSM_HEAP_MIN_PAYLOAD) then
    Exit;

  StartAddress := PtrUInt(Heap.Base);
  if StartAddress > High(PtrUInt) - Heap.Bytes then
    Exit;
  EndAddress := StartAddress + Heap.Bytes;
  if PtrUInt(Heap.FirstBlock) <> StartAddress then
    Exit;
  if Heap.Cookie <> (HEAP_COOKIE_SEED xor QWord(StartAddress) xor QWord(Heap.Bytes)) then
    Exit;

  MaxBlocks := QWord(Heap.Bytes div
    (WSM_HEAP_HEADER_BYTES + WSM_HEAP_MIN_PAYLOAD)) + 1;
  Cursor := Heap.FirstBlock;
  Previous := nil;
  ExpectedAddress := StartAddress;
  PhysicalCount := 0;
  FreeCount := 0;

  while Cursor <> nil do
  begin
    if PhysicalCount >= MaxBlocks then
      Exit;
    if PtrUInt(Cursor) <> ExpectedAddress then
      Exit;
    if not BlockValid(Heap, Cursor) then
      Exit;
    if Cursor.PrevPhysical <> Previous then
      Exit;

    if Cursor.Flags = WSM_HEAP_BLOCK_FREE then
    begin
      { Adjacent free blocks violate the coalesced-heap invariant. }
      if (Previous <> nil) and
         (Previous.Flags = WSM_HEAP_BLOCK_FREE) then
        Exit;
      Inc(FreeCount);
    end
    else if (Cursor.PrevFree <> nil) or (Cursor.NextFree <> nil) then
      Exit;

    Inc(PhysicalCount);
    Previous := Cursor;
    ExpectedAddress := PtrUInt(Cursor) + WSM_HEAP_HEADER_BYTES +
      PtrUInt(Cursor.PayloadBytes);
    Cursor := Cursor.NextPhysical;
  end;

  if (PhysicalCount = 0) or (ExpectedAddress <> EndAddress) then
    Exit;
  if (FreeCount = 0) and (Heap.FreeHead <> nil) then
    Exit;
  if (FreeCount > 0) and (Heap.FreeHead = nil) then
    Exit;

  FreeCursor := Heap.FreeHead;
  PreviousFree := nil;
  SeenFree := 0;
  while FreeCursor <> nil do
  begin
    if SeenFree >= FreeCount then
      Exit;
    if not BlockValid(Heap, FreeCursor) then
      Exit;
    if FreeCursor.Flags <> WSM_HEAP_BLOCK_FREE then
      Exit;
    if FreeCursor.PrevFree <> PreviousFree then
      Exit;

    Inc(SeenFree);
    PreviousFree := FreeCursor;
    FreeCursor := FreeCursor.NextFree;
  end;

  if SeenFree <> FreeCount then
    Exit;

  { Every physically free block must occur exactly once in the free list.
    Count equality alone is insufficient: a corrupted list could omit one
    free block while still containing the same number of other entries. }
  Cursor := Heap.FirstBlock;
  while Cursor <> nil do
  begin
    if Cursor.Flags = WSM_HEAP_BLOCK_FREE then
    begin
      Matches := 0;
      SearchFree := Heap.FreeHead;
      while SearchFree <> nil do
      begin
        Inc(Matches);
        if Matches > FreeCount then
          Exit;
        if SearchFree = Cursor then
          Break;
        SearchFree := SearchFree.NextFree;
      end;
      if SearchFree <> Cursor then
        Exit;
    end;
    Cursor := Cursor.NextPhysical;
  end;

  Result := True;
end;

function WsmHeapAlloc(var Heap: TWsmHeap; Bytes: PtrUInt): Pointer;
var
  Needed, Remaining: PtrUInt;
  Block, SplitBlock, OldNext: TWsmHeapBlock;
  BlockCount: QWord;
begin
  Result := nil;
  if (Bytes = 0) or (not WsmHeapValidate(Heap)) then
    Exit;
  if Bytes > High(PtrUInt) - (WSM_HEAP_ALIGNMENT - 1) then
    Exit;

  Needed := (Bytes + (WSM_HEAP_ALIGNMENT - 1)) and
    not PtrUInt(WSM_HEAP_ALIGNMENT - 1);
  Block := Heap.FreeHead;
  BlockCount := 0;

  while Block <> nil do
  begin
    Inc(BlockCount);
    if BlockCount > QWord(Heap.Bytes div
      (WSM_HEAP_HEADER_BYTES + WSM_HEAP_MIN_PAYLOAD)) + 1 then
      Exit;
    if not BlockValid(Heap, Block) or
       (Block.Flags <> WSM_HEAP_BLOCK_FREE) then
      Exit;

    if Block.PayloadBytes >= Needed then
      Break;
    Block := Block.NextFree;
  end;

  if Block = nil then
    Exit;

  RemoveFree(Heap, Block);
  Remaining := PtrUInt(Block.PayloadBytes) - Needed;

  if Remaining >= WSM_HEAP_HEADER_BYTES + WSM_HEAP_MIN_PAYLOAD then
  begin
    OldNext := Block.NextPhysical;
    SplitBlock := TWsmHeapBlock(PtrUInt(Block) +
      WSM_HEAP_HEADER_BYTES + Needed);
    InitBlock(Heap, SplitBlock,
      Remaining - WSM_HEAP_HEADER_BYTES,
      Block, OldNext, False);

    Block.PayloadBytes := Needed;
    Block.NextPhysical := SplitBlock;
    Block.Flags := WSM_HEAP_BLOCK_ALLOCATED;
    RefreshBlock(Heap, Block);

    if OldNext <> nil then
    begin
      OldNext.PrevPhysical := SplitBlock;
      RefreshBlock(Heap, OldNext);
    end;
    InsertFree(Heap, SplitBlock);
  end
  else
  begin
    Block.Flags := WSM_HEAP_BLOCK_ALLOCATED;
    RefreshBlock(Heap, Block);
  end;

  Result := Pointer(PtrUInt(Block) + WSM_HEAP_HEADER_BYTES);
end;

function FindAllocatedBlock(const Heap: TWsmHeap; Memory: Pointer;
  out Found: TWsmHeapBlock): Boolean;
var
  Cursor: TWsmHeapBlock;
  TargetAddress: PtrUInt;
  Count, MaxBlocks: QWord;
begin
  Found := nil;
  Result := False;
  if (Memory = nil) or (not WsmHeapValidate(Heap)) then
    Exit;

  TargetAddress := PtrUInt(Memory);
  MaxBlocks := QWord(Heap.Bytes div
    (WSM_HEAP_HEADER_BYTES + WSM_HEAP_MIN_PAYLOAD)) + 1;
  Cursor := Heap.FirstBlock;
  Count := 0;

  while Cursor <> nil do
  begin
    Inc(Count);
    if Count > MaxBlocks then
      Exit;
    if not BlockValid(Heap, Cursor) then
      Exit;
    if TargetAddress = PtrUInt(Cursor) + WSM_HEAP_HEADER_BYTES then
    begin
      if Cursor.Flags <> WSM_HEAP_BLOCK_ALLOCATED then
        Exit;
      Found := Cursor;
      Exit(True);
    end;
    Cursor := Cursor.NextPhysical;
  end;
end;

function WsmHeapFree(var Heap: TWsmHeap; Memory: Pointer): Boolean;
var
  Block, Previous, NextBlock, AfterNext: TWsmHeapBlock;
begin
  Result := False;
  if not FindAllocatedBlock(Heap, Memory, Block) then
    Exit;

  Block.Flags := WSM_HEAP_BLOCK_FREE;
  RefreshBlock(Heap, Block);

  Previous := Block.PrevPhysical;
  if (Previous <> nil) and
     (Previous.Flags = WSM_HEAP_BLOCK_FREE) then
  begin
    RemoveFree(Heap, Previous);
    Previous.PayloadBytes := Previous.PayloadBytes +
      WSM_HEAP_HEADER_BYTES + Block.PayloadBytes;
    Previous.NextPhysical := Block.NextPhysical;
    NextBlock := Previous.NextPhysical;
    if NextBlock <> nil then
    begin
      NextBlock.PrevPhysical := Previous;
      RefreshBlock(Heap, NextBlock);
    end;
    RefreshBlock(Heap, Previous);
    Block := Previous;
  end;

  NextBlock := Block.NextPhysical;
  if (NextBlock <> nil) and
     (NextBlock.Flags = WSM_HEAP_BLOCK_FREE) then
  begin
    RemoveFree(Heap, NextBlock);
    AfterNext := NextBlock.NextPhysical;
    Block.PayloadBytes := Block.PayloadBytes +
      WSM_HEAP_HEADER_BYTES + NextBlock.PayloadBytes;
    Block.NextPhysical := AfterNext;
    if AfterNext <> nil then
    begin
      AfterNext.PrevPhysical := Block;
      RefreshBlock(Heap, AfterNext);
    end;
    RefreshBlock(Heap, Block);
  end;

  InsertFree(Heap, Block);
  Result := WsmHeapValidate(Heap);
end;

function WsmHeapAvailable(const Heap: TWsmHeap): QWord;
var
  Cursor: TWsmHeapBlock;
begin
  Result := 0;
  if not WsmHeapValidate(Heap) then
    Exit;
  Cursor := Heap.FirstBlock;
  while Cursor <> nil do
  begin
    if Cursor.Flags = WSM_HEAP_BLOCK_FREE then
      Inc(Result, Cursor.PayloadBytes);
    Cursor := Cursor.NextPhysical;
  end;
end;

function WsmHeapBlockCount(const Heap: TWsmHeap): QWord;
var
  Cursor: TWsmHeapBlock;
begin
  Result := 0;
  if not WsmHeapValidate(Heap) then
    Exit;
  Cursor := Heap.FirstBlock;
  while Cursor <> nil do
  begin
    Inc(Result);
    Cursor := Cursor.NextPhysical;
  end;
end;

function WsmHeapPayloadSize(const Heap: TWsmHeap; Memory: Pointer;
  out Bytes: QWord): Boolean;
var
  Block: TWsmHeapBlock;
begin
  Bytes := 0;
  Result := FindAllocatedBlock(Heap, Memory, Block);
  if Result then
    Bytes := Block.PayloadBytes;
end;

end.
