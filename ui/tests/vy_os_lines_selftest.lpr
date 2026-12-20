{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Прямий самотест контракту OsSplitLines. }

program vy_os_lines_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  vy_os;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name, ' ', Detail);
  end;
end;

procedure CheckLines(const Name, Input: string; const Expected: array of string);
var
  Actual: TOsStringArray;
  I: LongInt;
  Ok: Boolean;
  Detail: string;
begin
  Actual := OsSplitLines(Input);
  Ok := Length(Actual) = Length(Expected);
  Detail := 'кількість рядків не збігається';
  if Ok then
    for I := 0 to High(Expected) do
      if Actual[I] <> Expected[I] then
      begin
        Ok := False;
        Detail := 'вміст рядка не збігається';
        Break;
      end;
  Check(Name, Ok, Detail);
end;

var
  WantSelftest: Boolean;
  I: LongInt;

begin
  { ÷нутрішній текст - KOI8-U (літерали CP21866); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_os_lines_selftest --selftest');
    Halt(2);
  end;

  CheckLines('порожній ввід', '', []);
  CheckLines('один рядок без LF', 'alpha', ['alpha']);
  CheckLines('два рядки з LF', 'alpha'#10'beta', ['alpha', 'beta']);
  CheckLines('CRLF нормалізується', 'alpha'#13#10'beta'#13#10,
    ['alpha', 'beta']);
  CheckLines('порожній рядок між рядками зберігається',
    'alpha'#10#10'beta', ['alpha', '', 'beta']);
  CheckLines('окремий LF означає один порожній рядок', #10, ['']);
  CheckLines('хвіст після завершального LF не додається',
    'alpha'#10, ['alpha']);

  WriteLn('OsSplitLines: ', OsIntToStr(Checks), ' перевірок, ',
    OsIntToStr(Failures), ' невдач');
  if Failures <> 0 then
    Halt(1);
end.
