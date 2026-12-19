{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������צ��� ��������� ����� (ui/src/vy_out.pas).

  WritePbm ���� PBM P4 - ��� ����� ������, �� ����Ҧ�Φ� ����, ���
  ���� ����� ��Ҧ����� � �������� ����� cmp. ������ �� ��� ����צ���.

  ����צ�Ѥ�� ��, �� ���� ��� �Ц�������� � golden-���Ԧ:

    - WritePbm ������������ �������������� ������� ����;
    - ��� צ���צ �ͦ�� ����� �� �ͦ�������;
    - ��������� Ҧ��� 'P4' + LF + '<W> <H>' + LF;
    - ���ͦ� ����� = ������� ��������� + Length(Bits);
    - ����� ����� �������� ���̦���.
}

program vy_out_selftest;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cwstring,{$endif} SysUtils, vy_frame, vy_out;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

function TempPath(const Suffix: string): string;
begin
  Result := GetTempDir(False) + 'vy_out_selftest_' + Suffix;
end;

function ReadAll(const Path: string): RawByteString;
var
  Handle: File;
  Size: LongInt;
begin
  Result := '';
  AssignFile(Handle, Path);
  {$I-}
  Reset(Handle, 1);
  {$I+}
  if IOResult <> 0 then
    Exit;
  Size := FileSize(Handle);
  if Size > 0 then
  begin
    SetLength(Result, Size);
    BlockRead(Handle, Result[1], Size);
  end;
  CloseFile(Handle);
end;

procedure WriteAll(const Path: string; const Data: string);
var
  Handle: File;
begin
  AssignFile(Handle, Path);
  {$I-}
  Rewrite(Handle, 1);
  {$I+}
  if IOResult <> 0 then
    Exit;
  if Length(Data) > 0 then
    BlockWrite(Handle, Data[1], Length(Data));
  CloseFile(Handle);
end;

procedure TestFreshWrite;
var
  F: TFrame;
  Path, Err, Data, Header: string;
begin
  Path := TempPath('fresh.pbm');
  DeleteFile(Path);

  FrameInit(F, 8, 4);
  Err := WritePbm(F, Path);
  Check('�צ��� ���� �������� ��� �������', Err = '', Err);
  Check('���� ��������', FileExists(Path));

  Data := ReadAll(Path);
  Header := 'P4' + #10 + '8 4' + #10;
  Check('��������� P4 � ���ͦ����',
    Copy(Data, 1, Length(Header)) = Header,
    '"' + Copy(Data, 1, 16) + '"');

  Check('���ͦ� = ��������� + ����� �����',
    Length(Data) = Length(Header) + Length(F.Bits),
    Format('%d ����� %d', [Length(Data), Length(Header) + Length(F.Bits)]));

  DeleteFile(Path);
end;

procedure TestRefusesOverwrite;
var
  F: TFrame;
  Path, Err: string;
  Before, After: RawByteString;
begin
  Path := TempPath('exists.pbm');
  DeleteFile(Path);
  WriteAll(Path, '�� ������');

  FrameInit(F, 4, 4);
  Err := WritePbm(F, Path);
  Check('������� ���� �� ���������դ����', Err <> '', '������� �� ����');

  After := ReadAll(Path);
  Before := UTF8Encode('�� ������');
  { ��Ҧ������ �����: Ц� LANG=C ����� ��������������� � ������� ̦����. }
  SetCodePage(After, CP_UTF8, False);
  SetCodePage(Before, CP_UTF8, False);
  Check('�ͦ�� �������� ����� �� �ͦ����', After = Before,
    '"' + After + '"');

  DeleteFile(Path);
end;

procedure TestBitsVerbatim;
var
  F: TFrame;
  Path, Err, Data, Header: string;
  I, Bad: LongInt;
begin
  Path := TempPath('bits.pbm');
  DeleteFile(Path);

  FrameInit(F, 5, 3);
  { ������դ�� ˦���� �����, ��� ����� �� ���� �Ӧ ��̦. }
  FrameSet(F, 0, 0, True);
  FrameSet(F, 4, 2, True);
  FrameSet(F, 2, 1, True);

  Err := WritePbm(F, Path);
  Check('���� � ������� �������� ��� �������', Err = '', Err);

  Data := ReadAll(Path);
  Header := 'P4' + #10 + '5 3' + #10;
  Bad := 0;
  for I := 1 to Length(F.Bits) do
    if Ord(Data[Length(Header) + I]) <> F.Bits[I - 1] then
      Inc(Bad);
  Check('����� ����� ������Φ ���̦���', Bad = 0, IntToStr(Bad));

  DeleteFile(Path);
end;

begin
  WriteLn('vy_out: ��������צ���');
  TestFreshWrite;
  TestRefusesOverwrite;
  TestBitsVerbatim;
  WriteLn;
  WriteLn(Format('����צ���: %d, ������: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('� �����ަ');
    Halt(1);
  end;
  WriteLn('WSM_OUT_SELFTEST_OK');
  Halt(0);
end.
