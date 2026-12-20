{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест bazar_dependencies.ReadWhole: в╕дсутн╕й файл, звичайний,
  порожн╕й, завеликий ╕ KOI8-U package.card. Працю╓ лише в тимчасовому каталоз╕. }
program bazar_dependencies_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, bazar_dependencies, vy_card,
  fpwidestring, cpkoi8_u;

type
  TKoi8UString = type AnsiString(21866);

const
  Koi8uCodePage = 21866;
  Koi8uBytes: array[0..7] of Byte =
    ($A4, $A6, $A7, $AD, $B4, $B6, $B7, $BD);
  Koi8uCodePoints: array[0..7] of Word =
    ($0454, $0456, $0457, $0491, $0404, $0406, $0407, $0490);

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

procedure WriteKoi8uPackageCard(const Path: string);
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
  KoiTitle: TKoi8UString;
  I: LongInt;
begin
  SetLength(KoiTitle, Length(Koi8uBytes));
  for I := 0 to High(Koi8uBytes) do
    KoiTitle[I + 1] := AnsiChar(Koi8uBytes[I]);
  F := TFileStream.Create(Path, fmCreate);
  try
    F.WriteBuffer(Prefix[1], Length(Prefix));
    F.WriteBuffer(KoiTitle[1], Length(KoiTitle));
    F.WriteBuffer(Suffix[1], Length(Suffix));
  finally
    F.Free;
  end;
end;

procedure TestKoi8uPackageCard(const Path: string);
var
  Text: string;
  Card: TCard;
  ErrorText: string;
  KoiTitle, RoundTrip: TKoi8UString;
  UnicodeTitle: UnicodeString;
  Parsed, ReadOk, SameBytes: Boolean;
  TitleStart, I: LongInt;
begin
  { Use the stock FPC mapping and manager, not a project-owned table. }
  SetMultiByteConversionCodePage(Koi8uCodePage);
  WriteKoi8uPackageCard(Path);

  ReadOk := ReadWhole(Path, Text);
  Check(ReadOk, 'KOI8-U package.card зчиту╓ться через ReadWhole');
  if not ReadOk then
    Exit;

  TitleStart := Length('card=1' + #10 +
    'id=readwhole-test' + #10 + 'version=1.0' + #10 + 'title=') + 1;
  SameBytes := TitleStart + High(Koi8uBytes) <= Length(Text);
  if SameBytes then
    for I := 0 to High(Koi8uBytes) do
      if Ord(Text[TitleStart + I]) <> Koi8uBytes[I] then
        SameBytes := False;
  Check(SameBytes, 'ReadWhole поверта╓ точн╕ KOI8-U байти package.card');

  Parsed := CardParse(Text, Card, ErrorText);
  if not Parsed then
    WriteLn('CardParse: ', ErrorText);
  Check(Parsed, 'CardParse прийма╓ package.card з KOI8-U title');
  if not Parsed then
    Exit;

  { ReadWhole and CardParse must preserve the exact byte sequence. }
  Check(Length(Card.Title) = Length(Koi8uBytes),
    'title збер╕га╓ довжину KOI8-U в байтах');
  SameBytes := Length(Card.Title) = Length(Koi8uBytes);
  if SameBytes then
    for I := 0 to High(Koi8uBytes) do
      if Ord(Card.Title[I + 1]) <> Koi8uBytes[I] then
        SameBytes := False;
  Check(SameBytes, 'ReadWhole/CardParse не перекодовують байти A4/A6/A7/AD ╕ B4/B6/B7/BD');

  { Label the already-read bytes with the explicit FPC code page, then use
    fpwidestring + cpkoi8_u for the only Unicode conversion in this test. }
  SetLength(KoiTitle, Length(Card.Title));
  if Length(Card.Title) > 0 then
    Move(Card.Title[1], KoiTitle[1], Length(Card.Title));
  Check(StringCodePage(KoiTitle) = Koi8uCodePage,
    'тип KOI8-U ма╓ CP21866');

  UnicodeTitle := UnicodeString(KoiTitle);
  Check(Length(UnicodeTitle) = Length(Koi8uCodePoints),
    'штатний FPC RTL декоду╓ вс╕ контрольн╕ л╕тери');
  if Length(UnicodeTitle) = Length(Koi8uCodePoints) then
    for I := 0 to High(Koi8uCodePoints) do
      Check(Ord(UnicodeTitle[I + 1]) = Koi8uCodePoints[I],
        'FPC KOI8-U code point для байта ' + IntToStr(Koi8uBytes[I]));

  { The reverse boundary must restore the exact source bytes. }
  RoundTrip := UnicodeTitle;
  Check(StringCodePage(RoundTrip) = Koi8uCodePage,
    'зворотне перетворення ма╓ CP21866');
  SameBytes := Length(RoundTrip) = Length(Koi8uBytes);
  if SameBytes then
    for I := 0 to High(Koi8uBytes) do
      if Ord(RoundTrip[I + 1]) <> Koi8uBytes[I] then
        SameBytes := False;
  Check(SameBytes, 'FPC Unicode round-trip поверта╓ точн╕ байти package.card');
end;

var
  Dir, Missing, Small, Empty, Huge, KoiCard: string;
  Text: string;
  R: Boolean;
  Raised: Boolean;
begin
  Failures := 0;

  Dir := IncludeTrailingPathDelimiter(GetTempDir(False)) +
         'bazar_deps_' + IntToStr(Random(1000000));
  CreateDir(Dir);
  Missing := Dir + PathDelim + 'нема╓.json';
  Small := Dir + PathDelim + 'small.json';
  Empty := Dir + PathDelim + 'empty.json';
  Huge := Dir + PathDelim + 'huge.json';

  { 1. В╕дсутн╕й файл: False ╕ порожн╕й текст, без винятку. }
  Text := 'см╕ття';
  R := ReadWhole(Missing, Text);
  Check(not R, 'в╕дсутн╕й файл -> False');
  Check(Text = '', 'в╕дсутн╕й файл -> порожн╕й текст');

  { 2. Звичайний файл: True ╕ точний вм╕ст. }
  WriteBytes(Small, 7, 'x');
  R := ReadWhole(Small, Text);
  Check(R, 'звичайний файл -> True');
  Check(Length(Text) = 7, 'прочитано 7 байт╕в');
  Check(Copy(Text, 1, 1) = 'x', 'вм╕ст зб╕га╓ться');

  { 3. Порожн╕й файл: True ╕ порожн╕й текст. }
  WriteBytes(Empty, 0, 'x');
  R := ReadWhole(Empty, Text);
  Check(R, 'порожн╕й файл -> True');
  Check(Text = '', 'порожн╕й файл -> порожн╕й текст');

  { 4. Завеликий файл: виняток, а не тихе обр╕зання. }
  WriteBytes(Huge, 1024 * 1024 + 1, 'y');
  Raised := False;
  try
    ReadWhole(Huge, Text);
  except
    on E: Exception do
      Raised := True;
  end;
  Check(Raised, 'файл понад 1 MiB -> виняток');

  KoiCard := Dir + PathDelim + 'package.card';
  TestKoi8uPackageCard(KoiCard);
  if FileExists(KoiCard) then DeleteFile(KoiCard);

  if FileExists(Small) then DeleteFile(Small);
  if FileExists(Empty) then DeleteFile(Empty);
  if FileExists(Huge) then DeleteFile(Huge);
  RemoveDir(Dir);

  WriteLn('bazar_dependencies selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
