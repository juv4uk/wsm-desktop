{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������צ��� ������Ҧ� ��Ǧ����� ������� � ������� Ц����������� ������.
  ����צ�Ѥ ���Ԧ ����æ� vy_screen ��� ������� �� ������, ���̦� ��� ����������.
}
program vy_screen_selftest;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_screen;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

procedure CheckInt(const Name: string; Actual, Expected: LongInt);
begin
  Check(Name + ' (�������� ' + IntToStr(Actual) +
    ', �ަ�������� ' + IntToStr(Expected) + ')', Actual = Expected);
end;

procedure CheckText(const Name, Actual, Expected: string);
begin
  Check(Name + ' (�������� ~' + Actual +
    '~, �ަ�������� ~' + Expected + '~)', Actual = Expected);
end;

procedure CheckCanvasBoundaries(Canvas: LongInt);
var
  W, H: LongInt;
begin
  W := CanvasWidths[Canvas];
  H := CanvasHeights[Canvas];

  CheckInt('������� ' + IntToStr(Canvas) + ': ������ ���ͦ� ��� x1',
    ScreenFitScale(Canvas, W, H), 1);
  CheckInt('������� ' + IntToStr(Canvas) + ': ���צ���� ���ͦ� ��� x2',
    ScreenFitScale(Canvas, W * 2, H * 2), 2);
  CheckInt('������� ' + IntToStr(Canvas) + ': ������������� ���ͦ� ��� x4',
    ScreenFitScale(Canvas, W * ScaleMax, H * ScaleMax), ScaleMax);

  CheckInt('������� ' + IntToStr(Canvas) + ': ������ �� Ц����� ����� �� x1',
    ScreenFitScale(Canvas, W - 1, H), 0);
  CheckInt('������� ' + IntToStr(Canvas) + ': ������ �� Ц����� ����� �� x1',
    ScreenFitScale(Canvas, W, H - 1), 0);
  CheckInt('������� ' + IntToStr(Canvas) + ': ������ �� Ц����� ����� �� x2',
    ScreenFitScale(Canvas, W * 2 - 1, H * 2), 1);
  CheckInt('������� ' + IntToStr(Canvas) + ': ������ �� Ц����� ����� �� x2',
    ScreenFitScale(Canvas, W * 2, H * 2 - 1), 1);
  CheckInt('������� ' + IntToStr(Canvas) + ': ���� Ц����� ������ ��� x2',
    ScreenFitScale(Canvas, W * 2 + 1, H * 2 + 1), 2);
end;

var
  Cfg: TScreenCfg;
  I, DefaultCanvas: LongInt;
