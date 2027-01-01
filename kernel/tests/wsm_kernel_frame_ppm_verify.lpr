{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перевірка GOP PPM проти незмінного PBM еталона з урахуванням цілого масштабу 1..4.
  Поле поза відмасштабованим і центрованим полотном має бути білим.
}
program wsm_kernel_frame_ppm_verify;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  Classes,
  SysUtils;

type
  TByteArray = array of Byte;

var
  LastError: string;

{ У FPC mode винятків немає: кожна відмова повертає False і кладе причину сюди. }
function Fail(const Message_: string): Boolean;
begin
  LastError := Message_;
  Fail := False;
end;

function ReadByte(Stream: TStream; var Value: Byte): Boolean;
begin
  ReadByte := Stream.Read(Value, 1) = 1;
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
  ReadToken := '';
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
  begin
    LastError := 'unexpected end of image header';
    Exit;
  end;
  repeat
    ReadToken := ReadToken + Chr(C);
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

function ReadPpm(const Path: string; var Width, Height: LongInt; var Pixels: TByteArray): Boolean;
var
  Stream: TFileStream;
  Magic, W, H, MaxValue: string;
  PayloadSize: QWord;
begin
  LastError := '';
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  Magic := ReadToken(Stream);
  W := ReadToken(Stream);
  H := ReadToken(Stream);
  MaxValue := ReadToken(Stream);
  if LastError <> '' then
  begin
    Stream.Free;
    ReadPpm := False; Exit;
  end;
  if Magic <> 'P6' then
  begin
    Stream.Free;
    ReadPpm := Fail('screenshot is not binary P6 PPM'); Exit;
  end;
  Width := StrToInt(W);
  Height := StrToInt(H);
  if (Width < 1) or (Height < 1) or (Width > 16384) or (Height > 16384) then
  begin
    Stream.Free;
    ReadPpm := Fail('screenshot dimensions are outside the K0 range'); Exit;
  end;
  if MaxValue <> '255' then
  begin
    Stream.Free;
    ReadPpm := Fail('PPM max channel value must be 255'); Exit;
  end;
  PayloadSize := QWord(Width) * QWord(Height) * 3;
  if (PayloadSize > QWord(High(SizeInt))) or
     (QWord(Stream.Size - Stream.Position) <> PayloadSize) then
  begin
    Stream.Free;
    ReadPpm := Fail('PPM payload length does not match dimensions'); Exit;
  end;
  SetLength(Pixels, SizeInt(PayloadSize));
  if Length(Pixels) > 0 then
    Stream.ReadBuffer(Pixels[0], Length(Pixels));
  Stream.Free;
  ReadPpm := True;
end;

function ReadPbm(const Path: string; var Width, Height: LongInt; var Bits: TByteArray): Boolean;
var
  Stream: TFileStream;
  Magic, W, H: string;
  PayloadSize: QWord;
begin
  LastError := '';
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  Magic := ReadToken(Stream);
  W := ReadToken(Stream);
  H := ReadToken(Stream);
  if LastError <> '' then
  begin
    Stream.Free;
    ReadPbm := False; Exit;
  end;
  if Magic <> 'P4' then
  begin
    Stream.Free;
    ReadPbm := Fail('golden is not binary P4 PBM'); Exit;
  end;
  Width := StrToInt(W);
  Height := StrToInt(H);
  { Логічний кадр 960x540 або фізичний Full HD (кадр ядра x2). }
  if not (((Width = 960) and (Height = 540)) or ((Width = 1920) and (Height = 1080))) then
  begin
    Stream.Free;
    ReadPbm := Fail('golden dimensions must be 960x540 or 1920x1080'); Exit;
  end;
  PayloadSize := QWord((Width + 7) div 8) * QWord(Height);
  if QWord(Stream.Size - Stream.Position) <> PayloadSize then
  begin
    Stream.Free;
    ReadPbm := Fail('PBM payload length does not match dimensions'); Exit;
  end;
  SetLength(Bits, SizeInt(PayloadSize));
  if Length(Bits) > 0 then
    Stream.ReadBuffer(Bits[0], Length(Bits));
  Stream.Free;
  ReadPbm := True;
end;

function VerifyBuffers(const Ppm, Pbm: TByteArray;
  ScreenW, ScreenH, GoldenW, GoldenH: LongInt;
  var Scale: LongInt; var ComparedBlack, ComparedWhite, OutsideWhite: QWord): Boolean;
var
  FitX, FitY, DrawW, DrawH, OriginX, OriginY: LongInt;
  X, Y, RelX, RelY, GX, GY: LongInt;
  PpmOffset, PbmOffset, PpmSize, PbmSize: QWord;
  ExpectedBlack: Boolean;
  R, G, B: Byte;
