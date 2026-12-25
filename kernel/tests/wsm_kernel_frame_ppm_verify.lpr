{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перевірка GOP PPM проти незмінного PBM еталона з урахуванням цілого масштабу 1..4.
  Поле поза відмасштабованим і центрованим полотном має бути білим.
}
program wsm_kernel_frame_ppm_verify;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  Classes,
  SysUtils;

type
  TByteArray = array of Byte;

function ReadByte(Stream: TStream; out Value: Byte): Boolean;
begin
  Result := Stream.Read(Value, 1) = 1;
end;

procedure SkipComment(Stream: TStream);
var
  C: Byte;
begin
  while ReadByte(Stream, C) do
    if (C = 10) or (C = 13) then
      Exit;
end;

function ReadToken(Stream: TStream): string;
var
  C, Following: Byte;
  Found: Boolean;
begin
  Result := '';
  Found := False;
  while ReadByte(Stream, C) do
  begin
    if C = 35 then
    begin
      SkipComment(Stream);
      Continue;
    end;
    if not (C in [9, 10, 13, 32]) then
    begin
      Found := True;
      Break;
    end;
  end;
  if not Found then
    raise Exception.Create('unexpected end of image header');
  repeat
    Result := Result + Chr(C);
    if not ReadByte(Stream, C) then
      Exit;
    if C = 35 then
    begin
      SkipComment(Stream);
      Exit;
    end;
    if C in [9, 10, 13, 32] then
    begin
      if C = 13 then
        if ReadByte(Stream, Following) and (Following <> 10) then
          Stream.Position := Stream.Position - 1;
      Exit;
    end;
  until False;
end;

procedure ReadPpm(const Path: string; out Width, Height: LongInt; out Pixels: TByteArray);
var
  Stream: TFileStream;
  Magic, W, H, MaxValue: string;
  PayloadSize: QWord;
begin
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    Magic := ReadToken(Stream);
    W := ReadToken(Stream);
    H := ReadToken(Stream);
    MaxValue := ReadToken(Stream);
    if Magic <> 'P6' then
      raise Exception.Create('screenshot is not binary P6 PPM');
    Width := StrToInt(W);
    Height := StrToInt(H);
    if (Width < 1) or (Height < 1) or (Width > 16384) or (Height > 16384) then
      raise Exception.Create('screenshot dimensions are outside the K0 range');
    if MaxValue <> '255' then
      raise Exception.Create('PPM max channel value must be 255');
    PayloadSize := QWord(Width) * QWord(Height) * 3;
    if (PayloadSize > QWord(High(SizeInt))) or
       (QWord(Stream.Size - Stream.Position) <> PayloadSize) then
      raise Exception.Create('PPM payload length does not match dimensions');
    SetLength(Pixels, SizeInt(PayloadSize));
    if Length(Pixels) > 0 then
      Stream.ReadBuffer(Pixels[0], Length(Pixels));
  finally
    Stream.Free;
  end;
end;

procedure ReadPbm(const Path: string; out Width, Height: LongInt; out Bits: TByteArray);
var
  Stream: TFileStream;
  Magic, W, H: string;
  PayloadSize: QWord;
begin
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    Magic := ReadToken(Stream);
    W := ReadToken(Stream);
    H := ReadToken(Stream);
    if Magic <> 'P4' then
      raise Exception.Create('golden is not binary P4 PBM');
    Width := StrToInt(W);
    Height := StrToInt(H);
    { Логічний кадр 960x540 або фізичний Full HD (кадр ядра x2). }
    if not (((Width = 960) and (Height = 540)) or ((Width = 1920) and (Height = 1080))) then
      raise Exception.Create('golden dimensions must be 960x540 or 1920x1080');
    PayloadSize := QWord((Width + 7) div 8) * QWord(Height);
    if QWord(Stream.Size - Stream.Position) <> PayloadSize then
      raise Exception.Create('PBM payload length does not match dimensions');
    SetLength(Bits, SizeInt(PayloadSize));
    if Length(Bits) > 0 then
      Stream.ReadBuffer(Bits[0], Length(Bits));
  finally
    Stream.Free;
  end;
end;

procedure VerifyBuffers(const Ppm, Pbm: TByteArray;
  ScreenW, ScreenH, GoldenW, GoldenH: LongInt;
  out Scale: LongInt; out ComparedBlack, ComparedWhite, OutsideWhite: QWord);
