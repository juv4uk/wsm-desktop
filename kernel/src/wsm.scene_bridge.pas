{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ������: ������Φ� �Ԧ� ���Φ �� ����Φ ����.

  �� ����� �Φ�� ���� �ͦ�� �������� ���� �������� ����� �������
  ����� (wsm.kernel_frame). ��� ��� Φ���� �� ���� ��� vy_scene, ���
  ~����� � ��Ҧ~ ���� ������� ���������, � �� ��� ����� �����������,
  �� �� ���Ԧ.

  ��� �'����Φ �צ ��������, �˦ ��� ���� ����צ:

    vy_scene.BuildDesktop  - ����� �Ԧ� � TFrame (��� SysUtils, K3)
    vy_blit.BlitFrame      - �������� TFrame � ����� ����� (K3)

  ��� �Φ� ���� ���������� ���� � ���� ��� �����: TWsmGopSurface
  (�� ���� צ���� BootInfo) � TBlitTarget (�� ���� ����� ��צ�).

  ������� ������, � ���� � ������ ��̦: � TWsmGopSurface Stride - ��
  ����� �� �����, � � TBlitTarget - �����. ����������� �������
  ������� ����� ��������� ����� � �������� ���� ��������, ��� ���
  ��̦� ����Φ �� � �������� ����� ���������.

  �Φ� �� ������ SysUtils.
}

unit wsm.scene_bridge;

{$mode objfpc}{$H-}{$J-}

interface

uses
  wsm.gop_surface, vy_frame, vy_wm, vy_scene, vy_blit;

{ ����� �Ԧ� ���Φ � �������� GOP.

  �������� ˦��˦��� ������������ Ц���̦�, ��� 0 ���� �������� ��
  ������. ���� - �� ������� ���� �� ��¦, ��� � �� ���צ� �������, ��
  ��� ������: ���, ��� �����, ������ ���� ����צ����. }
function WsmDrawDesktop(const S: TWsmGopSurface;
  const Ink, Paper: TWsmGopColor): Int64;

{ ��� ����� �Ԧ�, ��� � ���� - ��� ���� ����� ���� ����צ���� �� ���Ԧ
  ��� ������. }
procedure WsmBuildDesktopFrame(out F: TFrame);

{ �˦���� ���Ԧ� �� ����� � æ� ������Φ. �������� ������, �� ����
  ��� �������� ����������, � �� ����� ����צ���� ������. }
function WsmSurfaceStrideBytes(const S: TWsmGopSurface): Int64;

{ ���������� ��̦� ���, �� ���� ����� TBlitTarget: �������� ���� -
  ���, �� ��� � ���'��� ������. PixelFormat 1 = BGR, 0 = RGB
  (��� ��������� � BootInfo ABI). }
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
  { BuildDesktop ��� ������� ���ͦ� ����� � ��� �Φæ�̦�դ Wm. ����
    Wm ��� - ���� �������, � �� ������������. }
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
