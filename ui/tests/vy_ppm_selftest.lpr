{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка кольорового виводу (K3, #1326).

  Головне тут - не "файл створився", а що БАЙТИ в ньому правильні:
  порядок R, G, B і те, що замальований піксель дійсно дістав колір
  чорнила, а не паперу. PBM цього не показує, бо там один біт.

  Вивід латиницею: консоль CI не UTF-8.
}

program vy_ppm_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_frame, vy_ppm;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;
procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
end;

function B2H(B: Byte): string;
begin
  Result := IntToHex(B, 2);
end;

const
  Ink: TPpmColor = (R: $11; G: $22; B: $33);
  Paper: TPpmColor = (R: $AA; G: $BB; B: $CC);

procedure TestRgbOrder;
var
  F: TFrame;
  Rgb: TRgbBytes;
begin
  { 1x1, піксель замальований: мусить бути рівно чорнило в порядку R,G,B. }
  FrameInit(F, 1, 1);
  FrameSet(F, 0, 0, True);
  Rgb := FrameToRgb(F, Ink, Paper);
  Check('one pixel is 3 bytes', Length(Rgb) = 3, IntToStr(Length(Rgb)));
  Check('ink in R,G,B order', B2H(Rgb[0]) + B2H(Rgb[1]) + B2H(Rgb[2]) = '112233',
    B2H(Rgb[0]) + B2H(Rgb[1]) + B2H(Rgb[2]));
end;

procedure TestPaper;
var
  F: TFrame;
  Rgb: TRgbBytes;
begin
  { Порожній кадр: усі пікселі - папір. }
  FrameInit(F, 2, 1);
  Rgb := FrameToRgb(F, Ink, Paper);
  Check('empty frame is paper', Length(Rgb) = 6, IntToStr(Length(Rgb)));
  Check('paper colour first', B2H(Rgb[0]) + B2H(Rgb[1]) + B2H(Rgb[2]) = 'AABBCC',
    B2H(Rgb[0]) + B2H(Rgb[1]) + B2H(Rgb[2]));
end;

procedure TestZeroSize;
var
  F: TFrame;
  Rgb: TRgbBytes;
begin
  { Нульовий кадр проходить ранній вихід і повертає порожній результат. }
  FrameInit(F, 0, 0);
  Rgb := FrameToRgb(F, Ink, Paper);
  Check('zero-size frame has no pixels', Length(Rgb) = 0, IntToStr(Length(Rgb)));
end;

procedure TestMixed;
var
  F: TFrame;
  Rgb: TRgbBytes;
begin
  { 2x1: лівий замальований, правий ні. Перевіряє, що колір залежить
    від пікселя, а не від рядка. }
  FrameInit(F, 2, 1);
  FrameSet(F, 0, 0, True);
  Rgb := FrameToRgb(F, Ink, Paper);
  Check('mixed length', Length(Rgb) = 6, IntToStr(Length(Rgb)));
  Check('left is ink', B2H(Rgb[0]) + B2H(Rgb[1]) + B2H(Rgb[2]) = '112233',
    B2H(Rgb[0]) + B2H(Rgb[1]) + B2H(Rgb[2]));
  Check('right is paper', B2H(Rgb[3]) + B2H(Rgb[4]) + B2H(Rgb[5]) = 'AABBCC',
    B2H(Rgb[3]) + B2H(Rgb[4]) + B2H(Rgb[5]));
end;

procedure TestRows;
var
  F: TFrame;
  Rgb: TRgbBytes;
begin
  { 1x2: верхній папір, нижній чорнило. Ловить плутанину рядків -
    класична помилка, коли Stride беруть за ширину. }
  FrameInit(F, 1, 2);
  FrameSet(F, 0, 1, True);
  Rgb := FrameToRgb(F, Ink, Paper);
  Check('two rows length', Length(Rgb) = 6, IntToStr(Length(Rgb)));
  Check('top row paper', B2H(Rgb[0]) + B2H(Rgb[1]) + B2H(Rgb[2]) = 'AABBCC',
    B2H(Rgb[0]) + B2H(Rgb[1]) + B2H(Rgb[2]));
  Check('bottom row ink', B2H(Rgb[3]) + B2H(Rgb[4]) + B2H(Rgb[5]) = '112233',
    B2H(Rgb[3]) + B2H(Rgb[4]) + B2H(Rgb[5]));
end;

procedure TestWriteFile;
var
  F: TFrame;
  Path, Err: string;
  H: File;
  Buf: array[0..63] of Byte;
  N: LongInt;
  Head: string;
begin
  FrameInit(F, 1, 1);
  FrameSet(F, 0, 0, True);
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vy_ppm_selftest.ppm';

  { Прибираємо попередній, інакше WritePpm чесно відмовиться
    перезаписувати - і тест перевіряв би не те. }
  if FileExists(Path) then
    DeleteFile(Path);

  Err := WritePpm(F, Path, Ink, Paper);
  Check('write succeeds', Err = '', Err);
  Check('file exists after write', FileExists(Path));

  if FileExists(Path) then
  begin
    Assign(H, Path);
    {$I-}
    Reset(H, 1);
    {$I+}
    if IOResult = 0 then
    begin
      N := 0;
      BlockRead(H, Buf[0], 64, N);
      Close(H);
      Head := '';
      if N > 0 then
        SetLength(Head, N);
      if N > 0 then
        Move(Buf[0], Head[1], N);
      Check('header starts with P6', Copy(Head, 1, 2) = 'P6', Copy(Head, 1, 2));
      { Заголовок 'P6\n1 1\n255\n' - 11 байтів, далі три байти пікселя. }
      Check('pixel follows header',
        (Length(Head) >= 14) and
        (B2H(Buf[11]) + B2H(Buf[12]) + B2H(Buf[13]) = '112233'),
        IntToStr(Length(Head)));
    end
    else
      Check('file readable', False);
    DeleteFile(Path);
  end;
end;

procedure TestRefuses;
var
  F: TFrame;
  Path, Err: string;
begin
  FrameInit(F, 1, 1);
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vy_ppm_selftest_dup.ppm';
  if FileExists(Path) then
    DeleteFile(Path);
  Check('empty path refused', WritePpm(F, '', Ink, Paper) <> '');
  Err := WritePpm(F, Path, Ink, Paper);
  Check('first write ok', Err = '', Err);
  Err := WritePpm(F, Path, Ink, Paper);
  Check('second write refused', Err <> '', Err);
  if FileExists(Path) then
    DeleteFile(Path);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WriteLn('vy_ppm selftest');
  TestRgbOrder;
  TestPaper;
  TestZeroSize;
  TestMixed;
  TestRows;
  TestWriteFile;
  TestRefuses;
  WriteLn;
  WriteLn(Format('checks: %d, failures: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('FAILURES');
    Halt(1);
  end;
  WriteLn('WSM_PPM_SELFTEST_OK');
  Halt(0);
end.
