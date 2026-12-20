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
  Detail := 'к╕льк╕сть рядк╕в не зб╕га╓ться';
  if Ok then
    for I := 0 to High(Expected) do
      if Actual[I] <> Expected[I] then
      begin
        Ok := False;
        Detail := 'вм╕ст рядка не зб╕га╓ться';
        Break;
      end;
  Check(Name, Ok, Detail);
end;

var
  WantSelftest: Boolean;
  I: LongInt;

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
    WriteLn('usage: vy_os_lines_selftest --selftest');
    Halt(2);
  end;

  CheckLines('порожн╕й вв╕д', '', []);
  CheckLines('один рядок без LF', 'alpha', ['alpha']);
  CheckLines('два рядки з LF', 'alpha'#10'beta', ['alpha', 'beta']);
  CheckLines('CRLF нормал╕зу╓ться', 'alpha'#13#10'beta'#13#10,
    ['alpha', 'beta']);
  CheckLines('порожн╕й рядок м╕ж рядками збер╕га╓ться',
    'alpha'#10#10'beta', ['alpha', '', 'beta']);
  CheckLines('окремий LF означа╓ один порожн╕й рядок', #10, ['']);
  CheckLines('хв╕ст п╕сля завершального LF не дода╓ться',
    'alpha'#10, ['alpha']);

  WriteLn('OsSplitLines: ', OsIntToStr(Checks), ' перев╕рок, ',
    OsIntToStr(Failures), ' невдач');
  if Failures <> 0 then
    Halt(1);
end.
