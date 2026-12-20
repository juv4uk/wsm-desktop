{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка чистих функцій стану мережі.
  Не потребує Linux, LCL, файлової системи чи мережевого підключення.
}
program vy_net_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_net;

var
  Checks, Failures: LongInt;

{ Порівняння побайтово: обидва боки - KOI8-U. Параметр UTF8String тут
  змушував компілятор перекодувати очікуваний літерал у UTF-8, і
  підписи переставали збігатися. }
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
  Check('унікальні локальні IPv4 без loopback і повторів',
    (Count = 2) and (Addrs[0] = '192.0.2.10') and
    (Addrs[1] = '198.51.100.20'));

  { Повторний виклик не повинен залишати попередні адреси в невикористаних слотах. }
  Addrs[7] := 'stale';
  Count := NetParseFibTrie('|-- 203.0.113.7' + LineEnding +
    ' /32 host LOCAL', Addrs);
  Check('повторний розбір очищає невикористані старі слоти',
    (Count = 1) and (Addrs[0] = '203.0.113.7') and
    (Addrs[1] = '') and (Addrs[7] = ''));

  Count := NetParseFibTrie(
    '|-- 192.0.2.1' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 198.51.100.2' + LineEnding +
    ' /32 host LOCAL' + LineEnding,
    Small);
  Check('результат обмежено місткістю вихідного буфера',
    (Count = 1) and (Small[0] = '192.0.2.1'));

  SetLength(Empty, 0);
  Count := NetParseFibTrie(
    '|-- 192.0.2.1' + LineEnding + ' /32 host LOCAL',
    Empty);
  Check('нульова місткість вихідного буфера безпечна', Count = 0);

  Addrs[0] := 'stale';
  Addrs[7] := 'stale';
  Count := NetParseFibTrie('', Addrs);
  Check('порожній вхід очищає весь вихідний буфер',
    (Count = 0) and (Addrs[0] = '') and (Addrs[7] = ''));

  Count := NetParseFibTrie(
    ' /32 host LOCAL' + LineEnding +
    '|-- ' + LineEnding +
    ' /32 host LOCAL' + LineEnding +
    '|-- 203.0.113.8' + LineEnding +
    ' /33 host LOCAL' + LineEnding +
    '|-- 203.0.113.9' + LineEnding,
    Addrs);
  Check('обірвані та хибні записи ігноруються', Count = 0);
end;

procedure TestPresentation;
var
  I: TNetIface;
begin
  Check('стан up має український підпис', SameUtf8Bytes(NetStateName('up'), 'працює'));
  Check('стан down має український підпис', SameUtf8Bytes(NetStateName('down'), 'вимкнено'));
  Check('невідомий і порожній стани не вгадуються',
    SameUtf8Bytes(NetStateName('unknown'), 'невідомо') and
    SameUtf8Bytes(NetStateName(''), 'невідомо'));

  FillChar(I, SizeOf(I), 0);
  I.Name := 'eth0';
  I.State := 'up';
  I.Mac := '52:54:00:12:34:56';
  Check('рядок інтерфейсу містить ім''я, стан і MAC',
    SameUtf8Bytes(NetIfaceLine(I), 'eth0  працює  52:54:00:12:34:56'));

  I.Mac := '';
  Check('рядок без MAC не має зайвого розділювача',
    SameUtf8Bytes(NetIfaceLine(I), 'eth0  працює'));
end;

begin
  { ÷нутрішній текст самотесту - KOI8-U (літерали CP21866). Локаль ранера дає
    CP_NONE, і рядки, зібрані в рантаймі, перекодовувались інакше за літерали.
    Фіксуємо сторінку явно, щоб підписи збігалися побайтово. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  TestFibTrie;
  TestPresentation;
  if Failures = 0 then
  begin
    WriteLn('VY_NET_SELFTEST_OK (', Checks, ' перевірок)');
    Halt(0);
  end;
  WriteLn('VY_NET_SELFTEST_FAIL: ', Failures, ' із ', Checks);
  Halt(1);
end.
