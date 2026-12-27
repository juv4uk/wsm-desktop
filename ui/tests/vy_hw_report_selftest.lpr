{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест vy_hw_report: розбір звіту hwcheck і відмови на хибному вході.
  Парсер тестується на хибному вході й санітизованій C-SKY fixture.

  Запуск: vy_hw_report_selftest --selftest }

program vy_hw_report_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, vy_install_hw, vy_hw_report;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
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

procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
end;

{ Відмова мусить бути непорожньою: мовчазне прийняття хибного звіту гірше
  за будь-яке повідомлення. }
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
  ExpectReject('порожній рядок відхиляється', '');
  ExpectReject('сміття відхиляється', 'не json');
  ExpectReject('обірваний об''єкт відхиляється', '{"schema_version": "1.0"');
  ExpectReject('обірваний масив відхиляється', '[1, 2');
end;

procedure TestNotObject;
begin
  ExpectReject('масив не є звітом', '[]');
  ExpectReject('рядок не є звітом', '"текст"');
  ExpectReject('число не є звітом', '42');
  ExpectReject('null не є звітом', 'null');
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
  { Схема 2.x не підтримується - мусить бути явна відмова, а не мовчазний розбір. }
  Err := HwReportCheck('{"schema_version": "2.0"}', Info);
  Check('схема 2.x відхиляється', Err <> '', 'прийнято');
  Check('у відмові названо версію', Pos('2.0', Err) > 0, Err);
end;

procedure TestInfoReset;
var
  Info: THwReportInfo;
begin
  { Хибний вхід не має лишати в Info слідів попереднього розбору. }
  HwReportCheck('{"schema_version": "1.0", "report_id": "abc-123"}', Info);
  HwReportCheck('не json', Info);
  Check('після відмови поля скинуто',
    (Info.ReportId = '') and (Info.SchemaVersion = ''),
    Info.ReportId + '|' + Info.SchemaVersion);
end;

var
  WantSelftest: Boolean;
  I: LongInt;

function FindCskyFixture: string;
begin
  Result := '../tests/fixtures/hardware/denys-gx3211-observed.json';
  if FileExists(Result) then
    Exit;
  Result := 'tests/fixtures/hardware/denys-gx3211-observed.json';
  if not FileExists(Result) then
    Result := '';
end;

procedure TestCskyFixture;
var
  Info: THwReportInfo;
  Snap: THwSnapshot;
  Fixture: TStringList;
  Path, Err: string;
begin
  Path := FindCskyFixture;
  Check('знайдено C-SKY hardware fixture', Path <> '');
  if Path = '' then
    Exit;

  Fixture := TStringList.Create;
  try
    Fixture.LoadFromFile(Path);
    Err := HwReportCheck(Fixture.Text, Info);
    Check('C-SKY fixture schema 1.1.0 приймається', Err = '');
    if Err <> '' then
      Exit;

    Check('C-SKY architecture збережено', Info.Architecture = 'csky');
    Check('CK610 kernel release збережено',
      Info.KernelRelease = '2.6.27.55');
    Check('невідомий boot mode лишається unknown',
      Info.BootMode = 'unknown');
    Check('невідома virtualization лишається unknown',
      Info.Virtualization = 'unknown');
    Check('fixture містить п’ять device records', Info.DeviceCount = 5);

    FillChar(Snap, SizeOf(Snap), 0);
    HwReportApply(Info, False, Snap);
    Check('offline fixture не видається за звіт поточної сесії',
      Snap.Report = hrsStale);
    Check('джерело звіту не припускає PCI-шину',
      Snap.ReportSource = 'hardware report, 5 device records');
  finally
    Fixture.Free;
  end;
end;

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

  { Той самий сеанс робить звіт свіжим, інший - застарілим. }
  HwReportApply(Info, True, Snap);
  Check('той самий сеанс дає свіжий звіт', Snap.Report = hrsFresh,
    IntToStr(Ord(Snap.Report)));
  Check('ідентифікатор перенесено', Snap.ReportId = 'r-1', Snap.ReportId);
  Check('версія схеми перенесена', Snap.SchemaVersion = '1.0',
    Snap.SchemaVersion);
  Check('джерело звіту рахує пристрої без припущення про PCI',
    Snap.ReportSource = 'hardware report, 7 device records');
  Check('прошивка uefi перенесена', Snap.Firmware = 'uefi', Snap.Firmware);

  FillChar(Snap, SizeOf(Snap), 0);
  HwReportApply(Info, False, Snap);
  Check('інший сеанс дає застарілий звіт', Snap.Report = hrsStale,
    IntToStr(Ord(Snap.Report)));

  { Невідомий режим завантаження не має затирати прошивку. }
  FillChar(Snap, SizeOf(Snap), 0);
  Snap.Firmware := 'uefi';
  Info.BootMode := 'щось інше';
  HwReportApply(Info, True, Snap);
  Check('невідомий режим не затирає прошивку', Snap.Firmware = 'uefi',
    Snap.Firmware);

  Info.BootMode := 'bios';
  HwReportApply(Info, True, Snap);
  Check('bios переноситься', Snap.Firmware = 'bios', Snap.Firmware);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_hw_report_selftest --selftest');
    Halt(2);
  end;

  { Фікстура шукається відносно поточної теки (../tests або tests). З іншої
    теки тест дав би лише загадковий FAIL «знайдено C-SKY hardware fixture». }
  if FindCskyFixture = '' then
  begin
    WriteLn(StdErr, 'ЗАПУСК НЕ З КОРЕНЯ СХОВИЩА: не знайдено tests', PathDelim,
      'fixtures', PathDelim, 'hardware', PathDelim,
      'denys-gx3211-observed.json.');
    WriteLn(StdErr, 'Запусти з кореня: ui/build/hwreport-selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_hw_report: самотест');
  TestNotJson;
  TestNotObject;
  TestMissingFields;
  TestVersion;
  TestInfoReset;
  TestCskyFixture;
  TestApply;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
