{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ K5 VirtIO PCI discovery self-test over synthetic configuration space. }
{$mode objfpc}{$H+}{$Q-}{$R-}
program wsm_virtio_pci_selftest;
uses wsm_virtio_pci;
const BUS_COUNT=2; DEVICE_COUNT=32; FUNCTION_COUNT=8; DWORD_COUNT=64;
  TARGET_BUS=1; TARGET_DEVICE=5; TARGET_FUNCTION=0;
type
  TFakePci=record
    Config:array[0..BUS_COUNT-1,0..DEVICE_COUNT-1,0..FUNCTION_COUNT-1,
      0..DWORD_COUNT-1] of LongWord;
    RejectMapping:Boolean; RejectMappingAtCall,MappingCalls:LongInt;
    LastPhysical,LastLength:QWord;
  end;
  PFakePci=^TFakePci;
var
  Fake:TFakePci; Info:TVirtioPciTransport; Error:TVirtioPciError;
  Checks,Failures:LongInt;

procedure Check(const Name:string; Ok:Boolean);
begin Inc(Checks); if Ok then WriteLn('PASS ',Name)
  else begin Inc(Failures); WriteLn('FAIL ',Name); end; end;

procedure SetDword(var F:TFakePci; Bus,Dev,Func:Byte; Offset:Word; Value:LongWord);
begin F.Config[Bus,Dev,Func,Offset div 4]:=Value; end;

function ReadConfig(Context:Pointer; const Bdf:TPCIBdf; Offset:Word;
  out Value:LongWord):Boolean; cdecl;
var F:PFakePci;
begin
  Value:=0; Result:=False; F:=PFakePci(Context); if F=nil then Exit;
  if (Bdf.Bus>=BUS_COUNT) or (Bdf.Device>=DEVICE_COUNT) or
    (Bdf.Func>=FUNCTION_COUNT) or ((Offset and 3)<>0) or (Offset>$FC) then Exit;
  Value:=F^.Config[Bdf.Bus,Bdf.Device,Bdf.Func,Offset div 4]; Result:=True;
end;

function IsMapped(Context:Pointer; Physical,Length:QWord):Boolean; cdecl;
var F:PFakePci;
begin
  Result:=False; F:=PFakePci(Context); if F=nil then Exit;
  Inc(F^.MappingCalls); F^.LastPhysical:=Physical; F^.LastLength:=Length;
  Result:=not F^.RejectMapping and
    ((F^.RejectMappingAtCall=0) or
     (F^.MappingCalls<>F^.RejectMappingAtCall));
end;

procedure SetCommon(var F:TFakePci; Next:Byte);
begin
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$40,
    LongWord(WSM_PCI_CAP_ID_VIRTIO) or (LongWord(Next) shl 8) or
    (LongWord(16) shl 16) or (LongWord(WSM_PCI_CAP_COMMON_CFG) shl 24));
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$44,0);
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$48,$1000);
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$4C,$100);
end;

procedure SetDeviceCfg(var F:TFakePci; Next:Byte; RegionLength:LongWord);
begin
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$70,
    LongWord(WSM_PCI_CAP_ID_VIRTIO) or (LongWord(Next) shl 8) or
    (LongWord(16) shl 16) or (LongWord(WSM_PCI_CAP_DEVICE_CFG) shl 24));
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$74,0);
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$78,$3000);
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$7C,RegionLength);
end;

procedure SetNotify(var F:TFakePci; Next:Byte; Multiplier:LongWord);
begin
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$54,
    LongWord(WSM_PCI_CAP_ID_VIRTIO) or (LongWord(Next) shl 8) or
    (LongWord(20) shl 16) or (LongWord(WSM_PCI_CAP_NOTIFY_CFG) shl 24));
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$58,0);
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$5C,$2000);
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$60,$100);
  SetDword(F,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$64,Multiplier);
end;

procedure ResetFixture;
var B,D,F,I:LongInt;
begin
  FillChar(Fake,SizeOf(Fake),0);
  for B:=0 to BUS_COUNT-1 do for D:=0 to DEVICE_COUNT-1 do
    for F:=0 to FUNCTION_COUNT-1 do for I:=0 to DWORD_COUNT-1 do
      Fake.Config[B,D,F,I]:=$FFFFFFFF;
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$00,$10421AF4);
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$04,$00100000);
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$10,$F0000000);
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$34,$40);
  SetCommon(Fake,$54); SetNotify(Fake,$70,4); SetDeviceCfg(Fake,0,$100);
end;

