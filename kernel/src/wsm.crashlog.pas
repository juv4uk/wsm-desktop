{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Fixed-size crash record for the native kernel fatal path.
  The record is kept in static kernel memory and emitted over serial before halt.
  It is diagnostic evidence for this boot; it is not persistent recovery storage.
}
unit wsm.crashlog;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

type
  TWsmCrashRecord = packed record
    Magic: LongWord;
    Version: Word;
    RecordSize: Word;
    Vector: LongWord;
    ErrorCode: QWord;
    Rip: QWord;
    Rsp: QWord;
    Cr2: QWord;
    Ticks: QWord;
    Checksum: LongWord;
  end;

procedure WsmCrashRecordCapture(var RecordData: TWsmCrashRecord;
  Vector: LongWord; ErrorCode, Rip, Rsp, Cr2, Ticks: QWord);

function WsmCrashRecordChecksum(const RecordData: TWsmCrashRecord): LongWord;
function WsmCrashRecordValid(const RecordData: TWsmCrashRecord): Boolean;

implementation

const
  WSM_CRASH_MAGIC = $43534D57;
  WSM_CRASH_VERSION = 1;
  WSM_CRC32_POLYNOMIAL = $EDB88320;

function WsmCrashRecordChecksum(const RecordData: TWsmCrashRecord): LongWord;
var
  Bytes: PByte;
  I, BitIndex: LongInt;
begin
  { Checksum is the final field and is excluded from its own calculation. }
  WsmCrashRecordChecksum := $FFFFFFFF;
  Bytes := PByte(@RecordData);
  for I := 0 to SizeOf(TWsmCrashRecord) - SizeOf(LongWord) - 1 do
  begin
    WsmCrashRecordChecksum := WsmCrashRecordChecksum xor Bytes^;
    for BitIndex := 0 to 7 do
    begin
      if (WsmCrashRecordChecksum and 1) <> 0 then
        WsmCrashRecordChecksum := (WsmCrashRecordChecksum shr 1) xor WSM_CRC32_POLYNOMIAL
      else
        WsmCrashRecordChecksum := WsmCrashRecordChecksum shr 1;
    end;
    Inc(Bytes);
  end;
  WsmCrashRecordChecksum := not WsmCrashRecordChecksum;
end;

procedure WsmCrashRecordCapture(var RecordData: TWsmCrashRecord;
  Vector: LongWord; ErrorCode, Rip, Rsp, Cr2, Ticks: QWord);
begin
  RecordData.Magic := WSM_CRASH_MAGIC;
  RecordData.Version := WSM_CRASH_VERSION;
  RecordData.RecordSize := SizeOf(TWsmCrashRecord);
  RecordData.Vector := Vector;
  RecordData.ErrorCode := ErrorCode;
  RecordData.Rip := Rip;
  RecordData.Rsp := Rsp;
  RecordData.Cr2 := Cr2;
  RecordData.Ticks := Ticks;
  RecordData.Checksum := WsmCrashRecordChecksum(RecordData);
end;

function WsmCrashRecordValid(const RecordData: TWsmCrashRecord): Boolean;
begin
  WsmCrashRecordValid := False;
  if RecordData.Magic <> WSM_CRASH_MAGIC then
    Exit;
  if RecordData.Version <> WSM_CRASH_VERSION then
    Exit;
  if RecordData.RecordSize <> SizeOf(TWsmCrashRecord) then
    Exit;
  if RecordData.Checksum <> WsmCrashRecordChecksum(RecordData) then
    Exit;
  WsmCrashRecordValid := True;
end;

end.
