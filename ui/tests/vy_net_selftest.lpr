{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка чистих функц╕й стану мереж╕.
  Не потребу╓ Linux, LCL, файлово╖ системи чи мережевого п╕дключення.
}
program vy_net_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_net;

var
  Checks, Failures: LongInt;

function SameUtf8Bytes(const Actual: string; const Expected: UTF8String): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if Length(Actual) <> Length(Expected) then
    Exit;
  for I := 1 to Length(Actual) do
    if Ord(Actual[I]) <> Ord(Expected[I]) then
      Exit;
  Result := True;
end;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn(#$C7#$C1#$D2#$C1#$DA#$C4': ', Name)
  else
  begin
    Inc(Failures);
    WriteLn(#$F0#$EF#$ED#$E9#$EC#$EB#$E1': ', Name);
  end;
end;

procedure TestFibTrie;
var
  Addrs: array[0..7] of string;
  Small: array[0..0] of string;
  Empty: array of string;
  Count: LongInt;
begin
  Count := NetParseFibTrie(
    '|-- 192.0.2.10' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 127.0.0.1' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 198.51.100.20' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 192.0.2.10' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 203.0.113.40' + LineEnding +
    ' /24 host UNICAST' + LineEnding,
    Addrs);
  Check(#$D5#$CE#$A6#$CB#$C1#$CC#$D8#$CE#$A6' '#$CC#$CF#$CB#$C1#$CC#$D8#$CE#$A6' IPv4 '#$C2#$C5#$DA' loopback '#$A6' '#$D0#$CF#$D7#$D4#$CF#$D2#$A6#$D7'',
    (Count = 2) and (Addrs[0] = '192.0.2.10') and
    (Addrs[1] = '198.51.100.20'));

  { Повторний виклик не повинен залишати попередн╕ адреси в невикористаних слотах. }
  Addrs[7] := 'stale';
  Count := NetParseFibTrie('|-- 203.0.113.7' + LineEnding +
    ' /32 host LOCAL', Addrs);
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' '#$D2#$CF#$DA#$C2#$A6#$D2' '#$CF#$DE#$C9#$DD#$C1#$A4' '#$CE#$C5#$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$A6' '#$D3#$D4#$C1#$D2#$A6' '#$D3#$CC#$CF#$D4#$C9'',
    (Count = 1) and (Addrs[0] = '203.0.113.7') and
    (Addrs[1] = '') and (Addrs[7] = ''));

  Count := NetParseFibTrie(
    '|-- 192.0.2.1' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 198.51.100.2' + LineEnding +
    ' /32 host LOCAL' + LineEnding,
    Small);
  Check(#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CF' '#$CD#$A6#$D3#$D4#$CB#$A6#$D3#$D4#$C0' '#$D7#$C9#$C8#$A6#$C4#$CE#$CF#$C7#$CF' '#$C2#$D5#$C6#$C5#$D2#$C1'',
    (Count = 1) and (Small[0] = '192.0.2.1'));

  SetLength(Empty, 0);
  Count := NetParseFibTrie(
    '|-- 192.0.2.1' + LineEnding + ' /32 host LOCAL',
    Empty);
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$CD#$A6#$D3#$D4#$CB#$A6#$D3#$D4#$D8' '#$D7#$C9#$C8#$A6#$C4#$CE#$CF#$C7#$CF' '#$C2#$D5#$C6#$C5#$D2#$C1' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$C1'', Count = 0);

  Addrs[0] := 'stale';
  Addrs[7] := 'stale';
  Count := NetParseFibTrie('', Addrs);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D7#$C8#$A6#$C4' '#$CF#$DE#$C9#$DD#$C1#$A4' '#$D7#$C5#$D3#$D8' '#$D7#$C9#$C8#$A6#$C4#$CE#$C9#$CA' '#$C2#$D5#$C6#$C5#$D2'',
    (Count = 0) and (Addrs[0] = '') and (Addrs[7] = ''));

  Count := NetParseFibTrie(
    ' /32 host LOCAL' + LineEnding +
    '|-- ' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 203.0.113.8' + LineEnding +
    ' /33 host LOCAL' + LineEnding +
    '|-- 203.0.113.9' + LineEnding,
    Addrs);
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$A6' '#$D4#$C1' '#$C8#$C9#$C2#$CE#$A6' '#$DA#$C1#$D0#$C9#$D3#$C9' '#$A6#$C7#$CE#$CF#$D2#$D5#$C0#$D4#$D8#$D3#$D1'', Count = 0);
end;

procedure TestPresentation;
var
  I: TNetIface;
begin
  Check(#$D3#$D4#$C1#$CE' up '#$CD#$C1#$A4' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3'', SameUtf8Bytes(NetStateName('up'), UTF8String(#$D0#$D2#$C1#$C3#$C0#$A4'')));
  Check(#$D3#$D4#$C1#$CE' down '#$CD#$C1#$A4' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3'', SameUtf8Bytes(NetStateName('down'), UTF8String(#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'')));
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$A6' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D3#$D4#$C1#$CE#$C9' '#$CE#$C5' '#$D7#$C7#$C1#$C4#$D5#$C0#$D4#$D8#$D3#$D1'',
    SameUtf8Bytes(NetStateName('unknown'), UTF8String(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF'')) and
    SameUtf8Bytes(NetStateName(''), UTF8String(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF'')));

  FillChar(I, SizeOf(I), 0);
  I.Name := 'eth0';
  I.State := 'up';
  I.Mac := '52:54:00:12:34:56';
  Check(#$D2#$D1#$C4#$CF#$CB' '#$A6#$CE#$D4#$C5#$D2#$C6#$C5#$CA#$D3#$D5' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$A6#$CD''''#$D1', '#$D3#$D4#$C1#$CE' '#$A6' MAC',
    SameUtf8Bytes(NetIfaceLine(I), UTF8String('eth0  '#$D0#$D2#$C1#$C3#$C0#$A4'  52:54:00:12:34:56')));

  I.Mac := '';
  Check(#$D2#$D1#$C4#$CF#$CB' '#$C2#$C5#$DA' MAC '#$CE#$C5' '#$CD#$C1#$A4' '#$DA#$C1#$CA#$D7#$CF#$C7#$CF' '#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE#$C1'',
    SameUtf8Bytes(NetIfaceLine(I), UTF8String('eth0  '#$D0#$D2#$C1#$C3#$C0#$A4'')));
end;

begin
  TestFibTrie;
  TestPresentation;
  if Failures = 0 then
  begin
    WriteLn('VY_NET_SELFTEST_OK (', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB')');
    Halt(0);
  end;
  WriteLn('VY_NET_SELFTEST_FAIL: ', Failures, ' '#$A6#$DA' ', Checks);
  Halt(1);
end.
