{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_crashlog_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  wsm.crashlog;

var
  RecordData: TWsmCrashRecord;
  Corrupt: TWsmCrashRecord;
  Checks: LongInt;
  Failures: LongInt;
  RipValue: QWord;
  Cr2Value: QWord;

{ FPC 3.2.2 читає шістнадцятковий літерал, старший біт якого встановлено
  (наприклад $8877665544332211), як від'ємний Int64. У параметр QWord він
  потрапляє з правильними бітами, але порівняння QWord з таким літералом
  виконується зі знаком і завжди хибне — саме тому перевірки RIP і CR2
  хибно падали. Складаємо 64-бітні зразки з двох 32-бітних половин, щоб
  обидві сторони порівняння були беззнаковими. }
function QWordPair(High32, Low32: LongWord): QWord;
begin
  Result := (QWord(High32) shl 32) or QWord(Low32);
end;

procedure Check(Condition: Boolean; const What: string);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS ', What)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

begin
  Checks := 0;
  Failures := 0;

  RipValue := QWordPair($88776655, $44332211);
  Cr2Value := QWordPair($A0B0C0D0, $E0F00112);
  WsmCrashRecordCapture(RecordData, 14, $1122334455667788,
    RipValue, $1020304050607080, Cr2Value, 987654321);

  Check(RecordData.Magic = $43534D57, 'magic is stable');
  Check(RecordData.Version = 1, 'record version is explicit');
  Check(RecordData.RecordSize = SizeOf(TWsmCrashRecord),
    'record size matches its packed layout');
  Check(RecordData.Vector = 14, 'exception vector is preserved');
  Check(RecordData.ErrorCode = $1122334455667788,
    '64-bit error code is preserved');
  Check(RecordData.Rip = RipValue, 'RIP is preserved');
  Check(RecordData.Rsp = $1020304050607080, 'RSP is preserved');
  Check(RecordData.Cr2 = Cr2Value, 'CR2 is preserved');
  Check(RecordData.Ticks = 987654321, 'timer ticks are preserved');
  Check(RecordData.Checksum = WsmCrashRecordChecksum(RecordData),
    'CRC32 is stored');
  Check(RecordData.Checksum = $14826EC4,
    'CRC32 matches an independent known-answer vector');
  Check(WsmCrashRecordValid(RecordData), 'fresh record is valid');

  Corrupt := RecordData;
  Corrupt.Rip := Corrupt.Rip xor 1;
  Check(not WsmCrashRecordValid(Corrupt),
    'payload corruption is rejected');

  Corrupt := RecordData;
  Corrupt.Version := 2;
  Check(not WsmCrashRecordValid(Corrupt),
    'unknown version is rejected');

  Corrupt := RecordData;
  Dec(Corrupt.RecordSize);
  Check(not WsmCrashRecordValid(Corrupt),
    'wrong record size is rejected');

  Corrupt := RecordData;
  Corrupt.Checksum := Corrupt.Checksum xor 1;
  Check(not WsmCrashRecordValid(Corrupt),
    'checksum corruption is rejected');

  FillChar(Corrupt, SizeOf(Corrupt), 0);
  Check(not WsmCrashRecordValid(Corrupt),
    'empty memory is not a crash record');

  WriteLn('WSM_CRASHLOG_SELFTEST checks=', Checks,
    ' failures=', Failures);
  if Failures = 0 then
  begin
    WriteLn('WSM_CRASHLOG_SELFTEST=PASS');
    Halt(0);
  end;
  WriteLn('WSM_CRASHLOG_SELFTEST=FAIL');
  Halt(1);
end.
