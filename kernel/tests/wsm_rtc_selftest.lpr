{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест wsm.rtc: формати CMOS, межі часу та контрольовані відмови читання. }
program wsm_rtc_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.rtc;

type
  TFakeReadMode = (frmStable, frmUipBusy, frmUnstable, frmUipAfterSecondRead);

var
  Failures, Checks: LongInt;
  FakeMode: TFakeReadMode;
  FakeHour, FakeMinute, FakeFormat, FakeDay: Byte;
  FakeHourReads, FakeUipReads: LongInt;
  Year, Month, Day, Hour, Min, Sec: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function FakeCmosRead(Reg: Byte): Byte; cdecl;
begin
  FakeCmosRead := 0;
  case Reg of
    $0A:
      case FakeMode of
        frmUipBusy:
          FakeCmosRead := $80;
        frmUipAfterSecondRead:
          begin
            Inc(FakeUipReads);
            if FakeUipReads = 3 then
              FakeCmosRead := $80;
          end;
      end;
    $04:
      case FakeMode of
        frmUnstable:
          begin
            Inc(FakeHourReads);
            if (FakeHourReads mod 2) = 1 then
              FakeCmosRead := $10
            else
              FakeCmosRead := $11;
          end;
        frmUipAfterSecondRead:
          begin
            Inc(FakeHourReads);
            if FakeHourReads <= 2 then
              FakeCmosRead := $10
            else
              FakeCmosRead := $11;
          end;
      else
        FakeCmosRead := FakeHour;
      end;
    $00:
      FakeCmosRead := $00;
    $07:
      FakeCmosRead := FakeDay;
    $08:
      FakeCmosRead := $09;
    $09:
      FakeCmosRead := $09;
    $02:
      FakeCmosRead := FakeMinute;
    $0B:
      FakeCmosRead := FakeFormat;
  end;
end;

procedure SetFake(Mode: TFakeReadMode; AHour, AMinute, AFormat: Byte);
begin
  FakeMode := Mode;
  FakeHour := AHour;
  FakeMinute := AMinute;
  FakeFormat := AFormat;
  FakeDay := $08;
  FakeHourReads := 0;
  FakeUipReads := 0;
end;

procedure CheckRead(const Name: string; Expected: Boolean;
  ExpectedHour, ExpectedMinute: LongInt);
var
  Year, Month, Day, Hour, Min, Sec: LongInt;
  Actual: Boolean;
begin
  Hour := 123;
  Min := 456;
  Actual := WsmRtcReadWithReader(@FakeCmosRead, Year, Month, Day, Hour, Min, Sec);
  Check(Actual = Expected, Name + ': result');
  Check(Hour = ExpectedHour, Name + ': hour');
  Check(Min = ExpectedMinute, Name + ': minute');
end;

