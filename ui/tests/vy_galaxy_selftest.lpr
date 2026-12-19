{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������צ��� ���� ~���������~ (ui/src/vy_galaxy.pas).

  ������ ����� �Ԧ� ��� ��������: �����צ��� ����� ���������� �
  ��������� � �������æ, � ����ͦ��� - � Ҧ��� Z � ��������������
  ��������� ��ʤ��. ������� ��� �� ������ �¦���, ���� ������ ����
  �����դ ����������� ����.

  ����צ�Ѥ�� ��, �� ������ ��������� �� ����-���� �����:

    - �����צ��� Φ���� �� צ�'���� � �� ¦���� �� ����� 1.6;
    - ����� �����צ��� �� ����ަ��;
    - ����� Z ������� צ� 0 �� 1 � �� �������� �� ��֦;
    - BgApply צ����Ѥ �Ŧ������� ����� � �� ��դ ����;
    - GalaxyLitAt �����ͦ������� � �� ����� �� ����� Ħ������� Z.
}

program vy_galaxy_selftest;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Math, vy_galaxy;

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

procedure TestBgApply;
var
  Mode, Bad: LongInt;
begin
  Check('����� 0 �����������', BgApply(0, False));
  Check('Ц��� ������ 0 BgMode = 0', BgMode = 0, IntToStr(BgMode));
  Check('��������� �������� ����������', not BgNegative);

  Check('�����Φ� ����� �����������', BgApply(BgModeCount - 1, True));
  Check('��������� �������� ���������', BgNegative);

  Check('צ�''����� ����� צ����Ѥ����', not BgApply(-1, False));
  Check('����� �� ����� צ����Ѥ����', not BgApply(BgModeCount, False));
  Check('���� �� ڦ������� Ц��� צ�����',
    (BgMode = BgModeCount - 1) and BgNegative,
    Format('%d / %s', [BgMode, BoolToStr(BgNegative, True)]));

  Bad := 0;
  for Mode := 0 to BgModeCount - 1 do
    if not BgApply(Mode, False) then
      Inc(Bad);
  Check('�Ӧ �������Φ ������ �����������', Bad = 0, IntToStr(Bad));
end;

procedure TestFog;
var
  Z: LongInt;
  V, Prev: Double;
  Bad: LongInt;
begin
  Check('����� ��� Z=0 ��Ҧ���� 0', GalaxyFog(0) = 0.0);
  Check('����� ��� Z=6 ��Ҧ���� 0', GalaxyFog(6) = 0.0);
  Check('����� ��� Z=16 ��Ҧ���� 1', GalaxyFog(16) = 1.0);
  Check('����� ��� Z=21 ��Ҧ���� 1', GalaxyFog(21) = 1.0);
  Check('����� ��� Z=-5 �� צ�''�����', GalaxyFog(-5) >= 0.0);

  Bad := 0;
  Prev := GalaxyFog(0);
  for Z := 1 to 24 do
  begin
    V := GalaxyFog(Z);
    if (V < 0.0) or (V > 1.0) then
      Inc(Bad);
    if V < Prev then
      Inc(Bad);
    Prev := V;
  end;
  Check('����� �� ������ � ���������� 0..1', Bad = 0, IntToStr(Bad));
end;

procedure TestLum;
var
  X, Y, Bad, NonFinite: LongInt;
  V, Center, Far: Double;
  Detail: string;
begin
  Bad := 0;
  NonFinite := 0;
  Detail := '';
  for Y := -40 to 40 do
    for X := -40 to 40 do
    begin
      V := GalaxyLum(X, Y);
      if IsNan(V) or IsInfinite(V) then
        Inc(NonFinite);
      if (V < 0.0) or (V > GalaxyLumMax) then
      begin
        Inc(Bad);
        if Detail = '' then
          Detail := Format('�����: (%d,%d) = %.9f', [X, Y, V]);
      end;
    end;
  Check('�����צ��� �˦������ �����', NonFinite = 0, IntToStr(NonFinite));
  Check('�����צ��� ���������� 0..GalaxyLumMax', Bad = 0,
    Format('%d ���� ������; %s', [Bad, Detail]));

  Center := GalaxyLum(0, 0);
  Far := GalaxyLum(100, 100);
  Check('����� �����צ��� �� ����ަ��', Center > Far,
    Format('%.4f ����� %.4f', [Center, Far]));
  Check('����� ��������', Center > 0.0, Format('%.4f', [Center]));
  Check('����ަ�� ����� �����', Far < 0.05, Format('%.4f', [Far]));
  Check('�����צ��� �����ͦ������', GalaxyLum(3.5, -7.25) = GalaxyLum(3.5, -7.25));
end;

procedure TestLitAt;
var
  Z, Bad, Lit: LongInt;
  X, Y: LongInt;
  A, B: Boolean;
begin
  Bad := 0;
  Lit := 0;
  for Z := 0 to ZoomMax do
    for Y := -8 to 8 do
      for X := -8 to 8 do
      begin
        A := GalaxyLitAt(X, Y, Z);
        B := GalaxyLitAt(X, Y, Z);
        if A <> B then
          Inc(Bad);
        if A then
          Inc(Lit);
      end;
  Check('����ͦ��� �����ͦ������ �� ������ Ħ�����Φ Z', Bad = 0, IntToStr(Bad));
  Check('��� ���� �� �צ������', Lit > 0, IntToStr(Lit));
  Check('�צ������ �� ��� Ц����', Lit < 17 * 17 * (ZoomMax + 1), IntToStr(Lit));
end;

begin
  WriteLn('vy_galaxy: ��������צ���');
  TestBgApply;
  TestFog;
  TestLum;
  TestLitAt;
  WriteLn;
  WriteLn(Format('����צ���: %d, ������: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('� �����ަ');
    Halt(1);
  end;
  WriteLn('WSM_GALAXY_SELFTEST_OK');
  Halt(0);
end.
