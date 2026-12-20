{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Runtime self-test for the public FPC charset registry API.
  The KOI8-U table is registered by upstream cpkoi8_u; no local mapping exists. }
program koi8_u_charset_api_selftest;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  charset,
  cpkoi8_u;

var
  Mapping: punicodemap;
  Seen: array[0..$FFFF] of Boolean;
  I, J: LongInt;
  CodePoint: tunicodechar;
  EncodedByte: AnsiChar;
  EncodedLength: LongInt;
  Checks, Failures: LongInt;

procedure Check(Ok: Boolean; const Name: ShortString);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name);
  end;
end;

function Cp(ByteValue: Byte): tunicodechar;
begin
  Cp := GetUnicode(AnsiChar(ByteValue), Mapping);
end;

begin
  Checks := 0;
  Failures := 0;

  { cpkoi8_u unit initialization registers its upstream map in charset. }
  Mapping := GetMap(21866);
  Check(Mapping <> nil, 'FPC charset registry contains CP 21866');
  if Mapping = nil then
    Halt(1);
  Check(Mapping^.cp = 21866, 'registered code page number');
  Check(Mapping^.cpname = 'koi8-u', 'registered canonical name');
  Check(Mapping^.lastchar = 255, 'complete 256-byte range');

  FillChar(Seen, SizeOf(Seen), 0);
  for I := 0 to 255 do
  begin
    CodePoint := Cp(Byte(I));
    if CodePoint > High(Seen) then
    begin
      Check(False, 'mapping value fits FPC tunicodechar storage');
      Continue;
    end;
    if I < 128 then
      Check(CodePoint = I, 'ASCII identity');
    Check(not Seen[CodePoint], 'mapping has unique Unicode values');
    Seen[CodePoint] := True;
    for J := 0 to I - 1 do
      if Cp(Byte(J)) = CodePoint then
        Check(False, 'no duplicate mapping');
    EncodedByte := #0;
    EncodedLength := GetAscii(CodePoint, Mapping, @EncodedByte, SizeOf(EncodedByte));
    Check((EncodedLength = 1) and (Ord(EncodedByte) = I),
      'GetUnicode/GetAscii round-trip');
  end;

  { RFC 2319 Ukrainian lowercase/uppercase pairs. }
  Check(Cp($A4) = $0454, 'A4 -> U+0454');
  Check(Cp($A6) = $0456, 'A6 -> U+0456');
  Check(Cp($A7) = $0457, 'A7 -> U+0457');
  Check(Cp($AD) = $0491, 'AD -> U+0491');
  Check(Cp($B4) = $0404, 'B4 -> U+0404');
  Check(Cp($B6) = $0406, 'B6 -> U+0406');
  Check(Cp($B7) = $0407, 'B7 -> U+0407');
  Check(Cp($BD) = $0490, 'BD -> U+0490');

  { Box drawing and mathematical assignments. }
  Check(Cp($80) = $2500, '80 -> U+2500');
  Check(Cp($81) = $2502, '81 -> U+2502');
  Check(Cp($96) = $221A, '96 -> U+221A');
  Check(Cp($97) = $2248, '97 -> U+2248');
  Check(Cp($98) = $2264, '98 -> U+2264');
  Check(Cp($99) = $2265, '99 -> U+2265');

  EncodedByte := #$55;
  EncodedLength := GetAscii($2603, Mapping, @EncodedByte, SizeOf(EncodedByte));
  Check((EncodedLength <> 1) or (GetUnicode(EncodedByte, Mapping) <> $2603),
    'unrepresentable scalar cannot pass reverse verification');

  WriteLn('FPC charset.getmap/getunicode checks: ', Checks,
    ', failures: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('PASS: upstream cpkoi8_u mapping through charset API');
end.
