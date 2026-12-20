{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка кольорового виводу (K3, #1326).

  Головне тут - не "файл створився", а що БАЙТИ в ньому правильн╕:
  порядок R, G, B ╕ те, що замальований п╕ксель д╕йсно д╕став кол╕р
  чорнила, а не паперу. PBM цього не показу╓, бо там один б╕т.

  Вив╕д латиницею: консоль CI не UTF-8.
}

program vy_ppm_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_frame, vy_ppm;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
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
  { 1x1, п╕ксель замальований: мусить бути р╕вно чорнило в порядку R,G,B. }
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
  { Порожн╕й кадр: ус╕ п╕ксел╕ - пап╕р. }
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
  { Нульовий кадр проходить ранн╕й вих╕д ╕ поверта╓ порожн╕й результат. }
  FrameInit(F, 0, 0);
  Rgb := FrameToRgb(F, Ink, Paper);
  Check('zero-size frame has no pixels', Length(Rgb) = 0, IntToStr(Length(Rgb)));
end;

procedure TestMixed;
var
  F: TFrame;
  Rgb: TRgbBytes;
begin
  { 2x1: л╕вий замальований, правий н╕. Перев╕ря╓, що кол╕р залежить
    в╕д п╕кселя, а не в╕д рядка. }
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
  { 1x2: верхн╕й пап╕р, нижн╕й чорнило. Ловить плутанину рядк╕в -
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

  { Прибира╓мо попередн╕й, ╕накше WritePpm чесно в╕дмовиться
    перезаписувати - ╕ тест перев╕ряв би не те. }
  if FileExists(Path) then
    DeleteFile(Path);

  Err := WritePpm(F, Path, Ink, Paper);
  Check('write succeeds', Err = '', Err);
  Check('file exists after write', FileExists(Path));

  if FileExists(Path) then
  begin
    AssignFile(H, Path);
    {$I-}
    Reset(H, 1);
    {$I+}
    if IOResult = 0 then
    begin
      N := 0;
      BlockRead(H, Buf[0], 64, N);
      CloseFile(H);
      Head := '';
      if N > 0 then
        SetLength(Head, N);
      if N > 0 then
        Move(Buf[0], Head[1], N);
      Check('header starts with P6', Copy(Head, 1, 2) = 'P6', Copy(Head, 1, 2));
      { Заголовок 'P6\n1 1\n255\n' - 11 байт╕в, дал╕ три байти п╕кселя. }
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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
