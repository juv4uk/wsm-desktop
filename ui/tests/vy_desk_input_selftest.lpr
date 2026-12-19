{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ����צ�Ѥ Ħ� ��������� ���צ����� ����� ������� ����� input.keyboard. }
program vy_desk_input_selftest;

{$mode objfpc}{$H+}

uses
  cwstring, SysUtils, vy_actions, vy_actions_system, vy_app, vy_cmd,
  vy_wm, vy_region, vy_desk_app, vy_layout;

var
  Wm: TWm;
  Damage: TRegion;
  App, ActionIndex, Checks, Failures: LongInt;
  Action: TActionSpec;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function MenuHasTitle(const Title: string): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to MenuTitles - 1 do
    if Wm.Apps[App].MenuName[I] = Title then
      Exit(True);
end;

function MenuCommand(const Caption: string): LongInt;
var
  M, I: LongInt;
begin
  Result := -100;
  for M := 0 to MenuTitles - 1 do
    for I := 0 to Wm.Apps[App].MenuCount[M] - 1 do
      if Wm.Apps[App].MenuItems[M, I].Text = Caption then
        Exit(Wm.Apps[App].MenuItems[M, I].Cmd);
end;

procedure DispatchLayout;
begin
  WmPostAppCmd(Wm, App, CmdAppBase + ActionIndex);
  AppDispatch(Wm, Damage);
end;

begin
  Checks := 0;
  Failures := 0;
  RgnClear(Damage);
  WmInit(Wm, 480, 270);
  LayoutCur := LayoutUs;

  App := DeskRegister(DeskHostCapability);
  Check('�Ԧ� ���Ť��������', (App >= AppFirstUser) and
    (AppTitle(App) = DeskName));
  Check('�Ӧ ������Φ �� ���צ����Φ ��������Ԧ � ������ ����������',
    DeskActionCount = 3);

  ActionIndex := DeskActionIndex('keyboard.layout.next');
  Check('Ħ� ��������� ��������', ActionIndex >= 0);
  Check('������� Ħ� - �����Ҧ� input.keyboard',
    AppActionAt(App, ActionIndex, Action) and
    (Action.Source.Kind = askDevice) and
    (Action.Source.Identifier = 'input.keyboard'));
  Check('Ц���� � ����� Ħ�',
    (Action.Caption = '�������� ���������') and (Action.Group = 'input'));
  Check('Ħ� �������� ��� �����ϧ �������',
    (Action.Availability = aaEnabled) and (Action.DisabledReason = ''));
  Check('Ħ� �������� � ���������� ����� � צ���',
    ActionHasContext(Action, acDesk) and ActionHasContext(Action, acWindow));

  AppBuildMenu(Wm, App);
  Check('����� ��������� ��� ������ ����',
    MenuHasTitle('���צ�����') and
    (MenuCommand('�������� ���������') =
      CmdAppBase + ActionIndex));
  Check('צ������� ����� ��Ц���', AppOpen(Wm, App, Damage));

  Check('��������� ��������� ENG', LayoutCur = LayoutUs);
  DispatchLayout;
  Check('������� ���� ��������� ����� � ��������� �� ���',
    LayoutCur = LayoutUk);
  DispatchLayout;
  Check('�������� ������� �������� ENG',
    LayoutCur = LayoutUs);
  Check('����� ���� ��������� ���������',
    MenuCommand('�������� ���������') =
      CmdAppBase + ActionIndex);

  WriteLn('vy_desk_input_selftest: checks=', Checks,
    ' failures=', Failures);
  if Failures = 0 then
  begin
    WriteLn('VY_DESK_INPUT_SELFTEST_OK');
    Halt(0);
  end;
  Halt(1);
end.