begin
  Checks := 0;
  Failures := 0;

  Check(WsmRtcFromBcd($00) = 0, 'BCD 0x00 -> 0');
  Check(WsmRtcFromBcd($09) = 9, 'BCD 0x09 -> 9');
  Check(WsmRtcFromBcd($10) = 10, 'BCD 0x10 -> 10');
  Check(WsmRtcFromBcd($23) = 23, 'BCD 0x23 -> 23');
  Check(WsmRtcFromBcd($59) = 59, 'BCD 0x59 -> 59');
  Check(WsmRtcFromBcd($99) = 99, 'BCD 0x99 has valid decimal nibbles');
  Check(WsmRtcFromBcd($A0) = -1, 'BCD rejects a non-decimal high nibble');
  Check(WsmRtcFromBcd($0A) = -1, 'BCD rejects a non-decimal low nibble');
  Check(WsmRtcFromBcd($FA) = -1, 'BCD rejects two non-decimal nibbles');

  SetFake(frmStable, $00, $00, $02);
  CheckRead('BCD 24-hour midnight', True, 0, 0);
  SetFake(frmStable, $23, $59, $02);
  CheckRead('BCD 24-hour upper boundary', True, 23, 59);
  SetFake(frmStable, $24, $00, $02);
  CheckRead('BCD 24-hour rejects hour 24', False, 0, 0);
  SetFake(frmStable, $2A, $00, $02);
  CheckRead('BCD 24-hour rejects invalid digit', False, 0, 0);
  SetFake(frmStable, $12, $60, $02);
  CheckRead('BCD rejects minute 60', False, 0, 0);
  SetFake(frmStable, $12, $5A, $02);
  CheckRead('BCD rejects invalid minute digit', False, 0, 0);

  SetFake(frmStable, 23, 59, $06);
  CheckRead('binary 24-hour upper boundary', True, 23, 59);
  SetFake(frmStable, 24, 0, $06);
  CheckRead('binary 24-hour rejects hour 24', False, 0, 0);
  SetFake(frmStable, $81, 0, $06);
  CheckRead('24-hour rejects the PM flag', False, 0, 0);

  SetFake(frmStable, $12, $34, $00);
  CheckRead('BCD 12-hour 12 AM becomes 00', True, 0, 34);
  SetFake(frmStable, $92, $34, $00);
  CheckRead('BCD 12-hour 12 PM stays 12', True, 12, 34);
  SetFake(frmStable, $81, $05, $00);
  CheckRead('BCD 12-hour 1 PM becomes 13', True, 13, 5);
  SetFake(frmStable, $01, $05, $00);
  CheckRead('BCD 12-hour 1 AM stays 1', True, 1, 5);
  SetFake(frmStable, $00, $00, $00);
  CheckRead('BCD 12-hour rejects hour 0', False, 0, 0);
  SetFake(frmStable, $13, $00, $00);
  CheckRead('BCD 12-hour rejects hour 13', False, 0, 0);
  SetFake(frmStable, $0A, $00, $00);
  CheckRead('BCD 12-hour rejects invalid digit', False, 0, 0);

  SetFake(frmStable, 12, 34, $04);
  CheckRead('binary 12-hour 12 AM becomes 00', True, 0, 34);
  SetFake(frmStable, $8C, 34, $04);
  CheckRead('binary 12-hour 12 PM stays 12', True, 12, 34);
  SetFake(frmStable, $8B, 59, $04);
  CheckRead('binary 12-hour 11 PM becomes 23', True, 23, 59);
  SetFake(frmStable, 1, 5, $04);
  CheckRead('binary 12-hour 1 AM stays 1', True, 1, 5);
  SetFake(frmStable, $81, 5, $04);
  CheckRead('binary 12-hour 1 PM becomes 13', True, 13, 5);
  SetFake(frmStable, 0, 0, $04);
  CheckRead('binary 12-hour rejects hour 0', False, 0, 0);
  SetFake(frmStable, 13, 0, $04);
  CheckRead('binary 12-hour rejects hour 13', False, 0, 0);
  SetFake(frmStable, 12, 60, $04);
  CheckRead('binary 12-hour rejects minute 60', False, 0, 0);

  SetFake(frmUipBusy, $12, $34, $02);
  CheckRead('UIP timeout fails closed', False, 0, 0);
  SetFake(frmUnstable, $10, $00, $02);
  CheckRead('unstable samples fail closed', False, 0, 0);
  SetFake(frmUipAfterSecondRead, $10, $00, $02);
  CheckRead('UIP starting during second sample forces a fresh pair',
    True, 11, 0);

  SetFake(frmStable, $23, $59, $02);
  Check(WsmRtcReadWithReader(@FakeCmosRead, Year, Month, Day, Hour, Min, Sec) and
    (Year = 2009) and (Month = 9) and (Day = 8) and (Sec = 0), 'date is read with the time');
  FakeDay := $00;
  Check(not WsmRtcReadWithReader(@FakeCmosRead, Year, Month, Day, Hour, Min, Sec),
    'day 0 is rejected');

  Hour := 123;
  Min := 456;
  Check(not WsmRtcReadWithReader(nil, Year, Month, Day, Hour, Min, Sec), 'nil reader is rejected');
  Check(Hour = 0, 'nil reader clears hour');
  Check(Min = 0, 'nil reader clears minute');

  WriteLn('WSM_RTC_SELFTEST checks=', Checks, ' failures=', Failures);
  if Failures <> 0 then
    Halt(1);
end.
