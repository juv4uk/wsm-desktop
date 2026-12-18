{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_hw_report: розб╕р зв╕ту hwcheck ╕ в╕дмови на хибному вход╕.
  Перев╕ряються лише чист╕ в╕дмови - файлово╖ системи не торка╓мось.

  Запуск: vy_hw_report_selftest --selftest }

program vy_hw_report_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_install_hw, vy_hw_report;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

{ В╕дмова мусить бути непорожньою: мовчазне прийняття хибного зв╕ту г╕рше
  за будь-яке пов╕домлення. }
procedure ExpectReject(const Name, Json: string);
var
  Info: THwReportInfo;
  Err: string;
begin
  Err := HwReportCheck(Json, Info);
  Check(Name, Err <> '', #$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF' '#$C2#$C5#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$C9'');
end;

procedure TestNotJson;
begin
  ExpectReject(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', '');
  ExpectReject(#$D3#$CD#$A6#$D4#$D4#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', #$CE#$C5' json');
  ExpectReject(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$CF#$C2''''#$A4#$CB#$D4' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', '{"schema_version": "1.0"');
  ExpectReject(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$CD#$C1#$D3#$C9#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', '[1, 2');
end;

procedure TestNotObject;
begin
  ExpectReject(#$CD#$C1#$D3#$C9#$D7' '#$CE#$C5' '#$A4' '#$DA#$D7#$A6#$D4#$CF#$CD'', '[]');
  ExpectReject(#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$A4' '#$DA#$D7#$A6#$D4#$CF#$CD'', '"'#$D4#$C5#$CB#$D3#$D4'"');
  ExpectReject(#$DE#$C9#$D3#$CC#$CF' '#$CE#$C5' '#$A4' '#$DA#$D7#$A6#$D4#$CF#$CD'', '42');
  ExpectReject('null '#$CE#$C5' '#$A4' '#$DA#$D7#$A6#$D4#$CF#$CD'', 'null');
end;

procedure TestMissingFields;
begin
  ExpectReject(#$C2#$C5#$DA' schema_version', '{}');
  ExpectReject(#$C2#$C5#$DA' report_id', '{"schema_version": "1.0"}');
  ExpectReject(#$C2#$C5#$DA' collected_at',
    '{"schema_version": "1.0", "report_id": "abc-123"}');
  ExpectReject(#$C2#$C5#$DA' environment',
    '{"schema_version": "1.0", "report_id": "abc-123", "collected_at": "2026-01-01T00:00:00Z"}');
end;

procedure TestVersion;
var
  Info: THwReportInfo;
  Err: string;
begin
  { Схема 2.x не п╕дтриму╓ться - мусить бути явна в╕дмова, а не мовчазний розб╕р. }
  Err := HwReportCheck('{"schema_version": "2.0"}', Info);
  Check(#$D3#$C8#$C5#$CD#$C1' 2.x '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Err <> '', #$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'');
  Check(#$D5' '#$D7#$A6#$C4#$CD#$CF#$D7#$A6' '#$CE#$C1#$DA#$D7#$C1#$CE#$CF' '#$D7#$C5#$D2#$D3#$A6#$C0'', Pos('2.0', Err) > 0, Err);
end;

procedure TestInfoReset;
var
  Info: THwReportInfo;
begin
  { Хибний вх╕д не ма╓ лишати в Info сл╕д╕в попереднього розбору. }
  HwReportCheck('{"schema_version": "1.0", "report_id": "abc-123"}', Info);
  HwReportCheck(#$CE#$C5' json', Info);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$D0#$CF#$CC#$D1' '#$D3#$CB#$C9#$CE#$D5#$D4#$CF'',
    (Info.ReportId = '') and (Info.SchemaVersion = ''),
    Info.ReportId + '|' + Info.SchemaVersion);
end;

var
  WantSelftest: Boolean;
  I: Integer;

procedure TestApply;
var
  Info: THwReportInfo;
  Snap: THwSnapshot;
begin
  FillChar(Info, SizeOf(Info), 0);
  FillChar(Snap, SizeOf(Snap), 0);
  Info.ReportId := 'r-1';
  Info.SchemaVersion := '1.0';
  Info.DeviceCount := 7;
  Info.BootMode := 'uefi';

  { Той самий сеанс робить зв╕т св╕жим, ╕нший - застар╕лим. }
  HwReportApply(Info, True, Snap);
  Check(#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$D3#$C5#$C1#$CE#$D3' '#$C4#$C1#$A4' '#$D3#$D7#$A6#$D6#$C9#$CA' '#$DA#$D7#$A6#$D4'', Snap.Report = hrsFresh,
    IntToStr(Ord(Snap.Report)));
  Check(#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CF'', Snap.ReportId = 'r-1', Snap.ReportId);
  Check(#$D7#$C5#$D2#$D3#$A6#$D1' '#$D3#$C8#$C5#$CD#$C9' '#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$C1'', Snap.SchemaVersion = '1.0',
    Snap.SchemaVersion);
  Check(#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C1#$DA#$C9#$D7#$C1#$A4' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' PCI', Snap.ReportSource = 'hwcheck, 7 PCI',
    Snap.ReportSource);
  Check(#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C1' uefi '#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$C1'', Snap.Firmware = 'uefi', Snap.Firmware);

  FillChar(Snap, SizeOf(Snap), 0);
  HwReportApply(Info, False, Snap);
  Check(#$A6#$CE#$DB#$C9#$CA' '#$D3#$C5#$C1#$CE#$D3' '#$C4#$C1#$A4' '#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$CA' '#$DA#$D7#$A6#$D4'', Snap.Report = hrsStale,
    IntToStr(Ord(Snap.Report)));

  { Нев╕домий режим завантаження не ма╓ затирати прошивку. }
  FillChar(Snap, SizeOf(Snap), 0);
  Snap.Firmware := 'uefi';
  Info.BootMode := #$DD#$CF#$D3#$D8' '#$A6#$CE#$DB#$C5'';
  HwReportApply(Info, True, Snap);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$CE#$C5' '#$DA#$C1#$D4#$C9#$D2#$C1#$A4' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$D5'', Snap.Firmware = 'uefi',
    Snap.Firmware);

  Info.BootMode := 'bios';
  HwReportApply(Info, True, Snap);
  Check('bios '#$D0#$C5#$D2#$C5#$CE#$CF#$D3#$C9#$D4#$D8#$D3#$D1'', Snap.Firmware = 'bios', Snap.Firmware);
end;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_hw_report_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_hw_report: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4'');
  TestNotJson;
  TestNotObject;
  TestMissingFields;
  TestVersion;
  TestInfoReset;
  TestApply;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(0);
end.
