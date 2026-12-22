{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5: перевірка мосту з восьми секторів 512 байтів у блок «Комори» 4096 байтів.
  Тільки пам'ять; жодного пристрою чи запису.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
program wsm_kernel_komora_selftest;

uses
  SysUtils,
  wsm_block,
  wsm_sha256,
  wsm.kernel_komora,
  wsm_komora_read,
  wsm_komora_build,
  wsm_komora_fixture,
  wsm_komora_types;

type
  TSectors = array[0..15] of TBlockBuffer;
  PSectors = ^TSectors;

var
  { Образ тома для перевірки лічильника запусків: читання й запис ідуть через
    ту саму межу, що в ядрі, але в пам'ять, тож видно і вміст, і сам факт запису. }
  BootsImage: array of Byte;
  BootsWrites: LongInt;
  BootsFlushes: LongInt;
  Sectors: TSectors;
  Source: TKomoraSectorSource;
  Block: array[0..4095] of Byte;
  Checks, Failures: LongInt;
  FailLba: LongInt;
  ReadCalls: LongInt;

{ Диск у пам'яті для пошуку розділу: сектор 1 - заголовок GPT, сектор 2 - записи. }
var
  GptDisk: array[0..2] of TBlockBuffer;

function ReadGptSector(Context: Pointer; Lba: QWord; var Buffer: TBlockBuffer): Boolean;
begin
  FillChar(Buffer, SizeOf(Buffer), 0);
  if Lba <= 2 then
    Buffer := GptDisk[Lba];
  Result := True;
end;

procedure Check(const Name: string; Passed: Boolean);
begin
  Inc(Checks);
  if Passed then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function FakeReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
begin
  Inc(ReadCalls);
  Result := False;
  if (Context = nil) or (Lba >= 16) then
    Exit;
  if (FailLba >= 0) and (Lba = QWord(FailLba)) then
    Exit;
  Buffer := PSectors(Context)^[Lba];
  Result := True;
end;

{ Хостовий секторний адаптер для того самого API, який у ядрі викликає VirtIO. }
function FakeImageReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
var
  Builder: TKomoraBuilder;
  Offset: QWord;
begin
  Result := False;
  if Context = nil then
    Exit;
  Builder := TKomoraBuilder(Context);
  if Lba >= Builder.Total * 8 then
    Exit;
  Offset := Lba * WSM_BLOCK_SIZE;
  if (Offset + WSM_BLOCK_SIZE) > QWord(Length(Builder.Image)) then
    Exit;
  Move(Builder.Image[PtrUInt(Offset)], Buffer[0], SizeOf(Buffer));
  Result := True;
end;

function BootsReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
var
  Offset: QWord;
begin
  Result := False;
  Offset := Lba * WSM_BLOCK_SIZE;
  if (Offset + WSM_BLOCK_SIZE) > QWord(Length(BootsImage)) then
    Exit;
  Move(BootsImage[PtrUInt(Offset)], Buffer[0], SizeOf(Buffer));
  Result := True;
end;

function BootsWriteSector(Context: Pointer; Lba: QWord;
  const Buffer: TBlockBuffer): Boolean;
var
  Offset: QWord;
begin
  Inc(BootsWrites);
  Result := False;
  Offset := Lba * WSM_BLOCK_SIZE;
  if (Offset + WSM_BLOCK_SIZE) > QWord(Length(BootsImage)) then
    Exit;
  Move(Buffer[0], BootsImage[PtrUInt(Offset)], SizeOf(Buffer));
  Result := True;
end;

function BootsFlushSectors(Context: Pointer): Boolean;
begin
  Inc(BootsFlushes);
  Result := True;
end;

{ Том із єдиним пакетом wsm.state і файлом boots заданого вмісту. }
function BuildBootsVolume(const Content: RawByteString): TKomoraBuilder;
var
  Name: AnsiString;
  Key: TKmHash;
  Root: TKbNode;
begin
  Name := 'wsm.state';
  Sha256Buf(@Name[1], Length(Name), Key);
  Result := TKomoraBuilder.Create(256);
  Root := TKbNode.Create(KmKindDir, '');
  Root.AddFile('boots', Content, False);
  Result.AddPackage(Key, Root);
  Result.Commit('gen1');
end;

procedure LoadBootsVolume(const Content: RawByteString);
var
  Builder: TKomoraBuilder;
  Generation, Rings: QWord;
begin
  Builder := BuildBootsVolume(Content);
  try
    SetLength(BootsImage, Length(Builder.Image));
    Move(Builder.Image[0], BootsImage[0], Length(Builder.Image));
    BootsWrites := 0;
    BootsFlushes := 0;
    Source.ReadSector := @BootsReadSector;
    Source.WriteSector := @BootsWriteSector;
    Source.Flush := @BootsFlushSectors;
    Source.Context := nil;
    Source.SectorCount := Builder.Total * 8;
    Check('boots volume opens through the kernel sector API',
      WsmKernelKomoraOpenSource(Source, Generation, Rings) = KmOk);
  finally
    Builder.Free;
  end;
end;

{ Лічильник запусків: кожен некоректний вміст мусить дати відмову без запису,
  а коректний — рівно одне збільшення, яке переживає повторне читання. }
procedure CheckPartitionLookup;
const
  Head: AnsiString = 'EFI PART';
  LinuxData: array[0..15] of Byte = ($AF, $3D, $C6, $0F, $83, $84, $72, $47,
    $8E, $79, $3D, $69, $D8, $47, $7D, $E4);
var
  Disk: TKomoraSectorSource;
  First, Count: QWord;
  I: LongInt;
begin
  FillChar(GptDisk, SizeOf(GptDisk), 0);
  FillChar(Disk, SizeOf(Disk), 0);
  Disk.ReadSector := @ReadGptSector;
  Disk.SectorCount := 4096;
  Check('disk without GPT is a whole volume',
    WsmKomoraPartitionFromGpt(Disk, First, Count) = kpNoTable);
  for I := 1 to 8 do
    GptDisk[1][I - 1] := Ord(Head[I]);
  GptDisk[1][72] := 2;      { таблиця з сектора 2 }
  GptDisk[1][80] := 4;      { чотири записи }
  GptDisk[1][84] := 128;
  Check('GPT without a data partition is left alone',
    WsmKomoraPartitionFromGpt(Disk, First, Count) = kpNone);
  Move(LinuxData, GptDisk[2][128], 16);
  GptDisk[2][128 + 32] := 100;                { перший сектор }
  GptDisk[2][128 + 40] := 119;                { останній }
  Check('data partition is found and cut to whole blocks',
    (WsmKomoraPartitionFromGpt(Disk, First, Count) = kpFound) and
    (First = 100) and (Count = 16));
  GptDisk[2][128 + 41] := $FF;                { кінець за диском }
  Check('partition past the end of the disk is refused',
    WsmKomoraPartitionFromGpt(Disk, First, Count) = kpNone);
end;

procedure CheckBootsCounter;
var
  Boots: QWord;

  procedure ExpectRefused(const What: string; const Content: RawByteString);
  begin
    LoadBootsVolume(Content);
    Boots := 0;
    Check('boots refuses ' + What + ' as corrupt',
      WsmKernelKomoraCountBoot(Boots) = KmErrCorrupt);
    Check('boots refused ' + What + ' reports no counter', Boots = 0);
    Check('boots refused ' + What + ' writes nothing and flushes nothing',
      (BootsWrites = 0) and (BootsFlushes = 0));
  end;

  procedure ExpectAccepted(const What: string; const Content: RawByteString;
    Expected: QWord);
  begin
    LoadBootsVolume(Content);
    Boots := 0;
    Check('boots accepts ' + What,
      (WsmKernelKomoraCountBoot(Boots) = KmOk) and (Boots = Expected));
    Check('boots accepted ' + What + ' writes a new generation',
      BootsWrites > 0);
  end;

begin
  ExpectRefused('an empty file', '');
  ExpectRefused('a letter', 'garbage');
  ExpectRefused('an inner junk byte', '1x2');
  ExpectRefused('a trailing newline', '5'#10);
  ExpectRefused('a leading zero', '007');
  ExpectRefused('a minus sign', '-1');
  ExpectRefused('a plus sign', '+1');
  ExpectRefused('a trailing space', '1 ');
  ExpectRefused('21 digits', '100000000000000000000');
  ExpectRefused('a value above High(QWord)', '99999999999999999999');
  ExpectRefused('High(QWord) itself', '18446744073709551615');

  ExpectAccepted('zero', '0', 1);
  ExpectAccepted('nine', '9', 10);
  ExpectAccepted('ten', '10', 11);
  ExpectAccepted('ninety-nine', '99', 100);
  ExpectAccepted('a hundred', '100', 101);
  ExpectAccepted('High(QWord) minus one', '18446744073709551614', High(QWord));

  { Том зараз містить High(QWord): інкрементувати нема куди, а мовчазний нуль
    тут був би втратою доказу, що система пам'ятає запуски. }
  Boots := 0;
  Check('boots refuses to increment a stored High(QWord)',
    WsmKernelKomoraCountBoot(Boots) = KmErrCorrupt);
  Check('boots reports no counter after refusing High(QWord)', Boots = 0);

  LoadBootsVolume('41');
  Boots := 0;
  Check('boots increments the stored value',
    (WsmKernelKomoraCountBoot(Boots) = KmOk) and (Boots = 42));
  Boots := 0;
  Check('boots reads back what the previous boot wrote',
    (WsmKernelKomoraCountBoot(Boots) = KmOk) and (Boots = 43));
end;

function BufferEqualsText(const Data: array of Byte;
  const Expected: RawByteString): Boolean;
var
  I: LongInt;
begin
  Result := Length(Data) >= Length(Expected);
  if not Result then
    Exit;
  for I := 1 to Length(Expected) do
    if Data[I - 1] <> Byte(Expected[I]) then
      Exit(False);
  Result := True;
end;

procedure CheckKomoraFileRead;
var
  Builder: TKomoraBuilder;
  Generation, Rings, Got: QWord;
  Key: TKmHash;
  Root: TKmBlockPtr;
  Entry: TKmDirEntry;
  Path, Expected: RawByteString;
  FileData: array[0..8191] of Byte;
  Rc: Integer;
begin
  Builder := TKomoraBuilder.Create(256);
  try
    Builder.IndexFanout := 3;
    Builder.AddPackage(KbKey(1), BuildFirstTree);
    Builder.Commit('first');
    Builder.Commit('second');
    Builder.Commit('third');

    Source.ReadSector := @FakeImageReadSector;
    Source.Context := Builder;
    Source.SectorCount := Builder.Total * 8;

    Rc := WsmKernelKomoraOpenSource(Source, Generation, Rings);
    Check('opens a Komora volume through the kernel sector API', Rc = KmOk);
    if Rc <> KmOk then
      Exit;
    Check('selects generation 3 and all three rings',
      (Generation = 3) and (Rings = 3));

    Key := KbKey(1);
    Rc := WsmKernelKomoraPackage(Key, Root);
    Check('looks up package by its content hash', Rc = KmOk);
    if Rc <> KmOk then
      Exit;

    Path := 'README';
    Rc := WsmKernelKomoraResolve(Root, PByte(@Path[1]), Length(Path), Entry);
    Check('resolves an inline file path', Rc = KmOk);
    if Rc <> KmOk then
      Exit;
    FillChar(FileData, SizeOf(FileData), $AA);
    Expected := 'readme text';
    Got := 0;
    Rc := WsmKernelKomoraReadFile(Entry, 0, Length(Expected),
      @FileData[0], Got);
    Check('reads inline file with exact bytes',
      (Rc = KmOk) and (Got = QWord(Length(Expected))) and
      BufferEqualsText(FileData, Expected));

    Path := 'bin/run';
    Rc := WsmKernelKomoraResolve(Root, PByte(@Path[1]), Length(Path), Entry);
    Check('resolves a nested file path', Rc = KmOk);
    if Rc <> KmOk then
      Exit;
    Expected := Pseudo(1, 5000);
    FillChar(FileData, SizeOf(FileData), $AA);
    Got := 0;
    Rc := WsmKernelKomoraReadFile(Entry, 0, Length(Expected),
      @FileData[0], Got);
    Check('reads and verifies a two-block Merkle file',
      (Rc = KmOk) and (Got = QWord(Length(Expected))) and
      BufferEqualsText(FileData, Expected));
  finally
    Builder.Free;
  end;
end;

function SectorHasByte(const Data: array of Byte; Start, Count: LongInt;
  Value: Byte): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := Start to Start + Count - 1 do
    if Data[I] <> Value then
      Exit;
  Result := True;
end;

var
  I: LongInt;

begin
  Checks := 0;
  Failures := 0;
  FailLba := -1;
  ReadCalls := 0;
  FillChar(Sectors, SizeOf(Sectors), 0);
  for I := 0 to High(Sectors) do
    FillChar(Sectors[I], SizeOf(TBlockBuffer), I + 1);

  Source.ReadSector := @FakeReadSector;
  Source.Context := @Sectors;
  Source.SectorCount := 16;

  Check('8 sectors become one 4096-byte block',
    WsmKomoraReadBlockFromSectors(@Source, 0, @Block[0]));
  for I := 0 to 7 do
    Check('sector ' + IntToStr(I) + ' copied intact',
      SectorHasByte(Block, I * WSM_BLOCK_SIZE, WSM_BLOCK_SIZE, Byte(I + 1)));

  Check('second 4096-byte block is readable',
    WsmKomoraReadBlockFromSectors(@Source, 1, @Block[0]));
  for I := 0 to 7 do
    Check('second block sector ' + IntToStr(I) + ' copied intact',
      SectorHasByte(Block, I * WSM_BLOCK_SIZE, WSM_BLOCK_SIZE, Byte(I + 9)));

  { Failure at each LBA must not publish any part of the 4-KiB block. }
  for I := 0 to 7 do
  begin
    FillChar(Block, SizeOf(Block), $AA);
    FailLba := I;
    ReadCalls := 0;
    Check('rejects failed sector ' + IntToStr(I),
      not WsmKomoraReadBlockFromSectors(@Source, 0, @Block[0]));
    Check('failed sector ' + IntToStr(I) + ' leaves caller buffer unchanged',
      SectorHasByte(Block, 0, SizeOf(Block), $AA));
    Check('stops after failed sector ' + IntToStr(I),
      ReadCalls = I + 1);
  end;
  FailLba := -1;

  Check('rejects a block outside device capacity',
    not WsmKomoraReadBlockFromSectors(@Source, 2, @Block[0]));
  Check('rejects overflowing block number',
    not WsmKomoraReadBlockFromSectors(@Source, High(QWord), @Block[0]));
  Check('rejects missing callback',
    not WsmKomoraReadBlockFromSectors(nil, 0, @Block[0]));
  Check('rejects nil output buffer',
    not WsmKomoraReadBlockFromSectors(@Source, 0, nil));

  Source.SectorCount := 15;
  Check('rejects a truncated final block',
    not WsmKomoraReadBlockFromSectors(@Source, 1, @Block[0]));

  CheckKomoraFileRead;
  CheckBootsCounter;
  CheckPartitionLookup;

  WriteLn('WSM_KERNEL_KOMORA_SELFTEST checks=', Checks,
    ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
end.
