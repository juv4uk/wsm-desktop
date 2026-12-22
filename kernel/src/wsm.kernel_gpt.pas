{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5: обмежений читач первинної GPT без купи та RTL.

  Читає protective MBR, первинний заголовок і таблицю записів. Перевіряє CRC32
  заголовка й таблиці, межі та унікальність розділу Linux filesystem data.
  Резервний заголовок тут не відновлюється: при пошкодженні первинної GPT
  читання відхиляється явно, а не вгадує інший розділ.
}
{$mode objfpc}{$Q-}{$R-}{$POINTERMATH ON}{$CODEPAGE UTF8}
unit wsm.kernel_gpt;

interface

uses
  wsm_block;

type
  TGptReadSector = function(Context: Pointer; Lba: QWord;
    var Buffer: TBlockBuffer): Boolean;

  TGptPartition = record
    FirstLba: QWord;
    LastLba: QWord;
  end;

  TGptError = (
    gpeOk,
    gpeArgument,
    gpeIo,
    gpeProtectiveMbr,
    gpeHeader,
    gpeHeaderCrc,
    gpeTableCrc,
    gpeBounds,
    gpeNotFound,
    gpeMultiple
  );

{ Знайти єдиний розділ Linux filesystem data за первинною GPT. Лише читання. }
function WsmKernelGptFindLinuxDataPartition(ReadSector: TGptReadSector;
  Context: Pointer; SectorCount: QWord; out Partition: TGptPartition): TGptError;

function WsmKernelGptErrorName(Error: TGptError): PAnsiChar;

implementation

const
  SectorBytes = 512;
  GptHeaderBytesMin = 92;
  GptEntryBytes = 128;
  GptEntryLimit = 128;

  LinuxDataGuid: array[0..15] of Byte = (
    $AF, $3D, $C6, $0F, $83, $84, $72, $47,
    $8E, $79, $3D, $69, $D8, $47, $7D, $E4
  );

function GetLE32(const B: TBlockBuffer; Offset: LongWord): LongWord;
begin
  Result := LongWord(B[Offset]) or
    (LongWord(B[Offset + 1]) shl 8) or
    (LongWord(B[Offset + 2]) shl 16) or
    (LongWord(B[Offset + 3]) shl 24);
end;

function GetLE64(const B: TBlockBuffer; Offset: LongWord): QWord;
begin
  Result := QWord(GetLE32(B, Offset)) or
    (QWord(GetLE32(B, Offset + 4)) shl 32);
end;

function Crc32Byte(Crc: LongWord; Value: Byte): LongWord;
var
  I: LongWord;
begin
  Result := Crc xor Value;
  for I := 0 to 7 do
    if (Result and 1) <> 0 then
      Result := (Result shr 1) xor LongWord($EDB88320)
    else
      Result := Result shr 1;
end;

function IsZeroBytes(const B: TBlockBuffer; Start, Count: LongWord): Boolean;
var
  I: LongWord;
begin
  Result := True;
  for I := 0 to Count - 1 do
    if B[Start + I] <> 0 then
      Exit(False);
end;

function BytesEqual(const A, B: TBlockBuffer; StartA, StartB,
  Count: LongWord): Boolean;
var
  I: LongWord;
begin
  Result := True;
  for I := 0 to Count - 1 do
    if A[StartA + I] <> B[StartB + I] then
      Exit(False);
end;

function WsmKernelGptFindLinuxDataPartition(ReadSector: TGptReadSector;
  Context: Pointer; SectorCount: QWord; out Partition: TGptPartition): TGptError;
