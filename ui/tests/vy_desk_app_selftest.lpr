{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ �������� ���������� �����: ������Φ Ħ� ~��������~ � ~���������������~
  ������ � �Ť��Ҧ ��������, � ����-����ͦ ��������� � ���� ����������
  � ��������, � � �����צ��� �������� ������ ����������.
  ��'� �������� ������ �¦������ � ������ ����� - ����� �������
  wsm_pascal_sources. }
program vy_desk_app_selftest;

{$mode objfpc}{$H+}


uses
  cwstring, SysUtils, vy_actions, vy_actions_system, vy_app, vy_wm, vy_region,
  vy_desk_app;

var
  Wm: TWm;
  Dmg: TRegion;
  App, Fails, Checks: LongInt;
  Spec: TActionSpec;
  Has: Boolean;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if Cond then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Fails);
  end;
end;

{ Cmd ������ ���� �� Ц������; -100 ������� ~���� ������ ������~. }
function MenuCmd(const Text: string): LongInt;
var
  M, I: LongInt;
begin
  Result := -100;
  for M := 0 to MenuTitles - 1 do
    for I := 0 to Wm.Apps[App].MenuCount[M] - 1 do
      if Wm.Apps[App].MenuItems[M, I].Text = Text then
        Exit(Wm.Apps[App].MenuItems[M, I].Cmd);
end;

function HasMenuTitle(const Title: string): Boolean;
var
  M: LongInt;
begin
  Result := False;
  for M := 0 to MenuTitles - 1 do
    if Wm.Apps[App].MenuName[M] = Title then
      Exit(True);
end;

function PowerCapability(Shutdown, Reboot: Boolean): TPowerCapability;
begin
  Result.CanShutdown := Shutdown;
  Result.CanReboot := Reboot;
end;

begin
  Fails := 0;
  Checks := 0;
  RgnClear(Dmg);
  WriteLn('== �Ԧ�: ������Φ Ħ� ==');

  App := DeskRegister(DeskHostCapability);
  Check('���������� ����� ���Ť��������', (App = AppFirstUser) and (AppCount = 1));
  Check('����� ����������', AppTitle(App) = DeskName);
  Check('������Φ Ħ� �� Ħ� ���צ����� � �Ť��Ҧ ����������', DeskActionCount = 3);

  Has := DeskAction(SystemActionShutdown, Spec);
  Check('~��������~ ��������', Has);
  Check('������Ʀ����� ~��������~', Spec.Identifier = SystemActionShutdown);
  Check('Ц���� ~��������~', Spec.Caption = '��������');
  Check('� ����-����ͦ ~��������~ ����������', Spec.Availability = aaDisabled);
  Check('������� ����-������', Spec.DisabledReason = ReasonHostMode);
  Check('����� system', Spec.Group = 'system');
  Check('���������: �Ԧ� � צ���',
    ActionHasContext(Spec, acDesk) and ActionHasContext(Spec, acWindow));
  Check('�������� Ħ� ��� ���צۦ', not Spec.Shortcut.Present);

  Has := DeskAction(SystemActionReboot, Spec);
  Check('~���������������~ ��������', Has);
  Check('������Ʀ����� ~���������������~', Spec.Identifier = SystemActionReboot);
  Check('Ц���� ~���������������~', Spec.Caption = '���������������');
  Check('� ����-����ͦ ~���������������~ ����������', Spec.Availability = aaDisabled);
  Check('�� ���� ������� ����-������', Spec.DisabledReason = ReasonHostMode);

  { �������� Ħ� �� ������ � ����: ������ ������ �� � ����ͦ�, ���� ���� Ӧ��. }
  AppBuildMenu(Wm, App);
  Check('��������� ���� ~�������~', HasMenuTitle(DeskMenu));
  Check('~��������~ � � ����', MenuCmd('��������') = MiDisabled);
  Check('~���������������~ � � ����', MenuCmd('���������������') = MiDisabled);

  Check('�����צ��� �������� �����������',
    DeskApplyCapability(PowerCapability(True, True)));
  DeskAction(SystemActionShutdown, Spec);
  Check('� ����� ~��������~ ��������', Spec.Availability = aaEnabled);
  Check('�������� Ħ� ��� �������', Spec.DisabledReason = '');
  DeskAction(SystemActionReboot, Spec);
  Check('� ����� ~���������������~ ��������', Spec.Availability = aaEnabled);

  AppBuildMenu(Wm, App);
  Check('����� ~��������~ ���� Ħ��',
    MenuCmd('��������') = CmdAppBase + DeskActionIndex(SystemActionShutdown));
  Check('����� ~���������������~ ���� Ħ��',
    MenuCmd('���������������') = CmdAppBase + DeskActionIndex(SystemActionReboot));

  WmPostAppCmd(Wm, App, CmdAppBase + DeskActionIndex(SystemActionShutdown));
  AppDispatch(Wm, Dmg);
  Check('��������� Ħ� Ʀ��դ ��ͦ�',
    DeskLastRequest = DeskActionIndex(SystemActionShutdown));

  Check('���������� � ����-�����',
    DeskApplyCapability(DeskHostCapability));
  DeskAction(SystemActionShutdown, Spec);
  Check('����� ����������', Spec.Availability = aaDisabled);
  Check('����� � �������� ����-������', Spec.DisabledReason = ReasonHostMode);
  AppBuildMenu(Wm, App);
  Check('����� ����� ���������, ��� �� ͦ�æ', MenuCmd('��������') = MiDisabled);

  Check('�������� �Ť����æ� Φ���� �� �����',
    (DeskRegister(DeskHostCapability) = App) and (AppCount = 1));

  WriteLn;
  WriteLn(Format('����צ���: %d, �����̦�: %d', [Checks, Fails]));
  if Fails > 0 then
  begin
    WriteLn('���������: FAIL');
    Halt(1);
  end;
  WriteLn('���������: OK');
end.
