{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5: місток від 512-байтових секторів до блоків «Комори» 4096 байтів.

  wsm_komora_read лишається єдиним читачем формату. Цей модуль лише з'єднує його
  з VirtIO-blk, зберігає перевірений корінь і відкриває пакет/файл через API читача.
  Пише лише wsm_komora_commit (нове покоління, старі блоки не змінюються) і лише
  на том, що має пакет wsm.state. Дані з диска віддаються після перевірки SHA-256.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$POINTERMATH ON}{$CODEPAGE UTF8}
unit wsm.kernel_komora;

interface

uses
  wsm_block,
  wsm_sha256,
  wsm_komora_commit,
  wsm_komora_read,
  wsm_komora_types,
  wsm_virtio_blk;

type
  TKomoraSectorRead = function(Context: Pointer; Lba: QWord;
    var Buffer: TBlockBuffer): Boolean;

  TKomoraSectorWrite = function(Context: Pointer; Lba: QWord;
    const Buffer: TBlockBuffer): Boolean;
  TKomoraSectorFlush = function(Context: Pointer): Boolean;

  TKomoraSectorSource = record
    ReadSector: TKomoraSectorRead;
    WriteSector: TKomoraSectorWrite;  { nil = лише читання }
    Flush: TKomoraSectorFlush;
    Context: Pointer;
    SectorCount: QWord;
  end;

{ Читає один сирий блок «Комори» (8 послідовних секторів по 512 байтів). }
function WsmKomoraReadBlockFromSectors(Context: Pointer; Block: QWord;
  Buf: Pointer): Boolean;

type
  TKomoraPartition = (
    kpNoTable,      { GPT нема: том може займати весь диск }
    kpFound,        { є розділ даних: «Комора» лише в ньому }
    kpNone);        { GPT є, а придатного розділу нема: диск не чіпаємо }

{ Шукає в GPT перший розділ Linux data, у якому встановлена система тримає
  «Комору». Count кратний 8 секторам. }
function WsmKomoraPartitionFromGpt(const SectorSource: TKomoraSectorSource;
  var First, Count: QWord): TKomoraPartition;

{ Відкрити том через довільне джерело секторів. Джерело копіюється у стан модуля. }
function WsmKernelKomoraOpenSource(const SectorSource: TKomoraSectorSource;
  var Generation, RingCount: QWord): Integer;

{ Відкрити том на VirtIO і перевірити чинний корінь та таблицю кілець. Тільки читання. }
function WsmKernelKomoraOpen(var Device: TVirtioBlkDevice;
  var Generation, RingCount: QWord): Integer;

{ Доступ до вже перевіреного тому. Повертає коди Km*. }
function WsmKernelKomoraPackage(const Key: TKmHash;
  var Root: TKmBlockPtr): Integer;
function WsmKernelKomoraResolve(const Root: TKmBlockPtr;
  Path: PByte; PathLen: Integer; var Entry: TKmDirEntry): Integer;
function WsmKernelKomoraReadFile(const Entry: TKmDirEntry;
  Offset, Count: QWord; Buffer: Pointer; var Got: QWord): Integer;

{ Лічильник запусків у пакеті wsm.state (файл boots): доказ, що система пам'ятає.
  Нема пакета - KmErrNotFound і жодного запису. Некоректний вміст (порожній файл,
  сторонній байт, ведучий нуль, довжина понад 20 цифр, переповнення, High(QWord)) -
  KmErrCorrupt і теж жодного запису: некоректний том не перезаписується іншим числом. }
function WsmKernelKomoraCountBoot(var Boots: QWord): Integer;

{ Налаштування: пакет wsm.settings, файл settings.conf. Писати можна лише після
  того, як CountBoot знайшов wsm.state, тобто на власному томі системи. }
function WsmKernelKomoraStateWritable: Boolean;
function WsmKernelKomoraSettingsRead(Buffer: Pointer; Max: LongWord;
  var Len: LongWord): Integer;
function WsmKernelKomoraSettingsWrite(Data: Pointer; Len: LongWord): Integer;

{ Файли користувача: пакет wsm.home. Обхід викликає Visit для кожного запису. }
function WsmKernelKomoraHomeEach(Visit: TKmDirVisit; Context: Pointer): Integer;
{ Створити wsm.home з одним файлом, якщо пакета ще нема. Лише на власному томі
  системи; наявний пакет не чіпається. }
