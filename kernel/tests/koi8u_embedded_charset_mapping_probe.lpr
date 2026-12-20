{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Compile-only embedded proof that the upstream charset registry exposes
  the mapping registered by the upstream cpkoi8_u unit. No string manager,
  UnicodeString, local table or conversion implementation is used. }
program koi8u_embedded_charset_mapping_probe;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  charset,
  cpkoi8_u;

var
  Mapping: punicodemap;
  I, J: LongInt;
  CodePoint: tunicodechar;
  EncodedByte: AnsiChar;
  EncodedLength: LongInt;

procedure Fail(Code: LongInt);
begin
  Halt(Code);
end;

begin
  { cpkoi8_u registers its official mapping during unit initialization. }
  Mapping := GetMap(21866);
  if Mapping = nil then
    Fail(1);
  if Mapping^.cp <> 21866 then
    Fail(2);
  if Mapping^.cpname <> 'koi8-u' then
    Fail(3);
  if Mapping^.lastchar <> 255 then
    Fail(4);

  { Compile every lookup through the exact FPC RTL API that the kernel
    could use; no codepage table is defined by this program. }
  for I := 0 to 255 do
  begin
    CodePoint := GetUnicode(AnsiChar(I), Mapping);
    if (I < 128) and (CodePoint <> I) then
      Fail(10);
    if CodePoint > $FFFF then
    begin
      Fail(11);
      Continue;
    end;
    for J := 0 to I - 1 do
      if GetUnicode(AnsiChar(J), Mapping) = CodePoint then
        Fail(12);
    EncodedLength := GetAscii(CodePoint, Mapping, @EncodedByte, SizeOf(EncodedByte));
    if (EncodedLength <> 1) or (Ord(EncodedByte) <> I) then
      Fail(13);
  end;

  { RFC 2319 Ukrainian letters, including B4 -> U+0404 (Є). }
  if GetUnicode(AnsiChar($A4), Mapping) <> $0454 then Fail(20);
  if GetUnicode(AnsiChar($A6), Mapping) <> $0456 then Fail(21);
  if GetUnicode(AnsiChar($A7), Mapping) <> $0457 then Fail(22);
  if GetUnicode(AnsiChar($AD), Mapping) <> $0491 then Fail(23);
  if GetUnicode(AnsiChar($B4), Mapping) <> $0404 then Fail(24);
  if GetUnicode(AnsiChar($B6), Mapping) <> $0406 then Fail(25);
  if GetUnicode(AnsiChar($B7), Mapping) <> $0407 then Fail(26);
  if GetUnicode(AnsiChar($BD), Mapping) <> $0490 then Fail(27);

  { Pseudographics and mathematical assignments remain registered. }
  if GetUnicode(AnsiChar($80), Mapping) <> $2500 then Fail(30);
  if GetUnicode(AnsiChar($96), Mapping) <> $221A then Fail(31);

  EncodedLength := GetAscii($2603, Mapping, @EncodedByte, SizeOf(EncodedByte));
  if (EncodedLength = 1) and
     (GetUnicode(EncodedByte, Mapping) = $2603) then
    Fail(32);
end.
