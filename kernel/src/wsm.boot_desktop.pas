{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Стіл Вішні з BootInfo - те, що кличе вхід ядра.

  Окремий юніт від wsm.scene_bridge навмисно. Місток рівня поверхні
  (кадр -> пікселі) можна й треба перевіряти на хості: він не знає ні
  про BootInfo, ні про UEFI. А розбір BootInfo тягне wsm.bootinfo, який
  на хості не збирається - і якби він лежав у мостку, мосток перестав
  би бути тестованим.

  Тут лише з'єднання: прочитати кадровий буфер, зробити поверхню,
  віддати її містку. Розбору ABI немає - його робить wsm.bootinfo.
}

unit wsm.boot_desktop;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.bootinfo, wsm.gop_surface;

{ Коди повернення - ті самі, що вже вживає ядро:
    0 - намальовано
    1 - BootInfo не читається
    2 - поверхня не готова
    3 - намальовано нуль пікселів (поверхня є, але порожня) }
function WsmDrawDesktopFromBootInfo(BootInfo: Pointer;
  const Ink, Paper: TWsmGopColor): LongInt;

implementation

uses
  wsm.scene_bridge;

function WsmDrawDesktopFromBootInfo(BootInfo: Pointer;
  const Ink, Paper: TWsmGopColor): LongInt;
var
  Fb: TWsmFramebufferInfo;
  Diag: QWord;
  S: TWsmGopSurface;
  GopStatus: Byte;
  Drawn: Int64;
begin
  WsmDrawDesktopFromBootInfo := 1;
  if WsmBootInfoReadFramebuffer(BootInfo, Fb, Diag) <> WSM_BOOTINFO_STATUS_OK then
    Exit;

  GopStatus := WsmGopSurfaceInit(S, Fb.Buffer, Fb.ByteLength,
    Fb.Width, Fb.Height, Fb.Stride, Fb.BytesPerPixel, Fb.PixelFormat);
  if GopStatus <> WSM_GOP_STATUS_OK then
  begin
    WsmDrawDesktopFromBootInfo := 2;
    Exit;
  end;

  Drawn := WsmDrawDesktop(S, Ink, Paper);
  if Drawn <= 0 then
    WsmDrawDesktopFromBootInfo := 3
  else
    WsmDrawDesktopFromBootInfo := 0;
end;

end.
