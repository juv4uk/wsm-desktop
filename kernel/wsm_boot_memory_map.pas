{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Bootloader 0.11.17 memory-map reader for the WSM K5 x86-64 target.

  ABI source: rust-osdev/bootloader v0.11.17, api/src/info.rs.
  BootInfo.memory_regions is the repr(C) slice at +0x08 (ptr) / +0x10 (len).
  MemoryRegion is repr(C), 24 bytes: start u64, end-exclusive u64,
  MemoryRegionKind at +16 (repr(C) tag u32, payload u32).
  BootInfo.physical_memory_offset: Optional<u64> tag +0x58, value +0x60.
  Only RAM-class regions (Usable or Bootloader) are accepted for read-only
  page-table access. This callback does not authorize allocation or writes.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$modeswitch advancedrecords}
unit wsm_boot_memory_map;

interface

const
  WSM_BOOTINFO_MEMORY_REGIONS_PTR_OFFSET=$08;
  WSM_BOOTINFO_MEMORY_REGIONS_LEN_OFFSET=$10;
  WSM_BOOTINFO_PHYSICAL_MEMORY_TAG_OFFSET=$58;
  WSM_BOOTINFO_PHYSICAL_MEMORY_VALUE_OFFSET=$60;
  WSM_BOOTINFO_OPTIONAL_SOME_TAG=0;
  WSM_BOOTINFO_OPTIONAL_NONE_TAG=1;

  WSM_BOOT_MEMORY_REGION_BYTES=24;
  WSM_BOOT_MEMORY_REGION_KIND_OFFSET=16;
  WSM_BOOT_MEMORY_KIND_USABLE=0;
  WSM_BOOT_MEMORY_KIND_BOOTLOADER=1;
  WSM_BOOT_MEMORY_KIND_UNKNOWN_UEFI=2;
  WSM_BOOT_MEMORY_KIND_UNKNOWN_BIOS=3;
  WSM_BOOT_MEMORY_MAX_REGIONS=1024;

type
  TWsmBootMemoryMapError=(
    bmmeNone,bmmeMissingBootInfo,bmmeBadRegionPointer,bmmeEmptyRegionMap,
    bmmeTooManyRegions,bmmeRegionMapOverflow,bmmeNoPhysicalMemoryMap,
    bmmeBadPhysicalMemoryTag,bmmeBadPhysicalMemoryOffset,
    bmmeBadRegionRange,bmmeBadRegionKind
  );

  TWsmBootMemoryMap=record
  private
    FRegions:PByte;
    FRegionCount:LongWord;
    FPhysicalMemoryOffset:QWord;
    FValid:Boolean;
  public
    property RegionCount:LongWord read FRegionCount;
    property PhysicalMemoryOffset:QWord read FPhysicalMemoryOffset;
    property Valid:Boolean read FValid;
  end;

function WsmBootMemoryMapInit(var MemoryMap:TWsmBootMemoryMap;
  BootInfo:Pointer; out Error:TWsmBootMemoryMapError):Boolean;
function WsmBootMemoryMapIsValid(
  const MemoryMap:TWsmBootMemoryMap):Boolean;
function WsmBootMemoryMapIsReadable(Context:Pointer; Physical,
  ByteLength:QWord):Boolean; cdecl;

implementation

type
  TBytePtr=^Byte;
  TBootMemoryMapPtr=^TWsmBootMemoryMap;

function ReadByte(Base:TBytePtr; Offset:PtrUInt):Byte; inline;
begin
  Result:=(Base+Offset)^;
end;

function ReadUInt32LE(Base:TBytePtr; Offset:PtrUInt):LongWord; inline;
begin
  Result:=LongWord(ReadByte(Base,Offset)) or
    (LongWord(ReadByte(Base,Offset+1)) shl 8) or
    (LongWord(ReadByte(Base,Offset+2)) shl 16) or
    (LongWord(ReadByte(Base,Offset+3)) shl 24);
end;

function ReadUInt64LE(Base:TBytePtr; Offset:PtrUInt):QWord;
begin
  Result:=QWord(ReadByte(Base,Offset)) or
    (QWord(ReadByte(Base,Offset+1)) shl 8) or
    (QWord(ReadByte(Base,Offset+2)) shl 16) or
    (QWord(ReadByte(Base,Offset+3)) shl 24) or
    (QWord(ReadByte(Base,Offset+4)) shl 32) or
    (QWord(ReadByte(Base,Offset+5)) shl 40) or
    (QWord(ReadByte(Base,Offset+6)) shl 48) or
    (QWord(ReadByte(Base,Offset+7)) shl 56);
end;

function IsCanonical48(Address:QWord):Boolean;
var Top:Word;
begin
  Top:=Word(Address shr 48);
  if (Address and QWord($0000800000000000))=0 then
    Result:=Top=0
  else
    Result:=Top=$FFFF;
end;

function RegionAddress(const Map:TWsmBootMemoryMap;
  Index:LongWord):PByte;
var Offset,Address:QWord;
begin
  Result:=nil;
  Offset:=QWord(Index)*WSM_BOOT_MEMORY_REGION_BYTES;
  Address:=QWord(PtrUInt(Map.FRegions));
  if Address>High(QWord)-Offset then Exit;
  Result:=PByte(PtrUInt(Address+Offset));
end;

function WsmBootMemoryMapInit(var MemoryMap:TWsmBootMemoryMap;
  BootInfo:Pointer; out Error:TWsmBootMemoryMapError):Boolean;
var
  Base,Regions:PByte;
  RegionPointer,RegionCount,ByteCount,LastAddress:QWord;
  PhysicalMemoryOffset:QWord;
  Tag:Byte;
  Kind:LongWord;
  I:LongWord;
  Region:PByte;
  StartAddress,EndAddress:QWord;
  Candidate:TWsmBootMemoryMap;
