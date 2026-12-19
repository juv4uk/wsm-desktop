{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������צ��� ���������� ��������� ������Φ (vy_proto).
  ����צ�Ѥ ��֦ Ӧ���, ������Φ ��צ��������, ��Ҧ��Φ �� ���Φ �����,
  �������� ���� � ��������� ��Ħ�. �� צ������� ���̦� � ������ϧ�.

  ������: vy_proto_selftest --selftest
}
program vy_proto_selftest;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_proto, vy_cells, vy_events, vy_layout, vy_wm;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

{ �����˦ ����� FPC ����� CP_ACP. �������� ����ͦ��� ���� UTF-8 �����:
  ���������� ������Φ codepage ��� ������������� � ��Ҧ������ ���� �����. }
function ProtocolBytes(const Value: UTF8String): RawByteString;
begin
  Result := RawByteString(Value);
  SetCodePage(Result, CP_NONE, False);
end;

function SameUtf8Bytes(const Actual: ShortString;
  const Expected: UTF8String): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if Length(Actual) <> Length(Expected) then
    Exit;
  for I := 1 to Length(Actual) do
    if Ord(Actual[I]) <> Ord(Expected[I]) then
      Exit;
  Result := True;
end;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
    if Detail <> '' then
      WriteLn('        ', Detail);
  end;
end;

procedure CheckRejected(const Name, Line: string; var Surface: TSurface);
var
  BeforeErrors: LongInt;
begin
  BeforeErrors := Surface.Errors;
  Check(Name + ': ����� צ�������', not SurfApply(Surface, Line), Line);
  Check(Name + ': ������� ���������', Surface.Errors = BeforeErrors + 1,
    IntToStr(Surface.Errors) + ' ��ͦ��� ' + IntToStr(BeforeErrors + 1));
end;

procedure TestSurfaceAndGrid;
var
  Surface: TSurface;
begin
  SurfInit(Surface, 0, 0);
  Check('�������� ���������� ���ͦ� �������� ͦΦ�����',
    (Surface.Grid.Cols = 1) and (Surface.Grid.Rows = 1));

  SurfInit(Surface, 4, 3);
  Check('���������� ���ͦ� ���������',
    (Surface.Grid.Cols = 4) and (Surface.Grid.Rows = 3));
  Check('���� ����������� ��� �������', Surface.Errors = 0);

  Check('���ͦ� Ӧ��� ������� ������ ����',
    SurfApply(Surface, 'S 80 30'));
  Check('����Φ ��֦ �����������',
    (Surface.Grid.Cols = GridColsMax) and (Surface.Grid.Rows = GridRowsMax));
  Check('���ͦ� Ӧ��� ������� ����� ����',
    SurfApply(Surface, 'S 1 1'));
  Check('���Φ ��֦ �����������',
    (Surface.Grid.Cols = 1) and (Surface.Grid.Rows = 1));

  SurfInit(Surface, 4, 3);
  Check('����� �̦����� ������� ��� ��������',
    SurfApply(Surface, 'R 0 0 2 41:00000001 42:00000002'));
  Check('����� �̦����� ��������',
    (Surface.Grid.Cell[0].Ch = $41) and (Surface.Grid.Cell[0].Attr = 1));
  Check('����� �̦����� ��������',
    (Surface.Grid.Cell[1].Ch = $42) and (Surface.Grid.Cell[1].Attr = 2));

  CheckRejected('������ ��� ������', 'S 80', Surface);
  CheckRejected('������� ������', 'S 0 3', Surface);
  CheckRejected('������ ����� ����', 'S 81 30', Surface);
  CheckRejected('������ ����� ����', 'S 80 31', Surface);
  CheckRejected('����� �� ������� �����', 'R 3 0 1 43:00000000', Surface);
  CheckRejected('�������� �� ������ �����', 'R 0 4 1 43:00000000', Surface);
  CheckRejected('צ�~���� ˦��˦��� �̦�����', 'R 0 0 -1', Surface);
  CheckRejected('��Ҧ����� ����� ��� �̦�����', 'R 0 0 1', Surface);
  CheckRejected('�� hex ��� �̦�����', 'R 0 0 1 GG:00000000', Surface);
  CheckRejected('�� hex �������', 'R 0 0 1 41:0000000Z', Surface);
  Check('���Φ ����� �� ���������� ��������� �̦�����',
    (Surface.Grid.Cell[0].Ch = $41) and (Surface.Grid.Cell[0].Attr = 1));
end;

procedure TestTextCursorAndMenu;
var
  Surface: TSurface;
  I: LongInt;
  Line: RawByteString;
