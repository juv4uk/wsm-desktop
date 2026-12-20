{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  М╕сток: справжн╕й ст╕л В╕шн╕ на екран╕ ядра.

  До цього юн╕та ядро вм╕ло малювати лише статичну ягоду власним
  кодом (wsm.kernel_frame). Той код н╕чого не знав про vy_scene, тож
  ~В╕шня в ядр╕~ була окремою картинкою, а не тим самим ╕нтерфейсом,
  що на хост╕.

  Тут з'╓днан╕ дв╕ половини, як╕ вже були готов╕:

    vy_scene.BuildDesktop  - малю╓ ст╕л у TFrame (без SysUtils, K3)
    vy_blit.BlitFrame      - виводить TFrame у чужий буфер (K3)

  Цей юн╕т лише переклада╓ одне в одне два описи: TWsmGopSurface
  (як його в╕дда╓ BootInfo) ╕ TBlitTarget (як його чека╓ вив╕д).

  Головна пастка, ╕ вона в одному пол╕: у TWsmGopSurface Stride - це
  П╤КСЕЛ╤ на рядок, а в TBlitTarget - БАЙТИ. Переплутати означа╓
  зсунути кожен наступний рядок ╕ отримати косу картинку, яка при
  мал╕й ширин╕ ще й вигляда╓ майже правильно.

  Юн╕т не вжива╓ SysUtils.
}

unit wsm.scene_bridge;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  wsm.gop_surface, vy_frame, vy_wm, vy_scene, vy_blit;

{ Малю╓ ст╕л В╕шн╕ в поверхню GOP.

  Поверта╓ к╕льк╕сть намальованих п╕ксел╕в, або 0 якщо поверхня не
  готова. Нуль - не помилка сама по соб╕, але й не прив╕д вважати, що
  все гаразд: той, хто кличе, мусить його перев╕рити. }
function WsmDrawDesktop(const S: TWsmGopSurface;
  const Ink, Paper: TWsmGopColor): Int64;

{ Той самий ст╕л, але в кадр - щоб його можна було перев╕рити на хост╕
  без екрана. }
procedure WsmBuildDesktopFrame(out F: TFrame);

{ Ск╕льки байт╕в на рядок у ц╕й поверхн╕. Винесено окремо, бо саме
  тут найлегше помилитись, ╕ це варто перев╕ряти тестом. }
function WsmSurfaceStrideBytes(const S: TWsmGopSurface): Int64;

{ Упакований кол╕р так, як його чека╓ TBlitTarget: молодший байт -
  той, що йде в пам'ять першим. PixelFormat 1 = BGR, 0 = RGB
  (так визначено в BootInfo ABI). }
function WsmPackColor(const S: TWsmGopSurface; const C: TWsmGopColor): LongInt;

implementation

function WsmSurfaceStrideBytes(const S: TWsmGopSurface): Int64;
begin
  Result := Int64(S.Stride) * Int64(S.BytesPerPixel);
end;

function WsmPackColor(const S: TWsmGopSurface; const C: TWsmGopColor): LongInt;
begin
  if S.PixelFormat = 1 then
    Result := LongInt(C.Blue) or (LongInt(C.Green) shl 8) or (LongInt(C.Red) shl 16)
  else
    Result := LongInt(C.Red) or (LongInt(C.Green) shl 8) or (LongInt(C.Blue) shl 16);
end;

procedure WsmBuildDesktopFrame(out F: TFrame);
var
  Wm: TWm;
begin
  { BuildDesktop сам вибира╓ розм╕р сцени й сам ╕н╕ц╕ал╕зу╓ Wm. Тому
    Wm тут - лише приймач, а не налаштування. }
  BuildDesktop(Wm, F);
end;

function WsmDrawDesktop(const S: TWsmGopSurface;
  const Ink, Paper: TWsmGopColor): Int64;
var
  F: TFrame;
  T: TBlitTarget;
begin
  Result := 0;
  if (S.Base = nil) or (S.Ready = 0) then
    Exit;
  if (S.BytesPerPixel = 0) or (S.Width = 0) or (S.Height = 0) then
    Exit;

  WsmBuildDesktopFrame(F);

  T.Data := S.Base;
  T.Width := LongInt(S.Width);
  T.Height := LongInt(S.Height);
  T.Stride := LongInt(WsmSurfaceStrideBytes(S));
  T.BytesPerPixel := S.BytesPerPixel;
  T.Fg := WsmPackColor(S, Ink);
  T.Bg := WsmPackColor(S, Paper);
  Result := BlitFrame(F, T);
end;

end.