var
  FitX, FitY, DrawW, DrawH, OriginX, OriginY: LongInt;
  X, Y, RelX, RelY, GX, GY: LongInt;
  PpmOffset, PbmOffset, PpmSize, PbmSize: QWord;
  ExpectedBlack: Boolean;
  R, G, B: Byte;
begin
  if (ScreenW < 1) or (ScreenH < 1) or (GoldenW < 1) or (GoldenH < 1) then
    raise Exception.Create('image dimensions must be positive');
  PpmSize := QWord(ScreenW) * QWord(ScreenH) * 3;
  PbmSize := QWord((GoldenW + 7) div 8) * QWord(GoldenH);
  if (PpmSize > QWord(High(SizeInt))) or (QWord(Length(Ppm)) <> PpmSize) then
    raise Exception.Create('PPM pixel buffer length does not match dimensions');
  if QWord(Length(Pbm)) <> PbmSize then
    raise Exception.Create('PBM bit buffer length does not match dimensions');
  if (ScreenW < GoldenW) or (ScreenH < GoldenH) then
    raise Exception.Create('QEMU GOP mode is smaller than the logical golden frame');

  FitX := ScreenW div GoldenW;
  FitY := ScreenH div GoldenH;
  if FitX < FitY then
    Scale := FitX
  else
    Scale := FitY;
  if Scale > 4 then
    Scale := 4;
  if (Scale < 1) or (Scale > 4) then
    raise Exception.Create('logical golden frame does not fit at an integer scale from 1 to 4');
  DrawW := GoldenW * Scale;
  DrawH := GoldenH * Scale;
  OriginX := (ScreenW - DrawW) div 2;
  OriginY := (ScreenH - DrawH) div 2;
  ComparedBlack := 0;
  ComparedWhite := 0;
  OutsideWhite := 0;

  for Y := 0 to ScreenH - 1 do
    for X := 0 to ScreenW - 1 do
    begin
      PpmOffset := (QWord(Y) * QWord(ScreenW) + QWord(X)) * 3;
      R := Ppm[SizeInt(PpmOffset)];
      G := Ppm[SizeInt(PpmOffset + 1)];
      B := Ppm[SizeInt(PpmOffset + 2)];
      RelX := X - OriginX;
      RelY := Y - OriginY;
      if (RelX >= 0) and (RelX < DrawW) and
         (RelY >= 0) and (RelY < DrawH) then
      begin
        GX := RelX div Scale;
        GY := RelY div Scale;
        PbmOffset := QWord(GY) * QWord((GoldenW + 7) div 8) + QWord(GX shr 3);
        ExpectedBlack :=
          (Pbm[SizeInt(PbmOffset)] and (Byte($80) shr (GX and 7))) <> 0;
        if ExpectedBlack then
        begin
          if (R <> 0) or (G <> 0) or (B <> 0) then
            raise Exception.CreateFmt('golden mismatch at logical (%d,%d), screen (%d,%d): expected black RGB, got (%d,%d,%d)',
              [GX, GY, X, Y, R, G, B]);
          Inc(ComparedBlack);
        end
        else
        begin
          if (R <> 255) or (G <> 255) or (B <> 255) then
            raise Exception.CreateFmt('golden mismatch at logical (%d,%d), screen (%d,%d): expected white RGB, got (%d,%d,%d)',
              [GX, GY, X, Y, R, G, B]);
          Inc(ComparedWhite);
        end;
      end
      else
      begin
        if (R <> 255) or (G <> 255) or (B <> 255) then
          raise Exception.CreateFmt('non-white GOP border pixel at screen (%d,%d)', [X, Y]);
        Inc(OutsideWhite);
      end;
    end;
end;

procedure Verify(const PpmPath, PbmPath: string);
var
  Ppm, Pbm: TByteArray;
  ScreenW, ScreenH, GoldenW, GoldenH, Scale: LongInt;
  ComparedBlack, ComparedWhite, OutsideWhite: QWord;
begin
  ReadPpm(PpmPath, ScreenW, ScreenH, Ppm);
  ReadPbm(PbmPath, GoldenW, GoldenH, Pbm);
  VerifyBuffers(Ppm, Pbm, ScreenW, ScreenH, GoldenW, GoldenH, Scale,
    ComparedBlack, ComparedWhite, OutsideWhite);
  WriteLn('K0_GOLDEN_COMPARE=PASS source=', PbmPath,
    ' golden=', GoldenW, 'x', GoldenH,
    ' screen=', ScreenW, 'x', ScreenH, ' scale=', Scale,
    ' black=', ComparedBlack, ' white=', ComparedWhite,
    ' outside-white=', OutsideWhite);
