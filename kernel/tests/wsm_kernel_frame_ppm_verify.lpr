{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_kernel_frame_ppm_verify;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils;

type
  TPixelBytes = array of Byte;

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
    raise Exception.Create('unexpected end of PPM header');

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
      { CRLF is one logical line ending; consume both before binary payload. }
      if C = 13 then
        if ReadByte(Stream, Following) and (Following <> 10) then
          Stream.Position := Stream.Position - 1;
      Exit;
    end;
  until False;
end;

procedure Verify(const Path: string);
var
  Stream: TFileStream;
  Payload: TPixelBytes;
  Magic, WidthText, HeightText, MaxText: string;
  Width, Height: Int64;
  ExpectedBytes, PixelCount, I, P: QWord;
  BackgroundCount, AccentCount, BerryCount, LeafCount: QWord;
  R, G, B: Byte;
begin
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    Magic := ReadToken(Stream);
    WidthText := ReadToken(Stream);
    HeightText := ReadToken(Stream);
    MaxText := ReadToken(Stream);

    if Magic <> 'P6' then
      raise Exception.Create('screenshot is not binary P6 PPM');
    Width := StrToInt64(WidthText);
    Height := StrToInt64(HeightText);
    if (Width < 320) or (Height < 200) or (Width > 16384) or (Height > 16384) then
      raise Exception.Create('screenshot dimensions are outside the K0 range');
    if MaxText <> '255' then
      raise Exception.Create('PPM max channel value must be 255');

    ExpectedBytes := QWord(Width) * QWord(Height) * 3;
    if ExpectedBytes > QWord(High(SizeInt)) then
      raise Exception.Create('PPM payload is too large for this verifier');
    if QWord(Stream.Size - Stream.Position) <> ExpectedBytes then
      raise Exception.Create('PPM payload length does not match its dimensions');

    SetLength(Payload, SizeInt(ExpectedBytes));
    if Length(Payload) > 0 then
      Stream.ReadBuffer(Payload[0], Length(Payload));

    BackgroundCount := 0;
    AccentCount := 0;
    BerryCount := 0;
    LeafCount := 0;
    PixelCount := ExpectedBytes div 3;

    for I := 0 to PixelCount - 1 do
    begin
      P := I * 3;
      R := Payload[SizeInt(P)];
      G := Payload[SizeInt(P + 1)];
      B := Payload[SizeInt(P + 2)];

      if (R = 13) and (G = 23) and (B = 39) then
        Inc(BackgroundCount);
      if (R = 232) and (G = 58) and (B = 82) then
        Inc(AccentCount);
      if (R = 228) and (G = 42) and (B = 71) then
        Inc(BerryCount);
      if (R = 60) and (G = 166) and (B = 94) then
        Inc(LeafCount);
    end;

    if BackgroundCount = 0 then
      raise Exception.Create('GOP screenshot has no K0 background pixels');
    if AccentCount = 0 then
      raise Exception.Create('GOP screenshot has no K0 accent pixels');
    if BerryCount = 0 then
      raise Exception.Create('GOP screenshot has no cherry pixels');
    if LeafCount = 0 then
      raise Exception.Create('GOP screenshot has no leaf pixels');

    WriteLn('K0_GOP_PPM=PASS dimensions=', Width, 'x', Height,
      ' background=', BackgroundCount,
      ' accent=', AccentCount,
      ' berries=', BerryCount,
      ' leaves=', LeafCount);
  finally
    Stream.Free;
  end;
end;

begin
  if ParamCount <> 1 then
  begin
    WriteLn(ErrOutput, 'usage: wsm_kernel_frame_ppm_verify <screenshot.ppm>');
    Halt(2);
  end;
  try
    Verify(ParamStr(1));
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'K0_GOP_PPM=FAIL ', E.Message);
      Halt(1);
    end;
  end;
end.
