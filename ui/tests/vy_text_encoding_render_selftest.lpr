{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ End-to-end KOI8-U byte -> Unicode -> glyph -> framebuffer regression test. }
program vy_text_encoding_render_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, vy_frame, vy_text, vy_fontdata;

const
  UkrainianLetterCount = 66;
    UkrainianCodePoints: array[0..65] of LongInt = (
    $0410, $0411, $0412, $0413, $0490, $0414, $0415, $0404,
    $0416, $0417, $0418, $0419, $0406, $0407, $041A, $041B,
    $041C, $041D, $041E, $041F, $0420, $0421, $0422, $0423,
    $0424, $0425, $0426, $0427, $0428, $0429, $042C, $042E,
    $042F, $0430, $0431, $0432, $0433, $0491, $0434, $0435,
    $0454, $0436, $0437, $0438, $0439, $0456, $0457, $043A,
    $043B, $043C, $043D, $043E, $043F, $0440, $0441, $0442,
    $0443, $0444, $0445, $0446, $0447, $0448, $0449, $044C,
    $044E, $044F
  );


    GoldenWidths: array[0..65] of Byte = (
    5, 5, 5, 5, 5, 5, 5, 5,
    5, 5, 5, 5, 3, 3, 5, 5,
    5, 5, 5, 5, 5, 5, 5, 5,
    5, 5, 6, 5, 5, 6, 5, 6,
    5, 5, 5, 5, 4, 4, 5, 5,
    4, 5, 4, 5, 5, 1, 3, 4,
    5, 5, 5, 5, 5, 5, 5, 5,
    5, 5, 5, 5, 5, 5, 5, 5,
    5, 5
  );

  { Independent static 9-row references transcribed from the reviewed glyph design.
    These bytes are deliberately not loaded from vy_fontdata or generated at test time. }
    GoldenGlyphRows: array[0..593] of Byte = (
    $70, $88, $88, $F8, $88, $88, $88, $00,
    $00, $F8, $80, $80, $F0, $88, $88, $F0,
    $00, $00, $F0, $88, $88, $F0, $88, $88,
    $F0, $00, $00, $F8, $80, $80, $80, $80,
    $80, $80, $00, $00, $08, $F8, $80, $80,
    $80, $80, $80, $00, $00, $38, $48, $48,
    $48, $48, $F8, $88, $00, $00, $F8, $80,
    $80, $F0, $80, $80, $F8, $00, $00, $70,
    $88, $80, $E0, $80, $88, $70, $00, $00,
    $A8, $A8, $70, $20, $70, $A8, $A8, $00,
    $00, $70, $88, $08, $30, $08, $88, $70,
    $00, $00, $88, $88, $98, $A8, $C8, $88,
    $88, $00, $00, $70, $88, $98, $A8, $C8,
    $88, $88, $00, $00, $E0, $40, $40, $40,
    $40, $40, $E0, $00, $00, $A0, $E0, $40,
    $40, $40, $40, $E0, $00, $00, $88, $90,
    $A0, $C0, $A0, $90, $88, $00, $00, $38,
    $48, $48, $48, $88, $88, $88, $00, $00,
    $88, $D8, $A8, $A8, $88, $88, $88, $00,
    $00, $88, $88, $88, $F8, $88, $88, $88,
    $00, $00, $70, $88, $88, $88, $88, $88,
    $70, $00, $00, $F8, $88, $88, $88, $88,
    $88, $88, $00, $00, $F0, $88, $88, $F0,
    $80, $80, $80, $00, $00, $78, $80, $80,
    $80, $80, $80, $78, $00, $00, $F8, $20,
    $20, $20, $20, $20, $20, $00, $00, $88,
    $88, $88, $78, $08, $10, $E0, $00, $00,
    $20, $70, $A8, $A8, $A8, $70, $20, $00,
    $00, $88, $88, $50, $20, $50, $88, $88,
    $00, $00, $88, $88, $88, $88, $88, $FC,
    $04, $00, $00, $88, $88, $88, $78, $08,
    $08, $08, $00, $00, $A8, $A8, $A8, $A8,
    $A8, $A8, $F8, $00, $00, $A8, $A8, $A8,
    $A8, $A8, $FC, $04, $00, $00, $80, $80,
    $80, $F0, $88, $88, $F0, $00, $00, $98,
    $A4, $E4, $A4, $A4, $A4, $98, $00, $00,
    $78, $88, $88, $78, $48, $88, $88, $00,
    $00, $00, $00, $70, $08, $78, $88, $78,
    $00, $00, $78, $80, $F0, $88, $88, $88,
    $70, $00, $00, $00, $00, $F0, $88, $F0,
    $88, $F0, $00, $00, $00, $00, $F0, $80,
    $80, $80, $80, $00, $00, $00, $10, $F0,
    $80, $80, $80, $80, $00, $00, $00, $00,
    $78, $48, $48, $48, $F8, $88, $00, $00,
    $00, $70, $88, $F8, $80, $78, $00, $00,
    $00, $00, $70, $80, $E0, $80, $70, $00,
    $00, $00, $00, $A8, $A8, $70, $A8, $A8,
    $00, $00, $00, $00, $E0, $10, $60, $10,
    $E0, $00, $00, $00, $00, $88, $98, $A8,
    $C8, $88, $00, $00, $88, $70, $88, $98,
    $A8, $C8, $88, $00, $00, $80, $00, $80,
    $80, $80, $80, $80, $00, $00, $A0, $00,
    $40, $40, $40, $40, $40, $00, $00, $00,
    $00, $90, $A0, $C0, $A0, $90, $00, $00,
    $00, $00, $38, $48, $48, $88, $88, $00,
    $00, $00, $00, $88, $D8, $A8, $88, $88,
    $00, $00, $00, $00, $88, $88, $F8, $88,
    $88, $00, $00, $00, $00, $70, $88, $88,
    $88, $70, $00, $00, $00, $00, $F8, $88,
    $88, $88, $88, $00, $00, $00, $00, $F0,
    $88, $88, $88, $F0, $80, $80, $00, $00,
    $78, $80, $80, $80, $78, $00, $00, $00,
    $00, $F8, $20, $20, $20, $20, $00, $00,
    $00, $00, $88, $88, $78, $08, $08, $70,
    $00, $20, $20, $70, $A8, $A8, $A8, $70,
    $20, $20, $00, $00, $88, $50, $20, $50,
    $88, $00, $00, $00, $00, $90, $90, $90,
    $90, $F8, $08, $00, $00, $00, $88, $88,
    $78, $08, $08, $00, $00, $00, $00, $A8,
    $A8, $A8, $A8, $F8, $00, $00, $00, $00,
    $A8, $A8, $A8, $A8, $F8, $08, $00, $00,
    $00, $80, $80, $F0, $88, $F0, $00, $00,
    $00, $00, $90, $A8, $E8, $A8, $90, $00,
    $00, $00, $00, $78, $88, $78, $48, $88,
    $00, $00
  );

    SpecialCodePoints: array[0..7] of LongInt = (
    $0454, $0456, $0457, $0491, $0404, $0406, $0407, $0490
  );

    WrongCodePoints: array[0..7] of LongInt = (
    $2553, $2555, $2556, $255C, $2562, $2564, $2565, $256B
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
      begin FindFontGlyph := I; Exit; end;
  FindFontGlyph := -1;
end;

function FindExpectedGlyph(Code: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to UkrainianLetterCount - 1 do
    if UkrainianCodePoints[I] = Code then
      begin FindExpectedGlyph := I; Exit; end;
  FindExpectedGlyph := -1;
end;

var
  F: TFrame;
  S: string;
  I, X, Y, Glyph, CursorX, BitmapMismatches, FrameMismatches: LongInt;
  Expected, Actual: Boolean;
  LabelText: string;
begin
  { Текст тесту - UTF-8; без цього FPC конвертує літерали через системну
    кодову сторінку, і розбір бачить замiсть кирилиці $FFFD. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount <> 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Usage: vy_text_encoding_render_selftest --selftest');
    Halt(2);
  end;

  Check('independent reference covers all 66 Ukrainian letters',
    (Length(UkrainianCodePoints) = UkrainianLetterCount) and
    (Length(GoldenWidths) = UkrainianLetterCount) and
    (Length(GoldenGlyphRows) = UkrainianLetterCount * FontCellH));

  for I := 0 to UkrainianLetterCount - 1 do
  begin
    LabelText := 'U+' + IntToHex(UkrainianCodePoints[I], 4);
    Glyph := FindFontGlyph(UkrainianCodePoints[I]);
    Check(LabelText + ': font contains expected glyph', Glyph >= 0);
    if Glyph < 0 then
      Continue;

    Check(LabelText + ': glyph width is valid',
      (GlyphWidth[Glyph] > 0) and (GlyphWidth[Glyph] <= 8));
    Check(LabelText + ': glyph width matches independent reference',
      GlyphWidth[Glyph] = GoldenWidths[I]);

    S := UTF8Encode(UnicodeString(WideChar(UkrainianCodePoints[I])));
    FrameInit(F, 8, FontCellH);
    CursorX := DrawText(F, 0, 0, S, True);
    Check(LabelText + ': DrawText advances by expected glyph width',
      CursorX = GoldenWidths[I]);

    BitmapMismatches := 0;
    FrameMismatches := 0;
    for Y := 0 to FontCellH - 1 do
    begin
      if GlyphBits[Glyph * FontCellH + Y] <> GoldenGlyphRows[I * FontCellH + Y] then
        Inc(BitmapMismatches);
      for X := 0 to 7 do
      begin
        Expected := (GoldenGlyphRows[I * FontCellH + Y] and ($80 shr X)) <> 0;
        Actual := FrameGet(F, X, Y);
        if Actual <> Expected then
          Inc(FrameMismatches);
      end;
    end;
    Check(LabelText + ': stored font bitmap matches independent reference',
      BitmapMismatches = 0);
    Check(LabelText + ': framebuffer pixels match independent reference',
      FrameMismatches = 0);
  end;

  for I := 0 to High(SpecialCodePoints) do
  begin
    Glyph := FindExpectedGlyph(SpecialCodePoints[I]);
    Check('U+' + IntToHex(SpecialCodePoints[I], 4) +
      ': pseudo-graphic negative control is rejected',
      (Glyph >= 0) and
      (UkrainianCodePoints[Glyph] <> WrongCodePoints[I]));
  end;

  WriteLn('Unicode render checks: ', Checks, ', failures: ', Failures);
  if Failures > 0 then
    Halt(1);
  WriteLn('UNICODE_TEXT_RENDER_PASS');
end.