begin
  LastError := '';
  if (ScreenW < 1) or (ScreenH < 1) or (GoldenW < 1) or (GoldenH < 1) then
    begin VerifyBuffers := Fail('image dimensions must be positive'); Exit; end;
  PpmSize := QWord(ScreenW) * QWord(ScreenH) * 3;
  PbmSize := QWord((GoldenW + 7) div 8) * QWord(GoldenH);
  if (PpmSize > QWord(High(SizeInt))) or (QWord(Length(Ppm)) <> PpmSize) then
    begin VerifyBuffers := Fail('PPM pixel buffer length does not match dimensions'); Exit; end;
  if QWord(Length(Pbm)) <> PbmSize then
    begin VerifyBuffers := Fail('PBM bit buffer length does not match dimensions'); Exit; end;
  if (ScreenW < GoldenW) or (ScreenH < GoldenH) then
    begin VerifyBuffers := Fail('QEMU GOP mode is smaller than the logical golden frame'); Exit; end;

  FitX := ScreenW div GoldenW;
  FitY := ScreenH div GoldenH;
  if FitX < FitY then
    Scale := FitX
  else
    Scale := FitY;
  if Scale > 4 then
    Scale := 4;
  if (Scale < 1) or (Scale > 4) then
    begin VerifyBuffers := Fail('logical golden frame does not fit at an integer scale from 1 to 4'); Exit; end;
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
          begin
            VerifyBuffers := Fail(Format('golden mismatch at logical (%d,%d), screen (%d,%d): expected black RGB, got (%d,%d,%d)',
              [GX, GY, X, Y, R, G, B]));
            Exit;
          end;
          Inc(ComparedBlack);
        end
        else
        begin
          if (R <> 255) or (G <> 255) or (B <> 255) then
          begin
            VerifyBuffers := Fail(Format('golden mismatch at logical (%d,%d), screen (%d,%d): expected white RGB, got (%d,%d,%d)',
              [GX, GY, X, Y, R, G, B]));
            Exit;
          end;
          Inc(ComparedWhite);
        end;
      end
      else
      begin
        if (R <> 255) or (G <> 255) or (B <> 255) then
          begin VerifyBuffers := Fail(Format('non-white GOP border pixel at screen (%d,%d)', [X, Y])); Exit; end;
        Inc(OutsideWhite);
      end;
    end;
  VerifyBuffers := True;
end;

function Verify(const PpmPath, PbmPath: string): Boolean;
var
  Ppm, Pbm: TByteArray;
  ScreenW, ScreenH, GoldenW, GoldenH, Scale: LongInt;
  ComparedBlack, ComparedWhite, OutsideWhite: QWord;
begin
  if not ReadPpm(PpmPath, ScreenW, ScreenH, Ppm) then
    begin Verify := False; Exit; end;
  if not ReadPbm(PbmPath, GoldenW, GoldenH, Pbm) then
    begin Verify := False; Exit; end;
  if not VerifyBuffers(Ppm, Pbm, ScreenW, ScreenH, GoldenW, GoldenH, Scale,
    ComparedBlack, ComparedWhite, OutsideWhite) then
    begin Verify := False; Exit; end;
  WriteLn('K0_GOLDEN_COMPARE=PASS source=', PbmPath,
    ' golden=', GoldenW, 'x', GoldenH,
    ' screen=', ScreenW, 'x', ScreenH, ' scale=', Scale,
    ' black=', ComparedBlack, ' white=', ComparedWhite,
    ' outside-white=', OutsideWhite);
  Verify := True;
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
  var Ppm: TByteArray; var ScreenW, ScreenH: LongInt);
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

function SelfTest: Boolean;
var
  Bits, Ppm: TByteArray;
  ScreenW, ScreenH, Scale, WantedScale: LongInt;
  ComparedBlack, ComparedWhite, OutsideWhite: QWord;
begin
  LastError := '';
  { Tiny 4x2 PBM: rows 0101 and 1010, MSB first. }
  SetLength(Bits, 2);
  Bits[0] := $50;
  Bits[1] := $A0;
  for WantedScale := 1 to 4 do
  begin
    BuildScaledFixture(Bits, 4, 2, WantedScale, Ppm, ScreenW, ScreenH);
    if not VerifyBuffers(Ppm, Bits, ScreenW, ScreenH, 4, 2, Scale,
      ComparedBlack, ComparedWhite, OutsideWhite) then
      begin SelfTest := False; Exit; end;
    if Scale <> WantedScale then
    begin
      SelfTest := Fail(Format('selftest scale mismatch: wanted %d, got %d',
        [WantedScale, Scale]));
      Exit;
    end;
  end;

  { A one-pixel corruption in the white top-left logical cell must fail. }
  BuildScaledFixture(Bits, 4, 2, 2, Ppm, ScreenW, ScreenH);
  SetPpmPixel(Ppm, ScreenW, 1, 1, True);
  if VerifyBuffers(Ppm, Bits, ScreenW, ScreenH, 4, 2, Scale,
    ComparedBlack, ComparedWhite, OutsideWhite) then
    begin SelfTest := Fail('selftest accepted a corrupted framebuffer pixel'); Exit; end;
  WriteLn('K0_FRAME_VERIFY_SELFTEST=PASS scales=1,2,3,4 corrupted-pixel=REJECTED');
  SelfTest := True;
end;

begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    if not SelfTest then
    begin
      WriteLn(StdErr, 'K0_FRAME_VERIFY_SELFTEST=FAIL ', LastError);
      Halt(1);
    end;
    Halt(0);
  end;
  if ParamCount <> 2 then
  begin
    WriteLn(ErrOutput, 'usage: wsm_kernel_frame_ppm_verify <screenshot.ppm> <golden.pbm>');
    Halt(2);
  end;
  if not Verify(ParamStr(1), ParamStr(2)) then
  begin
    WriteLn(StdErr, 'K0_GOLDEN_COMPARE=FAIL ', LastError);
    Halt(1);
  end;
end.