begin
  WriteLn('== ������ ���Ʀ����æ� ==');
  DefaultCanvas := ScreenDefaultCanvas;
  Check('������ ������� � ����� CanvasCount',
    (DefaultCanvas >= 0) and (DefaultCanvas < CanvasCount));
  ScreenCfgDefault(Cfg);
  CheckInt('ScreenCfgDefault ����� ������� �¦���',
    Cfg.Canvas, DefaultCanvas);
  CheckInt('ScreenCfgDefault ����� ������������ �������',
    Cfg.ScaleSel, ScaleAuto);
  CheckInt('��������� ���Ʀ����æ� ��� ������ �������',
    ScreenCfg.Canvas, DefaultCanvas);
  CheckInt('��������� ���Ʀ����æ� ��� ������������ �������',
    ScreenCfg.ScaleSel, ScaleAuto);

  WriteLn('== ������Ҧ� ������� ������� ==');
  for I := 0 to CanvasCount - 1 do
    CheckCanvasBoundaries(I);

  WriteLn('== ����� � ���������� ������Ҧ� ==');
  CheckInt('צ�''����� ������ ������� צ����Ѥ����',
    ScreenFitScale(-1, 1920, 1080), 0);
  CheckInt('������ Ц��� ���������� ������� צ����Ѥ����',
    ScreenFitScale(CanvasCount, 1920, 1080), 0);
  CheckInt('������� ������ �� �ͦ�դ �������',
    ScreenFitScale(0, 0, 1080), 0);
  CheckInt('������� ������ �� �ͦ�դ �������',
    ScreenFitScale(0, 1920, 0), 0);
  CheckInt('צ�''���� ������ �� �ͦ�դ �������',
    ScreenFitScale(0, -1, 1080), 0);
  CheckInt('צ�''���� ������ �� �ͦ�դ �������',
    ScreenFitScale(0, 1920, -1), 0);
  CheckInt('������� ����� �����դ ������� �� �������',
    ScreenFitScale(0, 960, 540), 2);
  CheckInt('������� ����� �����դ ������� �� �������',
    ScreenFitScale(0, 1920, 270), 1);
  CheckInt('���� ������� ����� �� ���������� ���ͦ��� Ħ�����',
    ScreenFitScale(0, High(LongInt), High(LongInt)),
    High(LongInt) div CanvasWidths[0]);

  WriteLn('== ��¦� ���������� �������� ==');
  Cfg.Canvas := 0;
  Cfg.ScaleSel := ScaleAuto;
  CheckInt('������������ ������� ���� ���¦����� ���������',
    ScreenEffectiveScale(Cfg, 1920, 1080), 4);
  Cfg.ScaleSel := 1;
  CheckInt('���������� x1 ���Ҧ�������',
    ScreenEffectiveScale(Cfg, 1920, 1080), 1);
  Cfg.ScaleSel := 2;
  CheckInt('���������� x2 ���Ҧ�������',
    ScreenEffectiveScale(Cfg, 1920, 1080), 2);
  Cfg.ScaleSel := 4;
  CheckInt('���������� x4 ���Ҧ�������',
    ScreenEffectiveScale(Cfg, 1920, 1080), 4);
  Cfg.ScaleSel := 3;
  CheckInt('���������� ������� �����դ���� �� ����������',
    ScreenEffectiveScale(Cfg, 960, 540), 2);
  Cfg.ScaleSel := -1;
  CheckInt('צ�''����� ��¦� ������������ �� ���������� ��������',
    ScreenEffectiveScale(Cfg, 960, 540), 2);
  Cfg.ScaleSel := ScaleAuto;
  CheckInt('��������Φ� ����� ��� �������� ��������� �������',
    ScreenEffectiveScale(Cfg, 479, 270), 0);
  Cfg.Canvas := CanvasCount;
  Cfg.ScaleSel := 1;
  CheckInt('������ ������ ������� ��� �������� ��������� �������',
    ScreenEffectiveScale(Cfg, 1920, 1080), 0);

  WriteLn('== ��������� צ�̦� Ц����������� ==');
  CheckInt('Ҧ��� �� ������Φ - ��� ���������',
    ScreenRevertSeconds(1000, 1000), 0);
  CheckInt('Ц��� �������� - ��� ���������',
    ScreenRevertSeconds(1001, 1000), 0);
  CheckInt('���� ̦ͦ������� ������� ������������ �����',
    ScreenRevertSeconds(1000, 1001), 1);
  CheckInt('999 ̦ͦ������ ������� - ���� �������',
    ScreenRevertSeconds(1000, 1999), 1);
  CheckInt('Ҧ��� 1000 ̦ͦ������ - ���� �������',
    ScreenRevertSeconds(1000, 2000), 1);
  CheckInt('1001 ̦ͦ������� - �צ �������',
    ScreenRevertSeconds(1000, 2001), 2);
  CheckInt('Ҧ��� �צ ������� - �צ �������',
    ScreenRevertSeconds(1000, 3000), 2);
  CheckInt('����� �צ ������� ������������ �����',
    ScreenRevertSeconds(1000, 3001), 3);
  CheckInt('צ�̦� ��������� ��� צ�''����� ������� ͦ���',
    ScreenRevertSeconds(-1000, 0), 1);
  CheckInt('צ�̦� ��������� ¦�� �����ϧ ��֦ Int64',
    ScreenRevertSeconds(Low(Int64), Low(Int64) + 1000), 1);
  CheckInt('צ�̦� ��������� ¦�� ������ϧ ��֦ Int64',
    ScreenRevertSeconds(High(Int64) - 1000, High(Int64)), 1);

  WriteLn('== ����� ������ �������� ==');
  CheckText('������������ ������� ��� ���������� �����',
    ScaleSelName(ScaleAuto), '����');
  for I := 1 to ScaleMax do
    CheckText('����� ����������� �������� x' + IntToStr(I),
      ScaleSelName(I), 'x' + IntToStr(I));

  WriteLn('����צ���: ', Checks, '; �������: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_SCREEN_SELFTEST_OK');
end.
