{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.rtc: перетворення дв╕йково-десяткового байта CMOS у число.
  Чиста арифметика, без порт╕в. }
program wsm_rtc_selftest;

{$mode objfpc}{$H+}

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

  Check(WsmRtcFromBcd($00) = 0, 'BCD 0x00 '#$2D#$3E' 0');
  Check(WsmRtcFromBcd($09) = 9, 'BCD 0x09 '#$2D#$3E' 9');
  Check(WsmRtcFromBcd($10) = 10, 'BCD 0x10 '#$2D#$3E' 10');
  Check(WsmRtcFromBcd($23) = 23, 'BCD 0x23 '#$2D#$3E' 23 ('#$C7#$CF#$C4#$C9#$CE#$C1')');
  Check(WsmRtcFromBcd($59) = 59, 'BCD 0x59 '#$2D#$3E' 59 ('#$C8#$D7#$C9#$CC#$C9#$CE#$C1')');
  Check(WsmRtcFromBcd($99) = 99, 'BCD 0x99 '#$2D#$3E' 99');

  WriteLn('wsm.rtc selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
