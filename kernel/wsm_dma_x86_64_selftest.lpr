{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ x86 DMA adapter binding checks; never reads CR3 or dereferences physical RAM. }
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program wsm_dma_x86_64_selftest;

uses wsm_dma, wsm_dma_x86_64;

const DIRECT_MAP_OFFSET:QWord=High(QWord)-QWord($00007FFFFFFFFFFF);

type
  TFakeMap=record Calls:LongInt; Allow:Boolean; end;
  PFakeMap=^TFakeMap;

var
  Map:TDmaX86MemoryMap;
  Fake:TFakeMap;
  Value:QWord;
  Checks,Failures:LongInt;


procedure Check(const Name:string; Ok:Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ',Name)
  else begin Inc(Failures); WriteLn('FAIL ',Name); end;
end;

function IsReadable(Context:Pointer; Physical,ByteLength:QWord):Boolean; cdecl;
var F:PFakeMap;
begin
  Result:=False;
  F:=PFakeMap(Context);
  if F=nil then Exit;
  Inc(F^.Calls);
  Result:=F^.Allow and (ByteLength=8) and ((Physical and 7)=0);
end;

procedure TestBinding;
begin
  FillChar(Map,SizeOf(Map),0);
  FillChar(Fake,SizeOf(Fake),0);
  Fake.Allow:=True;
  Check('binds a canonical page-aligned boot direct-map offset',
    WsmDmaX86Init(Map,DIRECT_MAP_OFFSET,@Fake,@IsReadable));
  Check('stores the unsigned physical-memory offset',
    Map.PhysicalMemoryOffset=DIRECT_MAP_OFFSET);
  Check('stores the physical memory-map owner',
    Map.MapContext=@Fake);
  Check('stores the readable-range callback',
    Assigned(Map.IsReadable));
end;

procedure TestRejectsInvalidMap;
var Before:TDmaX86MemoryMap;
begin
  FillChar(Map,SizeOf(Map),$A5);
  Before:=Map;
  Check('rejects absent physical-memory offset',
    not WsmDmaX86Init(Map,0,@Fake,@IsReadable));
  Check('rejects unaligned direct-map offset',
    not WsmDmaX86Init(Map,DIRECT_MAP_OFFSET+QWord(1),@Fake,@IsReadable));
  Check('rejects non-canonical direct-map offset',
    not WsmDmaX86Init(Map,$0001000000000000,@Fake,@IsReadable));
  Check('rejects missing physical-range evidence callback',
    not WsmDmaX86Init(Map,DIRECT_MAP_OFFSET,@Fake,nil));
  Check('invalid init leaves the existing map untouched',
    (Map.PhysicalMemoryOffset=Before.PhysicalMemoryOffset) and
    (Map.MapContext=Before.MapContext) and
    (Assigned(Map.IsReadable)=Assigned(Before.IsReadable)));
end;

procedure TestReadGuard;
begin
  FillChar(Map,SizeOf(Map),0);
  FillChar(Fake,SizeOf(Fake),0);
  Fake.Allow:=False;
  WsmDmaX86Init(Map,DIRECT_MAP_OFFSET,@Fake,@IsReadable);
  Check('rejects unaligned physical page-table entry before dereference',
    not WsmDmaX86ReadPhysical64(@Map,$1001,Value) and (Fake.Calls=0));
  Check('rejects physical page-table entry absent from memory-map evidence',
    not WsmDmaX86ReadPhysical64(@Map,$1000,Value) and
    (Fake.Calls=1) and (Value=0));
  Check('rejects nil direct-map context',
    not WsmDmaX86ReadPhysical64(nil,$1000,Value));
end;

begin
  Checks:=0;
  Failures:=0;
  WriteLn('WSM K5 x86-64 DMA adapter self-test');
  TestBinding;
  TestRejectsInvalidMap;
  TestReadGuard;
  WriteLn('checks=',Checks,' failures=',Failures);
  if Failures<>0 then Halt(1);
  WriteLn('WSM_DMA_X86_64_SELFTEST_OK');
end.
