{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Виведення кадру В╕шн╕ в чужий буфер п╕ксел╕в.

  Нав╕що окремий юн╕т. Кадр (vy_frame.TFrame) - це б╕това маска:
  п╕ксель або чорний, або н╕. А поверхн╕, на як╕ його треба вивести,
  р╕зн╕ й чуж╕: GOP у ядр╕ (32 б╕ти на п╕ксель, св╕й порядок канал╕в),
  полотно в браузер╕ (RGBA), PBM у тестах (1 б╕т). Прив'язувати кадр
  до котро╖сь ╕з них означало б знову залежн╕сть, в╕д яко╖ K3 щойно
  позбувся.

  Тому тут одна функц╕я й один опис ц╕л╕: де буфер, який крок рядка,
  ск╕льки байт╕в на п╕ксель, як╕ кольори вважати передн╕м ╕ задн╕м.
  Усе ╕нше - справа того, хто кличе.

  Юн╕т не вжива╓ SysUtils ╕ не зна╓ н╕ про ядро, н╕ про браузер.
}

unit vy_blit;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_frame;

type
  { Куди малювати. Data - вказ╕вник на початок буфера; рядки йдуть
    через Stride байт╕в, що може бути б╕льше за Width*BytesPerPixel
    (так бува╓ в GOP: ширина буфера вир╕вняна). }
  TBlitTarget = record
    Data: PByte;
    Width, Height: LongInt;      { у п╕кселях, ск╕льки влазить }
    Stride: LongInt;             { байт╕в на рядок }
    BytesPerPixel: LongInt;      { 1, 2, 3 або 4 }
    Fg, Bg: LongInt;             { упакований кол╕р, молодший байт - перший }
  end;

{ Малю╓ кадр у ц╕ль. П╕ксел╕ кадру, що не вл╕зли в ц╕ль, в╕дкидаються -
  н╕ помилки, н╕ обр╕зання навп╕л.

  Поверта╓ к╕льк╕сть намальованих п╕ксел╕в: це да╓ тесту що перев╕ряти,
  а тому, хто кличе, - п╕дставу сказати "н╕чого не видно" зам╕сть
  мовчазного порожнього екрана. }
function BlitFrame(const F: TFrame; const T: TBlitTarget): Int64;

{ Ск╕льки байт╕в потр╕бно п╕д ц╕ль - щоб той, хто вид╕ля╓ пам'ять, не
  рахував це сам ╕ не помилився на одиницю. }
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

{ Запису╓ один п╕ксель. Байти йдуть в╕д молодшого: так GOP у UEFI
  збер╕га╓ BGR у молодших трьох байтах, ╕ так само зручно в╕ддати
  RGBA в браузер - р╕зниця лише в тому, яке число передали. }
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
      { FrameGet чита╓ з урахуванням масштабу й в╕дс╕кання - брати
        б╕т напряму означало б повторити цю лог╕ку тут ╕ роз╕йтися з
        нею при перш╕й же зм╕н╕. }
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
