{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест bazar_dependencies.ReadWhole: в╕дсутн╕й файл, звичайний,
  порожн╕й, завеликий ╕ KOI8-U package.card. Працю╓ лише в тимчасовому каталоз╕. }
program bazar_dependencies_selftest;

{$mode objfpc}{$H+}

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
  Check(ReadOk, 'KOI8-U package.card '#$DA#$DE#$C9#$D4#$D5#$A4#$D4#$D8#$D3#$D1' '#$DE#$C5#$D2#$C5#$DA' ReadWhole');
  if not ReadOk then
    Exit;

  TitleStart := Length('card=1' + #10 +
    'id=readwhole-test' + #10 + 'version=1.0' + #10 + 'title=') + 1;
  SameBytes := TitleStart + High(Koi8uBytes) <= Length(Text);
  if SameBytes then
    for I := 0 to High(Koi8uBytes) do
      if Ord(Text[TitleStart + I]) <> Koi8uBytes[I] then
        SameBytes := False;
  Check(SameBytes, 'ReadWhole '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D4#$CF#$DE#$CE#$A6' KOI8-U '#$C2#$C1#$CA#$D4#$C9' package.card');

  Parsed := CardParse(Text, Card, ErrorText);
  if not Parsed then
    WriteLn('CardParse: ', ErrorText);
  Check(Parsed, 'CardParse '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' package.card '#$DA' KOI8-U title');
  if not Parsed then
    Exit;

  { ReadWhole and CardParse must preserve the exact byte sequence. }
  Check(Length(Card.Title) = Length(Koi8uBytes),
    'title '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$C4#$CF#$D7#$D6#$C9#$CE#$D5' KOI8-U '#$D7' '#$C2#$C1#$CA#$D4#$C1#$C8);
  SameBytes := Length(Card.Title) = Length(Koi8uBytes);
  if SameBytes then
    for I := 0 to High(Koi8uBytes) do
      if Ord(Card.Title[I + 1]) <> Koi8uBytes[I] then
        SameBytes := False;
  Check(SameBytes, 'ReadWhole/CardParse '#$CE#$C5' '#$D0#$C5#$D2#$C5#$CB#$CF#$C4#$CF#$D7#$D5#$C0#$D4#$D8' '#$C2#$C1#$CA#$D4#$C9' A4/A6/A7/AD '#$A6' B4/B6/B7/BD');

  { Label the already-read bytes with the explicit FPC code page, then use
    fpwidestring + cpkoi8_u for the only Unicode conversion in this test. }
  SetLength(KoiTitle, Length(Card.Title));
  if Length(Card.Title) > 0 then
    Move(Card.Title[1], KoiTitle[1], Length(Card.Title));
  Check(StringCodePage(KoiTitle) = Koi8uCodePage,
    #$D4#$C9#$D0' KOI8-U '#$CD#$C1#$A4' CP21866');

  UnicodeTitle := UnicodeString(KoiTitle);
  Check(Length(UnicodeTitle) = Length(Koi8uCodePoints),
    #$DB#$D4#$C1#$D4#$CE#$C9#$CA' FPC RTL '#$C4#$C5#$CB#$CF#$C4#$D5#$A4' '#$D7#$D3#$A6' '#$CB#$CF#$CE#$D4#$D2#$CF#$CC#$D8#$CE#$A6' '#$CC#$A6#$D4#$C5#$D2#$C9);
  if Length(UnicodeTitle) = Length(Koi8uCodePoints) then
    for I := 0 to High(Koi8uCodePoints) do
      Check(Ord(UnicodeTitle[I + 1]) = Koi8uCodePoints[I],
        'FPC KOI8-U code point '#$C4#$CC#$D1' '#$C2#$C1#$CA#$D4#$C1' ' + IntToStr(Koi8uBytes[I]));

  { The reverse boundary must restore the exact source bytes. }
  RoundTrip := UnicodeTitle;
  Check(StringCodePage(RoundTrip) = Koi8uCodePage,
    #$DA#$D7#$CF#$D2#$CF#$D4#$CE#$C5' '#$D0#$C5#$D2#$C5#$D4#$D7#$CF#$D2#$C5#$CE#$CE#$D1' '#$CD#$C1#$A4' CP21866');
  SameBytes := Length(RoundTrip) = Length(Koi8uBytes);
  if SameBytes then
    for I := 0 to High(Koi8uBytes) do
      if Ord(RoundTrip[I + 1]) <> Koi8uBytes[I] then
        SameBytes := False;
  Check(SameBytes, 'FPC Unicode round-trip '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$D4#$CF#$DE#$CE#$A6' '#$C2#$C1#$CA#$D4#$C9' package.card');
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
  Missing := Dir + PathDelim + #$CE#$C5#$CD#$C1#$A4'.json';
  Small := Dir + PathDelim + 'small.json';
  Empty := Dir + PathDelim + 'empty.json';
  Huge := Dir + PathDelim + 'huge.json';

  { 1. В╕дсутн╕й файл: False ╕ порожн╕й текст, без винятку. }
  Text := #$D3#$CD#$A6#$D4#$D4#$D1;
  R := ReadWhole(Missing, Text);
  Check(not R, #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' '#$C6#$C1#$CA#$CC' '#$2D#$3E' False');
  Check(Text = '', #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' '#$C6#$C1#$CA#$CC' '#$2D#$3E' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D4#$C5#$CB#$D3#$D4);

  { 2. Звичайний файл: True ╕ точний вм╕ст. }
  WriteBytes(Small, 7, 'x');
  R := ReadWhole(Small, Text);
  Check(R, #$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$2D#$3E' True');
  Check(Length(Text) = 7, #$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF' 7 '#$C2#$C1#$CA#$D4#$A6#$D7);
  Check(Copy(Text, 1, 1) = 'x', #$D7#$CD#$A6#$D3#$D4' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1);

  { 3. Порожн╕й файл: True ╕ порожн╕й текст. }
  WriteBytes(Empty, 0, 'x');
  R := ReadWhole(Empty, Text);
  Check(R, #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C6#$C1#$CA#$CC' '#$2D#$3E' True');
  Check(Text = '', #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C6#$C1#$CA#$CC' '#$2D#$3E' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D4#$C5#$CB#$D3#$D4);

  { 4. Завеликий файл: виняток, а не тихе обр╕зання. }
  WriteBytes(Huge, 1024 * 1024 + 1, 'y');
  Raised := False;
  try
    ReadWhole(Huge, Text);
  except
    on E: Exception do
      Raised := True;
  end;
  Check(Raised, #$C6#$C1#$CA#$CC' '#$D0#$CF#$CE#$C1#$C4' 1 MiB '#$2D#$3E' '#$D7#$C9#$CE#$D1#$D4#$CF#$CB);

  KoiCard := Dir + PathDelim + 'package.card';
  TestKoi8uPackageCard(KoiCard);
  if FileExists(KoiCard) then DeleteFile(KoiCard);

  if FileExists(Small) then DeleteFile(Small);
  if FileExists(Empty) then DeleteFile(Empty);
  if FileExists(Huge) then DeleteFile(Huge);
  RemoveDir(Dir);

  WriteLn('bazar_dependencies selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
