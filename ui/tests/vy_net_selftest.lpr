{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка чистих функц╕й стану мереж╕.
  Не потребу╓ Linux, LCL, файлово╖ системи чи мережевого п╕дключення.
}
program vy_net_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_net;

var
  Checks, Failures: LongInt;

{ Пор╕вняння побайтово: обидва боки - KOI8-U. Параметр UTF8String тут
  змушував комп╕лятор перекодувати оч╕куваний л╕терал у UTF-8, ╕
  п╕дписи переставали зб╕гатися. }
function SameUtf8Bytes(const Actual: string; const Expected: string): Boolean;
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
    WriteLn('гаразд: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('ПОМИЛКА: ', Name);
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
  Check('ун╕кальн╕ локальн╕ IPv4 без loopback ╕ повтор╕в',
    (Count = 2) and (Addrs[0] = '192.0.2.10') and
    (Addrs[1] = '198.51.100.20'));

  { Повторний виклик не повинен залишати попередн╕ адреси в невикористаних слотах. }
  Addrs[7] := 'stale';
  Count := NetParseFibTrie('|-- 203.0.113.7' + LineEnding +
    ' /32 host LOCAL', Addrs);
  Check('повторний розб╕р очища╓ невикористан╕ стар╕ слоти',
    (Count = 1) and (Addrs[0] = '203.0.113.7') and
    (Addrs[1] = '') and (Addrs[7] = ''));

  Count := NetParseFibTrie(
    '|-- 192.0.2.1' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 198.51.100.2' + LineEnding +
    ' /32 host LOCAL' + LineEnding,
    Small);
  Check('результат обмежено м╕стк╕стю вих╕дного буфера',
    (Count = 1) and (Small[0] = '192.0.2.1'));

  SetLength(Empty, 0);
  Count := NetParseFibTrie(
    '|-- 192.0.2.1' + LineEnding + ' /32 host LOCAL',
    Empty);
  Check('нульова м╕стк╕сть вих╕дного буфера безпечна', Count = 0);

  Addrs[0] := 'stale';
  Addrs[7] := 'stale';
  Count := NetParseFibTrie('', Addrs);
  Check('порожн╕й вх╕д очища╓ весь вих╕дний буфер',
    (Count = 0) and (Addrs[0] = '') and (Addrs[7] = ''));

  Count := NetParseFibTrie(
    ' /32 host LOCAL' + LineEnding +
    '|-- ' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 203.0.113.8' + LineEnding +
    ' /33 host LOCAL' + LineEnding +
    '|-- 203.0.113.9' + LineEnding,
    Addrs);
  Check('об╕рван╕ та хибн╕ записи ╕гноруються', Count = 0);
end;

procedure TestPresentation;
var
  I: TNetIface;
begin
  Check('стан up ма╓ укра╖нський п╕дпис', SameUtf8Bytes(NetStateName('up'), 'працю╓'));
  Check('стан down ма╓ укра╖нський п╕дпис', SameUtf8Bytes(NetStateName('down'), 'вимкнено'));
  Check('нев╕домий ╕ порожн╕й стани не вгадуються',
    SameUtf8Bytes(NetStateName('unknown'), 'нев╕домо') and
    SameUtf8Bytes(NetStateName(''), 'нев╕домо'));

  FillChar(I, SizeOf(I), 0);
  I.Name := 'eth0';
  I.State := 'up';
  I.Mac := '52:54:00:12:34:56';
  Check('рядок ╕нтерфейсу м╕стить ╕м''я, стан ╕ MAC',
    SameUtf8Bytes(NetIfaceLine(I), 'eth0  працю╓  52:54:00:12:34:56'));

  I.Mac := '';
  Check('рядок без MAC не ма╓ зайвого розд╕лювача',
    SameUtf8Bytes(NetIfaceLine(I), 'eth0  працю╓'));
end;

begin
  { Внутр╕шн╕й текст самотесту - KOI8-U (л╕терали CP21866). Локаль ранера да╓
    CP_NONE, ╕ рядки, з╕бран╕ в рантайм╕, перекодовувались ╕накше за л╕терали.
    Ф╕ксу╓мо стор╕нку явно, щоб п╕дписи зб╕галися побайтово. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  TestFibTrie;
  TestPresentation;
  if Failures = 0 then
  begin
    WriteLn('VY_NET_SELFTEST_OK (', Checks, ' перев╕рок)');
    Halt(0);
  end;
  WriteLn('VY_NET_SELFTEST_FAIL: ', Failures, ' ╕з ', Checks);
  Halt(1);
end.