var
  Mbr, Header, Sector, HeaderCopy: TBlockBuffer;
  HeaderSize, EntryCount, EntrySize: LongWord;
  StoredHeaderCrc, StoredTableCrc, ActualHeaderCrc, ActualTableCrc: LongWord;
  CurrentLba, BackupLba, FirstUsable, LastUsable, EntriesLba: QWord;
  EntryBytes, TableSectors, TableEnd, Remaining: QWord;
  SectorIndex, EntryOffset, EntryBytesHere, I: LongWord;
  Found: LongWord;
  First, Last: QWord;
  CandidateFirst, CandidateLast: QWord;
  CandidateGuidZero: Boolean;
  IsLinuxData: Boolean;
  Ranges: array[0..GptEntryLimit - 1] of TGptPartition;
  RangeCount, CandidateRange: LongWord;
begin
  RangeCount := 0;
  CandidateRange := GptEntryLimit;
  FillChar(Partition, SizeOf(Partition), 0);
  if (not Assigned(ReadSector)) or (Context = nil) or (SectorCount < 68) then
    Exit(gpeArgument);

  if not ReadSector(Context, 0, Mbr) then
    Exit(gpeIo);
  if (Mbr[510] <> $55) or (Mbr[511] <> $AA) or (Mbr[450] <> $EE) or
    (GetLE32(Mbr, 454) <> 1) then
    Exit(gpeProtectiveMbr);

  if not ReadSector(Context, 1, Header) then
    Exit(gpeIo);
  if (Header[0] <> Ord('E')) or (Header[1] <> Ord('F')) or
    (Header[2] <> Ord('I')) or (Header[3] <> Ord(' ')) or
    (Header[4] <> Ord('P')) or (Header[5] <> Ord('A')) or
    (Header[6] <> Ord('R')) or (Header[7] <> Ord('T')) then
    Exit(gpeHeader);
  if GetLE32(Header, 8) <> $00010000 then
    Exit(gpeHeader);
  HeaderSize := GetLE32(Header, 12);
  if (HeaderSize < GptHeaderBytesMin) or (HeaderSize > SectorBytes) or
    (GetLE32(Header, 20) <> 0) then
    Exit(gpeHeader);

  CurrentLba := GetLE64(Header, 24);
  BackupLba := GetLE64(Header, 32);
  FirstUsable := GetLE64(Header, 40);
  LastUsable := GetLE64(Header, 48);
  EntriesLba := GetLE64(Header, 72);
  EntryCount := GetLE32(Header, 80);
  EntrySize := GetLE32(Header, 84);
  StoredTableCrc := GetLE32(Header, 88);

  if (CurrentLba <> 1) or (BackupLba <> SectorCount - 1) or
    (FirstUsable < 2) or (FirstUsable > LastUsable) or
    (LastUsable >= BackupLba) or
    IsZeroBytes(Header, 56, 16) then
    Exit(gpeHeader);

  if (EntryCount < 1) or (EntryCount > GptEntryLimit) or
    (EntrySize <> GptEntryBytes) then
    Exit(gpeHeader);

  EntryBytes := QWord(EntryCount) * EntrySize;
  TableSectors := (EntryBytes + (SectorBytes - 1)) div SectorBytes;
  if (EntriesLba < 2) or (EntriesLba > High(QWord) - TableSectors) then
    Exit(gpeBounds);
  TableEnd := EntriesLba + TableSectors;
  if (TableEnd > SectorCount) or (TableEnd > FirstUsable) then
    Exit(gpeBounds);

  Move(Header[0], HeaderCopy[0], SizeOf(HeaderCopy));
  StoredHeaderCrc := GetLE32(HeaderCopy, 16);
  for I := 0 to 3 do
    HeaderCopy[16 + I] := 0;
  ActualHeaderCrc := LongWord($FFFFFFFF);
  for I := 0 to HeaderSize - 1 do
    ActualHeaderCrc := Crc32Byte(ActualHeaderCrc, HeaderCopy[I]);
  ActualHeaderCrc := ActualHeaderCrc xor LongWord($FFFFFFFF);
  if ActualHeaderCrc <> StoredHeaderCrc then
    Exit(gpeHeaderCrc);

  ActualTableCrc := LongWord($FFFFFFFF);
  Remaining := EntryBytes;
  Found := 0;
  for SectorIndex := 0 to LongWord(TableSectors) - 1 do
  begin
    if not ReadSector(Context, EntriesLba + SectorIndex, Sector) then
      Exit(gpeIo);
    EntryBytesHere := SectorBytes;
    if Remaining < EntryBytesHere then
      EntryBytesHere := LongWord(Remaining);
    for I := 0 to EntryBytesHere - 1 do
      ActualTableCrc := Crc32Byte(ActualTableCrc, Sector[I]);

    EntryOffset := 0;
    while (EntryOffset + GptEntryBytes <= EntryBytesHere) do
    begin
      { Запам'ятовуємо діапазон кожного зайнятого запису - будь-якого типу, аби
        лише GUID типу не був нульовий, - щоб після звірки CRC відхилити
        вибраний розділ, який перекриває чужий запис (наприклад ESP). Самих меж
        FirstUsable/LastUsable для цього замало: ESP лежить усередині них. }
      if (RangeCount < GptEntryLimit) and
        (not IsZeroBytes(Sector, EntryOffset, 16)) then
      begin
        Ranges[RangeCount].FirstLba := GetLE64(Sector, EntryOffset + 32);
        Ranges[RangeCount].LastLba := GetLE64(Sector, EntryOffset + 40);
        Inc(RangeCount);
      end;
      IsLinuxData := True;
      for I := 0 to 15 do
        if Sector[EntryOffset + I] <> LinuxDataGuid[I] then
          IsLinuxData := False;
      if IsLinuxData then
      begin
        { Нічого не вирішуємо до збігу CRC таблиці: інакше неавтентичні байти
          диска керують розгалуженням. Запам'ятовуємо кандидата, перевіряємо
          його після звірки хешу. }
        if Found = 0 then
        begin
          CandidateFirst := GetLE64(Sector, EntryOffset + 32);
          CandidateLast := GetLE64(Sector, EntryOffset + 40);
          CandidateGuidZero := IsZeroBytes(Sector, EntryOffset + 16, 16);
          CandidateRange := RangeCount - 1;
        end;
        Inc(Found);
      end;
      Inc(EntryOffset, GptEntryBytes);
    end;
    Dec(Remaining, EntryBytesHere);
  end;
  ActualTableCrc := ActualTableCrc xor LongWord($FFFFFFFF);
  if ActualTableCrc <> StoredTableCrc then
    Exit(gpeTableCrc);

  if Found = 0 then
    Exit(gpeNotFound);
  if Found > 1 then
    Exit(gpeMultiple);
  First := CandidateFirst;
  Last := CandidateLast;
  if CandidateGuidZero or (First < FirstUsable) or (Last > LastUsable) or
    (Last < First) then
    Exit(gpeBounds);
  { Перекриття з іншим записом - така сама помилка меж, як і вихід за
    FirstUsable/LastUsable: вибраний розділ мусить бути вільним. Перевіряємо
    лише після збігу CRC таблиці, інакше неавтентичні байти керували б вердиктом. }
  if RangeCount > 0 then
    for I := 0 to RangeCount - 1 do
      if (I <> CandidateRange) and (First <= Ranges[I].LastLba) and
        (Last >= Ranges[I].FirstLba) then
        Exit(gpeBounds);
  Partition.FirstLba := First;
  Partition.LastLba := Last;
  Result := gpeOk;
end;

function WsmKernelGptErrorName(Error: TGptError): PAnsiChar;
begin
  case Error of
    gpeOk: Result := 'ok';
    gpeArgument: Result := 'argument';
    gpeIo: Result := 'io';
    gpeProtectiveMbr: Result := 'protective-mbr';
    gpeHeader: Result := 'header';
    gpeHeaderCrc: Result := 'header-crc';
    gpeTableCrc: Result := 'table-crc';
    gpeBounds: Result := 'bounds';
    gpeNotFound: Result := 'not-found';
    gpeMultiple: Result := 'multiple';
  else
    Result := 'unknown';
  end;
end;

end.
