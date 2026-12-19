{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ������ �������: �������� � ������� ������ ��� צ���, ��Ҧ��� ����, ���צۦ � ����.
  � ���������� --selftest ����.pbm ��������� ���Ҧ��� ���� �� ������. }
program vy_app_selftest;

{$mode objfpc}{$H+}


uses
  cwstring, SysUtils, vy_region, vy_frame, vy_cells, vy_events, vy_cmd, vy_core,
  vy_wm, vy_scene, vy_star, vy_app, vy_lichylnyk, vy_desk_app, vy_editor, vy_out;

var
  Wm: TWm;
  F: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Checks, Fails: LongInt;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Send(const E: TEvent);
begin
  CoreHandle(Wm, Reg, E, Dmg);
end;

{ ������� ������ ���� ������ϧ �������� �� Ц������; MiDisabled - 100 ������� ~����~. }
function MenuCmd(const Text: string): LongInt;
var
  M, I, A: LongInt;
begin
  Result := -100;
  A := ActiveApp(Wm);
  for M := 0 to 9 do
    for I := 0 to Wm.Apps[A].MenuCount[M] - 1 do
      if Wm.Apps[A].MenuItems[M, I].Text = Text then
        Exit(Wm.Apps[A].MenuItems[M, I].Cmd);
end;

procedure Nothing;
begin
end;

procedure BlankDraw(var G: TCellGrid);
begin
  GridClear(G);
end;

var
  P, W, X, Y, Q, R, S, I: LongInt;
  LongText: string;
