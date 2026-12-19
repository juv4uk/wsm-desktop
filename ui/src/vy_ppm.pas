{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ���� ���Φ � ���������� ���� PPM (P6).

  ��צ��, ���� � PBM. PBM - ���� ¦�, � �� ����� �� ����� Φ �������
  ����������, Φ ����, �� ͦ���� vy_blit �����̦ ������: ¦���� �����
  � ¦���� ����� �¦������� ��������� צ� ����, �� ���������
  ���������� ����� � Ц���̦.

  PPM �������� ��� ����� BlitFrame, �� Ц�� � GOP ���� � � �������
  ��������. ����� �� �� ������� ���� ��� �צ��, � ��� �����, Ԧ����
  �������� ����. ���� ��� ����� ��������� �������� - ͦ����
  ����������.

  �Φ� �� ������ SysUtils.
}

unit vy_ppm;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

type
  { �צ� ���, � �� TBytes: TBytes ���� � SysUtils, � ��� �Φ� ��������
    ���� �� ������ - ������ ���, צ� ����� �� ����� ���������
    ��������Ԧ, ���������� � ����� ������ Ȧ�. }
  TRgbBytes = array of Byte;

  TPpmColor = record
    R, G, B: Byte;
  end;

{ ���� ���� �� P6. �����Φ� ����� - ��Ц�, ������ ����� �������.

  ������� ��������� ������ ��� ������������� � ���������������
  Ц�����: ���� ����������, � ���� æ ��� ������� � ������� ������. }
function WritePpm(const F: TFrame; const Path: string;
  const Ink, Paper: TPpmColor): string;

{ ��� ����� ����, ��� � ���'���: �������� ������, �˦ �� ������
  ަ���� ����. }
function FrameToRgb(const F: TFrame; const Ink, Paper: TPpmColor): TRgbBytes;

implementation

uses
  vy_os_types, vy_os, vy_blit;

{ ������դ ��̦� ���, �� ���� ����� BlitFrame: �������� ���� ������.
  ��� P6 ������� � ���̦ - R, G, B, ��� ���� R � ���� ��������. }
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
  { �����Τ ��'� � FPC ������� ����������� ��צ�, � CloseFile ����
    ����ɤ - �� ���� ������, �� � WritePbm. }
  if Path = '' then
    Exit('�����Φ� ����');
  if OsFileExists(Path) = osOk then
    Exit('���� ��� ���դ, �� �����������: ' + Path);

  Rgb := FrameToRgb(F, Ink, Paper);
  if Length(Rgb) = 0 then
    Exit('�����Φ� ����');

  Header := 'P6' + #10 + OsIntToStr(FrameW(F)) + ' ' +
    OsIntToStr(FrameH(F)) + #10 + '255' + #10;

  AssignFile(Handle, Path);
  {$I-}
  Rewrite(Handle, 1);
  {$I+}
  if IOResult <> 0 then
    Exit('�� ������� �������� ����: ' + Path);
  {$I-}
  BlockWrite(Handle, Header[1], Length(Header));
  {$I+}
  if IOResult <> 0 then
  begin
    CloseFile(Handle);
    Exit('�� ������� �������� ���������: ' + Path);
  end;
  {$I-}
  BlockWrite(Handle, Rgb[0], Length(Rgb));
  {$I+}
  if IOResult <> 0 then
  begin
    CloseFile(Handle);
    Exit('�� ������� �������� Ц���̦: ' + Path);
  end;
  {$I-}
  CloseFile(Handle);
  {$I+}
  if IOResult <> 0 then
    Exit('�� ������� ������� ����: ' + Path);
  Result := '';
end;

end.
