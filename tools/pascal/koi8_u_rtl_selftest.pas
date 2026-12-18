{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8_u_rtl_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils,
  fpwidestring,
  cpkoi8_u;

const
  KOI8UCodePage = 21866;
  UTF8CodePage = 65001;

type
  TKoi8UString = type AnsiString(21866);

var
  EncodedBytes: TKoi8UString;
  RawBytes: RawByteString;
  Utf8Bytes: RawByteString;
  UnicodeText: UnicodeString;
  UnicodeFromUtf8: UnicodeString;
  RoundTrip: TKoi8UString;
  I: Integer;

procedure Fail(const Msg: string);
begin
  WriteLn('FAIL: ', Msg);
  Halt(1);
end;

procedure CheckCodePoint(
  const ByteValue: Byte;
  const Expected: Word;
  const LabelText: ShortString
);
begin
  if Ord(UnicodeText[Ord(ByteValue) + 1]) <> Expected then
    Fail(LabelText + ' mapping mismatch');
end;

begin
  { Build a complete byte sequence, including embedded NUL and all high bytes. }
  SetLength(EncodedBytes, 256);
  for I := 0 to 255 do
    EncodedBytes[I + 1] := AnsiChar(I);

  if StringCodePage(EncodedBytes) <> KOI8UCodePage then
    Fail('AnsiString(21866) did not retain its codepage');

  { Exercise the RTL metadata API without changing the bytes. }
  RawBytes := EncodedBytes;
  SetCodePage(RawBytes, KOI8UCodePage, False);
  if StringCodePage(RawBytes) <> KOI8UCodePage then
    Fail('SetCodePage did not set CP 21866');

  { fpwidestring must use the registered cpkoi8_u mapping, not the locale. }
  UnicodeText := UnicodeString(RawBytes);
  if Length(UnicodeText) <> 256 then
    Fail('KOI8-U to Unicode changed the byte count');

  for I := 0 to 127 do
    if Ord(UnicodeText[I + 1]) <> I then
      Fail('ASCII identity mismatch');

  { RFC 2319 Ukrainian lowercase and uppercase letters. }
  CheckCodePoint($A4, $0454, '0xA4');
  CheckCodePoint($A6, $0456, '0xA6');
  CheckCodePoint($A7, $0457, '0xA7');
  CheckCodePoint($AD, $0491, '0xAD');
  CheckCodePoint($B4, $0404, '0xB4');
  CheckCodePoint($B6, $0406, '0xB6');
  CheckCodePoint($B7, $0407, '0xB7');
  CheckCodePoint($BD, $0490, '0xBD');

  { The standard table also keeps box drawing and mathematical characters. }
  CheckCodePoint($80, $2500, '0x80 box drawing');
  CheckCodePoint($81, $2502, '0x81 box drawing');
  CheckCodePoint($96, $221A, '0x96 square root');
  CheckCodePoint($97, $2248, '0x97 almost equal');
  CheckCodePoint($98, $2264, '0x98 less-than-or-equal');
  CheckCodePoint($99, $2265, '0x99 greater-than-or-equal');

  { Verify the standard RTL conversion to UTF-8 and back to KOI8-U. }
  { First convert the payload, then explicitly mark the raw buffer's known encoding.
    The codepage tag describes bytes; it must not trigger a second conversion. }
  Utf8Bytes := UTF8String(RawBytes);
  SetCodePage(Utf8Bytes, UTF8CodePage, False);
  if StringCodePage(Utf8Bytes) <> UTF8CodePage then
    Fail('SetCodePage did not set UTF-8 codepage 65001');

  UnicodeFromUtf8 := UnicodeString(Utf8Bytes);
  if UnicodeFromUtf8 <> UnicodeText then
    Fail('KOI8-U to UTF-8 conversion changed Unicode text');

  RoundTrip := TKoi8UString(Utf8Bytes);
  if StringCodePage(RoundTrip) <> KOI8UCodePage then
    Fail('UTF-8 to KOI8-U conversion did not retain CP 21866');

  if Length(RoundTrip) <> 256 then
    Fail('UTF-8 to KOI8-U changed the byte count');

  for I := 0 to 255 do
    if Ord(RoundTrip[I + 1]) <> I then
      Fail('KOI8-U byte round-trip mismatch');

  WriteLn('PASS: FPC RTL cpkoi8_u / fpwidestring, CP 21866, all 256 bytes');
end.
