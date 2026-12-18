{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Стан мереж╕ для в╕кна "Налаштування -> Мережа" (ADR 0019). Т╕льки читання: система н╕чого не
  зм╕ню╓ в мереж╕, лише показу╓, що бачить ядро. Джерела: `/sys/class/net/<╕м'я>/operstate` ╕
  `address`, `/proc/net/fib_trie` (локальн╕ адреси IPv4). Розб╕р тексту винесено в чист╕ функц╕╖,
  щоб перев╕ряти ╖х без Linux.
}
unit vy_net;

{$mode objfpc}{$H+}{$codepage UTF8}

interface

const
  NetMax = 8;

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

{ Локальн╕ адреси IPv4 з тексту fib_trie (без 127.*), без повтор╕в; поверта╓ ╖х к╕льк╕сть. }
function NetParseFibTrie(const Text: string; out Addrs: array of string): LongInt;
{ Укра╖нська назва стану ядра: up -> "працю╓", down -> "вимкнено", решта -> "нев╕домо". }
function NetStateName(const State: string): string;
{ Один рядок списку: "eth0  працю╓  52:54:00:12:34:56". }
function NetIfaceLine(const I: TNetIface): string;
{ Чита╓ стан з /sys ╕ /proc. Без Linux (нема╓ каталог╕в) поверта╓ порожн╕й результат. }
procedure NetRead(out Info: TNetInfo; const SysDir: string = '/sys/class/net';
  const FibFile: string = '/proc/net/fib_trie');

implementation

uses
  SysUtils, Classes;

function NetParseFibTrie(const Text: string; out Addrs: array of string): LongInt;
var
  L: TStringList;
  I, J: LongInt;
  S, Last: string;
  Dup: Boolean;
begin
  for I := Low(Addrs) to High(Addrs) do
    Addrs[I] := '';
  Result := 0;
  Last := '';
  L := TStringList.Create;
  try
    L.Text := Text;
    for I := 0 to L.Count - 1 do
    begin
      S := Trim(L[I]);
      if Copy(S, 1, 4) = '|-- ' then
        Last := Trim(Copy(S, 5, Length(S)))
      else if (Pos('/32 host LOCAL', S) > 0) and (Last <> '') then
      begin
        Dup := False;
        for J := 0 to Result - 1 do
          if Addrs[J] = Last then
            Dup := True;
        if (not Dup) and (Copy(Last, 1, 4) <> '127.') and (Result <= High(Addrs)) then
        begin
          Addrs[Result] := Last;
          Inc(Result);
        end;
      end;
    end;
  finally
    L.Free;
  end;
end;

function NetStateName(const State: string): string;
begin
  if State = 'up' then
    Result := #$D0#$D2#$C1#$C3#$C0#$A4''
  else if State = 'down' then
    Result := #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF''
  else
    Result := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF'';
end;

function NetIfaceLine(const I: TNetIface): string;
begin
  Result := string(I.Name) + '  ' + NetStateName(I.State);
  if I.Mac <> '' then
    Result := Result + '  ' + string(I.Mac);
end;

function ReadFirstLine(const Path: string): string;
var
  F: TextFile;
begin
  Result := '';
  AssignFile(F, Path);
  {$I-}
  Reset(F);
  {$I+}
  if IOResult <> 0 then
    Exit;
  {$I-}
  ReadLn(F, Result);
  {$I+}
  if IOResult <> 0 then
    Result := '';
  CloseFile(F);
  Result := Trim(Result);
end;

function ReadWhole(const Path: string): string;
var
  L: TStringList;
begin
  Result := '';
  if not FileExists(Path) then
    Exit;
  L := TStringList.Create;
  try
    try
      L.LoadFromFile(Path);
      Result := L.Text;
    except
      Result := '';
    end;
  finally
    L.Free;
  end;
end;

procedure NetRead(out Info: TNetInfo; const SysDir, FibFile: string);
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
