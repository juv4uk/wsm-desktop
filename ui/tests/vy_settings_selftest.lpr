{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������צ��� ������� �����������. ����צ�Ѥ ���� ��������� ��������:
  ������� ����� �� ����� � �� �����դ, �������Φ ������������ �� ��������դ.
}
program vy_settings_selftest;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_settings, vy_access;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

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

procedure InitPrefs(out P: TPrefs);
var
  I: LongInt;
begin
  FillChar(P, SizeOf(P), 0);
  AccessFull(P.Access);            { �� � �����ͦ: ������ ������צ ��������� ��� }
  for I := Low(P.IconX) to High(P.IconX) do
  begin
    P.IconX[I] := -1;
    P.IconY[I] := -1;
  end;
end;

function SamePrefs(const A, B: TPrefs): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if (A.Screen.Canvas <> B.Screen.Canvas) or
     (A.Screen.ScaleSel <> B.Screen.ScaleSel) or
     (A.KeyDelay <> B.KeyDelay) or
     (A.KeyRate <> B.KeyRate) or
     (A.MouseDouble <> B.MouseDouble) or
     (A.MouseSpeed <> B.MouseSpeed) or
     (A.ClockFmt <> B.ClockFmt) or
     (A.DeskBg <> B.DeskBg) or
     (A.DeskNeg <> B.DeskNeg) or
     (A.DeskIcons <> B.DeskIcons) or
     (A.Seed <> B.Seed) then
    Exit;
  for I := Low(A.IconX) to High(A.IconX) do
    if (A.IconX[I] <> B.IconX[I]) or (A.IconY[I] <> B.IconY[I]) then
      Exit;
  Result := True;
end;

procedure CheckRejected(const Name, Input: string; var Cfg: TPrefs);
var
  Before: TPrefs;
  ErrorText: string;
begin
  Before := Cfg;
  ErrorText := SettingsParse(Input, Cfg);
  Check(Name + ': ������� ���������', ErrorText <> '', ErrorText);
  Check(Name + ': �������צ �������� �������Φ', SamePrefs(Cfg, Before));
end;

procedure CheckAccepted(const Name, Input: string; var Cfg: TPrefs);
var
  ErrorText: string;
begin
  ErrorText := SettingsParse(Input, Cfg);
  Check(Name, ErrorText = '', ErrorText);
end;

var
  Cfg, Decoded: TPrefs;
  Input, Serialized, ErrorText: string;
  Before: TPrefs;
