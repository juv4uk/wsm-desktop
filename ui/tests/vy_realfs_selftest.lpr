{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������צ��� ��������ϧ ������ϧ ������� (ui/src/vy_realfs.pas).

  TRealFs �����դ �������� � ����� Ц� ������� ������� � ����� ��
  �ͦ���: MakeDir, Copy, Move, Remove ������ צ���������. �� ��
  ����Φ���, � ���� ������� - �������� �� ��� ����� ������.

  ����צ�Ѥ�� ���� ����, � �� ���������:

    - ReadOnly ��������, � �Ӧ ������ �ͦ������Φ �����æ� - False;
    - '..' � ����� צ����Ѥ����;
    - Exists/IsDir ���Ҧ������ ����, ���� � צ����Τ;
    - List �������� ��, �� �� ��������;
    - ReadHead ����� ������� � ������� Max.

  ���� ��� ����� ����������� � ����������� ������ڦ � ������������.
}

program vy_realfs_selftest;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cwstring,{$endif} SysUtils, Classes, vy_fm, vy_realfs;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;
  Root: string;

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

procedure WriteAll(const Path, Data: string);
var
  S: TStringList;
begin
  S := TStringList.Create;
  try
    S.Text := Data;
    S.SaveToFile(Path);
  finally
    S.Free;
  end;
end;

function HasEntry(const E: TEntryArray; const Name: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(E) do
    if E[I].Name = Name then
      Exit(I);
  HasEntry := -1;
end;

procedure TestReadOnly;
var
  Fs: TRealFs;
begin
  Fs := TRealFs.Create(Root);
  try
    Check('������� ��������� �� read-only', Fs.ReadOnly);
    Check('MakeDir צ�����Ѥ', not Fs.MakeDir('/newdir'));
    Check('Copy צ�����Ѥ', not Fs.Copy('/a.txt', '/b.txt'));
    Check('Move צ�����Ѥ', not Fs.Move('/a.txt', '/c.txt'));
    Check('Remove צ�����Ѥ', not Fs.Remove('/a.txt'));
    Check('Ц��� צ���� ���� �� ͦ�æ', FileExists(Root + '/a.txt'));
    Check('Ц��� צ���� ���� �����', not DirectoryExists(Root + '/newdir'));
  finally
    Fs.Free;
  end;
end;

procedure TestTraversal;
var
  Fs: TRealFs;
  Text: string;
begin
  Fs := TRealFs.Create(Root);
  try
    Check('���� � .. צ����Ѥ����',
      Fs.ReadHead('/../etc/passwd', 16, Text) <> '');
    Check('���� � .. Φ���� �� ��������', Text = '');
    Check('.. � ������Φ ��� צ����Ѥ����',
      Fs.ReadHead('/sub/../../a.txt', 16, Text) <> '');
  finally
    Fs.Free;
  end;
end;

procedure TestKinds;
var
  Fs: TRealFs;
begin
  Fs := TRealFs.Create(Root);
  try
    Check('������� ���� ���դ', Fs.Exists('/a.txt'));
    Check('������ ���� ���դ', Fs.Exists('/sub'));
    Check('צ����Τ �� ���դ', not Fs.Exists('/nope.txt'));
    Check('���� - �� ����', Fs.IsDir('/sub'));
    Check('���� - �� ����', not Fs.IsDir('/a.txt'));
    Check('��Ҧ�� - �� ����', Fs.IsDir('/'));
  finally
    Fs.Free;
  end;
end;

procedure TestList;
var
  Fs: TRealFs;
  E: TEntryArray;
  Idx: LongInt;
begin
  Fs := TRealFs.Create(Root);
  try
    Check('List ������ ��������', Fs.List('/', E), IntToStr(Length(E)));
    Check('� ����Φ � a.txt', HasEntry(E, 'a.txt') >= 0);
    Check('� ����Φ � ���� sub', HasEntry(E, 'sub') >= 0);

    Idx := HasEntry(E, 'a.txt');
    if Idx >= 0 then
      Check('a.txt �� ���������� �����', not E[Idx].IsDir);
    Idx := HasEntry(E, 'sub');
    if Idx >= 0 then
      Check('sub ���������� �����', E[Idx].IsDir);

    Check('List �Ŧ�����ϧ ���� �� ��������', not Fs.List('/nope', E));
  finally
    Fs.Free;
  end;
end;

procedure TestReadHead;
var
  Fs: TRealFs;
  Text, Err: string;
begin
  Fs := TRealFs.Create(Root);
  try
    Err := Fs.ReadHead('/a.txt', 5, Text);
    Check('ReadHead ��� �������', Err = '', Err);
    Check('ReadHead צ���� �� ¦���� Max', Length(Text) <= 5, IntToStr(Length(Text)));
    Check('ReadHead צ���� �������', Copy(Text, 1, 5) = 'abcde', '"' + Text + '"');

    Err := Fs.ReadHead('/nope.txt', 5, Text);
    Check('ReadHead צ��������� - �������', Err <> '');
    Check('ReadHead צ��������� - ��������', Text = '');
  finally
    Fs.Free;
  end;
end;

{ ��Ϥ ���������� ����������: FileUtil �� Lazarus, � ��� ������ SysUtils. }
procedure RemoveTree(const Dir: string);
var
  R: TSearchRec;
  P: string;
begin
  if FindFirst(Dir + '/*', faAnyFile, R) = 0 then
  begin
    repeat
      if (R.Name = '.') or (R.Name = '..') then Continue;
      P := Dir + '/' + R.Name;
      if (R.Attr and faDirectory) <> 0 then RemoveTree(P) else DeleteFile(P);
    until FindNext(R) <> 0;
    FindClose(R);
  end;
  RemoveDir(Dir);
end;

procedure Setup;
begin
  Root := GetTempDir(False) + 'vy_realfs_selftest';
  if Root[Length(Root)] = PathDelim then
    SetLength(Root, Length(Root) - 1);
  if DirectoryExists(Root) then
    RemoveTree(Root);
  ForceDirectories(Root + '/sub');
  WriteAll(Root + '/a.txt', 'abcdefghij');
  WriteAll(Root + '/sub/b.txt', 'b');
end;

begin
  WriteLn('vy_realfs: ��������צ���');
  Setup;
  TestReadOnly;
  TestTraversal;
  TestKinds;
  TestList;
  TestReadHead;
  WriteLn;
  WriteLn(Format('����צ���: %d, ������: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('� �����ަ');
    Halt(1);
  end;
  WriteLn('WSM_REALFS_SELFTEST_OK');
  Halt(0);
end.
