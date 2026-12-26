{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест bazar_dependencies.ReadWhole: відсутній файл, звичайний,
  порожній, завеликий і UTF-8 package.card. Працює лише в тимчасовому каталозі. }
program bazar_dependencies_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, bazar_dependencies, vy_card,
  cwstring, wsm_utf8_locale;

const
  { є і ї ґ Є І Ї Ґ у UTF-8: літери, які найлегше зіпсувати перекодуванням. }
  CardTitle: array[0..15] of Byte =
    ($D1, $94, $D1, $96, $D1, $97, $D2, $91, $D0, $84, $D0, $86, $D0, $87,
     $D2, $90);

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

procedure WriteUtf8PackageCard(const Path: string);
const
  Prefix = 'card=1' + #10 +
           'id=readwhole-test' + #10 +
           'version=1.0' + #10 +
           'title=';
  Suffix = #10 +
           'licence=LicenseRef-VOLNOSTI' + #10 +
           'system=0.1' + #10 +
           'icon=icon.txt' + #10;
var
  F: TFileStream;
  Title: RawByteString;
  I: LongInt;
begin
  SetLength(Title, Length(CardTitle));
  for I := 0 to High(CardTitle) do
    Title[I + 1] := AnsiChar(CardTitle[I]);
  F := TFileStream.Create(Path, fmCreate);
  try
    F.WriteBuffer(Prefix[1], Length(Prefix));
    F.WriteBuffer(Title[1], Length(Title));
    F.WriteBuffer(Suffix[1], Length(Suffix));
  finally
    F.Free;
  end;
end;

procedure TestUtf8PackageCard(const Path: string);
var
  Text, ErrorText: string;
  Card: TCard;
  TitleStart, I: LongInt;
  SameBytes: Boolean;
begin
  WriteUtf8PackageCard(Path);
  if not ReadWhole(Path, Text) then
  begin
    Check(False, 'UTF-8 package.card зчитується через ReadWhole');
    Exit;
  end;

  TitleStart := Length('card=1' + #10 +
    'id=readwhole-test' + #10 + 'version=1.0' + #10 + 'title=') + 1;
  SameBytes := TitleStart + High(CardTitle) <= Length(Text);
  if SameBytes then
    for I := 0 to High(CardTitle) do
      if Ord(Text[TitleStart + I]) <> CardTitle[I] then
        SameBytes := False;
  Check(SameBytes, 'ReadWhole повертає точні UTF-8 байти package.card');

  if not CardParse(Text, Card, ErrorText) then
  begin
    WriteLn('CardParse: ', ErrorText);
    Check(False, 'CardParse приймає package.card з українським title');
    Exit;
  end;

  SameBytes := Length(Card.Title) = Length(CardTitle);
  if SameBytes then
    for I := 0 to High(CardTitle) do
      if Ord(Card.Title[I + 1]) <> CardTitle[I] then
        SameBytes := False;
  Check(SameBytes, 'CardParse не перекодовує title');
end;

var
  Dir, Missing, Small, Empty, Huge, CardPath: string;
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
  Check(not R, 'відсутній файл -> False');
  Check(Text = '', 'відсутній файл -> порожній текст');

  { 2. Звичайний файл: True і точний вміст. }
  WriteBytes(Small, 7, 'x');
  R := ReadWhole(Small, Text);
  Check(R, 'звичайний файл -> True');
  Check(Length(Text) = 7, 'прочитано 7 байтів');
  Check(Copy(Text, 1, 1) = 'x', 'вміст збігається');

  { 3. Порожній файл: True і порожній текст. }
  WriteBytes(Empty, 0, 'x');
  R := ReadWhole(Empty, Text);
  Check(R, 'порожній файл -> True');
  Check(Text = '', 'порожній файл -> порожній текст');

  { 4. Завеликий файл: виняток, а не тихе обрізання. }
  WriteBytes(Huge, 1024 * 1024 + 1, 'y');
  Raised := False;
  try
    ReadWhole(Huge, Text);
  except
    on E: Exception do
      Raised := True;
  end;
  Check(Raised, 'файл понад 1 MiB -> виняток');

  CardPath := Dir + PathDelim + 'package.card';
  TestUtf8PackageCard(CardPath);
  if FileExists(CardPath) then DeleteFile(CardPath);

  if FileExists(Small) then DeleteFile(Small);
  if FileExists(Empty) then DeleteFile(Empty);
  if FileExists(Huge) then DeleteFile(Huge);
  RemoveDir(Dir);

  WriteLn('bazar_dependencies selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