function WsmKernelKomoraHomeSeed(const Name: AnsiString; Data: Pointer;
  Len: LongWord): Integer;
{ Записати файл у наявний пакет wsm.home; інші файли пакета лишаються. }
function WsmKernelKomoraHomeWrite(const Name: AnsiString; Data: Pointer;
  Len: LongWord): Integer;
{ Видалити один файл пакета wsm.home. }
function WsmKernelKomoraHomeRemove(const Name: AnsiString): Integer;
{ Скільки разів том ущільнювався від запуску. }
function WsmKernelKomoraCompactions: LongWord;

implementation

type
  PKomoraSectorSource = ^TKomoraSectorSource;

var
  Source: TKomoraSectorSource;
  { Перший сектор тому на диску virtio; 0, коли том займає весь диск. }
  PartitionBase: QWord = 0;
  Volume: TKmVolume;
  VolumeOpen: Boolean = False;
  StateFound: Boolean = False;
  CommitWork: TKmCommitWork;
  Compactions: LongWord = 0;

const
  StatePackage: AnsiString = 'wsm.state';
  BootsName: AnsiString = 'boots';
  SettingsPackage: AnsiString = 'wsm.settings';
  HomePackage: AnsiString = 'wsm.home';
  SettingsName: AnsiString = 'settings.conf';
  { High(QWord) = 18446744073709551615, тобто рівно 20 десяткових цифр. }
  BootsMaxDigits = 20;

function WsmKomoraReadBlockFromSectors(Context: Pointer; Block: QWord;
  Buf: Pointer): Boolean;
var
  S: PKomoraSectorSource;
  FirstSector, Lba: QWord;
  I: LongWord;
  Sector: TBlockBuffer;
  StagedBlock: array[0..4095] of Byte;
begin
  WsmKomoraReadBlockFromSectors := False;
  if (Context = nil) or (Buf = nil) then
    Exit;
  S := PKomoraSectorSource(Context);
  if not Assigned(S^.ReadSector) then
    Exit;
  if S^.SectorCount < 8 then
    Exit;
  if Block > High(QWord) div 8 then
    Exit;
  FirstSector := Block * 8;
  if FirstSector > S^.SectorCount then
    Exit;
  if (S^.SectorCount - FirstSector) < 8 then
    Exit;

  Lba := FirstSector;
  for I := 0 to 7 do
  begin
    if not S^.ReadSector(S^.Context, Lba, Sector) then
      Exit;
    Move(Sector[0], StagedBlock[PtrUInt(I) * WSM_BLOCK_SIZE], WSM_BLOCK_SIZE);
    Inc(Lba);
  end;

  { Не публікуємо частковий блок, якщо будь-яке секторне читання відмовило. }
  Move(StagedBlock[0], PByte(Buf)[0], SizeOf(StagedBlock));
  WsmKomoraReadBlockFromSectors := True;
end;

function WriteBlockToSectors(Context: Pointer; Block: QWord;
  Buf: Pointer): Boolean;
var
  S: PKomoraSectorSource;
  I: LongWord;
  Sector: TBlockBuffer;
begin
  WriteBlockToSectors := False;
  S := PKomoraSectorSource(Context);
  if (not Assigned(S^.WriteSector)) or (Block >= S^.SectorCount div 8) then
    Exit;
  for I := 0 to 7 do
  begin
    Move(PByte(Buf)[PtrUInt(I) * WSM_BLOCK_SIZE], Sector[0], WSM_BLOCK_SIZE);
    if not S^.WriteSector(S^.Context, Block * 8 + I, Sector) then
      Exit;
  end;
  WriteBlockToSectors := True;
end;

function FlushSectors(Context: Pointer): Boolean;
var
  S: PKomoraSectorSource;
begin
  S := PKomoraSectorSource(Context);
  FlushSectors := Assigned(S^.Flush) and S^.Flush(S^.Context);
end;

function WsmKomoraPartitionFromGpt(const SectorSource: TKomoraSectorSource;
  var First, Count: QWord): TKomoraPartition;
const
  { 0FC63DAF-8483-4772-8E79-3D69D8477DE4 у порядку байтів на диску. }
  LinuxData: array[0..15] of Byte = ($AF, $3D, $C6, $0F, $83, $84, $72, $47,
    $8E, $79, $3D, $69, $D8, $47, $7D, $E4);
  Signature: array[0..7] of Byte = ($45, $46, $49, $20, $50, $41, $52, $54);
