{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ BootInfo memory-map and static DMA-arena checks; never reads CR3. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_dma_arena_x86_64_selftest;

uses wsm_boot_memory_map,wsm_dma_arena_x86_64;

const
  DIRECT_MAP_OFFSET:QWord=High(QWord)-QWord($00007FFFFFFFFFFF);
  REGION_COUNT=4;

type
  TBytes=array[0..8191] of Byte;
  TMemoryRegionRaw=record
    StartAddress,EndAddress:QWord;
    Kind,Payload:LongWord;
  end;
  TRegionArray=array[0..REGION_COUNT-1] of TMemoryRegionRaw;

var
  BootInfoStorage:TBytes;
  RegionStorage:TRegionArray;
  MemoryMap:TWsmBootMemoryMap;
  Error:TWsmBootMemoryMapError;
  Arena:PByte;
  Checks,Failures:LongInt;

procedure Check(const Name:string; Ok:Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ',Name)
  else begin Inc(Failures); WriteLn('FAIL ',Name); end;
end;

procedure PutByte(var Data:TBytes; Offset:LongWord; Value:Byte);
begin
  Data[Offset]:=Value;
end;

procedure PutUInt64LE(var Data:TBytes; Offset:LongWord; Value:QWord);
var I:LongWord;
begin
  for I:=0 to 7 do
  begin
    Data[Offset+I]:=Byte(Value);
    Value:=Value shr 8;
  end;
end;

procedure PutRegion(Index:LongWord; StartAddress,EndAddress:QWord;
  Kind:LongWord);
begin
  RegionStorage[Index].StartAddress:=StartAddress;
  RegionStorage[Index].EndAddress:=EndAddress;
  RegionStorage[Index].Kind:=Kind;
  RegionStorage[Index].Payload:=0;
end;

procedure ResetFixture;
begin
  FillChar(BootInfoStorage,SizeOf(BootInfoStorage),0);
  FillChar(RegionStorage,SizeOf(RegionStorage),0);
  PutRegion(0,$1000,$9000,WSM_BOOT_MEMORY_KIND_BOOTLOADER);
  PutRegion(1,$9000,$20000,WSM_BOOT_MEMORY_KIND_USABLE);
  PutRegion(2,$F0000000,$F0001000,WSM_BOOT_MEMORY_KIND_UNKNOWN_UEFI);
  PutRegion(3,$F1000000,$F1001000,WSM_BOOT_MEMORY_KIND_UNKNOWN_BIOS);
  PutUInt64LE(BootInfoStorage,WSM_BOOTINFO_MEMORY_REGIONS_PTR_OFFSET,
    QWord(PtrUInt(@RegionStorage[0])));
  PutUInt64LE(BootInfoStorage,WSM_BOOTINFO_MEMORY_REGIONS_LEN_OFFSET,
    REGION_COUNT);
  PutByte(BootInfoStorage,WSM_BOOTINFO_PHYSICAL_MEMORY_TAG_OFFSET,
    WSM_BOOTINFO_OPTIONAL_SOME_TAG);
  PutUInt64LE(BootInfoStorage,WSM_BOOTINFO_PHYSICAL_MEMORY_VALUE_OFFSET,
    DIRECT_MAP_OFFSET);
end;

procedure TestBootInfoDecode;
begin
  ResetFixture;
  Check('decodes BootInfo memory_regions and direct-map offset',
    WsmBootMemoryMapInit(MemoryMap,@BootInfoStorage[0],Error) and
    (Error=bmmeNone) and WsmBootMemoryMapIsValid(MemoryMap));
  Check('retains the exact bootloader region count',
    MemoryMap.RegionCount=REGION_COUNT);
  Check('retains the exact canonical physical-memory offset',
    MemoryMap.PhysicalMemoryOffset=DIRECT_MAP_OFFSET);
end;

procedure TestReadableRanges;
begin
  Check('permits read-only access to bootloader-owned page-table RAM',
    WsmBootMemoryMapIsReadable(@MemoryMap,$2000,8));
  Check('permits read-only access to usable RAM',
    WsmBootMemoryMapIsReadable(@MemoryMap,$A000,8));
  Check('rejects unknown UEFI memory',
    not WsmBootMemoryMapIsReadable(@MemoryMap,$F0000000,8));
  Check('rejects unknown BIOS memory',
    not WsmBootMemoryMapIsReadable(@MemoryMap,$F1000000,8));
  Check('rejects a range outside all known memory regions',
    not WsmBootMemoryMapIsReadable(@MemoryMap,$40000000,8));
  Check('rejects a request crossing adjacent memory-region boundary',
    not WsmBootMemoryMapIsReadable(@MemoryMap,$8FFC,8));
  Check('rejects zero-length physical range',
    not WsmBootMemoryMapIsReadable(@MemoryMap,$2000,0));
  Check('rejects physical range arithmetic overflow',
    not WsmBootMemoryMapIsReadable(@MemoryMap,High(QWord)-3,8));
end;

procedure TestAmbiguousRegionOverlap;
begin
  ResetFixture;
  PutRegion(1,$8000,$20000,WSM_BOOT_MEMORY_KIND_USABLE);
  Check('accepts structurally valid memory-map records',
    WsmBootMemoryMapInit(MemoryMap,@BootInfoStorage[0],Error));
  Check('rejects a physical range covered by overlapping map entries',
    not WsmBootMemoryMapIsReadable(@MemoryMap,$8100,8));
end;

procedure TestInitFailures;
var SavedCount:LongWord;
begin
  ResetFixture;
  Check('rejects nil BootInfo',
    not WsmBootMemoryMapInit(MemoryMap,nil,Error) and
    (Error=bmmeMissingBootInfo));

  ResetFixture;
  PutByte(BootInfoStorage,WSM_BOOTINFO_PHYSICAL_MEMORY_TAG_OFFSET,
    WSM_BOOTINFO_OPTIONAL_NONE_TAG);
  Check('rejects absent physical-memory direct map',
    not WsmBootMemoryMapInit(MemoryMap,@BootInfoStorage[0],Error) and
    (Error=bmmeNoPhysicalMemoryMap));

  ResetFixture;
  PutByte(BootInfoStorage,WSM_BOOTINFO_PHYSICAL_MEMORY_TAG_OFFSET,2);
  Check('rejects unknown Optional tag',
    not WsmBootMemoryMapInit(MemoryMap,@BootInfoStorage[0],Error) and
    (Error=bmmeBadPhysicalMemoryTag));

  ResetFixture;
  PutUInt64LE(BootInfoStorage,WSM_BOOTINFO_PHYSICAL_MEMORY_VALUE_OFFSET,0);
  Check('rejects Some(0) physical-memory offset',
    not WsmBootMemoryMapInit(MemoryMap,@BootInfoStorage[0],Error) and
    (Error=bmmeBadPhysicalMemoryOffset));

  ResetFixture;
  PutUInt64LE(BootInfoStorage,WSM_BOOTINFO_MEMORY_REGIONS_PTR_OFFSET,0);
  Check('rejects a null memory-region slice pointer',
    not WsmBootMemoryMapInit(MemoryMap,@BootInfoStorage[0],Error) and
    (Error=bmmeBadRegionPointer));

  ResetFixture;
  PutUInt64LE(BootInfoStorage,WSM_BOOTINFO_MEMORY_REGIONS_LEN_OFFSET,0);
  Check('rejects an empty memory-region slice',
    not WsmBootMemoryMapInit(MemoryMap,@BootInfoStorage[0],Error) and
    (Error=bmmeEmptyRegionMap));

  ResetFixture;
  PutUInt64LE(BootInfoStorage,WSM_BOOTINFO_MEMORY_REGIONS_LEN_OFFSET,
    WSM_BOOT_MEMORY_MAX_REGIONS+1);
  Check('caps memory-region traversal before dereferencing entries',
    not WsmBootMemoryMapInit(MemoryMap,@BootInfoStorage[0],Error) and
    (Error=bmmeTooManyRegions));

  ResetFixture;
  RegionStorage[0].EndAddress:=RegionStorage[0].StartAddress;
  Check('rejects an empty physical memory region',
    not WsmBootMemoryMapInit(MemoryMap,@BootInfoStorage[0],Error) and
    (Error=bmmeBadRegionRange));

  ResetFixture;
  RegionStorage[0].Kind:=4;
  Check('rejects an unknown repr(C) memory kind tag',
    not WsmBootMemoryMapInit(MemoryMap,@BootInfoStorage[0],Error) and
    (Error=bmmeBadRegionKind));

  ResetFixture;
  PutByte(BootInfoStorage,WSM_BOOTINFO_PHYSICAL_MEMORY_TAG_OFFSET,2);
  SavedCount:=MemoryMap.RegionCount;
  Check('failed init leaves the previous map view unchanged',
    (not WsmBootMemoryMapInit(MemoryMap,@BootInfoStorage[0],Error)) and
    (MemoryMap.RegionCount=SavedCount) and WsmBootMemoryMapIsValid(MemoryMap));
end;

procedure TestStaticArena;
begin
  Arena:=PByte(WsmDmaArenaX86_64Address);
  Check('static DMA arena symbol is linked',Arena<>nil);
  Check('static DMA arena begins at a 4096-byte boundary',
    (PtrUInt(Arena) and $FFF)=0);
  if Arena<>nil then
  begin
    Arena^:=$5A;
    (Arena+4095)^:=$A5;
    Check('static DMA arena exposes the complete writable 4096-byte page',
      (Arena^=$5A) and ((Arena+4095)^=$A5));
  end
  else
    Check('static DMA arena exposes the complete writable 4096-byte page',False);
end;

begin
  Checks:=0;
  Failures:=0;
  WriteLn('WSM K5 boot memory-map / static DMA-arena self-test');
  TestBootInfoDecode;
  TestReadableRanges;
  TestAmbiguousRegionOverlap;
  TestInitFailures;
  TestStaticArena;
  WriteLn('checks=',Checks,' failures=',Failures);
  if Failures<>0 then Halt(1);
  WriteLn('WSM_DMA_ARENA_X86_64_SELFTEST_OK');
end.
