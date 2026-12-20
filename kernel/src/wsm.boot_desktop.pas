{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Ст╕л В╕шн╕ з BootInfo - те, що кличе вх╕д ядра.

  Окремий юн╕т в╕д wsm.scene_bridge навмисно. М╕сток р╕вня поверхн╕
  (кадр -> п╕ксел╕) можна й треба перев╕ряти на хост╕: в╕н не зна╓ н╕
  про BootInfo, н╕ про UEFI. А розб╕р BootInfo тягне wsm.bootinfo, який
  на хост╕ не збира╓ться - ╕ якби в╕н лежав у мостку, мосток перестав
  би бути тестованим.

  Тут лише з'╓днання: прочитати кадровий буфер, зробити поверхню,
  в╕ддати ╖╖ м╕стку. Розбору ABI нема╓ - його робить wsm.bootinfo.
}

unit wsm.boot_desktop;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  wsm.bootinfo, wsm.gop_surface;

{ Коди повернення - т╕ сам╕, що вже вжива╓ ядро:
    0 - намальовано
    1 - BootInfo не чита╓ться
    2 - поверхня не готова
    3 - намальовано нуль п╕ксел╕в (поверхня ╓, але порожня) }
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
  Result := 1;
  if WsmBootInfoReadFramebuffer(BootInfo, Fb, Diag) <> WSM_BOOTINFO_STATUS_OK then
    Exit;

  GopStatus := WsmGopSurfaceInit(S, Fb.Buffer, Fb.ByteLength,
    Fb.Width, Fb.Height, Fb.Stride, Fb.BytesPerPixel, Fb.PixelFormat);
  if GopStatus <> WSM_GOP_STATUS_OK then
  begin
    Result := 2;
    Exit;
  end;

  Drawn := WsmDrawDesktop(S, Ink, Paper);
  if Drawn <= 0 then
    Result := 3
  else
    Result := 0;
end;

end.
