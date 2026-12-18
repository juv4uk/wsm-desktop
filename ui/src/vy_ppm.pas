{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кадр В╕шн╕ у кольоровий файл PPM (P6).

  Нав╕що, якщо ╓ PBM. PBM - один б╕т, ╕ на ньому не видно н╕ кольору
  ╕нтерфейсу, н╕ того, що м╕сток vy_blit узагал╕ працю╓: б╕това маска
  й б╕това маска зб╕гаються незалежно в╕д того, чи правильно
  розкладено байти в п╕ксел╕.

  PPM пишеться тим самим BlitFrame, що п╕де в GOP ядра й у полотно
  браузера. Тобто це не окремий шлях для зв╕ту, а той самий, т╕льки
  поверхня ╕нша. Якщо тут видно правильну картинку - м╕сток
  правильний.

  Юн╕т не вжива╓ SysUtils.
}

unit vy_ppm;

{$mode objfpc}{$H+}{$codepage UTF8}

interface

uses
  vy_frame;

type
  { Св╕й тип, а не TBytes: TBytes живе в SysUtils, а цей юн╕т навмисно
    його не вжива╓ - ╕накше шар, в╕д якого ми щойно позбулись
    залежност╕, повернувся б через чорний х╕д. }
  TRgbBytes = array of Byte;

  TPpmColor = record
    R, G, B: Byte;
  end;

{ Пише кадр як P6. Порожн╕й рядок - усп╕х, ╕накше текст причини.

  Кольори задаються окремо для замальованого й незамальованого
  п╕кселя: кадр двобарвний, ╕ саме ц╕ два кольори й задають вигляд. }
function WritePpm(const F: TFrame; const Path: string;
  const Ink, Paper: TPpmColor): string;

{ Той самий кадр, але в пам'ять: корисний тестам, як╕ не хочуть
  ч╕пати диск. }
function FrameToRgb(const F: TFrame; const Ink, Paper: TPpmColor): TRgbBytes;

implementation

uses
  vy_os_types, vy_os, vy_blit;

{ Упакову╓ кол╕р так, як його чита╓ BlitFrame: молодший байт перший.
  Для P6 порядок у файл╕ - R, G, B, тож саме R ╕ буде молодшим. }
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
  { Порожн╓ ╕м'я в FPC означа╓ стандартний вив╕д, ╕ CloseFile його
    закри╓ - та сама пастка, що в WritePbm. }
  if Path = '' then
    Exit(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8'');
  if OsFileExists(Path) = osOk then
    Exit(#$C6#$C1#$CA#$CC' '#$D5#$D6#$C5' '#$A6#$D3#$CE#$D5#$A4', '#$CE#$C5' '#$D0#$C5#$D2#$C5#$DA#$C1#$D0#$C9#$D3#$D5#$C0': ' + Path);

  Rgb := FrameToRgb(F, Ink, Paper);
  if Length(Rgb) = 0 then
    Exit(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CB#$C1#$C4#$D2'');

  Header := 'P6' + #10 + OsIntToStr(FrameW(F)) + ' ' +
    OsIntToStr(FrameH(F)) + #10 + '255' + #10;

  AssignFile(Handle, Path);
  {$I-}
  Rewrite(Handle, 1);
  {$I+}
  if IOResult <> 0 then
    Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' '#$C6#$C1#$CA#$CC': ' + Path);
  {$I-}
  BlockWrite(Handle, Header[1], Length(Header));
  {$I+}
  if IOResult <> 0 then
  begin
    CloseFile(Handle);
    Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$DA#$C1#$D0#$C9#$D3#$C1#$D4#$C9' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB': ' + Path);
  end;
  {$I-}
  BlockWrite(Handle, Rgb[0], Length(Rgb));
  {$I+}
  if IOResult <> 0 then
  begin
    CloseFile(Handle);
    Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$DA#$C1#$D0#$C9#$D3#$C1#$D4#$C9' '#$D0#$A6#$CB#$D3#$C5#$CC#$A6': ' + Path);
  end;
  {$I-}
  CloseFile(Handle);
  {$I+}
  if IOResult <> 0 then
    Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$DA#$C1#$CB#$D2#$C9#$D4#$C9' '#$C6#$C1#$CA#$CC': ' + Path);
  Result := '';
end;

end.