begin
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, F);
  Check('�Ԧ�: ��������� power-����� �������� � ��� backend-� ��������',
    (Wm.Apps[0].MenuCount[0] = 4) and
    (Wm.Apps[0].MenuItems[0, 2].Text = '���������������') and
    (Wm.Apps[0].MenuItems[0, 2].Cmd = MiDisabled) and
    (Wm.Apps[0].MenuItems[0, 2].Hint = '���Ҧ��� ����') and
    (Wm.Apps[0].MenuItems[0, 3].Text = '��������') and
    (Wm.Apps[0].MenuItems[0, 3].Cmd = MiDisabled));
  P := LichylnykRegister;
  Check('��������, �Ԧ�, �����, ������ � ������ ���Ť������Φ',
    (P = AppFirstUser) and (AppCount = 5) and (DeskApp = AppFirstUser + 1));
  Check('�Ԧ� � � ���������� ���� �������',
    MenuCmd('�Ԧ�...') = CmdLaunch + 1);
  Check('����� ������� � ���� �����', MenuCmd('��������...') = CmdLaunch);

  AppOpen(Wm, P, Dmg);
  Check('� צ��� � ������ ��Ҧ��� ����', (WmFindApp(Wm, P) >= 0) and
    (ActiveApp(Wm) = P) and (MenuCmd('������ ����') = CmdAppBase + 1));
  Check('����� ��� �ͦ��� ���������', MenuCmd('������� ����') = MiDisabled);
  Check('��������� power-����� �������� � צ��� ��������',
    (MenuCmd('���������������') = MiDisabled) and
    (MenuCmd('��������') = MiDisabled));
  Check('������� ����� ~������� צ���~', MenuCmd('������� צ���') = cmClose);

  Send(MakeKey(kUp, 0));
  Send(MakeKey(kUp, 0));
  Check('����Φ ���צۦ ��������', LichylnykValue = 2);
  Check('���� ���� ��������', MenuCmd('������� ����') = CmdAppBase + 2);

  WmPostAppCmd(Wm, P, CmdAppBase + 1);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check('������� ���� �����դ����', LichylnykValue = 3);

  Send(MakeKey(Ord('n'), modCtrl));
  Check('���������� � ����', LichylnykValue = 0);

  W := WmFindApp(Wm, P);
  X := Wm.Win[W].X + Wm.Win[W].W div 2;
  Y := Wm.Win[W].Y + Wm.Win[W].H div 2;
  Send(MakeMouse(evMouseMenu, X, Y));
  Check('���� ��������: ���� ������Φ Ħ�', Wm.StarOpen and (Wm.StarMenu[0] = stMenuApp) and
    (StarItemCount(stMenuApp) = 1) and (StarItem(stMenuApp, 0).Text = '������ ����'));
  Send(MakeMouse(evMouseMove, X + StarTipDX[1], Y + StarTipDY[1]));
  if (ParamCount >= 2) then
  begin
    WmPaintAll(Wm, F);
    Check('�Φ��� ��������', WritePbm(F, ParamStr(2)) = '');
  end;
  Send(MakeMouse(evMouseUp, X + StarTipDX[1], Y + StarTipDY[1]));
  Check('Ħ� � ���� ��������', (LichylnykValue = 1) and not Wm.StarOpen);

  Check('������������� ���¦��æ� צ�������',
    not AppAction(P, 'count.bad', '������', '������', 'alt+f4', @Nothing) and (AppError <> ''));
  Check('�������� ���¦��æ� צ�������',
    not AppAction(P, 'count.dup', '������', '�����', 'ctrl+n', @Nothing) and (AppError <> ''));

  WmCloseTop(Wm, Dmg);
  Send(MakeKey(kUp, 0));
  Check('Ц��� �������� ���צۦ �� ��������', LichylnykValue = 1);

  { ����Φ �������� � ������� צ����: �� ���� ��Ҧ��� ���� � ����. }
  Check('�������� צ������', EditorRequestOpen(Wm, 'zrazok.pas', Dmg));
  WmMenuReload(Wm);
  Check('���� ��������� � �������', AppDeclared(AppEditor) and
    (MenuCmd('�������') = EditorCmdBuild) and (MenuCmd('��������') = EditorCmdPaste) and
    (MenuCmd('������� צ���') = cmClose) and (MenuCmd('�����...') = cmAttention));
  W := WmFindApp(Wm, AppEditor);
  X := Wm.Win[W].X + Wm.Win[W].W div 2;
  Y := Wm.Win[W].Y + Wm.Win[W].H div 2;
  Send(MakeMouse(evMouseMenu, X, Y));
  { ~��������~ ����� ��������: ���� ����� צ������, �ͦ� �����, � �����, ��
    Φ���� �� �������, � ���� �� �������Ѥ (���� ������ ���� ������Φ Ħ�). }
  Check('���� ���������: ����Φ Ħ�', Wm.StarOpen and (StarItemCount(stMenuApp) = 4) and
    (StarItem(stMenuApp, 0).Text = '��Ц�����') and (StarItem(stMenuApp, 3).Text = '�������'));
  Send(MakeMouse(evMouseMove, X + StarTipDX[1], Y + StarTipDY[1]));
  Send(MakeMouse(evMouseUp, X + StarTipDX[1], Y + StarTipDY[1]));
  Check('��� ��������� ������� ���� ������� � �����', (Wm.AppCmdN = 1) and
    (Wm.AppCmdApp[0] = AppEditor) and (Wm.AppCmdId[0] = EditorCmdCopy));

  { ������Φ ��������� Lisa-��Ħ��ϧ ��Ҧ��� ����:
    �Ť����æ� �� ���� ��Ц��� ��������� Ħ�, ��� �� �ͦ�դ ����. }
  LongText := StringOfChar('N', 32);
  Check('����� ����� �������� צ����Ѥ����',
    AppDefine(LongText, 2, 2, @BlankDraw) < 0);
  Q := AppDefine('���� ����', 2, 2, @BlankDraw);
  Check('�������� ��֦ ���� ��������', Q = AppFirstUser + 5);
  LongText := StringOfChar('M', 32);
  Check('��������� ���� ����� 31 ���� צ����Ѥ����',
    not AppAction(Q, 'long.menu', LongText, '��', '', @Nothing) and (AppError <> ''));
  LongText := StringOfChar('C', 64);
  Check('Ц���� ���� ����� 63 ����� צ����Ѥ����',
    not AppAction(Q, 'long.caption', '����', LongText, '', @Nothing) and (AppError <> ''));
  LongText := StringOfChar('i', 64);
  Check('������Ʀ����� ����� 63 ����� צ����Ѥ����',
    not AppAction(Q, LongText, '����', '��', '', @Nothing) and (AppError <> ''));

  for I := 1 to 11 do
    Check('�Ť���դ���� ����� ���� ' + IntToStr(I),
      AppAction(Q, 'file.' + IntToStr(I), '����', '����� ' + IntToStr(I), '', @Nothing));
  Check('����� ����� ͦ��˦��� ���� צ����Ѥ����',
    not AppAction(Q, 'file.overflow', '����', '������ �����', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, Q);
  Check('���� ������դ ͦ��� ��� power-����� � �������� צ���',
    Wm.Apps[Q].MenuCount[0] = MenuItemMax);
  Check('�����Φ� ������� ����� ���� �� ���������',
    Wm.Apps[Q].MenuItems[0, 10].Text = '����� 11');
  Check('������Φ Ħ� ����Φ Ц��� ������� ������',
    (Wm.Apps[Q].MenuItems[0, 12].Text = '���������������') and
    (Wm.Apps[Q].MenuItems[0, 12].Cmd = MiDisabled) and
    (Wm.Apps[Q].MenuItems[0, 13].Text = '��������') and
    (Wm.Apps[Q].MenuItems[0, 13].Cmd = MiDisabled));

  R := AppDefine('���� �����', 2, 2, @BlankDraw);
  Check('�������� ��֦ ����� ��������', R = AppFirstUser + 6);
  for I := 1 to 8 do
    Check('�Ť���դ���� ����� ���������Ԧ� ' + IntToStr(I),
      AppAction(R, 'tool.' + IntToStr(I), '�����������',
        '���������� ' + IntToStr(I), '', @Nothing));
  for I := 1 to 4 do
  begin
    AppSeparator(R);
    Check('�Ť���դ���� ����� Ц��� ����� ' + IntToStr(I),
      AppAction(R, 'tool.sep.' + IntToStr(I), '�����������',
        '���� ����� ' + IntToStr(I), '', @Nothing));
  end;
  AppSeparator(R);
  Check('���Ħ����� ������դ���� � ̦ͦԦ ����',
    not AppAction(R, 'tool.overflow', '�����������', '������ �����', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, R);
  Check('���� ���������Ԧ� �� �������դ 16 ������Ԧ�',
    Wm.Apps[R].MenuCount[1] = MenuItemMax);
  Check('�����Φ� ����� Ц��� ���Ħ������ �� ���������',
    Wm.Apps[R].MenuItems[1, 15].Text = '���� ����� 4');

  S := AppDefine('���� �������˦�', 2, 2, @BlankDraw);
  Check('�������� ��֦ �������˦� ��������', S = AppFirstUser + 7);
  for I := 1 to MenuTitles - 2 do
    Check('�Ť���դ���� ��������� ' + IntToStr(I),
      AppAction(S, 'header.' + IntToStr(I), '���Ħ� ' + IntToStr(I),
        '����� ' + IntToStr(I), '', @Nothing));
  Check('���~���� ������� ��������� צ����Ѥ����',
    not AppAction(S, 'header.overflow', '���Ħ� 9', '������ �����', '', @Nothing) and
    (AppError <> ''));
  AppBuildMenu(Wm, S);
  for I := 1 to MenuTitles - 2 do
    Check('��������� ���������� ' + IntToStr(I),
      Wm.Apps[S].MenuName[I] = '���Ħ� ' + IntToStr(I));
  Check('�����Φ� ��������� �������� ���� �����',
    Wm.Apps[S].MenuName[MenuTitles - 1] = '�����');

  WriteLn('����צ���: ', Checks, ', ������: ', Fails);
  if Fails > 0 then
    Halt(1);
end.
