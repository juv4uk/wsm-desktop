{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  K5: самотест первинної GPT. Тільки 34 сектори в пам'яті; жодного пристрою.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
program wsm_kernel_gpt_selftest;

uses
  SysUtils,
  wsm_block,
  wsm.kernel_gpt;

type
  TMetaSectors = array[0..33] of TBlockBuffer;
  PMetaSectors = ^TMetaSectors;

var
  Sectors: TMetaSectors;
  Checks, Failures: LongInt;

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

procedure PutLE32(var B: TBlockBuffer; Offset: LongWord; Value: LongWord);
begin
  B[Offset] := Byte(Value);
  B[Offset + 1] := Byte(Value shr 8);
  B[Offset + 2] := Byte(Value shr 16);
  B[Offset + 3] := Byte(Value shr 24);
end;

procedure PutLE64(var B: TBlockBuffer; Offset: LongWord; Value: QWord);
begin
  PutLE32(B, Offset, LongWord(Value));
  PutLE32(B, Offset + 4, LongWord(Value shr 32));
end;

function CrcByte(Crc: LongWord; Value: Byte): LongWord;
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

function TableCrc: LongWord;
var
  Crc: LongWord;
  Lba, I: LongWord;
begin
  Crc := LongWord($FFFFFFFF);
  for Lba := 2 to 33 do
    for I := 0 to 511 do
      Crc := CrcByte(Crc, Sectors[Lba][I]);
  Result := Crc xor LongWord($FFFFFFFF);
end;

function HeaderCrc: LongWord;
var
  Crc: LongWord;
  I: LongWord;
begin
  Crc := LongWord($FFFFFFFF);
  for I := 0 to 91 do
  begin
    if (I >= 16) and (I <= 19) then
      Crc := CrcByte(Crc, 0)
    else
      Crc := CrcByte(Crc, Sectors[1][I]);
  end;
  Result := Crc xor LongWord($FFFFFFFF);
end;

procedure RefreshCrcs;
begin
  PutLE32(Sectors[1], 88, TableCrc);
  PutLE32(Sectors[1], 16, 0);
  PutLE32(Sectors[1], 16, HeaderCrc);
end;

procedure MakeValidGpt;
const
  LinuxData: array[0..15] of Byte = (
    $AF, $3D, $C6, $0F, $83, $84, $72, $47,
    $8E, $79, $3D, $69, $D8, $47, $7D, $E4
  );
var
  I: LongWord;
begin
  FillChar(Sectors, SizeOf(Sectors), 0);
  Sectors[0][510] := $55;
  Sectors[0][511] := $AA;
  Sectors[0][450] := $EE;
  PutLE32(Sectors[0], 454, 1);
  PutLE32(Sectors[0], 458, $FFFFFFFF);

  Sectors[1][0] := Ord('E');
  Sectors[1][1] := Ord('F');
  Sectors[1][2] := Ord('I');
  Sectors[1][3] := Ord(' ');
  Sectors[1][4] := Ord('P');
  Sectors[1][5] := Ord('A');
  Sectors[1][6] := Ord('R');
  Sectors[1][7] := Ord('T');
  PutLE32(Sectors[1], 8, $00010000);
  PutLE32(Sectors[1], 12, 92);
  PutLE64(Sectors[1], 24, 1);
  PutLE64(Sectors[1], 32, 8191);
  PutLE64(Sectors[1], 40, 34);
  PutLE64(Sectors[1], 48, 8158);
  for I := 0 to 15 do
    Sectors[1][56 + I] := Byte(I + 1);
  PutLE64(Sectors[1], 72, 2);
  PutLE32(Sectors[1], 80, 128);
  PutLE32(Sectors[1], 84, 128);

  for I := 0 to 15 do
    Sectors[2][I] := LinuxData[I];
  for I := 0 to 15 do
    Sectors[2][16 + I] := Byte($20 + I);
  PutLE64(Sectors[2], 32, 2048);
  PutLE64(Sectors[2], 40, 4095);
  RefreshCrcs;
end;

function FakeReadSector(Context: Pointer; Lba: QWord;
  var Buffer: TBlockBuffer): Boolean;
begin
  Result := False;
  if (Context = nil) or (Lba >= 34) then
    Exit;
  Buffer := PMetaSectors(Context)^[Lba];
  Result := True;
end;

procedure CheckPartition(Expected: TGptError; const Name: string);
var
  P: TGptPartition;
  E: TGptError;
begin
  E := WsmKernelGptFindLinuxDataPartition(@FakeReadSector, @Sectors, 8192, P);
  Check(Name, E = Expected);
  if Expected = gpeOk then
    Check('partition LBA is exact', (P.FirstLba = 2048) and (P.LastLba = 4095));
end;

begin
  Checks := 0;
  Failures := 0;

  MakeValidGpt;
  CheckPartition(gpeOk, 'valid primary GPT and Linux data partition');

  MakeValidGpt;
  Sectors[2][200] := Sectors[2][200] xor 1;
  CheckPartition(gpeTableCrc, 'rejects corrupted partition-table CRC');

  MakeValidGpt;
  Sectors[1][12] := 96;
  CheckPartition(gpeHeaderCrc, 'rejects corrupted header CRC');

  MakeValidGpt;
  Move(Sectors[2][0], Sectors[2][128], 128);
  Sectors[2][144] := $7F;
  RefreshCrcs;
  CheckPartition(gpeMultiple, 'rejects multiple Linux data partitions');

  MakeValidGpt;
  FillChar(Sectors[2][0], 16, 0);
  RefreshCrcs;
  CheckPartition(gpeNotFound, 'reports missing Linux data partition');

  MakeValidGpt;
  Sectors[0][510] := 0;
  CheckPartition(gpeProtectiveMbr, 'rejects invalid protective MBR');

  MakeValidGpt;
  PutLE64(Sectors[2], 32, 33);
  RefreshCrcs;
  CheckPartition(gpeBounds, 'rejects partition outside usable GPT bounds');

  { Межі розділу не сміють впливати на вердикт до збігу CRC таблиці: той самий
    зіпсований FirstLba без перерахованого хешу мусить дати table-crc, а не bounds. }
  MakeValidGpt;
  PutLE64(Sectors[2], 32, 0);
  CheckPartition(gpeTableCrc, 'stale table CRC wins over partition bounds');

  MakeValidGpt;
  PutLE64(Sectors[2], 32, 0);
  RefreshCrcs;
  CheckPartition(gpeBounds, 'rejects zero first LBA after valid CRC');

  WriteLn('WSM_KERNEL_GPT_SELFTEST checks=', Checks,
    ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
end.
