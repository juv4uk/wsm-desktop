{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_hw_report: розб╕р зв╕ту hwcheck ╕ в╕дмови на хибному вход╕.
  Перев╕ряються лише чист╕ в╕дмови - файлово╖ системи не торка╓мось.

  Запуск: vy_hw_report_selftest --selftest }

program vy_hw_report_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Check(Name, Err <> '', 'прийнято без причини');
end;

procedure TestNotJson;
begin
  ExpectReject('порожн╕й рядок в╕дхиля╓ться', '');
  ExpectReject('см╕ття в╕дхиля╓ться', 'не json');
  ExpectReject('об╕рваний об''╓кт в╕дхиля╓ться', '{"schema_version": "1.0"');
  ExpectReject('об╕рваний масив в╕дхиля╓ться', '[1, 2');
end;

procedure TestNotObject;
begin
  ExpectReject('масив не ╓ зв╕том', '[]');
  ExpectReject('рядок не ╓ зв╕том', '"текст"');
  ExpectReject('число не ╓ зв╕том', '42');
  ExpectReject('null не ╓ зв╕том', 'null');
end;

procedure TestMissingFields;
begin
  ExpectReject('без schema_version', '{}');
  ExpectReject('без report_id', '{"schema_version": "1.0"}');
  ExpectReject('без collected_at',
    '{"schema_version": "1.0", "report_id": "abc-123"}');
  ExpectReject('без environment',
    '{"schema_version": "1.0", "report_id": "abc-123", "collected_at": "2026-01-01T00:00:00Z"}');
end;

procedure TestVersion;
var
  Info: THwReportInfo;
  Err: string;
begin
  { Схема 2.x не п╕дтриму╓ться - мусить бути явна в╕дмова, а не мовчазний розб╕р. }
  Err := HwReportCheck('{"schema_version": "2.0"}', Info);
  Check('схема 2.x в╕дхиля╓ться', Err <> '', 'прийнято');
  Check('у в╕дмов╕ названо верс╕ю', Pos('2.0', Err) > 0, Err);
end;

procedure TestInfoReset;
var
  Info: THwReportInfo;
begin
  { Хибний вх╕д не ма╓ лишати в Info сл╕д╕в попереднього розбору. }
  HwReportCheck('{"schema_version": "1.0", "report_id": "abc-123"}', Info);
  HwReportCheck('не json', Info);
  Check('п╕сля в╕дмови поля скинуто',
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
  Check('той самий сеанс да╓ св╕жий зв╕т', Snap.Report = hrsFresh,
    IntToStr(Ord(Snap.Report)));
  Check('╕дентиф╕катор перенесено', Snap.ReportId = 'r-1', Snap.ReportId);
  Check('верс╕я схеми перенесена', Snap.SchemaVersion = '1.0',
    Snap.SchemaVersion);
  Check('джерело назива╓ к╕льк╕сть PCI', Snap.ReportSource = 'hwcheck, 7 PCI',
    Snap.ReportSource);
  Check('прошивка uefi перенесена', Snap.Firmware = 'uefi', Snap.Firmware);

  FillChar(Snap, SizeOf(Snap), 0);
  HwReportApply(Info, False, Snap);
  Check('╕нший сеанс да╓ застар╕лий зв╕т', Snap.Report = hrsStale,
    IntToStr(Ord(Snap.Report)));

  { Нев╕домий режим завантаження не ма╓ затирати прошивку. }
  FillChar(Snap, SizeOf(Snap), 0);
  Snap.Firmware := 'uefi';
  Info.BootMode := 'щось ╕нше';
  HwReportApply(Info, True, Snap);
  Check('нев╕домий режим не затира╓ прошивку', Snap.Firmware = 'uefi',
    Snap.Firmware);

  Info.BootMode := 'bios';
  HwReportApply(Info, True, Snap);
  Check('bios переноситься', Snap.Firmware = 'bios', Snap.Firmware);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_hw_report_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_hw_report: самотест');
  TestNotJson;
  TestNotObject;
  TestMissingFields;
  TestVersion;
  TestInfoReset;
  TestApply;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('ус╕ перев╕рки пройдено');
  Halt(0);
end.
