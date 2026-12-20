{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ðÏÂÁÊÔÏ×Á ÐÅÒÅ×¦ÒËÁ ËÁÄÒÕ QEMU ÐÒÏÔÉ ÚÁÔ×ÅÒÄÖÅÎÏÇÏ PBM P4 (ÓÔÁÒÔÏ×ÉÊ ÓÔ¦Ì, ui/expected/kernel-boot.pbm).
  GOP ËÁÄÒ ×ÉÒ¦×ÎÀ¤ÔØÓÑ ÐÏ ÃÅÎÔÒÕ; ×ÓÅ ÐÏÌÅ ÐÏÚÁ ÅÔÁÌÏÎÏÍ ÍÁ¤ ÂÕÔÉ Â¦ÌÉÍ.
}
program wsm_kernel_frame_ppm_verify;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
    if (Width <> 960) or (Height <> 540) then
      raise Exception.Create('golden dimensions must remain 960x540');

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

procedure Verify(const PpmPath, PbmPath: string);
var
  Ppm, Pbm: TByteArray;
  ScreenW, ScreenH, GoldenW, GoldenH: LongInt;
  OriginX, OriginY, Scale, ScaleX, ScaleY: LongInt;
  X, Y, GX, GY: LongInt;
  PpmOffset, PbmOffset: QWord;
  ExpectedBlack: Boolean;
  R, G, B: Byte;
  ComparedBlack, ComparedWhite, OutsideWhite: QWord;
begin
  ReadPpm(PpmPath, ScreenW, ScreenH, Ppm);
  ReadPbm(PbmPath, GoldenW, GoldenH, Pbm);

  if (ScreenW < GoldenW) or (ScreenH < GoldenH) then
    raise Exception.Create('QEMU GOP mode is smaller than the 960x540 golden frame');

  ScaleX := ScreenW div GoldenW;
  ScaleY := ScreenH div GoldenH;
  if ScaleX < ScaleY then
    Scale := ScaleX
  else
    Scale := ScaleY;
  if Scale > 4 then
    Scale := 4;
  if Scale < 1 then
    raise Exception.Create('QEMU GOP mode is too small for the golden frame');
  OriginX := (ScreenW - GoldenW * Scale) div 2;
  OriginY := (ScreenH - GoldenH * Scale) div 2;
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

      if (X >= OriginX) and (X < OriginX + GoldenW * Scale) and
         (Y >= OriginY) and (Y < OriginY + GoldenH * Scale) then
      begin
        GX := (X - OriginX) div Scale;
        GY := (Y - OriginY) div Scale;
        PbmOffset := QWord(GY) * QWord((GoldenW + 7) div 8) + QWord(GX shr 3);
        ExpectedBlack :=
          (Pbm[SizeInt(PbmOffset)] and (Byte($80) shr (GX and 7))) <> 0;

        if ExpectedBlack then
        begin
          if (R <> 0) or (G <> 0) or (B <> 0) then
            raise Exception.CreateFmt('golden mismatch at (%d,%d): expected black RGB, got (%d,%d,%d)',
              [GX, GY, R, G, B]);
          Inc(ComparedBlack);
        end
        else
        begin
          if (R <> 255) or (G <> 255) or (B <> 255) then
            raise Exception.CreateFmt('golden mismatch at (%d,%d): expected white RGB, got (%d,%d,%d)',
              [GX, GY, R, G, B]);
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

  WriteLn('K0_GOLDEN_COMPARE=PASS source=ui/expected/kernel-boot.pbm',
    ' golden=', GoldenW, 'x', GoldenH,
    ' screen=', ScreenW, 'x', ScreenH,
    ' scale=', Scale,
    ' black=', ComparedBlack,
    ' white=', ComparedWhite,
    ' outside-white=', OutsideWhite);
end;

begin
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
