{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест bazar_dependencies.ReadWhole: відсутній файл, звичайний,
  порожній і завеликий. Працює лише в тимчасовому каталозі. }
program bazar_dependencies_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, bazar_dependencies;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function WriteBytes(const Path: string; N: Int64; Fill: Char): Boolean;
var
  F: TFileStream;
  Buf: array[0..1023] of Char;
  Left: Int64;
  Chunk: LongInt;
begin
  Result := False;
  FillChar(Buf, SizeOf(Buf), Ord(Fill));
  F := TFileStream.Create(Path, fmCreate);
  try
    Left := N;
    while Left > 0 do
    begin
      Chunk := SizeOf(Buf);
      if Left < Chunk then
        Chunk := Left;
      F.WriteBuffer(Buf[0], Chunk);
      Dec(Left, Chunk);
    end;
    Result := True;
  finally
    F.Free;
  end;
end;

var
  Dir, Missing, Small, Empty, Huge: string;
  Text: string;
  R: Boolean;
  Raised: Boolean;
begin
  Failures := 0;

  Dir := IncludeTrailingPathDelimiter(GetTempDir(False)) +
         'bazar_deps_' + IntToStr(Random(1000000));
  CreateDir(Dir);
  Missing := Dir + PathDelim + 'немає.json';
  Small := Dir + PathDelim + 'small.json';
  Empty := Dir + PathDelim + 'empty.json';
  Huge := Dir + PathDelim + 'huge.json';

  { 1. Відсутній файл: False і порожній текст, без винятку. }
  Text := 'сміття';
  R := ReadWhole(Missing, Text);
  Check(not R, 'відсутній файл → False');
  Check(Text = '', 'відсутній файл → порожній текст');

  { 2. Звичайний файл: True і точний вміст. }
  WriteBytes(Small, 7, 'x');
  R := ReadWhole(Small, Text);
  Check(R, 'звичайний файл → True');
  Check(Length(Text) = 7, 'прочитано 7 байтів');
  Check(Copy(Text, 1, 1) = 'x', 'вміст збігається');

  { 3. Порожній файл: True і порожній текст. }
  WriteBytes(Empty, 0, 'x');
  R := ReadWhole(Empty, Text);
  Check(R, 'порожній файл → True');
  Check(Text = '', 'порожній файл → порожній текст');

  { 4. Завеликий файл: виняток, а не тихе обрізання. }
  WriteBytes(Huge, 1024 * 1024 + 1, 'y');
  Raised := False;
  try
    ReadWhole(Huge, Text);
  except
    on E: Exception do
      Raised := True;
  end;
  Check(Raised, 'файл понад 1 MiB → виняток');

  if FileExists(Small) then DeleteFile(Small);
  if FileExists(Empty) then DeleteFile(Empty);
  if FileExists(Huge) then DeleteFile(Huge);
  RemoveDir(Dir);

  WriteLn('bazar_dependencies selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
