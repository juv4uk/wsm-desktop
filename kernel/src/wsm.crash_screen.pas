{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Екран аварії: те, що лишається на екрані після fatal-винятку.

  Навіщо окремий модуль. Fatal-шлях живе в `wsm.kernel_irq`, а поверхня
  екрана — у `wsm.desktop`; `wsm.desktop` уже залежить від IRQ, тож зворотна
  залежність замкнула б цикли. Тому стіл один раз прив'язує сюди живу
  поверхню (WsmCrashScreenBind), а fatal-шлях малює нею, не знаючи про стіл.

  Малюнок навмисно без шрифту: самі смуги та блоки. Шрифт, тема й кадровий
  буфер стола на момент аварії можуть бути зіпсовані — а смуги й блоки
  малюються прямими заливками GOP, тож видно навіть тоді, коли графіка
  зламалася. Вектор винятку видно як двійковий код у рядку блоків.
}
unit wsm.crash_screen;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.gop_surface;

const
  { Статуси WsmCrashScreenPaint. }
  WsmCrashScreenPainted = 0;
  WsmCrashScreenUnbound = 1;
  WsmCrashScreenBadGeometry = 2;

  { Кольори екрана аварії. Три різні, щоб знімок екрана можна було перевірити
    машинно: тло, верхня смуга й нижня смуга. }
  WsmCrashBackRed = 64;
  WsmCrashBackGreen = 0;
  WsmCrashBackBlue = 0;
  WsmCrashBandRed = 255;
  WsmCrashBandGreen = 0;
  WsmCrashBandBlue = 0;
  WsmCrashFootRed = 0;
  WsmCrashFootGreen = 0;
  WsmCrashFootBlue = 64;
  WsmCrashBitRed = 255;
  WsmCrashBitGreen = 255;
  WsmCrashBitBlue = 255;

{ Стіл прив'язує живу поверхню після того, як GOP готовий. }
procedure WsmCrashScreenBind(const Surface: TWsmGopSurface);
procedure WsmCrashScreenUnbind;
function WsmCrashScreenBound: Boolean;

{ Геометрія екрана аварії. Чиста функція: жодного доступу до відеопам'яті,
  тому її перевіряє самотест на будь-якому розмірі екрана. }
procedure WsmCrashScreenLayout(W, H: LongInt;
  var Band, Margin, BlockWidth, Gap, StripTop, StripHeight: LongInt);

{ Малює екран аварії для вказаного вектора. Повертає статус із const-ів вище;
  коли поверхня не прив'язана, не чіпає нічого (fail-closed). }
function WsmCrashScreenPaint(Vector: LongWord): Byte;

implementation

var
  BoundSurface: TWsmGopSurface;
  Bound: Boolean = False;

function ColorOf(Red, Green, Blue: Byte): TWsmGopColor;
begin
  ColorOf.Red := Red;
  ColorOf.Green := Green;
  ColorOf.Blue := Blue;
end;

procedure WsmCrashScreenBind(const Surface: TWsmGopSurface);
begin
  BoundSurface := Surface;
  Bound := Surface.Ready = 1;
end;

procedure WsmCrashScreenUnbind;
begin
  Bound := False;
  FillChar(BoundSurface, SizeOf(BoundSurface), 0);
end;

function WsmCrashScreenBound: Boolean;
begin
  WsmCrashScreenBound := Bound;
end;

procedure WsmCrashScreenLayout(W, H: LongInt;
  var Band, Margin, BlockWidth, Gap, StripTop, StripHeight: LongInt);
begin
  Band := H div 8;
  if Band < 8 then
    Band := 8;
  if Band > H div 4 then
    Band := H div 4;

  Margin := W div 32;
  if Margin < 2 then
    Margin := 2;

  Gap := Margin div 2;
  if Gap < 1 then
    Gap := 1;

  { 32 блоки — по одному на біт вектора. Ширина блоку не може бути меншою за
    піксель: на вузькому екрані блоки злипаються, і це краще за відсутність
    коду взагалі. }
  BlockWidth := (W - 2 * Margin - 31 * Gap) div 32;
  if BlockWidth < 1 then
    BlockWidth := 1;

  StripHeight := Band div 2;
  if StripHeight < 4 then
    StripHeight := 4;
  StripTop := H div 2 - StripHeight div 2;
end;

function WsmCrashScreenPaint(Vector: LongWord): Byte;
var
  S: TWsmGopSurface;
  W, H, Band, Margin, BlockWidth, Gap, StripTop, StripHeight: LongInt;
  I, X: LongInt;
begin
  WsmCrashScreenPaint := WsmCrashScreenUnbound;
  if not Bound then
    Exit;

  S := BoundSurface;
  if (S.Width < 16) or (S.Height < 16) then
  begin
    WsmCrashScreenPaint := WsmCrashScreenBadGeometry;
    Exit;
  end;

  { Стіл міг лишити власну область відсікання; екран аварії має право на весь
    екран, інакше від нього лишиться шматок. }
  WsmGopSurfaceSetClipWhole(S);

  W := LongInt(S.Width);
  H := LongInt(S.Height);
  WsmCrashScreenLayout(W, H, Band, Margin, BlockWidth, Gap, StripTop, StripHeight);

  WsmGopSurfaceFillRect(S, 0, 0, W, H,
    ColorOf(WsmCrashBackRed, WsmCrashBackGreen, WsmCrashBackBlue));
  WsmGopSurfaceFillRect(S, 0, 0, W, Band,
    ColorOf(WsmCrashBandRed, WsmCrashBandGreen, WsmCrashBandBlue));
  WsmGopSurfaceFillRect(S, 0, H - Band, W, H,
    ColorOf(WsmCrashFootRed, WsmCrashFootGreen, WsmCrashFootBlue));

  for I := 0 to 31 do
    if (Vector and (LongWord(1) shl I)) <> 0 then
    begin
      X := Margin + I * (BlockWidth + Gap);
      WsmGopSurfaceFillRect(S, X, StripTop, X + BlockWidth, StripTop + StripHeight,
        ColorOf(WsmCrashBitRed, WsmCrashBitGreen, WsmCrashBitBlue));
    end;

  WsmCrashScreenPaint := WsmCrashScreenPainted;
end;

end.
