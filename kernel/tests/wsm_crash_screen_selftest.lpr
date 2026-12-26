{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест wsm.crash_screen: екран аварії малюється у власний буфер.
  Відеокарти не торкається — та сама поверхня, що й у wsm_gop_* самотестах. }
program wsm_crash_screen_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, wsm.gop_surface, wsm.crash_screen;

const
  W = 320;
  H = 180;
  Bpp = 4;

type
  TRgb = record
    Red, Green, Blue: Byte;
  end;

var
  Failures: LongInt;
  Checks: LongInt;
  Buf: array[0..W * H * Bpp - 1] of Byte;
  Surface: TWsmGopSurface;

procedure Check(const Cond: Boolean; const What: string);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function ColorOf(Red, Green, Blue: Byte): TWsmGopColor;
begin
  Result.Red := Red;
  Result.Green := Green;
  Result.Blue := Blue;
end;

{ Піксель читаємо з буфера тим самим порядком байтів, що задає формат. }
function PixelAt(X, Y: LongInt): TRgb;
var
  Ofs: LongInt;
begin
  Ofs := (Y * W + X) * Bpp;
  if Surface.PixelFormat = WSM_GOP_PIXEL_BGR then
  begin
    Result.Blue := Buf[Ofs];
    Result.Green := Buf[Ofs + 1];
    Result.Red := Buf[Ofs + 2];
  end
  else
  begin
    Result.Red := Buf[Ofs];
    Result.Green := Buf[Ofs + 1];
    Result.Blue := Buf[Ofs + 2];
  end;
end;

function Same(const P: TRgb; Red, Green, Blue: Byte): Boolean;
begin
  Result := (P.Red = Red) and (P.Green = Green) and (P.Blue = Blue);
end;

procedure ResetBuffer;
begin
  FillChar(Buf, SizeOf(Buf), $A5);
end;

function InitSurface: Boolean;
begin
  FillChar(Surface, SizeOf(Surface), 0);
  Result := WsmGopSurfaceInit(Surface, @Buf[0], SizeOf(Buf), W, H, W,
    Bpp, WSM_GOP_PIXEL_BGR) = WSM_GOP_STATUS_OK;
end;

var
  Band, Margin, BlockWidth, Gap, StripTop, StripHeight: LongInt;
  Status: Byte;
  X, Y, I: LongInt;
  StripWhites: LongInt;
  Outside: LongInt;

