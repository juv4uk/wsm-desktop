{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.rtc: BCD, 12/24h, стабільний зразок і відмова CMOS. }
program wsm_rtc_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.rtc;

const
  FAKE_STABLE = 0;
  FAKE_UIP_STUCK = 1;
  FAKE_UNSTABLE_HOUR = 2;
  FAKE_UNSTABLE_FORMAT = 3;

var
  Failures, Checks: LongInt;
  FakeRegisters: array[0..$0B] of Byte;
  FakeMode: LongInt;
  FakeHourReads, FakeFormatReads: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure SetFakeRtc(HourValue, MinValue, FormatValue: Byte;
  ReadMode: LongInt);
begin
  FillChar(FakeRegisters, SizeOf(FakeRegisters), 0);
  FakeRegisters[$04] := HourValue;
  FakeRegisters[$02] := MinValue;
  FakeRegisters[$0B] := FormatValue;
  FakeMode := ReadMode;
  FakeHourReads := 0;
  FakeFormatReads := 0;
  if ReadMode = FAKE_UIP_STUCK then
    FakeRegisters[$0A] := $80;
end;

function FakeRtcRead(Reg: Byte): Byte;
begin
  if (Reg = $0A) and (FakeMode = FAKE_UIP_STUCK) then
  begin
    Result := $80;
    Exit;
  end;

  if (Reg = $04) and (FakeMode = FAKE_UNSTABLE_HOUR) then
  begin
    Inc(FakeHourReads);
    if (FakeHourReads and 1) <> 0 then
      Result := $10
    else
      Result := $11;
    Exit;
  end;

  if (Reg = $0B) and (FakeMode = FAKE_UNSTABLE_FORMAT) then
  begin
    Inc(FakeFormatReads);
    if (FakeFormatReads and 1) <> 0 then
      Result := $02
    else
      Result := $06;
    Exit;
  end;

  Result := FakeRegisters[Reg];
end;

procedure CheckRtcRead(HourValue, MinValue, FormatValue: Byte;
  ReadMode: LongInt; ExpectedOk: Boolean; ExpectedHour, ExpectedMin: LongInt;
  const What: string);
var
  Hour, Min: LongInt;
  Ok: Boolean;
begin
  SetFakeRtc(HourValue, MinValue, FormatValue, ReadMode);
  Hour := 123;
  Min := 456;
  Ok := WsmRtcReadUsing(@FakeRtcRead, Hour, Min);
  Check(Ok = ExpectedOk, What + ': result');
  if ExpectedOk then
  begin
    Check((Hour = ExpectedHour) and (Min = ExpectedMin),
      What + ': decoded time');
  end
  else
  begin
    Check((Hour = 0) and (Min = 0), What + ': outputs stay zero on refusal');
  end;
end;

var
  Hour, Min: LongInt;
begin
  Failures := 0;
  Checks := 0;

  Check(WsmRtcFromBcd($00) = 0, 'BCD 0x00');
  Check(WsmRtcFromBcd($09) = 9, 'BCD 0x09');
  Check(WsmRtcFromBcd($10) = 10, 'BCD 0x10');
  Check(WsmRtcFromBcd($23) = 23, 'BCD 0x23');
  Check(WsmRtcFromBcd($59) = 59, 'BCD 0x59');
  Check(WsmRtcFromBcd($99) = 99, 'BCD digits 9 and 9 decode as 99');
  Check(WsmRtcFromBcd($A0) = -1, 'invalid BCD high digit');
  Check(WsmRtcFromBcd($0A) = -1, 'invalid BCD low digit');

  { BCD, 24-hour mode. }
  CheckRtcRead($00, $00, $02, FAKE_STABLE, True, 0, 0, '24h midnight');
  CheckRtcRead($23, $59, $02, FAKE_STABLE, True, 23, 59, '24h upper boundary');
  CheckRtcRead($24, $00, $02, FAKE_STABLE, False, 0, 0, '24h hour 24 refused');
  CheckRtcRead($99, $00, $02, FAKE_STABLE, False, 0, 0, 'BCD hour 99 out of range');
  CheckRtcRead($1A, $00, $02, FAKE_STABLE, False, 0, 0, 'invalid BCD hour refused');
  CheckRtcRead($12, $5A, $02, FAKE_STABLE, False, 0, 0, 'invalid BCD minute refused');
  CheckRtcRead($12, $60, $02, FAKE_STABLE, False, 0, 0, 'minute 60 refused');
  CheckRtcRead($12, $99, $02, FAKE_STABLE, False, 0, 0, 'BCD minute 99 out of range');
  CheckRtcRead($A3, $00, $02, FAKE_STABLE, False, 0, 0, 'PM bit refused in 24h mode');

  { BCD, 12-hour mode: noon and midnight must not be confused. }
  CheckRtcRead($12, $34, $00, FAKE_STABLE, True, 0, 34, '12 AM becomes 00');
  CheckRtcRead($92, $34, $00, FAKE_STABLE, True, 12, 34, '12 PM becomes 12');
  CheckRtcRead($01, $05, $00, FAKE_STABLE, True, 1, 5, '1 AM');
  CheckRtcRead($81, $05, $00, FAKE_STABLE, True, 13, 5, '1 PM');
  CheckRtcRead($00, $00, $00, FAKE_STABLE, False, 0, 0, '12h hour zero refused');
  CheckRtcRead($13, $00, $00, FAKE_STABLE, False, 0, 0, '12h hour 13 refused');

  { Binary modes use the same hour/minute bounds. }
  CheckRtcRead($17, $3B, $06, FAKE_STABLE, True, 23, 59, 'binary 24h');
  CheckRtcRead($18, $00, $06, FAKE_STABLE, False, 0, 0, 'binary 24h hour 24 refused');
  CheckRtcRead($0C, $15, $04, FAKE_STABLE, True, 0, 15, 'binary 12 AM');
  CheckRtcRead($8C, $15, $04, FAKE_STABLE, True, 12, 15, 'binary 12 PM');
  CheckRtcRead($0D, $00, $04, FAKE_STABLE, False, 0, 0, 'binary 12h hour 13 refused');
  CheckRtcRead($01, $3C, $06, FAKE_STABLE, False, 0, 0, 'binary minute 60 refused');

  { Failure paths are exercised with a deterministic register reader. }
  CheckRtcRead($12, $00, $02, FAKE_UIP_STUCK, False, 0, 0, 'UIP timeout');
  CheckRtcRead($10, $00, $02, FAKE_UNSTABLE_HOUR, False, 0, 0,
    'unstable hour samples');
  CheckRtcRead($10, $00, $02, FAKE_UNSTABLE_FORMAT, False, 0, 0,
    'changing RTC format');

  Hour := 123;
  Min := 456;
  Check(not WsmRtcReadUsing(nil, Hour, Min), 'nil reader refused');
  Check((Hour = 0) and (Min = 0), 'nil reader leaves zero outputs');

  WriteLn('wsm.rtc selftest: ', Failures, ' збоїв / ', Checks, ' перевірок');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
