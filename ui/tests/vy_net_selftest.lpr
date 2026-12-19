{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������צ��� ������ ����æ� ����� ����֦.
  �� ������դ Linux, LCL, ������ϧ ������� �� ���������� Ц���������.
}
program vy_net_selftest;

{$mode objfpc}{$H+}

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
    WriteLn('������: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('�������: ', Name);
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
  Check('�Φ����Φ ������Φ IPv4 ��� loopback � �����Ҧ�',
    (Count = 2) and (Addrs[0] = '192.0.2.10') and
    (Addrs[1] = '198.51.100.20'));

  { ��������� ������ �� ������� �������� �������Φ ������ � �������������� ������. }
  Addrs[7] := 'stale';
  Count := NetParseFibTrie('|-- 203.0.113.7' + LineEnding +
    ' /32 host LOCAL', Addrs);
  Check('��������� ���¦� ������ �����������Φ ���Ҧ �����',
    (Count = 1) and (Addrs[0] = '203.0.113.7') and
    (Addrs[1] = '') and (Addrs[7] = ''));

  Count := NetParseFibTrie(
    '|-- 192.0.2.1' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 198.51.100.2' + LineEnding +
    ' /32 host LOCAL' + LineEnding,
    Small);
  Check('��������� �������� ͦ��˦��� ��Ȧ����� ������',
    (Count = 1) and (Small[0] = '192.0.2.1'));

  SetLength(Empty, 0);
  Count := NetParseFibTrie(
    '|-- 192.0.2.1' + LineEnding + ' /32 host LOCAL',
    Empty);
  Check('������� ͦ��˦��� ��Ȧ����� ������ ��������', Count = 0);

  Addrs[0] := 'stale';
  Addrs[7] := 'stale';
  Count := NetParseFibTrie('', Addrs);
  Check('�����Φ� �Ȧ� ������ ���� ��Ȧ���� �����',
    (Count = 0) and (Addrs[0] = '') and (Addrs[7] = ''));

  Count := NetParseFibTrie(
    ' /32 host LOCAL' + LineEnding +
    '|-- ' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 203.0.113.8' + LineEnding +
    ' /33 host LOCAL' + LineEnding +
    '|-- 203.0.113.9' + LineEnding,
    Addrs);
  Check('�¦���Φ �� ���Φ ������ �����������', Count = 0);
end;

procedure TestPresentation;
var
  I: TNetIface;
begin
  Check('���� up ��� ����������� Ц����', SameUtf8Bytes(NetStateName('up'), UTF8String('������')));
  Check('���� down ��� ����������� Ц����', SameUtf8Bytes(NetStateName('down'), UTF8String('��������')));
  Check('��צ����� � �����Φ� ����� �� ����������',
    SameUtf8Bytes(NetStateName('unknown'), UTF8String('��צ����')) and
    SameUtf8Bytes(NetStateName(''), UTF8String('��צ����')));

  FillChar(I, SizeOf(I), 0);
  I.Name := 'eth0';
  I.State := 'up';
  I.Mac := '52:54:00:12:34:56';
  Check('����� ���������� ͦ����� ��~�, ���� � MAC',
    SameUtf8Bytes(NetIfaceLine(I), UTF8String('eth0  ������  52:54:00:12:34:56')));

  I.Mac := '';
  Check('����� ��� MAC �� ��� ������� ���Ħ������',
    SameUtf8Bytes(NetIfaceLine(I), UTF8String('eth0  ������')));
end;

begin
  TestFibTrie;
  TestPresentation;
  if Failures = 0 then
  begin
    WriteLn('VY_NET_SELFTEST_OK (', Checks, ' ����צ���)');
    Halt(0);
  end;
  WriteLn('VY_NET_SELFTEST_FAIL: ', Failures, ' �� ', Checks);
  Halt(1);
end.