begin
  InitPrefs(Cfg);

  WriteLn('== ���Φ ��֦ ==');
  Input :=
    '# ��������' + LineEnding +
    'version=1' + LineEnding +
    'screen.canvas=0' + LineEnding +
    'screen.scale=0' + LineEnding +
    'keyboard.delay=0' + LineEnding +
    'keyboard.rate=0' + LineEnding +
    'mouse.double=0' + LineEnding +
    'mouse.speed=0' + LineEnding +
    'clock.format=0' + LineEnding +
    'desk.background=0' + LineEnding +
    'desk.negative=0' + LineEnding +
    'seed.value=0' + LineEnding +
    'icon.0.x=0' + LineEnding +
    'icon.0.y=0' + LineEnding;
  CheckAccepted('�����צ �������ͦ �������� �����������', Input, Cfg);
  Check('ͦΦ������� ���ͦ� �������', Cfg.Screen.Canvas = 0);
  Check('������������ �������', Cfg.Screen.ScaleSel = 0);
  Check('������� �����', Cfg.Seed = 0);
  Check('�����צ ���������� ������', (Cfg.IconX[0] = 0) and (Cfg.IconY[0] = 0));

  WriteLn('== ����Φ ��֦ ==');
  Input :=
    'version=1' + LineEnding +
    'screen.canvas=2' + LineEnding +
    'screen.scale=4' + LineEnding +
    'keyboard.delay=3' + LineEnding +
    'keyboard.rate=2' + LineEnding +
    'mouse.double=3' + LineEnding +
    'mouse.speed=3' + LineEnding +
    'clock.format=2' + LineEnding +
    'desk.background=1' + LineEnding +
    'desk.negative=1' + LineEnding +
    'desk.icons=1' + LineEnding +
    'seed.value=2147483647' + LineEnding +
    'icon.6.x=100000' + LineEnding +
    'icon.6.y=100000' + LineEnding;
  CheckAccepted('���������Φ �������ͦ �������� �����������', Input, Cfg);
  Check('�����Φ� ���ͦ� �������', Cfg.Screen.Canvas = 2);
  Check('���¦����� �������', Cfg.Screen.ScaleSel = 4);
  Check('���¦���� �����', Cfg.Seed = 2147483647);
  Check('����� ����˦� � ���������� �����������', Cfg.DeskIcons = 1);
  Check('������� ������ �� ��������� �����������',
    (Cfg.IconX[6] = 100000) and (Cfg.IconY[6] = 100000));

  WriteLn('== ��צ��ͦ ���� � �����Φ� �צ� ==');
  Before := Cfg;
  ErrorText := SettingsParse('', Cfg);
  Check('�����Φ� �צ� �� � ��������', ErrorText = '', ErrorText);
  Check('�����Φ� �צ� �� �ͦ��� ��������', SamePrefs(Cfg, Before));
  ErrorText := SettingsParse('# ���� ��������' + LineEnding +
    'future.preference=opaque' + LineEnding, Cfg);
  Check('�������Ҧ � ��צ��ͦ ���� �����������', ErrorText = '', ErrorText);
  Check('��צ���� ���� �� �ͦ��� צ��ͦ ��������', SamePrefs(Cfg, Before));

  WriteLn('== �¦���Φ � ���Φ ������ ==');
  CheckRejected('����� ��� ����� Ҧ����Ԧ', 'screen.canvas', Cfg);
  CheckRejected('�����Φ� ����', '=1', Cfg);
  CheckRejected('�����Τ ��������', 'screen.canvas=', Cfg);
  CheckRejected('�¦����� ���Ӧ�', 'version=', Cfg);
  CheckRejected('��������� ���Ӧ�', 'version=abc', Cfg);
  CheckRejected('���Ӧ� ����� Ц���������ϧ', 'version=0', Cfg);
  CheckRejected('���Ӧ� ���� Ц���������ϧ', 'version=2', Cfg);
  CheckRejected('������� ����� ��֦', 'screen.canvas=-1', Cfg);
  CheckRejected('������� ���� ��֦', 'screen.canvas=3', Cfg);
  CheckRejected('��������� �������', 'screen.canvas=large', Cfg);
  CheckRejected('������� ����� ��֦', 'screen.scale=-1', Cfg);
  CheckRejected('������� ���� ��֦', 'screen.scale=5', Cfg);
  CheckRejected('�¦������ ��¦� ��������', 'keyboard.delay=', Cfg);
  CheckRejected('�������� ���� ��֦', 'keyboard.delay=4', Cfg);
  CheckRejected('���� ���� ��֦', 'keyboard.rate=3', Cfg);
  CheckRejected('���צ���� �̦� ���� ��֦', 'mouse.double=4', Cfg);
  CheckRejected('����˦��� ���ڦ����� ���� ��֦', 'mouse.speed=4', Cfg);
  CheckRejected('������ ��������� ���� ��֦', 'clock.format=3', Cfg);
  CheckRejected('����� ���� ���� ��֦', 'desk.background=4', Cfg);
  CheckRejected('����� ����˦� ���� ��֦', 'desk.icons=2', Cfg);
  CheckRejected('���������� ����� ����˦�', 'desk.icons=x', Cfg);
  CheckRejected('������������� ��������� ��������', 'desk.negative=2', Cfg);
  CheckRejected('צ�''���� �����', 'seed.value=-1', Cfg);
  CheckRejected('������������ �����', 'seed.value=2147483648', Cfg);
  CheckRejected('צ�''���� ���������� ������', 'icon.6.x=-1', Cfg);
  CheckRejected('���������� ������ ���� ��֦', 'icon.6.y=100001', Cfg);
  CheckRejected('����� ������ ���� ������', 'icon.7.x=0', Cfg);
  CheckRejected('���������� ����� ������', 'icon.x=0', Cfg);

  WriteLn('== ������Φ��� ������� ==');
  CheckRejected('������� Ц��� ���������� ���Ʀ���',
    'screen.canvas=0' + LineEnding + 'screen.scale=5', Cfg);

  WriteLn('== ��Ҧ�̦��æ� �� ��������� ���¦� ==');
  InitPrefs(Cfg);
  Cfg.Screen.Canvas := 1;
  Cfg.Screen.ScaleSel := 2;
  Cfg.KeyDelay := 2;
  Cfg.KeyRate := 1;
  Cfg.MouseDouble := 3;
  Cfg.MouseSpeed := 2;
  Cfg.ClockFmt := 1;
  Cfg.DeskBg := 1;
  Cfg.DeskNeg := 1;
  Cfg.DeskIcons := 1;
  Cfg.Seed := 2147483647;
  Cfg.IconX[2] := 50;
  Cfg.IconY[2] := 75;
  Cfg.IconX[6] := 100000;
  Cfg.IconY[6] := 100000;
  Serialized := SettingsSerialize(Cfg);

  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check('��Ҧ�̦������� �������� ����� ���������', ErrorText = '', ErrorText);
  Check('��Ҧ�̦��æ� ���Ҧ��� �Ӧ ����', SamePrefs(Cfg, Decoded));
  Check('��Ҧ�̦��æ� ���Ҧ��� ����� ����˦� � ����������', Decoded.DeskIcons = 1);

  { ������ ������ (MCP): ������� � ���� ����������� � ��������� ����� ������ }
  InitPrefs(Decoded);
  Check('������ �� �������������: ��� ���������',
        AccessDecide(Decoded.Access, arFiles, True) = adAllow);
  Cfg.Access := Decoded.Access;
  AccessSet(Cfg.Access, arFiles, alNone, asGui);
  AccessSet(Cfg.Access, arNet, alAsk, asGui);
  Serialized := SettingsSerialize(Cfg);
  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check('�������� ������ ��������� �����', (ErrorText = '') and
        (AccessDecide(Decoded.Access, arFiles, False) = adDeny) and
        (AccessDecide(Decoded.Access, arNet, True) = adAsk) and
        (AccessDecide(Decoded.Access, arScreen, False) = adAllow), ErrorText);
  InitPrefs(Decoded);
  ErrorText := SettingsParse('access.agent.files=���' + LineEnding, Decoded);
  Check('������ Ҧ���� ������� צ����Ѥ ����, ���Ʀ�� �� �ͦ����',
        (ErrorText <> '') and (AccessDecide(Decoded.Access, arFiles, True) = adAllow));
  ErrorText := SettingsParse('access.agent.nothing=full' + LineEnding, Decoded);
  Check('��צ���� ����� ������� צ����Ѥ ����', ErrorText <> '');

  { �����: ����� � ��֦. }
  InitPrefs(Cfg);
  Cfg.TrashMode := 2;
  Cfg.TrashMaxMB := 250;
  Cfg.TrashMaxItems := 40;
  Serialized := SettingsSerialize(Cfg);
  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check('�����: ����� � ��֦ ��������� �����', (ErrorText = '') and
        (Decoded.TrashMode = 2) and (Decoded.TrashMaxMB = 250) and
        (Decoded.TrashMaxItems = 40), ErrorText);
  InitPrefs(Decoded);
  Check('�����: ����� ���� 0..2 צ�������',
        SettingsParse('trash.mode=3' + LineEnding, Decoded) <> '');
  Check('�����: ͦ������ ���� צ�������',
        SettingsParse('trash.max_mb=-1' + LineEnding, Decoded) <> '');
  Check('�����: ��������� ���� צ�������',
        SettingsParse('trash.max_items=������' + LineEnding, Decoded) <> '');
  InitPrefs(Decoded);
  Decoded.TrashMode := 1;
  ErrorText := SettingsParse('# ��� ���ަ� �ͦ�����' + LineEnding, Decoded);
  Check('�����: צ����Φ ���ަ ������� ��������', (ErrorText = '') and
        (Decoded.TrashMode = 1));

  WriteLn('����צ���: ', Checks, '; �������: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_SETTINGS_SELFTEST_OK');
end.
