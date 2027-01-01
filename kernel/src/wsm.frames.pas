{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K2: фізичні 4-КіБ фрейми з карти UEFI.
  Модуль лише видає фізичні адреси: він не відображає сторінки й не пише у фрейми.
  Bitmap належить викликачеві, має бути writable/mapped і фізично лежати в області
  kind=1 (пам'ять, зарезервована завантажувачем). Буфер не повинен перекривати Regions.
}
unit wsm.frames;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.memmap;

const
  WSM_FRAME_BYTES = QWord(4096);

type
  TWsmFramesError = (
    wfeNone,
    wfeInvalidMap,
    wfeOverlappingRegions,
    wfeNoUsableFrames,
    wfeMissingBitmap,
    wfeBitmapTooSmall,
    wfeBitmapNotReserved,
    wfeAddressOverflow
  );

  TWsmFrames = record
    Bitmap: PByte;
    BitmapBytes: PtrUInt;
    FrameCount: QWord;
    FreeCount: QWord;
    SearchHint: QWord;
    Ready: Boolean;
  end;

{ Required bitmap size uses two bits per physical frame.
  Frame zero is always reserved. Only complete 4096-byte pages in kind=0
  regions are considered usable. The map must contain no overlapping regions. }
function WsmFramesBitmapRequiredBytes(Regions: PByte; Count: QWord;
  var RequiredBytes, FrameCount: QWord; var Error: TWsmFramesError): Boolean;

{ Caller supplies a writable bitmap buffer and its physical address.
  The physical range must be covered by kind=1 bootloader-owned memory, so the
  allocator can never hand the bitmap pages back as free frames. }
function WsmFramesInit(var Frames: TWsmFrames; Regions: PByte; Count: QWord;
  Bitmap: PByte; BitmapBytes: PtrUInt; BitmapPhysical: QWord;
  var Error: TWsmFramesError): Boolean;

{ Returns the lowest available frame from the rotating search hint.
  On failure PhysicalAddress is zero. }
function WsmFramesAlloc(var Frames: TWsmFrames;
  var PhysicalAddress: QWord): Boolean;

{ Allocates Count physically contiguous frames, each lying entirely below
  MaxPhysical (0 means no ceiling). All or nothing: on failure no frame is taken
  and PhysicalAddress stays zero. Device rings and page tables link linearly, so
  a gap in the middle would make the result unusable. }
function WsmFramesAllocSpan(var Frames: TWsmFrames; Count, MaxPhysical: QWord;
  var PhysicalAddress: QWord): Boolean;

{ Releases a span returned by WsmFramesAllocSpan. All or nothing: every frame in
  the range must be allocated by this allocator, otherwise nothing changes. }
function WsmFramesFreeSpan(var Frames: TWsmFrames;
  PhysicalAddress, Count: QWord): Boolean;

{ Free frames lying entirely below MaxPhysical (0 means no ceiling). Callers size
  a span request with this instead of guessing. Cost is linear in the number of
  frames below the ceiling. }
function WsmFramesAvailableBelow(const Frames: TWsmFrames;
  MaxPhysical: QWord): QWord;

{ Releases only an aligned frame previously returned by WsmFramesAlloc.
  Reserved, foreign, unaligned and already-free frames are rejected. }
function WsmFramesFree(var Frames: TWsmFrames;
  PhysicalAddress: QWord): Boolean;

function WsmFramesAvailable(const Frames: TWsmFrames): QWord;

implementation

const
  FRAME_STATE_RESERVED = 0;
  FRAME_STATE_FREE = 1;
  FRAME_STATE_ALLOCATED = 2;

function ReadU32(P: PByte): LongWord;
begin
  ReadU32 := LongWord(P[0]) or (LongWord(P[1]) shl 8) or
    (LongWord(P[2]) shl 16) or (LongWord(P[3]) shl 24);
end;

function ReadU64(P: PByte): QWord;
begin
  ReadU64 := QWord(ReadU32(P)) or (QWord(ReadU32(P + 4)) shl 32);
end;

function RegionAddress(Regions: PByte; Index: QWord): PByte;
begin
  RegionAddress := Regions + PtrUInt(Index) * WSM_MEMMAP_REGION_BYTES;
end;

procedure ReadRegion(Regions: PByte; Index: QWord;
  var First, Last: QWord; var Kind: LongWord);
var
  R: PByte;
begin
  R := RegionAddress(Regions, Index);
  First := ReadU64(R);
  Last := ReadU64(R + 8);
  Kind := ReadU32(R + 16);
end;

procedure ResetFrames(var Frames: TWsmFrames);
begin
  Frames.Bitmap := nil;
  Frames.BitmapBytes := 0;
  Frames.FrameCount := 0;
  Frames.FreeCount := 0;
  Frames.SearchHint := 1;
  Frames.Ready := False;
end;

{ Validate every descriptor first. UEFI may return descriptors in any order,
  so overlap detection is pairwise rather than relying on sorting. }
function InspectMap(Regions: PByte; Count: QWord;
  var MaxFrameCount, FreeFrameCount: QWord;
  var Error: TWsmFramesError): Boolean;
var
  I, J: QWord;
  FirstA, LastA, FirstB, LastB: QWord;
  FirstFrame, LastFrame, Pages: QWord;
  KindA, KindB: LongWord;
begin
  MaxFrameCount := 0;
  FreeFrameCount := 0;
  Error := wfeInvalidMap;
  InspectMap := False;

  if (Regions = nil) or (Count = 0) or
    (Count > WSM_MEMMAP_MAX_REGIONS) then
    Exit;

  I := 0;
  while I < Count do
  begin
    ReadRegion(Regions, I, FirstA, LastA, KindA);
    if LastA < FirstA then
      Exit;
    Inc(I);
  end;

  I := 0;
  while I < Count do
  begin
    ReadRegion(Regions, I, FirstA, LastA, KindA);
    J := I + 1;
    while J < Count do
    begin
      ReadRegion(Regions, J, FirstB, LastB, KindB);
      if (LastA > FirstA) and (LastB > FirstB) and
        (FirstA < LastB) and (FirstB < LastA) then
      begin
        Error := wfeOverlappingRegions;
        Exit;
      end;
      Inc(J);
    end;
    Inc(I);
  end;

  I := 0;
  while I < Count do
  begin
    ReadRegion(Regions, I, FirstA, LastA, KindA);
    if (KindA = 0) and (LastA > FirstA) then
    begin
      FirstFrame := FirstA div WSM_FRAME_BYTES;
      if (FirstA mod WSM_FRAME_BYTES) <> 0 then
        Inc(FirstFrame);
      if FirstFrame = 0 then
        FirstFrame := 1;
      LastFrame := LastA div WSM_FRAME_BYTES;

      if LastFrame > MaxFrameCount then
        MaxFrameCount := LastFrame;
      if LastFrame > FirstFrame then
      begin
        Pages := LastFrame - FirstFrame;
        if Pages > High(QWord) - FreeFrameCount then
        begin
          Error := wfeAddressOverflow;
          Exit;
        end;
        Inc(FreeFrameCount, Pages);
      end;
    end;
    Inc(I);
  end;

  if (MaxFrameCount = 0) or (FreeFrameCount = 0) then
  begin
    Error := wfeNoUsableFrames;
    Exit;
  end;

  Error := wfeNone;
  InspectMap := True;
end;

function BitmapRangeIsBootloaderOwned(Regions: PByte; Count: QWord;
  StartAddress, StopAddress: QWord): Boolean;
var
  I, Cursor, NextCursor: QWord;
  First, Last: QWord;
  Kind: LongWord;
begin
  BitmapRangeIsBootloaderOwned := False;
  if StopAddress <= StartAddress then
    Exit;

  Cursor := StartAddress;
  while Cursor < StopAddress do
  begin
    NextCursor := Cursor;
    I := 0;
    while I < Count do
    begin
      ReadRegion(Regions, I, First, Last, Kind);
      if (First <= Cursor) and (Cursor < Last) then
      begin
        if Kind <> 1 then
          Exit;
        if Last > NextCursor then
          NextCursor := Last;
      end;
      Inc(I);
    end;

    if NextCursor = Cursor then
      Exit;
    if NextCursor > StopAddress then
      NextCursor := StopAddress;
    Cursor := NextCursor;
  end;

  BitmapRangeIsBootloaderOwned := True;
end;

function BitmapBytesForFrames(FrameCount: QWord;
  var RequiredBytes: QWord): Boolean;
begin
  RequiredBytes := 0;
  BitmapBytesForFrames := False;
  if FrameCount > High(QWord) - 3 then
    Exit;
  RequiredBytes := (FrameCount + 3) div 4;
  BitmapBytesForFrames := True;
end;

function WsmFramesBitmapRequiredBytes(Regions: PByte; Count: QWord;
  var RequiredBytes, FrameCount: QWord; var Error: TWsmFramesError): Boolean;
var
  FreeFrameCount: QWord;
begin
  RequiredBytes := 0;
  FrameCount := 0;
  WsmFramesBitmapRequiredBytes := False;
  if not InspectMap(Regions, Count, FrameCount, FreeFrameCount, Error) then
    Exit;
  if not BitmapBytesForFrames(FrameCount, RequiredBytes) then
  begin
    Error := wfeAddressOverflow;
    Exit;
  end;
  Error := wfeNone;
  WsmFramesBitmapRequiredBytes := True;
end;

procedure SetFrameState(Bitmap: PByte; FrameIndex: QWord; State: Byte);
var
  ByteIndex: PtrUInt;
  Shift: Byte;
  Mask: Byte;
begin
  ByteIndex := PtrUInt(FrameIndex shr 2);
  Shift := Byte((FrameIndex and 3) * 2);
  Mask := Byte(3 shl Shift);
  Bitmap[ByteIndex] := Byte(
    (Bitmap[ByteIndex] and Byte(not Mask)) or Byte(State shl Shift));
end;

function GetFrameState(Bitmap: PByte; FrameIndex: QWord): Byte;
var
  ByteIndex: PtrUInt;
  Shift: Byte;
begin
  ByteIndex := PtrUInt(FrameIndex shr 2);
  Shift := Byte((FrameIndex and 3) * 2);
  GetFrameState := Byte((Bitmap[ByteIndex] shr Shift) and 3);
end;

function WsmFramesInit(var Frames: TWsmFrames; Regions: PByte; Count: QWord;
  Bitmap: PByte; BitmapBytes: PtrUInt; BitmapPhysical: QWord;
  var Error: TWsmFramesError): Boolean;
var
  MaxFrameCount, FreeFrameCount, RequiredBytes: QWord;
  BitmapStop, I, FirstFrame, LastFrame, FrameIndex: QWord;
  First, Last: QWord;
  Kind: LongWord;
begin
  ResetFrames(Frames);
  Error := wfeInvalidMap;
  WsmFramesInit := False;

  if not InspectMap(Regions, Count, MaxFrameCount, FreeFrameCount, Error) then
    Exit;
  if Bitmap = nil then
  begin
    Error := wfeMissingBitmap;
    Exit;
  end;
  if not BitmapBytesForFrames(MaxFrameCount, RequiredBytes) then
  begin
    Error := wfeAddressOverflow;
    Exit;
  end;
  if (RequiredBytes > QWord(High(PtrUInt))) or
    (RequiredBytes > QWord(BitmapBytes)) then
  begin
    Error := wfeBitmapTooSmall;
    Exit;
  end;
  if BitmapPhysical > High(QWord) - RequiredBytes then
  begin
    Error := wfeAddressOverflow;
    Exit;
  end;
  BitmapStop := BitmapPhysical + RequiredBytes;
  if not BitmapRangeIsBootloaderOwned(Regions, Count,
    BitmapPhysical, BitmapStop) then
  begin
    Error := wfeBitmapNotReserved;
    Exit;
  end;

  { All checks precede the first write to caller-owned memory. }
  I := 0;
  while I < RequiredBytes do
  begin
    Bitmap[PtrUInt(I)] := 0;
    Inc(I);
  end;

  I := 0;
  while I < Count do
  begin
    ReadRegion(Regions, I, First, Last, Kind);
    if (Kind = 0) and (Last > First) then
    begin
      FirstFrame := First div WSM_FRAME_BYTES;
      if (First mod WSM_FRAME_BYTES) <> 0 then
        Inc(FirstFrame);
      if FirstFrame = 0 then
        FirstFrame := 1;
      LastFrame := Last div WSM_FRAME_BYTES;

      FrameIndex := FirstFrame;
      while FrameIndex < LastFrame do
      begin
        SetFrameState(Bitmap, FrameIndex, FRAME_STATE_FREE);
        Inc(FrameIndex);
      end;
    end;
    Inc(I);
  end;

  Frames.Bitmap := Bitmap;
  Frames.BitmapBytes := PtrUInt(RequiredBytes);
  Frames.FrameCount := MaxFrameCount;
  Frames.FreeCount := FreeFrameCount;
  Frames.SearchHint := 1;
  Frames.Ready := True;
  Error := wfeNone;
  WsmFramesInit := True;
end;

function AllocateFrom(var Frames: TWsmFrames;
  FirstIndex, StopIndex: QWord; var PhysicalAddress: QWord): Boolean;
var
  I: QWord;
begin
  AllocateFrom := False;
  I := FirstIndex;
  while I < StopIndex do
  begin
    if GetFrameState(Frames.Bitmap, I) = FRAME_STATE_FREE then
    begin
      SetFrameState(Frames.Bitmap, I, FRAME_STATE_ALLOCATED);
      Dec(Frames.FreeCount);
      if I + 1 >= Frames.FrameCount then
        Frames.SearchHint := 1
      else
        Frames.SearchHint := I + 1;
      PhysicalAddress := I * WSM_FRAME_BYTES;
      Exit(True);
    end;
    Inc(I);
  end;
end;

{ Exclusive upper bound of frame indices that lie entirely below MaxPhysical. }
function SpanFrameLimit(const Frames: TWsmFrames; MaxPhysical: QWord): QWord;
begin
  SpanFrameLimit := Frames.FrameCount;
  if MaxPhysical <> 0 then
  begin
    SpanFrameLimit := MaxPhysical div WSM_FRAME_BYTES;
    if SpanFrameLimit > Frames.FrameCount then
      SpanFrameLimit := Frames.FrameCount;
  end;
end;

function FindSpan(const Frames: TWsmFrames; StopIndex, Count: QWord;
  var FirstIndex: QWord): Boolean;
var
  I, Run: QWord;
begin
  FindSpan := False;
  FirstIndex := 0;
  if (StopIndex <= 1) or (Count = 0) then
    Exit;
  I := 1;                       { frame zero is always reserved }
  Run := 0;
  while I < StopIndex do
  begin
    if GetFrameState(Frames.Bitmap, I) = FRAME_STATE_FREE then
    begin
      Inc(Run);
      if Run = Count then
      begin
        FirstIndex := I + 1 - Count;
        Exit(True);
      end;
    end
    else
      Run := 0;
    Inc(I);
  end;
end;

function WsmFramesAllocSpan(var Frames: TWsmFrames; Count, MaxPhysical: QWord;
  var PhysicalAddress: QWord): Boolean;
var
  Limit, FirstIndex, I: QWord;
begin
  PhysicalAddress := 0;
  WsmFramesAllocSpan := False;
  if (not Frames.Ready) or (Frames.Bitmap = nil) then
    Exit;
  if (Count = 0) or (Count > Frames.FreeCount) then
    Exit;
  Limit := SpanFrameLimit(Frames, MaxPhysical);
  if not FindSpan(Frames, Limit, Count, FirstIndex) then
    Exit;

  I := FirstIndex;
  while I < FirstIndex + Count do
  begin
    SetFrameState(Frames.Bitmap, I, FRAME_STATE_ALLOCATED);
    Inc(I);
  end;
  Dec(Frames.FreeCount, Count);
  if FirstIndex + Count >= Frames.FrameCount then
    Frames.SearchHint := 1
  else
    Frames.SearchHint := FirstIndex + Count;
  PhysicalAddress := FirstIndex * WSM_FRAME_BYTES;
  WsmFramesAllocSpan := True;
end;

function WsmFramesFreeSpan(var Frames: TWsmFrames;
  PhysicalAddress, Count: QWord): Boolean;
var
  FirstIndex, I: QWord;
begin
  WsmFramesFreeSpan := False;
  if (not Frames.Ready) or (Frames.Bitmap = nil) or (Count = 0) then
    Exit;
  if (PhysicalAddress mod WSM_FRAME_BYTES) <> 0 then
    Exit;

  FirstIndex := PhysicalAddress div WSM_FRAME_BYTES;
  if (FirstIndex = 0) or (FirstIndex >= Frames.FrameCount) then
    Exit;
  if Count > Frames.FrameCount - FirstIndex then
    Exit;

  { Every frame is checked before the first change: a partially foreign range
    releases nothing. }
  I := FirstIndex;
  while I < FirstIndex + Count do
  begin
    if GetFrameState(Frames.Bitmap, I) <> FRAME_STATE_ALLOCATED then
      Exit;
    Inc(I);
  end;

  I := FirstIndex;
  while I < FirstIndex + Count do
  begin
    SetFrameState(Frames.Bitmap, I, FRAME_STATE_FREE);
    Inc(I);
  end;
  Inc(Frames.FreeCount, Count);
  if FirstIndex < Frames.SearchHint then
    Frames.SearchHint := FirstIndex;
  WsmFramesFreeSpan := True;
end;

function WsmFramesAvailableBelow(const Frames: TWsmFrames;
  MaxPhysical: QWord): QWord;
var
  Limit, I: QWord;
begin
  WsmFramesAvailableBelow := 0;
  if (not Frames.Ready) or (Frames.Bitmap = nil) then
    Exit;
  Limit := SpanFrameLimit(Frames, MaxPhysical);
  I := 1;
  while I < Limit do
  begin
    if GetFrameState(Frames.Bitmap, I) = FRAME_STATE_FREE then
      Inc(WsmFramesAvailableBelow);
    Inc(I);
  end;
end;

function WsmFramesAlloc(var Frames: TWsmFrames;
  var PhysicalAddress: QWord): Boolean;
var
  StartIndex: QWord;
begin
  PhysicalAddress := 0;
  WsmFramesAlloc := False;
  if (not Frames.Ready) or (Frames.Bitmap = nil) or
    (Frames.FreeCount = 0) or (Frames.FrameCount <= 1) then
    Exit;

  StartIndex := Frames.SearchHint;
  if (StartIndex = 0) or (StartIndex >= Frames.FrameCount) then
    StartIndex := 1;

  if AllocateFrom(Frames, StartIndex, Frames.FrameCount, PhysicalAddress) then
    Exit(True);
  if (StartIndex > 1) and
    AllocateFrom(Frames, 1, StartIndex, PhysicalAddress) then
    Exit(True);

  WsmFramesAlloc := False;
end;

function WsmFramesFree(var Frames: TWsmFrames;
  PhysicalAddress: QWord): Boolean;
var
  FrameIndex: QWord;
begin
  WsmFramesFree := False;
  if (not Frames.Ready) or (Frames.Bitmap = nil) or
    ((PhysicalAddress mod WSM_FRAME_BYTES) <> 0) then
    Exit;

  FrameIndex := PhysicalAddress div WSM_FRAME_BYTES;
  if (FrameIndex = 0) or (FrameIndex >= Frames.FrameCount) then
    Exit;
  if GetFrameState(Frames.Bitmap, FrameIndex) <> FRAME_STATE_ALLOCATED then
    Exit;

  SetFrameState(Frames.Bitmap, FrameIndex, FRAME_STATE_FREE);
  Inc(Frames.FreeCount);
  if FrameIndex < Frames.SearchHint then
    Frames.SearchHint := FrameIndex;
  WsmFramesFree := True;
end;

function WsmFramesAvailable(const Frames: TWsmFrames): QWord;
begin
  if Frames.Ready then
    WsmFramesAvailable := Frames.FreeCount
  else
    WsmFramesAvailable := 0;
end;

end.
