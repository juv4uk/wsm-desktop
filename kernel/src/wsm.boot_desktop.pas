{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  �Ԧ� ���Φ � BootInfo - ��, �� ����� �Ȧ� ����.

  ������� �Φ� צ� wsm.scene_bridge ��������. ������ Ҧ��� ������Φ
  (���� -> Ц���̦) ����� � ����� ����צ���� �� ���Ԧ: צ� �� ���� Φ
  ��� BootInfo, Φ ��� UEFI. � ���¦� BootInfo ����� wsm.bootinfo, ����
  �� ���Ԧ �� ���������� - � ���� צ� ����� � ������, ������ ��������
  �� ���� ����������.

  ��� ���� �'�������: ��������� �������� �����, ������� ��������,
  צ����� �� ͦ����. ������� ABI ����� - ���� ������ wsm.bootinfo.
}

unit wsm.boot_desktop;

{$mode objfpc}{$H-}{$J-}

interface

uses
  wsm.bootinfo, wsm.gop_surface;

{ ���� ���������� - Ԧ ��ͦ, �� ��� ������ ����:
    0 - �����������
    1 - BootInfo �� ���������
    2 - �������� �� ������
    3 - ����������� ���� Ц���̦� (�������� �, ��� �������) }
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