end;

procedure SetPpmPixel(var Pixels: TByteArray; Width, X, Y: LongInt; Black: Boolean);
var
  Offset: SizeInt;
  Value: Byte;
begin
  Offset := SizeInt((QWord(Y) * QWord(Width) + QWord(X)) * 3);
  if Black then Value := 0 else Value := 255;
  Pixels[Offset] := Value;
  Pixels[Offset + 1] := Value;
  Pixels[Offset + 2] := Value;
end;

procedure BuildScaledFixture(const Bits: TByteArray; GoldenW, GoldenH, WantedScale: LongInt;
  out Ppm: TByteArray; out ScreenW, ScreenH: LongInt);
var
  X, Y, SX, SY, GX, GY: LongInt;
  Offset: QWord;
  Black: Boolean;
begin
  ScreenW := GoldenW * WantedScale + 2;
  ScreenH := GoldenH * WantedScale + 2;
  SetLength(Ppm, SizeInt(QWord(ScreenW) * QWord(ScreenH) * 3));
  for Y := 0 to ScreenH - 1 do
    for X := 0 to ScreenW - 1 do
      SetPpmPixel(Ppm, ScreenW, X, Y, False);
  for GY := 0 to GoldenH - 1 do
    for GX := 0 to GoldenW - 1 do
    begin
      Offset := QWord(GY) * QWord((GoldenW + 7) div 8) + QWord(GX shr 3);
      Black := (Bits[SizeInt(Offset)] and (Byte($80) shr (GX and 7))) <> 0;
      if Black then
        for SY := 0 to WantedScale - 1 do
          for SX := 0 to WantedScale - 1 do
            SetPpmPixel(Ppm, ScreenW, 1 + GX * WantedScale + SX,
              1 + GY * WantedScale + SY, True);
    end;
end;

procedure SelfTest;
var
  Bits, Ppm: TByteArray;
  ScreenW, ScreenH, Scale, WantedScale: LongInt;
  ComparedBlack, ComparedWhite, OutsideWhite: QWord;
  FailedAsExpected: Boolean;
begin
  { Tiny 4x2 PBM: rows 0101 and 1010, MSB first. }
  SetLength(Bits, 2);
  Bits[0] := $50;
  Bits[1] := $A0;
  for WantedScale := 1 to 4 do
  begin
    BuildScaledFixture(Bits, 4, 2, WantedScale, Ppm, ScreenW, ScreenH);
    VerifyBuffers(Ppm, Bits, ScreenW, ScreenH, 4, 2, Scale,
      ComparedBlack, ComparedWhite, OutsideWhite);
    if Scale <> WantedScale then
      raise Exception.CreateFmt('selftest scale mismatch: wanted %d, got %d',
        [WantedScale, Scale]);
  end;

  { A one-pixel corruption in the white top-left logical cell must fail. }
  BuildScaledFixture(Bits, 4, 2, 2, Ppm, ScreenW, ScreenH);
  SetPpmPixel(Ppm, ScreenW, 1, 1, True);
  FailedAsExpected := False;
  try
    VerifyBuffers(Ppm, Bits, ScreenW, ScreenH, 4, 2, Scale,
      ComparedBlack, ComparedWhite, OutsideWhite);
  except
    on E: Exception do
      FailedAsExpected := True;
  end;
  if not FailedAsExpected then
    raise Exception.Create('selftest accepted a corrupted framebuffer pixel');
  WriteLn('K0_FRAME_VERIFY_SELFTEST=PASS scales=1,2,3,4 corrupted-pixel=REJECTED');
end;

begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    try
      SelfTest;
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'K0_FRAME_VERIFY_SELFTEST=FAIL ', E.Message);
        Halt(1);
      end;
    end;
    Halt(0);
  end;
  if ParamCount <> 2 then
  begin
    WriteLn(ErrOutput, 'usage: wsm_kernel_frame_ppm_verify <screenshot.ppm> <golden.pbm>');
    Halt(2);
  end;
  try
    Verify(ParamStr(1), ParamStr(2));
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'K0_GOLDEN_COMPARE=FAIL ', E.Message);
      Halt(1);
    end;
  end;
end.