var
  Sector: TBlockBuffer;
  TableLba, Lba, Start, Stop, Total: QWord;
  Entries, I, J, At: LongWord;
  Same: Boolean;

  function U32(Offset: LongWord): LongWord;
  begin
    U32 := LongWord(Sector[Offset]) or (LongWord(Sector[Offset + 1]) shl 8) or
      (LongWord(Sector[Offset + 2]) shl 16) or (LongWord(Sector[Offset + 3]) shl 24);
  end;

  function U64(Offset: LongWord): QWord;
  begin
    U64 := QWord(U32(Offset)) or (QWord(U32(Offset + 4)) shl 32);
  end;

begin
  First := 0;
  Count := 0;
  WsmKomoraPartitionFromGpt := kpNoTable;
  Total := SectorSource.SectorCount;
  if (not Assigned(SectorSource.ReadSector)) or (Total < 68) then
    Exit;
  if not SectorSource.ReadSector(SectorSource.Context, 1, Sector) then
    Exit;
  for I := 0 to 7 do
    if Sector[I] <> Signature[I] then
      Exit;
  WsmKomoraPartitionFromGpt := kpNone;
  TableLba := U64(72);
  Entries := U32(80);
  { Лише звичайна таблиця: 128-байтові записи, не більше 128, у межах диска. }
  if (U32(84) <> 128) or (Entries = 0) or (Entries > 128) or (TableLba < 2) or
     (TableLba >= Total - 32) then
    Exit;
  for I := 0 to Entries - 1 do
  begin
    At := (I mod 4) * 128;
    if At = 0 then
    begin
      Lba := TableLba + I div 4;
      if not SectorSource.ReadSector(SectorSource.Context, Lba, Sector) then
        Exit;
    end;
    Same := True;
    for J := 0 to 15 do
      if Sector[At + J] <> LinuxData[J] then
        Same := False;
    if not Same then
      Continue;
    Start := U64(At + 32);
    Stop := U64(At + 40);                        { останній сектор включно }
    if (Start < 34) or (Stop < Start) or (Stop >= Total) then
      Exit;
    First := Start;
    Count := ((Stop - Start + 1) div 8) * 8;
    if Count = 0 then
      Exit;
    Exit(kpFound);
  end;
end;

function WriteVirtioSector(Context: Pointer; Lba: QWord;
  const Buffer: TBlockBuffer): Boolean;
var
  Error: TVirtioBlkError;
begin
  WriteVirtioSector := (Context <> nil) and
    WsmVirtioBlkWriteSector(PVirtioBlkDevice(Context)^, PartitionBase + Lba, Buffer, Error);
end;

function FlushVirtio(Context: Pointer): Boolean;
var
  Error: TVirtioBlkError;
begin
  FlushVirtio := (Context <> nil) and
    WsmVirtioBlkFlush(PVirtioBlkDevice(Context)^, Error);
end;

function ReadVirtioSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
var
  Error: TVirtioBlkError;
begin
  ReadVirtioSector := False;
  if Context = nil then
    Exit;
  ReadVirtioSector := WsmVirtioBlkReadSector(PVirtioBlkDevice(Context)^, PartitionBase + Lba, Buffer, Error);
end;

function WsmKernelKomoraOpenSource(const SectorSource: TKomoraSectorSource;
  var Generation, RingCount: QWord): Integer;
begin
  Generation := 0;
  RingCount := 0;
  VolumeOpen := False;
  FillChar(Volume, SizeOf(Volume), 0);
  FillChar(Source, SizeOf(Source), 0);

  if not Assigned(SectorSource.ReadSector) then
    Exit(KmErrArg);
  if (SectorSource.SectorCount < 8) or ((SectorSource.SectorCount mod 8) <> 0) then
    Exit(KmErrArg);

  Source := SectorSource;
  WsmKernelKomoraOpenSource := KmOpen(Volume, @WsmKomoraReadBlockFromSectors, @Source,
    SectorSource.SectorCount div 8);
  if WsmKernelKomoraOpenSource <> KmOk then
    Exit;

  WsmKernelKomoraOpenSource := KmRingCount(Volume, RingCount);
  if WsmKernelKomoraOpenSource <> KmOk then
    Exit;

  Generation := Volume.Slot.Generation;
  VolumeOpen := True;