begin
  SurfInit(Surface, 8, 4);

  Check('����� צ��� �����������',
    SurfApply(Surface, ProtocolBytes('T �����')));
  Check('����� צ��� ���������',
    SameUtf8Bytes(Surface.Title, '�����'));
  Check('������ ������� ��� �����', SurfApply(Surface, 'P 7 3 1'));
  Check('���������� � ����ͦ��� ������� ���������',
    (Surface.CurX = 7) and (Surface.CurY = 3) and Surface.CurVisible);
  CheckRejected('��Ҧ���� ��צ�������� �������', 'P 8', Surface);
  Check('��Ҧ����� ������ �� �ͦ��� �������Φ� ����',
    (Surface.CurX = 7) and (Surface.CurY = 3) and Surface.CurVisible);

  Check('������� ���� ������ �������Φ� �ͦ��',
    SurfApply(Surface, 'MB'));
  Check('Ц��� MB ���� �����Τ � �� ������',
    (Surface.Menu.MenuCount[0] = 0) and not Surface.MenuReady);
  Check('����� ���� �����������',
    SurfApply(Surface, ProtocolBytes('MT 0 ����')));
  Check('����� ���� ���������',
    SameUtf8Bytes(Surface.Menu.MenuName[0], '����'));
  CheckRejected('������ ���� �� �������� �����', 'MT 10 ����', Surface);
  CheckRejected('����� ���� ��� �������', 'MT', Surface);

  Line := ProtocolBytes('MI 0 42 ctrl+s' + #9 + '��������');
  Check('����� ���� � �������� �����������', SurfApply(Surface, Line));
  Check('����� ���� ���Ҧ��� �������, Ц������ � �����',
    (Surface.Menu.MenuCount[0] = 1) and
    (Surface.Menu.MenuItems[0, 0].Cmd = CmdAppBase + 42) and
    (Surface.Menu.MenuItems[0, 0].Hint = 'ctrl+s') and
    SameUtf8Bytes(Surface.Menu.MenuItems[0, 0].Text, '��������'));

  Line := 'MI 0 x ��� ���צۦ' + #9 + '����������';
  Check('��������� ����� �����������', SurfApply(Surface, Line));
  Check('��������� ����� ��� MiDisabled',
    Surface.Menu.MenuItems[0, 1].Cmd = MiDisabled);

  Line := 'MI 0 - ' + #9 + '���Ħ�����';
  Check('���Ħ����� �����������', SurfApply(Surface, Line));
  Check('���Ħ����� ��� MiSeparator',
    Surface.Menu.MenuItems[0, 2].Cmd = MiSeparator);

  CheckRejected('����� ���� ��� ������æ�', 'MI 0 7 ���-����', Surface);
  CheckRejected('��������� Ħ� ����', 'MI 0 z hint' + #9 + '�����', Surface);
  CheckRejected('������ ���� �� �������� �����', 'MI 10 7 hint' + #9 + '�����', Surface);

  for I := 1 to MenuItemMax - 3 do
  begin
    Line := 'MI 0 5 F5' + #9 + '�����';
    Check('��������� ������ ���� ' + IntToStr(I), SurfApply(Surface, Line));
  end;
  Check('���� �ͦ�դ Ҧ��� MenuItemMax ����Ԧ�',
    Surface.Menu.MenuCount[0] = MenuItemMax);
  CheckRejected('������������ ����Ԧ� ����',
    'MI 0 5 F5' + #9 + '������', Surface);

  Check('���� ������������ �������', SurfApply(Surface, 'ME'));
  Check('ME ���������� MenuReady', Surface.MenuReady);
  Check('���� ������������ ����������', SurfApply(Surface, 'F'));
  Check('F ���������� Dirty', Surface.Dirty);
  Check('�������� �����������', SurfApply(Surface, 'Q'));
  Check('Q ���������� CloseRequested', Surface.CloseRequested);
  CheckRejected('��צ���� ������� ���������', '?', Surface);

  Check('MB ������ ���� Ц��� ����������', SurfApply(Surface, 'MB'));
  Check('Ц��� ���������� MB ̦������� ��������',
    Surface.Menu.MenuCount[0] = 0);
end;

procedure TestEventEncoding;
var
  Cells: array[0..0] of TCell;
begin
  LayoutCur := LayoutUs;
  Check('��������� ���צ�� ���դ���� Ʀ������ ����-�����',
    PhysKey(Ord('a'), 0) = $03001E61);
  Check('Shift �ͦ��� ������ � ���������',
    PhysKey(Ord('a'), modShift) = $03011E41);
  Check('Ctrl+Alt+F1 ������������� �� ��������',
    PhysKey(kF1, modCtrl or modAlt) = 0);
  Check('Super �� ����������� ������ͦ',
    PhysKey(Ord('a'), modSuper) = 0);
  Check('��צ���� Ʀ����� ���צ�� צ����Ѥ����',
    PhysKey(-1, 0) = 0);

  Check('����� ���צۦ ��������', vy_proto.EvKey(123) = 'K 123');
  Check('����� ��ۦ ��������', vy_proto.EvMouse(2, 3, 1) = 'X 2 3 1');
  Check('����� ������� ��������', vy_proto.EvCommand(142) = 'C 142');
  Check('����� �ͦ�� ���ͦ�� ��������', vy_proto.EvSize(80, 30) = 'Z 80 30');
  Check('����� �������� ��������', vy_proto.EvClose = 'Q');
  Check('��צ�������� ���ͦ�� ��������', vy_proto.MsgSize(80, 30) = 'S 80 30');
  Check('��צ�������� ���������� �����', vy_proto.MsgFlush = 'F');

  Cells[0].Ch := Ord('A');
  Cells[0].Attr := 3;
  Check('��צ�������� �̦����� ��� hex-����',
    vy_proto.MsgCells(2, 1, Cells) = 'R 2 1 1 41:3',
    vy_proto.MsgCells(2, 1, Cells));
end;

var
  WantSelftest: Boolean;
  I: LongInt;
begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('������������: vy_proto_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_proto: ��������צ���');
  TestSurfaceAndGrid;
  TestTextCursorAndMenu;
  TestEventEncoding;
  WriteLn;
  WriteLn('����צ���: ', Checks, '; �������: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_PROTO_SELFTEST_OK');
end.