begin
  Result:=False;
  Error:=bmmeNone;
  if BootInfo=nil then
  begin Error:=bmmeMissingBootInfo; Exit; end;
  Base:=PByte(BootInfo);

  RegionPointer:=ReadUInt64LE(Base,WSM_BOOTINFO_MEMORY_REGIONS_PTR_OFFSET);
  RegionCount:=ReadUInt64LE(Base,WSM_BOOTINFO_MEMORY_REGIONS_LEN_OFFSET);
  if (RegionPointer=0) or not IsCanonical48(RegionPointer) or
    ((RegionPointer and QWord(7))<>0) then
  begin Error:=bmmeBadRegionPointer; Exit; end;
  if RegionCount=0 then
  begin Error:=bmmeEmptyRegionMap; Exit; end;
  if RegionCount>WSM_BOOT_MEMORY_MAX_REGIONS then
  begin Error:=bmmeTooManyRegions; Exit; end;

  ByteCount:=RegionCount*WSM_BOOT_MEMORY_REGION_BYTES;
  if ByteCount=0 then
  begin Error:=bmmeRegionMapOverflow; Exit; end;
  if RegionPointer>High(QWord)-(ByteCount-1) then
  begin Error:=bmmeRegionMapOverflow; Exit; end;
  LastAddress:=RegionPointer+ByteCount-1;
  if not IsCanonical48(LastAddress) then
  begin Error:=bmmeBadRegionPointer; Exit; end;
  Regions:=PByte(PtrUInt(RegionPointer));

  Tag:=ReadByte(Base,WSM_BOOTINFO_PHYSICAL_MEMORY_TAG_OFFSET);
  if Tag=WSM_BOOTINFO_OPTIONAL_NONE_TAG then
  begin Error:=bmmeNoPhysicalMemoryMap; Exit; end;
  if Tag<>WSM_BOOTINFO_OPTIONAL_SOME_TAG then
  begin Error:=bmmeBadPhysicalMemoryTag; Exit; end;
  PhysicalMemoryOffset:=ReadUInt64LE(Base,
    WSM_BOOTINFO_PHYSICAL_MEMORY_VALUE_OFFSET);
  if (PhysicalMemoryOffset=0) or
    ((PhysicalMemoryOffset and QWord($FFF))<>0) or
    not IsCanonical48(PhysicalMemoryOffset) then
  begin Error:=bmmeBadPhysicalMemoryOffset; Exit; end;

  for I:=0 to LongWord(RegionCount)-1 do
  begin
    Region:=PByte(PtrUInt(RegionPointer+
      QWord(I)*WSM_BOOT_MEMORY_REGION_BYTES));
    StartAddress:=ReadUInt64LE(Region,0);
    EndAddress:=ReadUInt64LE(Region,8);
    Kind:=ReadUInt32LE(Region,WSM_BOOT_MEMORY_REGION_KIND_OFFSET);
    if StartAddress>=EndAddress then
    begin Error:=bmmeBadRegionRange; Exit; end;
    if Kind>WSM_BOOT_MEMORY_KIND_UNKNOWN_BIOS then
    begin Error:=bmmeBadRegionKind; Exit; end;
  end;

  FillChar(Candidate,SizeOf(Candidate),0);
  Candidate.FRegions:=Regions;
  Candidate.FRegionCount:=LongWord(RegionCount);
  Candidate.FPhysicalMemoryOffset:=PhysicalMemoryOffset;
  Candidate.FValid:=True;
  MemoryMap:=Candidate;
  Result:=True;
end;

function WsmBootMemoryMapIsValid(
  const MemoryMap:TWsmBootMemoryMap):Boolean;
begin
  Result:=MemoryMap.FValid and (MemoryMap.FRegions<>nil) and
    (MemoryMap.FRegionCount>0) and
    (MemoryMap.FRegionCount<=WSM_BOOT_MEMORY_MAX_REGIONS) and
    (MemoryMap.FPhysicalMemoryOffset<>0);
end;

function WsmBootMemoryMapIsReadable(Context:Pointer; Physical,
  ByteLength:QWord):Boolean; cdecl;
var
  Map:TBootMemoryMapPtr;
  QueryEnd,StartAddress,EndAddress:QWord;
  Region:PByte;
  Kind:LongWord;
  I,Matches:LongWord;
begin
  Result:=False;
  if Context=nil then Exit;
  Map:=TBootMemoryMapPtr(Context);
  if not WsmBootMemoryMapIsValid(Map^) then Exit;
  if ByteLength=0 then Exit;
  if Physical>High(QWord)-ByteLength then Exit;
  QueryEnd:=Physical+ByteLength;
  Matches:=0;

  for I:=0 to Map^.FRegionCount-1 do
  begin
    Region:=RegionAddress(Map^,I);
    if Region=nil then Exit(False);
    StartAddress:=ReadUInt64LE(Region,0);
    EndAddress:=ReadUInt64LE(Region,8);
    Kind:=ReadUInt32LE(Region,WSM_BOOT_MEMORY_REGION_KIND_OFFSET);

    if (Physical<EndAddress) and (StartAddress<QueryEnd) then
    begin
      if (Kind<>WSM_BOOT_MEMORY_KIND_USABLE) and
        (Kind<>WSM_BOOT_MEMORY_KIND_BOOTLOADER) then Exit(False);
      if (Physical<StartAddress) or (QueryEnd>EndAddress) then Exit(False);
      Inc(Matches);
      if Matches>1 then Exit(False);
    end;
  end;
  Result:=Matches=1;
end;

end.