begin
  Failures := 0;
  Checks := 0;
  ResetBuffer;

  { 1. Без прив'язки екран аварії не малює нічого: fail-closed. }
  WsmCrashScreenUnbind;
  Status := WsmCrashScreenPaint(14);
  Check(Status = WsmCrashScreenUnbound, 'unbound surface refuses to paint');
  Outside := 0;
  for I := 0 to SizeOf(Buf) - 1 do
    if Buf[I] <> $A5 then
      Inc(Outside);
  Check(Outside = 0, 'unbound surface leaves the framebuffer untouched');
  Check(not WsmCrashScreenBound, 'surface is not reported as bound');

  { 2. Геометрія: чиста функція, перевіряємо на трьох екранах. }
  WsmCrashScreenLayout(W, H, Band, Margin, BlockWidth, Gap, StripTop, StripHeight);
  Check(Band >= 8, 'top band is at least eight pixels');
  Check(BlockWidth >= 1, 'code block is at least one pixel wide');
  Check(StripTop > Band, 'code strip sits below the top band');
  Check(StripTop + StripHeight < H - Band, 'code strip sits above the bottom band');
  WsmCrashScreenLayout(16, 16, Band, Margin, BlockWidth, Gap, StripTop, StripHeight);
  Check(BlockWidth >= 1, 'narrow screen still gets a code block');
  Check(Band >= 1, 'narrow screen still gets a band');
  WsmCrashScreenLayout(3840, 2160, Band, Margin, BlockWidth, Gap, StripTop, StripHeight);
  Check(StripTop + StripHeight <= 2160 - Band, '4K layout keeps the strip inside');

  { 3. Малювання: спершу залитий білим буфер, щоб бачити, що екран справді
       перемальовано, а не лишився попередній кадр. }
  ResetBuffer;
  FillChar(Buf, SizeOf(Buf), $FF);
  Check(InitSurface, 'surface initialises on the test buffer');
  WsmCrashScreenBind(Surface);
  Check(WsmCrashScreenBound, 'bound surface is reported as bound');

  Status := WsmCrashScreenPaint(2);
  Check(Status = WsmCrashScreenPainted, 'fatal fault paints the crash screen');
  Check(Same(PixelAt(2, 2), WsmCrashBandRed, WsmCrashBandGreen, WsmCrashBandBlue),
    'top band uses the band colour');
  Check(Same(PixelAt(2, H - 2), WsmCrashFootRed, WsmCrashFootGreen, WsmCrashFootBlue),
    'bottom band uses the footer colour');
  { Геометрію перечитуємо саме для цього екрана: попередні виклики міняли
    розміри, а перевірка мусить рахувати від того кадру, що намальований. }
  WsmCrashScreenLayout(W, H, Band, Margin, BlockWidth, Gap, StripTop, StripHeight);
  Check(Same(PixelAt(W div 2, H - Band - 2),
    WsmCrashBackRed, WsmCrashBackGreen, WsmCrashBackBlue),
    'the desktop is replaced by the crash background');

  { 4. Вектор видно як код: у вектора 2 встановлено рівно біт 1. }
  WsmCrashScreenLayout(W, H, Band, Margin, BlockWidth, Gap, StripTop, StripHeight);
  X := Margin + 1 * (BlockWidth + Gap);
  Y := StripTop + StripHeight div 2;
  Check(Same(PixelAt(X + BlockWidth div 2, Y),
    WsmCrashBitRed, WsmCrashBitGreen, WsmCrashBitBlue),
    'set vector bit is drawn as a bright block');
  X := Margin + 0 * (BlockWidth + Gap);
  Check(Same(PixelAt(X + BlockWidth div 2, Y),
    WsmCrashBackRed, WsmCrashBackGreen, WsmCrashBackBlue),
    'clear vector bit stays background');
  X := Margin + 2 * (BlockWidth + Gap);
  Check(Same(PixelAt(X + BlockWidth div 2, Y),
    WsmCrashBackRed, WsmCrashBackGreen, WsmCrashBackBlue),
    'the next clear bit stays background too');

  { 5. Кількість яскравих блоків дорівнює кількості встановлених біт. }
  StripWhites := 0;
  for I := 0 to 31 do
  begin
    X := Margin + I * (BlockWidth + Gap) + BlockWidth div 2;
    if Same(PixelAt(X, Y), WsmCrashBitRed, WsmCrashBitGreen, WsmCrashBitBlue) then
      Inc(StripWhites);
  end;
  Check(StripWhites = 1, 'one set bit draws exactly one block');

  { 6. Інший вектор малює інший код. }
  Status := WsmCrashScreenPaint($80000001);
  Check(Status = WsmCrashScreenPainted, 'second fault repaints the screen');
  StripWhites := 0;
  for I := 0 to 31 do
  begin
    X := Margin + I * (BlockWidth + Gap) + BlockWidth div 2;
    if Same(PixelAt(X, Y), WsmCrashBitRed, WsmCrashBitGreen, WsmCrashBitBlue) then
      Inc(StripWhites);
  end;
  Check(StripWhites = 2, 'two set bits draw exactly two blocks');

  WriteLn('WSM_CRASH_SCREEN_SELFTEST checks=', Checks, ' failures=', Failures);
  if Failures = 0 then
  begin
    WriteLn('WSM_CRASH_SCREEN_SELFTEST=PASS');
    Halt(0);
  end;
  WriteLn('WSM_CRASH_SCREEN_SELFTEST=FAIL');
  Halt(1);
end.
