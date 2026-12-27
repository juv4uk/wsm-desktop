{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Місток: справжній стіл Вішні на екрані ядра.

  До цього юніта ядро вміло малювати лише статичну ягоду власним
  кодом (wsm.kernel_frame). Той код нічого не знав про vy_scene, тож
  ~Вішня в ядрі~ була окремою картинкою, а не тим самим інтерфейсом,
  що на хості.

  Тут з'єднані дві половини, які вже були готові:

    vy_scene.BuildDesktop  - малює стіл у TFrame (без SysUtils, K3)
    vy_blit.BlitFrame      - виводить TFrame у чужий буфер (K3)

  Цей юніт лише перекладає одне в одне два описи: TWsmGopSurface
  (як його віддає BootInfo) і TBlitTarget (як його чекає вивід).

  Головна пастка, і вона в одному полі: у TWsmGopSurface Stride - це
  ПІКСЕЛІ на рядок, а в TBlitTarget - БАЙТИ. Переплутати означає
  зсунути кожен наступний рядок і отримати косу картинку, яка при
  малій ширині ще й виглядає майже правильно.

  Юніт не вживає SysUtils.
}

unit wsm.scene_bridge;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.gop_surface, vy_wm_types, vy_frame, vy_wm, vy_scene, vy_blit;

{ Малює стіл Вішні в поверхню GOP.

  Повертає кількість намальованих пікселів, або 0 якщо поверхня не
  готова. Нуль - не помилка сама по собі, але й не привід вважати, що
  все гаразд: той, хто кличе, мусить його перевірити. }
function WsmDrawDesktop(const S: TWsmGopSurface;
  const Ink, Paper: TWsmGopColor): Int64;

{ Той самий стіл, але в кадр - щоб його можна було перевірити на хості
  без екрана. }
procedure WsmBuildDesktopFrame(var F: TFrame);

{ Скільки байтів на рядок у цій поверхні. Винесено окремо, бо саме
  тут найлегше помилитись, і це варто перевіряти тестом. }
function WsmSurfaceStrideBytes(const S: TWsmGopSurface): Int64;

{ Упакований колір так, як його чекає TBlitTarget: молодший байт -
  той, що йде в пам'ять першим. PixelFormat 1 = BGR, 0 = RGB
  (так визначено в BootInfo ABI). }
function WsmPackColor(const S: TWsmGopSurface; const C: TWsmGopColor): LongInt;

implementation

function WsmSurfaceStrideBytes(const S: TWsmGopSurface): Int64;
begin
  WsmSurfaceStrideBytes := Int64(S.Stride) * Int64(S.BytesPerPixel);
end;

function WsmPackColor(const S: TWsmGopSurface; const C: TWsmGopColor): LongInt;
begin
  if S.PixelFormat = 1 then
    WsmPackColor := LongInt(C.Blue) or (LongInt(C.Green) shl 8) or (LongInt(C.Red) shl 16)
  else
    WsmPackColor := LongInt(C.Red) or (LongInt(C.Green) shl 8) or (LongInt(C.Blue) shl 16);
end;

procedure WsmBuildDesktopFrame(var F: TFrame);
var
  Wm: TWm;
begin
  { BuildDesktop сам вибирає розмір сцени й сам ініціалізує Wm. Тому
    Wm тут - лише приймач, а не налаштування. }
  BuildDesktop(Wm, F);
end;

function WsmDrawDesktop(const S: TWsmGopSurface;
  const Ink, Paper: TWsmGopColor): Int64;
var
  F: TFrame;
  T: TBlitTarget;
begin
  WsmDrawDesktop := 0;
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
  WsmDrawDesktop := BlitFrame(F, T);
end;

end.
