{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кадр Вішні у кольоровий файл PPM (P6).

  Навіщо, якщо є PBM. PBM - один біт, і на ньому не видно ні кольору
  інтерфейсу, ні того, що місток vy_blit узагалі працює: бітова маска
  й бітова маска збігаються незалежно від того, чи правильно
  розкладено байти в пікселі.

  PPM пишеться тим самим BlitFrame, що піде в GOP ядра й у полотно
  браузера. Тобто це не окремий шлях для звіту, а той самий, тільки
  поверхня інша. Якщо тут видно правильну картинку - місток
  правильний.

  Юніт не вживає SysUtils.
}

unit vy_ppm;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

interface

uses
  vy_frame;

type
  { Свій тип, а не TBytes: TBytes живе в SysUtils, а цей юніт навмисно
    його не вживає - інакше шар, від якого ми щойно позбулись
    залежності, повернувся б через чорний хід. }
  TRgbBytes = array of Byte;

  TPpmColor = record
    R, G, B: Byte;
  end;

{ Пише кадр як P6. Порожній рядок - успіх, інакше текст причини.

  Кольори задаються окремо для замальованого й незамальованого
  пікселя: кадр двобарвний, і саме ці два кольори й задають вигляд. }
function WritePpm(const F: TFrame; const Path: string;
  const Ink, Paper: TPpmColor): string;

{ Той самий кадр, але в пам'ять: корисний тестам, які не хочуть
  чіпати диск. }
function FrameToRgb(const F: TFrame; const Ink, Paper: TPpmColor): TRgbBytes;

implementation

uses
  vy_os_types, vy_os, vy_blit;

{ Упаковує колір так, як його читає BlitFrame: молодший байт перший.
  Для P6 порядок у файлі - R, G, B, тож саме R і буде молодшим. }
function PackRgb(const C: TPpmColor): LongInt;
begin
  Result := LongInt(C.R) or (LongInt(C.G) shl 8) or (LongInt(C.B) shl 16);
end;

function FrameToRgb(const F: TFrame; const Ink, Paper: TPpmColor): TRgbBytes;
var
  T: TBlitTarget;
  W, H: LongInt;
begin
  Result := nil;
  W := FrameW(F);
  H := FrameH(F);
  if (W <= 0) or (H <= 0) then
    Exit;

  SetLength(Result, BlitBytesNeeded(W, H, W * 3, 3));
  if Length(Result) = 0 then
    Exit;

  T.Data := @Result[0];
  T.Width := W;
  T.Height := H;
  T.Stride := W * 3;
  T.BytesPerPixel := 3;
  T.Fg := PackRgb(Ink);
  T.Bg := PackRgb(Paper);
  BlitFrame(F, T);
end;

function WritePpm(const F: TFrame; const Path: string;
  const Ink, Paper: TPpmColor): string;
var
  Rgb: TRgbBytes;
  Header: string;
  Handle: File;
begin
  { Порожнє ім'я в FPC означає стандартний вивід, і CloseFile його
    закриє - та сама пастка, що в WritePbm. }
  if Path = '' then
    Exit('порожній шлях');
  if OsFileExists(Path) = osOk then
    Exit('файл уже існує, не перезаписую: ' + Path);

  Rgb := FrameToRgb(F, Ink, Paper);
  if Length(Rgb) = 0 then
    Exit('порожній кадр');

  Header := 'P6' + #10 + OsIntToStr(FrameW(F)) + ' ' +
    OsIntToStr(FrameH(F)) + #10 + '255' + #10;

  AssignFile(Handle, Path);
  {$I-}
  Rewrite(Handle, 1);
  {$I+}
  if IOResult <> 0 then
    Exit('не вдалося створити файл: ' + Path);
  {$I-}
  BlockWrite(Handle, Header[1], Length(Header));
  {$I+}
  if IOResult <> 0 then
  begin
    CloseFile(Handle);
    Exit('не вдалося записати заголовок: ' + Path);
  end;
  {$I-}
  BlockWrite(Handle, Rgb[0], Length(Rgb));
  {$I+}
  if IOResult <> 0 then
  begin
    CloseFile(Handle);
    Exit('не вдалося записати пікселі: ' + Path);
  end;
  {$I-}
  CloseFile(Handle);
  {$I+}
  if IOResult <> 0 then
    Exit('не вдалося закрити файл: ' + Path);
  Result := '';
end;

end.
