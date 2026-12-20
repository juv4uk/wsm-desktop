{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ wsm_komora_fixture: тестові дерева пакетів для "Комори" (самотест і хостовий інструмент). }
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
unit wsm_komora_fixture;

interface

uses
  wsm_komora_types, wsm_komora_build;

function Pseudo(Seed, N: Integer): AnsiString;
function Rep(C: Char; N: Integer): AnsiString;
function BuildFirstTree: TKbNode;
function BuildSmallTree(N: Integer): TKbNode;

implementation

uses
  SysUtils;

function Pseudo(Seed, N: Integer): AnsiString;
var
  I: Integer;
  X: LongWord;
begin
  SetLength(Result, N);
  X := LongWord(Seed) * 2654435761 + 12345;
  for I := 1 to N do
  begin
    X := X * 1664525 + 1013904223;
    Result[I] := Chr(X shr 24);
  end;
end;

function Rep(C: Char; N: Integer): AnsiString;
begin
  SetLength(Result, N);
  if N > 0 then FillChar(Result[1], N, Ord(C));
end;

function BuildFirstTree: TKbNode;
var
  R, D: TKbNode;
  Koi8Name: RawByteString;
begin
  R := TKbNode.Create(KmKindDir, '');
  D := R.AddDir('bin');
  D.AddFile('run', Pseudo(1, 5000), True);
  D.AddFile('hello', 'echo hi', True);
  R.AddFile('README', 'readme text', False);
  R.AddFile('empty', '', False);
  R.AddSymlink('link', 'bin/run');
  R.AddFile('inline-max', Rep('a', KmMaxInlineBytes), False);
  R.AddFile('merkle-min', Rep('b', KmMaxInlineBytes + 1), False);
  R.AddFile('one-block', Pseudo(2, 4096), False);
  R.AddFile('two-blocks', Pseudo(3, 4097), False);
  R.AddFile('Z', 'Z', False);
  R.AddFile('a', 'a', False);
  R.AddFile('a b', 'a b', False);
  R.AddFile('ab', 'ab', False);
  { Format names are bytes. Build KOI8-U as bytes; do not pass through character encoding. }
  SetLength(Koi8Name, 4);
  PByte(@Koi8Name[1])^ := $F4;
  PByte(@Koi8Name[2])^ := $C1;
  PByte(@Koi8Name[3])^ := $CA;
  PByte(@Koi8Name[4])^ := $CC;
  R.AddFile(Koi8Name, 'koi8u-name', False);
  R.AddDir('sub').AddDir('deep').AddDir('er').AddFile('file', 'deep', False);
  Result := R;
end;

function BuildSmallTree(N: Integer): TKbNode;
var
  R: TKbNode;
begin
  R := TKbNode.Create(KmKindDir, '');
  R.AddFile('f' + IntToStr(N), 'content ' + IntToStr(N), N mod 2 = 0);
  R.AddDir('d').AddFile('x', Pseudo(N, 100 + N * 37), False);
  Result := R;
end;


end.
