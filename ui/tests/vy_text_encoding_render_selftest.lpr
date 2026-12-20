{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ End-to-end KOI8-U byte -> Unicode -> glyph -> framebuffer regression test. }
program vy_text_encoding_render_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_frame, vy_text, vy_fontdata;

const
  ByteValues: array[0..7] of Byte =
    ($A4, $A6, $A7, $AD, $B4, $B6, $B7, $BD);
  CodePoints: array[0..7] of LongInt =
    ($0454, $0456, $0457, $0491, $0404, $0406, $0407, $0490);
  WrongCodePoints: array[0..7] of LongInt =
    ($2553, $2555, $2556, $255C, $2562, $2564, $2565, $256B);
  Labels: array[0..7] of string = (
    'lowercase ie', 'lowercase i', 'lowercase yi', 'lowercase ghe upturn',
    'uppercase ie', 'uppercase i', 'uppercase yi', 'uppercase ghe upturn'
  );

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function FindFontGlyph(Code: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to GlyphCount - 1 do
    if GlyphCode[I] = Code then
      Exit(I);
  Result := -1;
end;

var
  F: TFrame;
  S: string;
  I, X, Y, Glyph, CursorX, Mismatches: LongInt;
  Expected, Actual: Boolean;
begin
  if (ParamCount <> 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Usage: vy_text_encoding_render_selftest --selftest');
    Halt(2);
  end;

  for I := 0 to High(ByteValues) do
  begin
    Check(Labels[I] + ': KOI8-U byte maps to expected Unicode',
      Koi8UToUnicode(ByteValues[I]) = CodePoints[I]);
    Check(Labels[I] + ': Unicode maps back to original KOI8-U byte',
      UnicodeToKoi8U(CodePoints[I]) = ByteValues[I]);
    Check(Labels[I] + ': pseudo-graphic box-drawing code point is not selected',
      Koi8UToUnicode(ByteValues[I]) <> WrongCodePoints[I]);

    Glyph := FindFontGlyph(CodePoints[I]);
    Check(Labels[I] + ': font contains expected glyph', Glyph >= 0);
    if Glyph < 0 then
      Continue;

    Check(Labels[I] + ': glyph width is valid',
      (GlyphWidth[Glyph] > 0) and (GlyphWidth[Glyph] <= 8));

    SetLength(S, 1);
    S[1] := AnsiChar(ByteValues[I]);
    FrameInit(F, 8, FontCellH);
    CursorX := DrawText(F, 0, 0, S, True);
    Check(Labels[I] + ': DrawText advances by glyph width',
      CursorX = GlyphWidth[Glyph]);

    Mismatches := 0;
    for Y := 0 to FontCellH - 1 do
      for X := 0 to 7 do
      begin
        Expected := (X < GlyphWidth[Glyph]) and
          ((GlyphBits[Glyph * FontCellH + Y] and ($80 shr X)) <> 0);
        Actual := FrameGet(F, X, Y);
        if Actual <> Expected then
          Inc(Mismatches);
      end;
    Check(Labels[I] + ': framebuffer pixels equal the expected glyph bitmap',
      Mismatches = 0);
  end;

  WriteLn('KOI8-U render checks: ', Checks, ', failures: ', Failures);
  if Failures > 0 then
    Halt(1);
  WriteLn('KOI8U_TEXT_RENDER_PASS');
end.
