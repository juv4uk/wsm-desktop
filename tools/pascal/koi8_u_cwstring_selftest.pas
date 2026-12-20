{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8_u_cwstring_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

{ Keep this test separate from fpwidestring_selftest: cwstring installs a
  different Unicode string manager and delegates explicit codepage conversion
  to the platform iconv implementation. }

uses
  cwstring,
  SysUtils;

const
  KOI8UCodePage = 21866;
  UTF8CodePage = 65001;

  ExpectedCodePoints: array[0..7] of Word =
    ($0454, $0456, $0457, $0491, $0404, $0406, $0407, $0490);

type
  TKoi8UString = type AnsiString(21866);

var
  Koi8UBytes: TKoi8UString;
  Utf8Bytes: UTF8String;
  RoundTrip: TKoi8UString;
  UnicodeText, UnicodeFromUtf8: UnicodeString;
  I: LongInt;
  Checks, Failures: LongInt;

procedure Check(Condition: Boolean; const Name: string);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure CheckCodePoint(AByte: Byte; AExpected: Word;
  const Name: string);
begin
  if Length(UnicodeText) <> 256 then
    Check(False, Name + ' (Unicode buffer length mismatch)')
  else
    Check(Ord(UnicodeText[LongInt(AByte) + 1]) = AExpected, Name);
end;

begin
  Checks := 0;
  Failures := 0;

  { Explicit conversion codepage: never depend on the host locale. }
  SetMultiByteConversionCodePage(KOI8UCodePage);

  { Every byte is a valid KOI8-U input, including NUL and the full high half. }
  SetLength(Koi8UBytes, 256);
  for I := 0 to 255 do
    Koi8UBytes[I + 1] := AnsiChar(I);

  Check(StringCodePage(Koi8UBytes) = KOI8UCodePage,
    'explicit AnsiString codepage is 21866');

  { cwstring must use the explicit KOI8-U codepage, not the process locale. }
  UnicodeText := UnicodeString(Koi8UBytes);
  Check(Length(UnicodeText) = 256,
    'cwstring decodes every byte, including embedded NUL');

  if Length(UnicodeText) = 256 then
    for I := 0 to 127 do
      Check(Ord(UnicodeText[I + 1]) = I,
        'ASCII identity ' + IntToStr(I));

  CheckCodePoint($A4, $0454, 'RFC 2319 $A4 -> U+0454');
  CheckCodePoint($A6, $0456, 'RFC 2319 $A6 -> U+0456');
  CheckCodePoint($A7, $0457, 'RFC 2319 $A7 -> U+0457');
  CheckCodePoint($AD, $0491, 'RFC 2319 $AD -> U+0491');
  CheckCodePoint($B4, $0404, 'RFC 2319 $B4 -> U+0404');
  CheckCodePoint($B6, $0406, 'RFC 2319 $B6 -> U+0406');
  CheckCodePoint($B7, $0407, 'RFC 2319 $B7 -> U+0407');
  CheckCodePoint($BD, $0490, 'RFC 2319 $BD -> U+0490');

  CheckCodePoint($80, $2500, 'KOI8-U box drawing $80 -> U+2500');
  CheckCodePoint($81, $2502, 'KOI8-U box drawing $81 -> U+2502');
  CheckCodePoint($96, $221A, 'KOI8-U square root $96 -> U+221A');
  CheckCodePoint($97, $2248, 'KOI8-U almost equal $97 -> U+2248');
  CheckCodePoint($98, $2264, 'KOI8-U less-than-or-equal $98 -> U+2264');
  CheckCodePoint($99, $2265, 'KOI8-U greater-than-or-equal $99 -> U+2265');

  Utf8Bytes := Koi8UBytes;
  Check(StringCodePage(Utf8Bytes) = UTF8CodePage,
    'cwstring marks boundary output as UTF-8');
  UnicodeFromUtf8 := Utf8Bytes;
  Check(UnicodeFromUtf8 = UnicodeText,
    'KOI8-U -> UTF-8 -> Unicode preserves text');

  RoundTrip := Utf8Bytes;
  Check(StringCodePage(RoundTrip) = KOI8UCodePage,
    'UTF-8 -> KOI8-U restores codepage 21866');
  Check(Length(RoundTrip) = 256,
    'UTF-8 -> KOI8-U restores all 256 byte positions');

  if Length(RoundTrip) = 256 then
    for I := 0 to 255 do
      Check(Ord(RoundTrip[I + 1]) = I,
        'full-byte round-trip ' + IntToStr(I));

  WriteLn('cwstring KOI8-U selftest: ', Checks, ' перев╕рок, ',
    Failures, ' помилок');
  Halt(Failures);
end.
