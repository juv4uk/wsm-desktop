{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Стан мережі для вікна "Налаштування -> Мережа" (ADR 0019). Тільки читання: система нічого не
  змінює в мережі, лише показує, що бачить ядро. Джерела: `/sys/class/net/<ім'я>/operstate` і
  `address`, `/proc/net/fib_trie` (локальні адреси IPv4). Розбір тексту винесено в чисті функції,
  щоб перевіряти їх без Linux.
}
unit vy_net;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  NetMax = 8;
  { Типові теки ядра. Доти вони були типовими значеннями параметрів NetRead,
    а в FPC mode типових значень немає (#3413). }
  NetSysDir = '/sys/class/net';
  NetFibFile = '/proc/net/fib_trie';

type
  TNetIface = record
    Name: string[15];
    State: string[15];    { up, down, unknown, ... як у ядра }
    Mac: string[17];
  end;

  TNetInfo = record
    Count: LongInt;
    Iface: array[0..NetMax - 1] of TNetIface;
    AddrCount: LongInt;
    Addr: array[0..NetMax - 1] of string[15];
  end;

{ Локальні адреси IPv4 з тексту fib_trie (без 127.*), без повторів; повертає їх кількість. }
function NetParseFibTrie(const Text: string; var Addrs: array of string): LongInt;
{ Українська назва стану ядра: up -> "працює", down -> "вимкнено", решта -> "невідомо". }
function NetStateName(const State: string): string;
{ Один рядок списку: "eth0  працює  52:54:00:12:34:56". }
function NetIfaceLine(const I: TNetIface): string;
{ Читає стан з /sys і /proc. Без Linux (немає каталогів) повертає порожній результат. }
procedure NetRead(var Info: TNetInfo; const SysDir, FibFile: string);

implementation

uses
  SysUtils, Classes;

function NetParseFibTrie(const Text: string; var Addrs: array of string): LongInt;
var
  L: TStringList;
  I, J: LongInt;
  S, Last: string;
  Dup: Boolean;
begin
  for I := Low(Addrs) to High(Addrs) do
    Addrs[I] := '';
  NetParseFibTrie := 0;
  Last := '';
  { Без try..finally: у FPC mode винятків немає (#3413), тож список
    звільняється просто в кінці. }
  L := TStringList.Create;
  L.Text := Text;
  for I := 0 to L.Count - 1 do
  begin
    S := Trim(L[I]);
    if Copy(S, 1, 4) = '|-- ' then
      Last := Trim(Copy(S, 5, Length(S)))
    else if (Pos('/32 host LOCAL', S) > 0) and (Last <> '') then
    begin
      Dup := False;
      for J := 0 to NetParseFibTrie - 1 do
        if Addrs[J] = Last then
          Dup := True;
      if (not Dup) and (Copy(Last, 1, 4) <> '127.') and (NetParseFibTrie <= High(Addrs)) then
      begin
        Addrs[NetParseFibTrie] := Last;
        Inc(NetParseFibTrie);
      end;
    end;
  end;
  L.Free;
end;

function NetStateName(const State: string): string;
begin
  if State = 'up' then
    NetStateName := 'працює'
  else if State = 'down' then
    NetStateName := 'вимкнено'
  else
    NetStateName := 'невідомо';
end;

function NetIfaceLine(const I: TNetIface): string;
begin
  NetIfaceLine := string(I.Name) + '  ' + NetStateName(I.State);
  if I.Mac <> '' then
    NetIfaceLine := NetIfaceLine + '  ' + string(I.Mac);
end;

function ReadFirstLine(const Path: string): string;
var
  F: TextFile;
begin
  ReadFirstLine := '';
  Assign(F, Path);
  {$I-}
  Reset(F);
  {$I+}
  if IOResult <> 0 then
    Exit;
  {$I-}
  ReadLn(F, ReadFirstLine);
  {$I+}
  if IOResult <> 0 then
    ReadFirstLine := '';
  Close(F);
  ReadFirstLine := Trim(ReadFirstLine);
end;

{ Цілий файл як текст. Читання класичне, з IOResult: у FPC mode try..except
  немає (#3413), а невідкритий файл і далі дає порожній рядок, як раніше.
  Кожен рядок завершується LineEnding - так само, як TStringList.Text. }
function ReadWhole(const Path: string): string;
var
  F: TextFile;
  Line: string;
begin
  ReadWhole := '';
  if not FileExists(Path) then
    Exit;
  Assign(F, Path);
  {$I-}
  Reset(F);
  {$I+}
  if IOResult <> 0 then
    Exit;
  while not Eof(F) do
  begin
    {$I-}
    ReadLn(F, Line);
    {$I+}
    if IOResult <> 0 then
      Break;
    ReadWhole := ReadWhole + Line + LineEnding;
  end;
  Close(F);
end;

procedure NetRead(var Info: TNetInfo; const SysDir, FibFile: string);
var
  SR: TSearchRec;
  Dir: string;
  A: array[0..NetMax - 1] of string;
  K: LongInt;
begin
  FillChar(Info, SizeOf(Info), 0);
  Dir := IncludeTrailingPathDelimiter(SysDir);
  if FindFirst(Dir + '*', faAnyFile, SR) = 0 then
  begin
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') and (SR.Name <> 'lo') and (Info.Count < NetMax) then
      begin
        Info.Iface[Info.Count].Name := Copy(SR.Name, 1, 15);
        Info.Iface[Info.Count].State := Copy(ReadFirstLine(Dir + SR.Name + '/operstate'), 1, 15);
        Info.Iface[Info.Count].Mac := Copy(ReadFirstLine(Dir + SR.Name + '/address'), 1, 17);
        Inc(Info.Count);
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
  Info.AddrCount := NetParseFibTrie(ReadWhole(FibFile), A);
  for K := 0 to Info.AddrCount - 1 do
    Info.Addr[K] := Copy(A[K], 1, 15);
end;

end.
