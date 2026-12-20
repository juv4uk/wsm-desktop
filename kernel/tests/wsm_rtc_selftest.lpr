{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.rtc: перетворення дв╕йково-десяткового байта CMOS у число.
  Чиста арифметика, без порт╕в. }
program wsm_rtc_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, wsm.rtc;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

begin
  Failures := 0;

  Check(WsmRtcFromBcd($00) = 0, 'BCD 0x00 -> 0');
  Check(WsmRtcFromBcd($09) = 9, 'BCD 0x09 -> 9');
  Check(WsmRtcFromBcd($10) = 10, 'BCD 0x10 -> 10');
  Check(WsmRtcFromBcd($23) = 23, 'BCD 0x23 -> 23 (година)');
  Check(WsmRtcFromBcd($59) = 59, 'BCD 0x59 -> 59 (хвилина)');
  Check(WsmRtcFromBcd($99) = 99, 'BCD 0x99 -> 99');

  WriteLn('wsm.rtc selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