end;

function WsmKernelKomoraOpen(var Device: TVirtioBlkDevice;
  var Generation, RingCount: QWord): Integer;
var
  DeviceSource: TKomoraSectorSource;
  First, Count: QWord;
begin
  Generation := 0;
  RingCount := 0;
  { Невдала спроба відкрити інший пристрій не повинна лишати старий том активним. }
  VolumeOpen := False;
  FillChar(Volume, SizeOf(Volume), 0);
  FillChar(Source, SizeOf(Source), 0);
  if not Device.Ready then
    Exit(KmErrArg);
  if (Device.CapacitySectors < 8) or ((Device.CapacitySectors mod 8) <> 0) then
    Exit(KmErrArg);

  FillChar(DeviceSource, SizeOf(DeviceSource), 0);
  StateFound := False;
  DeviceSource.ReadSector := @ReadVirtioSector;
  DeviceSource.WriteSector := @WriteVirtioSector;
  DeviceSource.Flush := @FlushVirtio;
  DeviceSource.Context := @Device;
  DeviceSource.SectorCount := Device.CapacitySectors;
  { Встановлена система тримає том у розділі GPT; диск стану з QEMU — без таблиці. }
  PartitionBase := 0;
  case WsmKomoraPartitionFromGpt(DeviceSource, First, Count) of
    kpFound:
      begin
        DeviceSource.SectorCount := Count;
        PartitionBase := First;
      end;
    kpNone:
      Exit(KmErrNoVolume);
  end;
  WsmKernelKomoraOpen := WsmKernelKomoraOpenSource(DeviceSource, Generation, RingCount);
end;

function WsmKernelKomoraPackage(const Key: TKmHash;
  var Root: TKmBlockPtr): Integer;
begin
  if not VolumeOpen then
    Exit(KmErrNoVolume);
  WsmKernelKomoraPackage := KmIndexLookup(Volume, Key, Root);
end;

function WsmKernelKomoraResolve(const Root: TKmBlockPtr;
  Path: PByte; PathLen: Integer; var Entry: TKmDirEntry): Integer;
begin
  if not VolumeOpen then
    Exit(KmErrNoVolume);
  WsmKernelKomoraResolve := KmResolve(Volume, Root, Path, PathLen, Entry);
end;

function WsmKernelKomoraReadFile(const Entry: TKmDirEntry;
  Offset, Count: QWord; Buffer: Pointer; var Got: QWord): Integer;
var
  Extent: TKmExtent;
begin
  Got := 0;
  if not VolumeOpen then
    Exit(KmErrNoVolume);
  if Entry.Kind <> KmKindFile then
    Exit(KmErrType);
  WsmKernelKomoraReadFile := KmOpenFile(Volume, Entry.Child, Entry.Mode, Extent);
  if WsmKernelKomoraReadFile <> KmOk then
    Exit;
  WsmKernelKomoraReadFile := KmExtentRead(Volume, Extent, Offset, Count, Buffer, Got);
end;

function Reopen: Integer;
begin
  VolumeOpen := False;
  Reopen := KmOpen(Volume, @WsmKomoraReadBlockFromSectors, @Source,
    Source.SectorCount div 8);
  VolumeOpen := Reopen = KmOk;
end;

{ Коли вільного лишається менше третини тому, ущільнити його перед записом.
  Невдача нічого не псує: запис далі або влізе, або чесно відмовить. }
procedure MakeRoom;
var
  Pass: Integer;
  AtStart: Boolean;
begin
  if not VolumeOpen then
    Exit;
  if Volume.Slot.TotalBlocks - KmTailReservedBlocks - Volume.Slot.NextFree >=
     Volume.Slot.TotalBlocks div 3 then
    Exit;
  for Pass := 1 to 2 do
  begin
    if KmCompact(Volume, @WriteBlockToSectors, @FlushSectors, CommitWork, AtStart) <> KmOk then
    begin
      Reopen;
      Exit;
    end;
    if Reopen <> KmOk then
      Exit;
    if AtStart then
    begin
      Inc(Compactions);
      Exit;
    end;
  end;
end;

function WsmKernelKomoraCompactions: LongWord;
begin
  WsmKernelKomoraCompactions := Compactions;
end;

