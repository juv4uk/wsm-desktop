{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ wsm_komora_fixture: тестові дерева пакетів для "Комори" (самотест і хостовий інструмент). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit wsm_komora_fixture;

interface

uses
  wsm_komora_types, wsm_komora_build;

function Pseudo(Seed, N: LongInt): AnsiString;
function Rep(C: Char; N: LongInt): AnsiString;
function BuildFirstTree: PKbNode;
function BuildSmallTree(N: LongInt): PKbNode;

implementation

uses
  SysUtils;

function Pseudo(Seed, N: LongInt): AnsiString;
var
  I: LongInt;
  X: LongWord;
begin
  SetLength(Pseudo, N);
  X := LongWord(Seed) * 2654435761 + 12345;
  for I := 1 to N do
  begin
    X := X * 1664525 + 1013904223;
    Pseudo[I] := Chr(X shr 24);
  end;
end;

function Rep(C: Char; N: LongInt): AnsiString;
begin
  SetLength(Rep, N);
  if N > 0 then FillChar(Rep[1], N, Ord(C));
end;

function BuildFirstTree: PKbNode;
var
  R, D: PKbNode;
  Koi8Name: RawByteString;
begin
  R := KbNodeNew(KmKindDir, '');
  D := R^.AddDir('bin');
  D^.AddFile('run', Pseudo(1, 5000), True);
  D^.AddFile('hello', 'echo hi', True);
  R^.AddFile('README', 'readme text', False);
  R^.AddFile('empty', '', False);
  R^.AddSymlink('link', 'bin/run');
  R^.AddFile('inline-max', Rep('a', KmMaxInlineBytes), False);
  R^.AddFile('merkle-min', Rep('b', KmMaxInlineBytes + 1), False);
  R^.AddFile('one-block', Pseudo(2, 4096), False);
  R^.AddFile('two-blocks', Pseudo(3, 4097), False);
  R^.AddFile('Z', 'Z', False);
  R^.AddFile('a', 'a', False);
  R^.AddFile('a b', 'a b', False);
  R^.AddFile('ab', 'ab', False);
  { Format names are bytes. Build KOI8-U as bytes; do not pass through character encoding. }
  SetLength(Koi8Name, 4);
  PByte(@Koi8Name[1])^ := $F4;
  PByte(@Koi8Name[2])^ := $C1;
  PByte(@Koi8Name[3])^ := $CA;
  PByte(@Koi8Name[4])^ := $CC;
  R^.AddFile(Koi8Name, 'koi8u-name', False);
  R^.AddDir('sub')^.AddDir('deep')^.AddDir('er')^.AddFile('file', 'deep', False);
  BuildFirstTree := R;
end;

function BuildSmallTree(N: LongInt): PKbNode;
var
  R: PKbNode;
begin
  R := KbNodeNew(KmKindDir, '');
  R^.AddFile('f' + IntToStr(N), 'content ' + IntToStr(N), N mod 2 = 0);
  R^.AddDir('d')^.AddFile('x', Pseudo(N, 100 + N * 37), False);
  BuildSmallTree := R;
end;


end.
