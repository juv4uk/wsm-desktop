{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������� ����� ���Φ � ����� ����� Ц���̦�.

  ��צ�� ������� �Φ�. ���� (vy_frame.TFrame) - �� ¦���� �����:
  Ц����� ��� ������, ��� Φ. � ������Φ, �� �˦ ���� ����� �������,
  Ҧ�Φ � ��֦: GOP � ��Ҧ (32 ¦�� �� Ц�����, �צ� ������� ����̦�),
  ������� � ������Ҧ (RGBA), PBM � ������ (1 ¦�). ����'������� ����
  �� ����ϧ�� �� ��� �������� � ����� �����Φ���, צ� ��ϧ K3 �����
  ��������.

  ���� ��� ���� ����æ� � ���� ���� æ̦: �� �����, ���� ���� �����,
  �˦���� ���Ԧ� �� Ц�����, �˦ ������� ������� �����Φ� � ���Φ�.
  ��� ���� - ������ ����, ��� �����.

  �Φ� �� ������ SysUtils � �� ���� Φ ��� ����, Φ ��� �������.
}

unit vy_blit;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

type
  { ���� ��������. Data - ���ڦ���� �� ������� ������; ����� �����
    ����� Stride ���Ԧ�, �� ���� ���� ¦���� �� Width*BytesPerPixel
    (��� ����� � GOP: ������ ������ ��Ҧ�����). }
  TBlitTarget = record
    Data: PByte;
    Width, Height: LongInt;      { � Ц������, �˦���� ������� }
    Stride: LongInt;             { ���Ԧ� �� ����� }
    BytesPerPixel: LongInt;      { 1, 2, 3 ��� 4 }
    Fg, Bg: LongInt;             { ���������� ��̦�, �������� ���� - ������ }
  end;

{ ����� ���� � æ��. ����̦ �����, �� �� �̦��� � æ��, צ���������� -
  Φ �������, Φ ��Ҧ����� ���Ц�.

  �������� ˦��˦��� ������������ Ц���̦�: �� ��� ����� �� ����צ����,
  � ����, ��� �����, - Ц������ ������� ~Φ���� �� �����~ ��ͦ���
  ���������� ���������� ������. }
function BlitFrame(const F: TFrame; const T: TBlitTarget): Int64;

{ �˦���� ���Ԧ� ���Ҧ��� Ц� æ�� - ��� ���, ��� ��Ħ�Ѥ ���'���, ��
  ������� �� ��� � �� ��������� �� �������. }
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

{ �����դ ���� Ц�����. ����� ����� צ� ���������: ��� GOP � UEFI
  ���Ҧ��� BGR � �������� ����� ������, � ��� ���� ������ צ�����
  RGBA � ������� - Ҧ����� ���� � ����, ��� ����� ��������. }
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
      { FrameGet ����� � ����������� �������� � צ�Ӧ����� - �����
        ¦� ������� �������� � ��������� �� ��Ǧ�� ��� � ��ڦ����� �
        ��� ��� ���ۦ� �� �ͦΦ. }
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