function PutAndReopen(const Key: TKmHash; const Name: AnsiString;
  Data: Pointer; Len: LongWord): Integer;
var
  Reopened: Integer;
begin
  MakeRoom;
  PutAndReopen := KmPutFile(Volume, @WriteBlockToSectors, @FlushSectors, Key,
    @Name[1], Length(Name), Data, Len, CommitWork);
  { Хоч би чим скінчився запис, далі читаємо те, що справді на диску. }
  VolumeOpen := False;
  Reopened := KmOpen(Volume, @WsmKomoraReadBlockFromSectors, @Source,
    Source.SectorCount div 8);
  VolumeOpen := Reopened = KmOk;
  if PutAndReopen = KmOk then
    PutAndReopen := Reopened;
end;

{ Розбір лічильника: канонічний десятковий запис, без знака, без ведучих нулів.
  Модуль зібраний без перевірки переповнення (директива Q-), тож переповнення
  перевіряється явно до множення: інакше High(QWord) + 1 тихо став би нулем і
  том перезаписався б ним. }
function ParseBoots(Text: PByte; Len: QWord; var Boots: QWord): Integer;
var
  I: Integer;
  Digit: QWord;
begin
  Boots := 0;
  { Порожній файл не тотожний лічильнику 0: інакше втрачений вміст виглядав би
    як перший запуск і перезаписувався одиницею. }
  if Len = 0 then
    Exit(KmErrCorrupt);
  if Len > BootsMaxDigits then
    Exit(KmErrCorrupt);
  if (Len > 1) and (Text[0] = Ord('0')) then
    Exit(KmErrCorrupt);
  for I := 0 to Integer(Len) - 1 do
  begin
    if (Text[I] < Ord('0')) or (Text[I] > Ord('9')) then
      Exit(KmErrCorrupt);
    Digit := QWord(Text[I] - Ord('0'));
    if Boots > (High(QWord) - Digit) div 10 then
      Exit(KmErrCorrupt);
    Boots := Boots * 10 + Digit;
  end;
  ParseBoots := KmOk;
end;

function WsmKernelKomoraCountBoot(var Boots: QWord): Integer;
var
  Key: TKmHash;
  Root: TKmBlockPtr;
  Entry: TKmDirEntry;
  { 21 байт: 20 цифр найбільшого QWord плюс один, щоб відрізнити задовге
    значення від найбільшого припустимого. }
  Text: array[0..BootsMaxDigits] of Byte;
  Got, Stored, Value: QWord;
  N: Integer;
begin
  Boots := 0;
  if not VolumeOpen then
    Exit(KmErrNoVolume);
  Sha256Buf(@StatePackage[1], Length(StatePackage), Key);
  WsmKernelKomoraCountBoot := WsmKernelKomoraPackage(Key, Root);
  if WsmKernelKomoraCountBoot <> KmOk then
    Exit;
  WsmKernelKomoraCountBoot := WsmKernelKomoraResolve(Root, @BootsName[1], Length(BootsName), Entry);
  if WsmKernelKomoraCountBoot <> KmOk then
    Exit;
  WsmKernelKomoraCountBoot := WsmKernelKomoraReadFile(Entry, 0, SizeOf(Text), @Text[0], Got);
  if WsmKernelKomoraCountBoot <> KmOk then
    Exit;
  WsmKernelKomoraCountBoot := ParseBoots(@Text[0], Got, Stored);
  if WsmKernelKomoraCountBoot <> KmOk then
    Exit;
  { Інкрементувати High(QWord) нема куди: відмова, а не нуль. }
  if Stored = High(QWord) then
    Exit(KmErrCorrupt);
  Boots := Stored + 1;

  N := SizeOf(Text);
  Value := Boots;
  repeat
    Dec(N);
    Text[N] := Ord('0') + Value mod 10;
    Value := Value div 10;
  until (Value = 0) or (N = 0);
  StateFound := True;
  WsmKernelKomoraCountBoot := PutAndReopen(Key, BootsName, @Text[N], SizeOf(Text) - N);
end;

function WsmKernelKomoraStateWritable: Boolean;
begin
  WsmKernelKomoraStateWritable := VolumeOpen and StateFound;
end;

function WsmKernelKomoraSettingsRead(Buffer: Pointer; Max: LongWord;
  var Len: LongWord): Integer;
