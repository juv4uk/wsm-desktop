{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_heap_selftest;

{$mode objfpc}{$H+}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  wsm.heap;

const
  ARENA_BYTES = 8192;
  RAW_BYTES = ARENA_BYTES + 64;

type
  TRawArena = array[0..RAW_BYTES - 1] of Byte;
  PQWordValue = ^QWord;

var
  RawArena: TRawArena;
  Heap: TWsmHeap;
  ArenaBase: PByte;
  ArenaOffset: PtrUInt;
  Checks, Failures: LongInt;

procedure Check(const Name: ShortString; Passed: Boolean);
begin
  Inc(Checks);
  if Passed then
    WriteLn('PASS ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

procedure PrepareArena;
var
  Candidate: PtrUInt;
begin
  FillChar(RawArena, SizeOf(RawArena), $A7);
  Candidate := PtrUInt(@RawArena[16]);
  ArenaOffset := ((Candidate + WSM_HEAP_ALIGNMENT - 1) and
    not PtrUInt(WSM_HEAP_ALIGNMENT - 1)) - PtrUInt(@RawArena[0]);
  ArenaBase := @RawArena[ArenaOffset];
  FillChar(ArenaBase^, ARENA_BYTES, 0);
end;

procedure InitArena;
begin
  PrepareArena;
  Check('heap init', WsmHeapInit(Heap, ArenaBase, ARENA_BYTES));
  Check('heap initial structure', WsmHeapValidate(Heap));
end;

procedure TestInitialization;
begin
  PrepareArena;
  Check('reject unaligned RAM region',
    not WsmHeapInit(Heap, Pointer(PtrUInt(ArenaBase) + 1), ARENA_BYTES - 1));
  Check('reject undersized RAM region',
    not WsmHeapInit(Heap, ArenaBase,
      WSM_HEAP_HEADER_BYTES + WSM_HEAP_MIN_PAYLOAD - 1));
  Check('reject address overflow',
    not WsmHeapInit(Heap, Pointer(High(PtrUInt) - 7), 64));
  InitArena;
  Check('initial payload capacity',
    WsmHeapAvailable(Heap) = ARENA_BYTES - WSM_HEAP_HEADER_BYTES);
  Check('one initial physical block', WsmHeapBlockCount(Heap) = 1);
end;

procedure TestAllocationAndFree;
var
  A, B, C: Pointer;
  ABytes, BBytes, CBytes: QWord;
begin
  InitArena;
  Check('zero-size allocation rejected', WsmHeapAlloc(Heap, 0) = nil);

  A := WsmHeapAlloc(Heap, 1);
  B := WsmHeapAlloc(Heap, 33);
  C := WsmHeapAlloc(Heap, 127);
  Check('small allocation succeeds', A <> nil);
  Check('medium allocation succeeds', B <> nil);
  Check('large allocation succeeds', C <> nil);
  Check('all payloads are 16-byte aligned',
    (A <> nil) and (B <> nil) and (C <> nil) and
    ((PtrUInt(A) and 15) = 0) and
    ((PtrUInt(B) and 15) = 0) and
    ((PtrUInt(C) and 15) = 0));

  Check('rounded payload sizes',
    WsmHeapPayloadSize(Heap, A, ABytes) and (ABytes = 16) and
    WsmHeapPayloadSize(Heap, B, BBytes) and (BBytes = 48) and
    WsmHeapPayloadSize(Heap, C, CBytes) and (CBytes = 128));

  if (A <> nil) and (B <> nil) and (C <> nil) then
  begin
    FillChar(A^, SizeInt(ABytes), $31);
    FillChar(B^, SizeInt(BBytes), $52);
    FillChar(C^, SizeInt(CBytes), $73);
    Check('allocated payload contents remain independent',
      (PByte(A)^ = $31) and (PByte(B)^ = $52) and (PByte(C)^ = $73));
    Check('allocations do not overlap',
      (PtrUInt(A) + ABytes <= PtrUInt(B)) and
      (PtrUInt(B) + BBytes <= PtrUInt(C)));
  end
  else
    Check('allocated payload contents remain independent', False);

  Check('interior pointer rejected',
    not WsmHeapFree(Heap, Pointer(PtrUInt(B) + 1)));
  Check('foreign pointer rejected', not WsmHeapFree(Heap, @RawArena[0]));
  Check('heap remains valid after rejected frees', WsmHeapValidate(Heap));

  Check('free first allocation', WsmHeapFree(Heap, A));
  Check('double free rejected', not WsmHeapFree(Heap, A));
  Check('free second allocation', WsmHeapFree(Heap, B));
  Check('free third allocation', WsmHeapFree(Heap, C));
  Check('all adjacent blocks coalesced',
    WsmHeapValidate(Heap) and (WsmHeapBlockCount(Heap) = 1) and
    (WsmHeapAvailable(Heap) = ARENA_BYTES - WSM_HEAP_HEADER_BYTES));
end;

procedure TestCoalescing;
var
  A, B, C: Pointer;
  BeforeFree: QWord;
begin
  InitArena;
  A := WsmHeapAlloc(Heap, 128);
  B := WsmHeapAlloc(Heap, 128);
  C := WsmHeapAlloc(Heap, 128);
  Check('three adjacent test allocations', (A <> nil) and (B <> nil) and (C <> nil));
  Check('free left block', WsmHeapFree(Heap, A));
  Check('free right block', WsmHeapFree(Heap, C));
  BeforeFree := WsmHeapAvailable(Heap);
  Check('middle live block prevents full coalescing',
    (BeforeFree > 256) and (WsmHeapBlockCount(Heap) = 3));
  Check('free middle block joins both neighbours', WsmHeapFree(Heap, B));
  Check('single block after two-sided coalescing',
    WsmHeapValidate(Heap) and (WsmHeapBlockCount(Heap) = 1));
  Check('coalescing restores complete payload',
    WsmHeapAvailable(Heap) = ARENA_BYTES - WSM_HEAP_HEADER_BYTES);
end;

procedure TestExhaustionAndReuse;
var
  A, B: Pointer;
begin
  InitArena;
  A := WsmHeapAlloc(Heap, ARENA_BYTES - WSM_HEAP_HEADER_BYTES);
  Check('allocation consumes the only free block', A <> nil);
  Check('fully allocated heap is still structurally valid',
    WsmHeapValidate(Heap) and (WsmHeapAvailable(Heap) = 0) and
    (WsmHeapBlockCount(Heap) = 1));
  Check('exhausted heap rejects another allocation', WsmHeapAlloc(Heap, 1) = nil);
  Check('full block can be freed', WsmHeapFree(Heap, A));
  B := WsmHeapAlloc(Heap, ARENA_BYTES - WSM_HEAP_HEADER_BYTES);
  Check('coalesced block can be reused', B <> nil);
  Check('reused heap remains valid', WsmHeapValidate(Heap));
  Check('reused block can be freed', WsmHeapFree(Heap, B));
end;

procedure TestCorruptionAndGuards;
var
  A: Pointer;
  MagicPointer: PQWordValue;
  SavedMagic: QWord;
begin
  InitArena;
  A := WsmHeapAlloc(Heap, 64);
  Check('metadata test allocation', A <> nil);
  if A = nil then
    Exit;

  MagicPointer := PQWordValue(PtrUInt(A) - WSM_HEAP_HEADER_BYTES);
  SavedMagic := MagicPointer^;
  MagicPointer^ := SavedMagic xor 1;
  Check('corrupted block magic rejected', not WsmHeapValidate(Heap));
  Check('free refuses corrupted metadata', not WsmHeapFree(Heap, A));
  MagicPointer^ := SavedMagic;
  Check('restored metadata validates', WsmHeapValidate(Heap));
  Check('allocation frees after metadata restore', WsmHeapFree(Heap, A));

  Check('left guard byte untouched', RawArena[ArenaOffset - 1] = $A7);
  Check('right guard byte untouched', RawArena[ArenaOffset + ARENA_BYTES] = $A7);
end;

begin
  Checks := 0;
  Failures := 0;
  TestInitialization;
  TestAllocationAndFree;
  TestCoalescing;
  TestExhaustionAndReuse;
  TestCorruptionAndGuards;
  WriteLn('K1 HEAP SELFTEST: ', Checks - Failures, '/', Checks, ' passed');
  if Failures <> 0 then
    Halt(1);
end.
