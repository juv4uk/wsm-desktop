{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ÷иведення кадру ÷ішні в чужий буфер пікселів.

  Навіщо окремий юніт. Кадр (vy_frame.TFrame) - це бітова маска:
  піксель або чорний, або ні. А поверхні, на які його треба вивести,
  різні й чужі: GOP у ядрі (32 біти на піксель, свій порядок каналів),
  полотно в браузері (RGBA), PBM у тестах (1 біт). Прив'язувати кадр
  до котроїсь із них означало б знову залежність, від якої K3 щойно
  позбувся.

  Тому тут одна функція й один опис цілі: де буфер, який крок рядка,
  скільки байтів на піксель, які кольори вважати переднім і заднім.
  Усе інше - справа того, хто кличе.

  Юніт не вживає SysUtils і не знає ні про ядро, ні про браузер.
}

unit vy_blit;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

uses
  vy_frame;

type
  { Куди малювати. Data - вказівник на початок буфера; рядки йдуть
    через Stride байтів, що може бути більше за Width*BytesPerPixel
    (так буває в GOP: ширина буфера вирівняна). }
  TBlitTarget = record
    Data: PByte;
    Width, Height: LongInt;      { у пікселях, скільки влазить }
    Stride: LongInt;             { байтів на рядок }
    BytesPerPixel: LongInt;      { 1, 2, 3 або 4 }
    Fg, Bg: LongInt;             { упакований колір, молодший байт - перший }
  end;

{ Малює кадр у ціль. Пікселі кадру, що не влізли в ціль, відкидаються -
  ні помилки, ні обрізання навпіл.

  Повертає кількість намальованих пікселів: це дає тесту що перевіряти,
  а тому, хто кличе, - підставу сказати "нічого не видно" замість
  мовчазного порожнього екрана. }
function BlitFrame(const F: TFrame; const T: TBlitTarget): Int64;

{ Скільки байтів потрібно під ціль - щоб той, хто виділяє пам'ять, не
  рахував це сам і не помилився на одиницю. }
function BlitBytesNeeded(Width, Height, Stride, BytesPerPixel: LongInt): Int64;

implementation

function BlitBytesNeeded(Width, Height, Stride, BytesPerPixel: LongInt): Int64;
var
  RowBytes: LongInt;
begin
  if (Width <= 0) or (Height <= 0) or (BytesPerPixel <= 0) then
    Exit(0);
  RowBytes := Width * BytesPerPixel;
  if Stride < RowBytes then
    Stride := RowBytes;
  Result := Int64(Stride) * Int64(Height - 1) + RowBytes;
end;

{ Записує один піксель. Байти йдуть від молодшого: так GOP у UEFI
  зберігає BGR у молодших трьох байтах, і так само зручно віддати
  RGBA в браузер - різниця лише в тому, яке число передали. }
procedure PutPixel(P: PByte; Bpp: LongInt; Color: LongInt);
begin
  P[0] := Byte(Color and $FF);
  if Bpp >= 2 then
    P[1] := Byte((Color shr 8) and $FF);
  if Bpp >= 3 then
    P[2] := Byte((Color shr 16) and $FF);
  if Bpp >= 4 then
    P[3] := Byte((Color shr 24) and $FF);
end;

function BlitFrame(const F: TFrame; const T: TBlitTarget): Int64;
var
  X, Y, W, H: LongInt;
  Src: PByte;
  Dst: PByte;
  Color: LongInt;
begin
  Result := 0;
  if (T.Data = nil) or (T.BytesPerPixel <= 0) then
    Exit;

  W := FrameW(F);
  H := FrameH(F);
  if W > T.Width then
    W := T.Width;
  if H > T.Height then
    H := T.Height;
  if (W <= 0) or (H <= 0) then
    Exit;

  for Y := 0 to H - 1 do
  begin
    Src := @F.Bits[Y * F.Stride];
    Dst := T.Data + Int64(Y) * Int64(T.Stride);
    for X := 0 to W - 1 do
    begin
      { FrameGet читає з урахуванням масштабу й відсікання - брати
        біт напряму означало б повторити цю логіку тут і розійтися з
        нею при першій же зміні. }
      if FrameGet(F, X, Y) then
        Color := T.Fg
      else
        Color := T.Bg;
      PutPixel(Dst + Int64(X) * Int64(T.BytesPerPixel), T.BytesPerPixel, Color);
      Inc(Result);
    end;
  end;
end;

end.
