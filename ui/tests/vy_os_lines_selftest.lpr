{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Прямий самотест контракту OsSplitLines. }

program vy_os_lines_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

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
  Detail := #$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D2#$D1#$C4#$CB#$A6#$D7' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'';
  if Ok then
    for I := 0 to High(Expected) do
      if Actual[I] <> Expected[I] then
      begin
        Ok := False;
        Detail := #$D7#$CD#$A6#$D3#$D4' '#$D2#$D1#$C4#$CB#$C1' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'';
        Break;
      end;
  Check(Name, Ok, Detail);
end;

var
  WantSelftest: Boolean;
  I: LongInt;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_os_lines_selftest --selftest');
    Halt(2);
  end;

  CheckLines(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D7#$D7#$A6#$C4'', '', []);
  CheckLines(#$CF#$C4#$C9#$CE' '#$D2#$D1#$C4#$CF#$CB' '#$C2#$C5#$DA' LF', 'alpha', ['alpha']);
  CheckLines(#$C4#$D7#$C1' '#$D2#$D1#$C4#$CB#$C9' '#$DA' LF', 'alpha'#10'beta', ['alpha', 'beta']);
  CheckLines('CRLF '#$CE#$CF#$D2#$CD#$C1#$CC#$A6#$DA#$D5#$A4#$D4#$D8#$D3#$D1'', 'alpha'#13#10'beta'#13#10,
    ['alpha', 'beta']);
  CheckLines(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CD#$A6#$D6' '#$D2#$D1#$C4#$CB#$C1#$CD#$C9' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'',
    'alpha'#10#10'beta', ['alpha', '', 'beta']);
  CheckLines(#$CF#$CB#$D2#$C5#$CD#$C9#$CA' LF '#$CF#$DA#$CE#$C1#$DE#$C1#$A4' '#$CF#$C4#$C9#$CE' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', #10, ['']);
  CheckLines(#$C8#$D7#$A6#$D3#$D4' '#$D0#$A6#$D3#$CC#$D1' '#$DA#$C1#$D7#$C5#$D2#$DB#$C1#$CC#$D8#$CE#$CF#$C7#$CF' LF '#$CE#$C5' '#$C4#$CF#$C4#$C1#$A4#$D4#$D8#$D3#$D1'',
    'alpha'#10, ['alpha']);

  WriteLn('OsSplitLines: ', OsIntToStr(Checks), ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB', ',
    OsIntToStr(Failures), ' '#$CE#$C5#$D7#$C4#$C1#$DE'');
  if Failures <> 0 then
    Halt(1);
end.