procedure TestDiscovery;
begin
  ResetFixture;
  Check('finds target BDF',
    WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeNone) and (Info.Bdf.Bus=1) and
    (Info.Bdf.Device=5) and (Info.Bdf.Func=0));
  Check('decodes common cfg range',
    (Info.CommonCfg.Bar=0) and (Info.CommonCfg.Physical=$F0001000) and
    (Info.CommonCfg.Length=$100));
  Check('decodes notify cfg and multiplier',
    (Info.NotifyCfg.Bar=0) and (Info.NotifyCfg.Physical=$F0002000) and
    (Info.NotifyCfg.Length=$100) and (Info.NotifyMultiplier=4));
  Check('decodes device cfg range',
    (Info.DeviceCfg.Bar=0) and (Info.DeviceCfg.Physical=$F0003000) and
    (Info.DeviceCfg.Length=$100));
  Check('checks every complete mapping range',
    (Fake.MappingCalls=3) and (Fake.LastPhysical=$F0003000) and
    (Fake.LastLength=$100));
end;

procedure TestBarAndBounds;
begin
  ResetFixture;
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$10,$F0000004);
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$14,$00000012);
  Check('decodes 64-bit memory BAR',
    WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Info.CommonCfg.Physical=$12F0001000) and
    (Info.NotifyCfg.Physical=$12F0002000) and
    (Info.DeviceCfg.Physical=$12F0003000));
  ResetFixture;
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$10,$FFFFF004);
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$14,$FFFFFFFF);
  Check('rejects BAR plus capability-offset overflow',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeAddressOverflow));
end;

procedure TestDuplicateDeviceCfg;
begin
  ResetFixture;
  SetDeviceCfg(Fake,$88,$100);
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$88,
    LongWord(WSM_PCI_CAP_ID_VIRTIO) or
    (LongWord(16) shl 16) or (LongWord(WSM_PCI_CAP_DEVICE_CFG) shl 24));
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$8C,0);
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$90,$4000);
  SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$94,$100);
  Check('rejects duplicate DEVICE_CFG capabilities',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeDuplicateCapability));
end;

procedure TestFailures;
begin
  ResetFixture; SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$10,$F0000001);
  Check('rejects I/O BAR',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and (Error=vpeIoBar));
  ResetFixture; SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$10,$F0000002);
  Check('rejects reserved memory BAR type',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeReservedBarType));
  ResetFixture; Fake.RejectMapping:=True;
  Check('rejects an MMIO range outside the active mapping',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeRangeNotMapped));
  ResetFixture; Fake.RejectMappingAtCall:=3;
  Check('rejects DeviceCfg when only its BAR subrange is unmapped',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeRangeNotMapped) and (Fake.MappingCalls=3));
  ResetFixture; SetCommon(Fake,$40);
  Check('rejects cyclic capability list',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeCapabilityCycle));
  ResetFixture; SetCommon(Fake,$20);
  Check('rejects capability pointer below 0x40',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeBadCapabilityPointer));
  ResetFixture; SetNotify(Fake,0,3);
  Check('rejects odd notify multiplier',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeBadNotifyMultiplier));
  ResetFixture; SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$04,0);
  Check('rejects absent PCI capabilities-list bit',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeNoCapabilityList));
  ResetFixture; SetCommon(Fake,0);
  Check('rejects missing notify capability',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeMissingNotify));
  ResetFixture; SetNotify(Fake,0,4);
  Check('rejects missing device configuration capability',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeMissingDeviceCfg));
  ResetFixture; SetDeviceCfg(Fake,0,4);
  Check('rejects device config shorter than capacity field',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeDeviceCfgTooSmall));
  ResetFixture; SetDword(Fake,TARGET_BUS,TARGET_DEVICE,TARGET_FUNCTION,$00,$FFFFFFFF);
  Check('rejects missing VirtIO block function',
    not WsmVirtioPciDiscover(@Fake,@ReadConfig,@IsMapped,Info,Error) and
    (Error=vpeNoDevice));
  Check('requires both platform callbacks',
    not WsmVirtioPciDiscover(@Fake,nil,@IsMapped,Info,Error) and
    (Error=vpeMissingCallback));
end;

begin
  Checks:=0; Failures:=0;
  WriteLn('WSM K5 VirtIO PCI discovery self-test');
  TestDiscovery; TestBarAndBounds; TestDuplicateDeviceCfg; TestFailures;
  WriteLn('checks=',Checks,' failures=',Failures);
  if Failures<>0 then Halt(1);
  WriteLn('WSM_VIRTIO_PCI_SELFTEST_OK');
end.
