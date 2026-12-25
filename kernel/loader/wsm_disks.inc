{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Перелік дисків від прошивки для інсталятора: назва й розмір, поки диски веде
  вона. Секторів не читаємо й не пишемо, серійних номерів не беремо. Ядро читає
  перелік з BootInfo, коли власні драйвери дисків нічого не дали (справжній
  комп'ютер, режим огляду). }

const
  GuidBlockIo: TGuid_ = (A: $964E5B21; B: $6459; C: $11D2; D: ($8E, $39, $00, $A0, $C9, $69, $72, $3B));
  GuidDiskInfo: TGuid_ = (A: $D432A67F; B: $14DC; C: $484B; D: ($B3, $BB, $3F, $02, $91, $84, $93, $27));
  { перше слово GUID інтерфейсу з EFI_DISK_INFO_PROTOCOL }
  DiskKindAhci = $9E498932;
  DiskKindIde = $5E948FE3;
  DiskKindNvme = $3AB14680;
  DiskKindUsb = $CB871572;
  FwDisksAt = $200;            { зсув переліку в BootInfo; читає wsm.desktop }
  FwDisksMagic = $4B534457;
  FwDisksMax = 16;
  FwDiskBytes = 64;            { секторів по 512 (8), ознаки (4), запас (4), назва (48) }
  FwNameBytes = 48;

type
  TLocateHandles = function(SearchType: LongWord; const Guid: TGuid_; Key: Pointer;
    var Count: PtrUInt; var Handles: PPointer): TStatus; ms_abi_default;
  TBlockMedia = record
    MediaId: LongWord;
    Removable, Present, Partition, ReadOnly, WriteCaching: Byte;
    BlockSize, IoAlign: LongWord;
    LastBlock: QWord;
  end;
  TBlockIo = record
    Revision: QWord;
    Media: ^TBlockMedia;
  end;
  TDiskIdentify = function(This: Pointer; Data: Pointer; var Size: LongWord): TStatus; ms_abi_default;
  TDiskInfo = record
    Kind: TGuid_;
    Inquiry: Pointer;
    Identify: TDiskIdentify;
  end;

type
  TPciRead = function(This: Pointer; Width, Offset: LongWord; Count: PtrUInt;
    Buffer: Pointer): TStatus; ms_abi_default;
  TPciIo = record
    PollMem, PollIo, MemRead, MemWrite, IoRead, IoWrite: Pointer;
    PciRead: TPciRead;
  end;
  TConnect = function(Controller, Driver, Path: Pointer; Recursive: Byte): TStatus; ms_abi_default;

const
  GuidPciIo: TGuid_ = (A: $4CF5B200; B: $68B8; C: $4CA5; D: ($9E, $EC, $B2, $3E, $3F, $50, $02, $9A));

{ Прошивка часто піднімає лише той накопичувач, з якого вантажиться. Просимо її
  під'єднати всі контролери накопичувачів (клас PCI 01h), і тільки їх: екран та
  консоль лишаються як були. }
procedure ConnectStorage;
var
  Handles: PPointer;
  Count, I: PtrUInt;
  Iface: Pointer;
  Pci: ^TPciIo;
  ClassReg: LongWord;
begin
  Count := 0;
  Handles := nil;
  if TLocateHandles(Boot^.LocateHandleBuffer)(2, GuidPciIo, nil, Count, Handles) <> 0 then
    Exit;
  for I := 1 to Count do
  begin
    Iface := nil;
    if Boot^.HandleProtocol(Handles[I - 1], GuidPciIo, Iface) <> 0 then
      Continue;
    Pci := Iface;
    ClassReg := 0;
    if (Pci^.PciRead(Pci, 2, 8, 1, @ClassReg) = 0) and ((ClassReg shr 24) = 1) then
      TConnect(Boot^.Connect)(Handles[I - 1], nil, nil, 1);
  end;
end;

var
  Identify: array[0..4095] of Byte;

{ Назва диска: вид шини й, для SATA, модель з відповіді IDENTIFY. }
procedure DiskName(Device: Pointer; Removable: Boolean; Out_: PByte);
var
  Info: ^TDiskInfo;
  Iface: Pointer;
  Len, I: LongInt;
  Size: LongWord;
  Kind: LongWord;

  procedure Put(Text: PAnsiChar);
  begin
    while (Text^ <> #0) and (Len < FwNameBytes - 1) do
    begin
      Out_[Len] := Byte(Text^);
      Inc(Len);
      Inc(Text);
    end;
  end;

begin
  Len := 0;
  Iface := nil;
  Kind := 0;
  Info := nil;
  if Boot^.HandleProtocol(Device, GuidDiskInfo, Iface) = 0 then
  begin
    Info := Iface;
    Kind := Info^.Kind.A;
  end;
  if (Kind = DiskKindAhci) or (Kind = DiskKindIde) then
  begin
    Put('SATA');
    Size := SizeOf(Identify);
    if Info^.Identify(Info, @Identify, Size) = 0 then
    begin
      Put(' ');
      { слова 27..46, байти в кожному переставлені }
      for I := 54 to 93 do
        if (Len < FwNameBytes - 1) and (Identify[I xor 1] >= 32) and (Identify[I xor 1] < 127) then
        begin
          Out_[Len] := Identify[I xor 1];
          Inc(Len);
        end;
      while (Len > 0) and (Out_[Len - 1] = Ord(' ')) do
        Dec(Len);
    end;
  end
  else if Kind = DiskKindNvme then
    Put('NVMe')
  else if (Kind = DiskKindUsb) or Removable then
    Put('USB')
  else
    Put('disk');
  Out_[Len] := 0;
end;

procedure CollectDisks(Info: PByte);
var
  Handles: PPointer;
  Count, I: PtrUInt;
  Iface: Pointer;
  Io: ^TBlockIo;
  N: LongWord;
  At: PByte;
begin
  ConnectStorage;
  N := 0;
  Count := 0;
  Handles := nil;
  if TLocateHandles(Boot^.LocateHandleBuffer)(2, GuidBlockIo, nil, Count, Handles) = 0 then
    for I := 1 to Count do
    begin
      Iface := nil;
      if (N = FwDisksMax) or (Boot^.HandleProtocol(Handles[I - 1], GuidBlockIo, Iface) <> 0) then
        Continue;
      Io := Iface;
      { лише цілі диски з носієм }
      if (Io^.Media^.Partition <> 0) or (Io^.Media^.Present = 0) then
        Continue;
      At := Info + FwDisksAt + 8 + PtrUInt(N) * FwDiskBytes;
      PQWord(At)^ := (Io^.Media^.LastBlock + 1) * (Io^.Media^.BlockSize div 512);
      PLongWord(At + 8)^ := Ord(Io^.Media^.Removable <> 0);
      DiskName(Handles[I - 1], Io^.Media^.Removable <> 0, At + 16);
      Inc(N);
    end;
  PLongWord(Info + FwDisksAt)^ := FwDisksMagic;
  PLongWord(Info + FwDisksAt + 4)^ := N;
end;

