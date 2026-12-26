{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка виведення кадру в чужий буфер (K3, #1326).

  Місток перевіряється тут, а не в ядрі, бо ядро ще не на main. Якщо
  він неправильний, то неправильний однаково і для GOP, і для браузера.

  Гострі місця, зафіксовані явно:

    - порядок байтів у пікселі: молодший байт перший;
    - 1, 2, 3 і 4 байти на піксель;
    - Stride більший за Width*BytesPerPixel (GOP вирівнює рядки);
    - кадр більший за ціль - обрізається, а не псує сусідні рядки;
    - кадр менший за ціль - решта буфера не чіпається.

  Вивід латиницею: консоль CI не UTF-8, і кириличні мітки
  перетворюються на знаки питання - це вже було в vy_os_selftest.
}

program vy_blit_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_frame, vy_blit;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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

function HexByte(B: Byte): string;
begin
  Result := IntToHex(B, 2);
end;

{ Рядок байтів у шістнадцятковому вигляді - щоб бачити порядок каналів,
  а не здогадуватись про нього. }
function RowHex(P: PByte; N: LongInt): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to N - 1 do
    Result := Result + HexByte(P[I]);
end;

procedure TestByteOrder;
var
  F: TFrame;
  Buf: array[0..15] of Byte;
  T: TBlitTarget;
  N: Int64;
begin
  FillChar(Buf, SizeOf(Buf), 0);

  { Кадр 1x1, піксель замальований. }
  FrameInit(F, 1, 1);
  FrameSet(F, 0, 0, True);

  T.Data := @Buf[0];
  T.Width := 1;
  T.Height := 1;
  T.Stride := 4;
  T.BytesPerPixel := 4;
  T.Fg := $04030201;      { молодший байт 01 - перший у буфері }
  T.Bg := 0;

  N := BlitFrame(F, T);
  Check('one pixel drawn', N = 1, IntToStr(N));
  Check('byte order low-first', RowHex(@Buf[0], 4) = '01020304',
    RowHex(@Buf[0], 4));
end;

procedure TestBpp;
var
  F: TFrame;
  Buf: array[0..15] of Byte;
  T: TBlitTarget;
begin
  FrameInit(F, 1, 1);
  FrameSet(F, 0, 0, True);

  T.Data := @Buf[0];
  T.Width := 1;
  T.Height := 1;
  T.Fg := $0A0B0C;
  T.Bg := 0;

  T.Stride := 1; T.BytesPerPixel := 1;
  FillChar(Buf, SizeOf(Buf), 0);
  BlitFrame(F, T);
  Check('bpp1 writes one byte', RowHex(@Buf[0], 1) = '0C', RowHex(@Buf[0], 1));

  T.Stride := 2; T.BytesPerPixel := 2;
  FillChar(Buf, SizeOf(Buf), 0);
  BlitFrame(F, T);
  Check('bpp2 writes two bytes', RowHex(@Buf[0], 2) = '0C0B', RowHex(@Buf[0], 2));

  T.Stride := 3; T.BytesPerPixel := 3;
  FillChar(Buf, SizeOf(Buf), 0);
  BlitFrame(F, T);
  Check('bpp3 writes three bytes', RowHex(@Buf[0], 3) = '0C0B0A',
    RowHex(@Buf[0], 3));
end;

procedure TestStride;
var
  F: TFrame;
  Buf: array[0..15] of Byte;
  T: TBlitTarget;
begin
  { Кадр 2x2, усі пікселі замальовані. Stride 8 при 2 пікселях по 2
    байти - тобто між рядками 4 байти запасу. }
  FrameInit(F, 2, 2);
  FrameSet(F, 0, 0, True);
  FrameSet(F, 1, 0, True);
  FrameSet(F, 0, 1, True);
  FrameSet(F, 1, 1, True);

  FillChar(Buf, SizeOf(Buf), $EE);
  T.Data := @Buf[0];
  T.Width := 2;
  T.Height := 2;
  T.Stride := 8;
  T.BytesPerPixel := 2;
  T.Fg := $0B0C;
  T.Bg := $0000;

  BlitFrame(F, T);
  Check('row0 written', RowHex(@Buf[0], 4) = '0C0B0C0B', RowHex(@Buf[0], 4));
  { Байти 4..7 - запас рядка, мусять лишитись недоторканими. }
  Check('stride padding untouched', RowHex(@Buf[4], 4) = 'EEEEEEEE',
    RowHex(@Buf[4], 4));
  Check('row1 at stride offset', RowHex(@Buf[8], 4) = '0C0B0C0B',
    RowHex(@Buf[8], 4));
end;

procedure TestClip;
var
  F: TFrame;
  Buf: array[0..15] of Byte;
  T: TBlitTarget;
  N: Int64;
begin
  { Кадр 4x4, ціль 2x2 - мусить намалювати рівно 4 пікселі й не
    вилізти за межі буфера. }
  FrameInit(F, 4, 4);
  FrameSet(F, 0, 0, True);
  FrameSet(F, 1, 0, True);
  FrameSet(F, 0, 1, True);
  FrameSet(F, 1, 1, True);

  FillChar(Buf, SizeOf(Buf), 0);
  T.Data := @Buf[0];
  T.Width := 2;
  T.Height := 2;
  T.Stride := 4;
  T.BytesPerPixel := 1;
  T.Fg := $FF;
  T.Bg := $00;

  N := BlitFrame(F, T);
  Check('clip counts only fitted pixels', N = 4, IntToStr(N));
  Check('clip wrote exactly 4 bytes', RowHex(@Buf[0], 4) = 'FFFF0000',
    RowHex(@Buf[0], 4));
end;

procedure TestSmaller;
var
  F: TFrame;
  Buf: array[0..15] of Byte;
  T: TBlitTarget;
begin
  { Кадр 1x1 у ціль 2x2: решта буфера мусить лишитись як була. }
  FrameInit(F, 1, 1);
  FrameSet(F, 0, 0, True);

  FillChar(Buf, SizeOf(Buf), $77);
  T.Data := @Buf[0];
  T.Width := 2;
  T.Height := 2;
  T.Stride := 4;
  T.BytesPerPixel := 2;
  T.Fg := $0102;
  T.Bg := $0000;

  BlitFrame(F, T);
  Check('only first pixel written', RowHex(@Buf[0], 2) = '0201', RowHex(@Buf[0], 2));
  Check('rest untouched', RowHex(@Buf[2], 6) = '777777777777', RowHex(@Buf[2], 6));
end;

procedure TestBytesNeeded;
begin
  Check('needed for 4x2x2', BlitBytesNeeded(4, 2, 0, 2) = 16,
    IntToStr(BlitBytesNeeded(4, 2, 0, 2)));
  { Stride більший - рахується з ним. }
  Check('needed honours stride', BlitBytesNeeded(4, 2, 10, 2) = 18,
    IntToStr(BlitBytesNeeded(4, 2, 10, 2)));
  Check('needed zero on empty', BlitBytesNeeded(0, 2, 4, 4) = 0, '');
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WriteLn('vy_blit selftest');
  TestByteOrder;
  TestBpp;
  TestStride;
  TestClip;
  TestSmaller;
  TestBytesNeeded;
  WriteLn;
  WriteLn(Format('checks: %d, failures: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('FAILURES');
    Halt(1);
  end;
  WriteLn('WSM_BLIT_SELFTEST_OK');
  Halt(0);
end.