var
  Key: TKmHash;
  Root: TKmBlockPtr;
  Entry: TKmDirEntry;
  Got: QWord;
begin
  Len := 0;
  if not VolumeOpen then
    Exit(KmErrNoVolume);
  Sha256Buf(@SettingsPackage[1], Length(SettingsPackage), Key);
  WsmKernelKomoraSettingsRead := WsmKernelKomoraPackage(Key, Root);
  if WsmKernelKomoraSettingsRead <> KmOk then
    Exit;
  WsmKernelKomoraSettingsRead := WsmKernelKomoraResolve(Root, @SettingsName[1], Length(SettingsName), Entry);
  if WsmKernelKomoraSettingsRead <> KmOk then
    Exit;
  WsmKernelKomoraSettingsRead := WsmKernelKomoraReadFile(Entry, 0, Max, Buffer, Got);
  if WsmKernelKomoraSettingsRead = KmOk then
    Len := Got;
end;

function WsmKernelKomoraSettingsWrite(Data: Pointer; Len: LongWord): Integer;
var
  Key: TKmHash;
begin
  if not WsmKernelKomoraStateWritable then
    Exit(KmErrNoVolume);
  Sha256Buf(@SettingsPackage[1], Length(SettingsPackage), Key);
  WsmKernelKomoraSettingsWrite := PutAndReopen(Key, SettingsName, Data, Len);
end;

function HomeRoot(var Key: TKmHash; var Root: TKmBlockPtr): Integer;
begin
  Sha256Buf(@HomePackage[1], Length(HomePackage), Key);
  if not VolumeOpen then
    Exit(KmErrNoVolume);
  HomeRoot := WsmKernelKomoraPackage(Key, Root);
end;

function WsmKernelKomoraHomeEach(Visit: TKmDirVisit; Context: Pointer): Integer;
var
  Key: TKmHash;
  Root: TKmBlockPtr;
begin
  WsmKernelKomoraHomeEach := HomeRoot(Key, Root);
  if WsmKernelKomoraHomeEach = KmOk then
    WsmKernelKomoraHomeEach := KmDirEach(Volume, Root, Visit, Context);
end;

function WsmKernelKomoraHomeSeed(const Name: AnsiString; Data: Pointer;
  Len: LongWord): Integer;
var
  Key: TKmHash;
  Root: TKmBlockPtr;
begin
  if not WsmKernelKomoraStateWritable then
    Exit(KmErrNoVolume);
  WsmKernelKomoraHomeSeed := HomeRoot(Key, Root);
  if WsmKernelKomoraHomeSeed = KmErrNotFound then
    WsmKernelKomoraHomeSeed := PutAndReopen(Key, Name, Data, Len);
end;

function WsmKernelKomoraHomeWrite(const Name: AnsiString; Data: Pointer;
  Len: LongWord): Integer;
var
  Key: TKmHash;
  Root: TKmBlockPtr;
begin
  if not WsmKernelKomoraStateWritable then
    Exit(KmErrNoVolume);
  WsmKernelKomoraHomeWrite := HomeRoot(Key, Root);
  if WsmKernelKomoraHomeWrite = KmOk then
    WsmKernelKomoraHomeWrite := PutAndReopen(Key, Name, Data, Len);
end;

function WsmKernelKomoraHomeRemove(const Name: AnsiString): Integer;
var
  Key: TKmHash;
  Root: TKmBlockPtr;
  Reopened: Integer;
begin
  if (not WsmKernelKomoraStateWritable) or (Name = '') then
    Exit(KmErrNoVolume);
  WsmKernelKomoraHomeRemove := HomeRoot(Key, Root);
  if WsmKernelKomoraHomeRemove <> KmOk then
    Exit;
  MakeRoom;
  WsmKernelKomoraHomeRemove := KmRemoveFile(Volume, @WriteBlockToSectors, @FlushSectors, Key,
    @Name[1], Length(Name), CommitWork);
  { Як і після запису: далі читаємо те, що справді на диску. }
  VolumeOpen := False;
  Reopened := KmOpen(Volume, @WsmKomoraReadBlockFromSectors, @Source,
    Source.SectorCount div 8);
  VolumeOpen := Reopened = KmOk;
  if WsmKernelKomoraHomeRemove = KmOk then
    WsmKernelKomoraHomeRemove := Reopened;
end;

end.
