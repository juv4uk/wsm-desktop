{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������צ��� ��������� SENS (ui/src/vy_ornament.pas).

  �������� �� צ���������� SENS-�������� �� �������: ����� �� ������� 3
  � ������Φ� �Ц��̦ צ� ������ �����Φ. ��Φ ������ � ������������
  vy_ornament_data.inc, ��� ������ �� �� �����.

  ����צ�Ѥ�� �� ~�� ����� ��������~, � ����Ҧ���� צ����������:

    - ������� ����� � ������� (������ ����� �� ��� æ�ϧ �����);
    - ����� ���� � ����� 0..2 - ������ �������� �� ���դ;
    - ����� ���� �������� ��� OrnWhite, � �� �ͦ���;
    - צ���������� �����ͦ������;
    - ������� ������������ � ��Ҧ���� 2 * Side (�� ����� � Reflect:
      M := V mod (2 * Period));
    - Count �� �������դ Side * Side - ������ ������ ������ �� �� ��Φ.
}

program vy_ornament_selftest;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_ornament;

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

procedure TestShape;
var
  Side, Count: LongInt;
  SectorCapacity: Int64;
begin
  Side := OrnamentSide;
  Count := OrnamentTritCount;
  SectorCapacity := Int64(Side div 2) * (Int64(Side div 2) + 1) div 2;
  Check('������� �������', Side > 0, IntToStr(Side));
  Check('������� �����', (Side mod 2) = 0, IntToStr(Side));
  Check('���Ԧ� ¦���� ����', Count > 0, IntToStr(Count));
  Check('���Ԧ� �ͦ������� � ���������� �����Ҧ',
    Int64(Count) <= SectorCapacity,
    Format('%d > %d', [Count, SectorCapacity]));
end;

procedure TestOutside;
var
  Side: LongInt;
begin
  Side := OrnamentSide;
  Check('̦����� ���� ������ - ¦���', OrnamentTritAt(-1, 0) = OrnWhite);
  Check('���Ҧ ���� ������ - ¦���', OrnamentTritAt(0, -1) = OrnWhite);
  Check('�������� ���� ������ - ¦���', OrnamentTritAt(Side, 0) = OrnWhite);
  Check('����� ���� ������ - ¦���', OrnamentTritAt(0, Side) = OrnWhite);
  Check('������ ���� ������ - ¦���', OrnamentTritAt(100000, 100000) = OrnWhite);
end;

procedure TestTritRange;
var
  Side, X, Y, T, Bad: LongInt;
begin
  Side := OrnamentSide;
  Bad := 0;
  for Y := 0 to Side - 1 do
    for X := 0 to Side - 1 do
    begin
      T := OrnamentTritAt(X, Y);
      if (T < OrnBlack) or (T > OrnWhite) then
        Inc(Bad);
    end;
  Check('�Ӧ ����� � ����� 0..2', Bad = 0, Format('%d ���� ������', [Bad]));
end;

procedure TestTrailingPaddingWhite;
var
  Side, Count, X, Y, Checked, Bad: LongInt;
  DX, DY, Hi, Lo, Row, Col, Index: Int64;
begin
  Side := OrnamentSide;
  Count := OrnamentTritCount;
  Checked := 0;
  Bad := 0;
  for Y := 0 to Side - 1 do
    for X := 0 to Side - 1 do
    begin
      { ��������� ���������� ����� ����æ� ���������� ������� ��� �����. }
      DX := Abs(2 * Int64(X) + 1 - Side);
      DY := Abs(2 * Int64(Y) + 1 - Side);
      if DX > DY then
      begin
        Hi := DX;
        Lo := DY;
      end
      else
      begin
        Hi := DY;
        Lo := DX;
      end;
      Row := (Hi - 1) div 2;
      Col := (Lo - 1) div 2;
      Index := Row * (Row + 1) div 2 + Col;

      if Index >= Count then
      begin
        Inc(Checked);
        if OrnamentTritAt(X, Y) <> OrnWhite then
          Inc(Bad);
      end;
    end;
  Check('� ���������� �����Ҧ � �צ�� Ц��� ���������� �����',
    Checked > 0, IntToStr(Checked));
  Check('�Ӧ ����æ� ������ ¦̦', Bad = 0, IntToStr(Bad));
end;

procedure TestDeterministic;
var
  Side, X, Y, Index, Bad: LongInt;
  FirstPass: array of LongInt;
begin
  Side := OrnamentSide;
  SetLength(FirstPass, Side * Side);
  Index := 0;
  for Y := 0 to Side - 1 do
    for X := 0 to Side - 1 do
    begin
      FirstPass[Index] := OrnamentTritAt(X, Y);
      Inc(Index);
    end;

  Bad := 0;
  Index := 0;
  for Y := 0 to Side - 1 do
    for X := 0 to Side - 1 do
    begin
      if FirstPass[Index] <> OrnamentTritAt(X, Y) then
        Inc(Bad);
      Inc(Index);
    end;
  Check('��������� ���Ȧ� ��� Ԧ ��ͦ �����', Bad = 0, IntToStr(Bad));
end;

procedure TestWorldPeriod;
var
  Side, OX, OY, BadX, BadY: LongInt;
begin
  Side := OrnamentSide;
  BadX := 0;
  BadY := 0;
  for OY := -Side to Side do
    for OX := -Side to Side do
    begin
      if OrnamentTritWorld(OX, OY) <> OrnamentTritWorld(OX + 2 * Side, OY) then
        Inc(BadX);
      if OrnamentTritWorld(OX, OY) <> OrnamentTritWorld(OX, OY + 2 * Side) then
        Inc(BadY);
    end;
  Check('������������� ������� ������������ � ��Ҧ���� 2 * Side',
    BadX = 0, IntToStr(BadX));
  Check('����������� ������� ������������ � ��Ҧ���� 2 * Side',
    BadY = 0, IntToStr(BadY));
end;

procedure TestWorldRange;
var
  Side, OX, OY, T, Bad: LongInt;
begin
  Side := OrnamentSide;
  Bad := 0;
  for OY := -2 * Side to 2 * Side do
    for OX := -2 * Side to 2 * Side do
    begin
      T := OrnamentTritWorld(OX, OY);
      if (T < OrnBlack) or (T > OrnWhite) then
        Inc(Bad);
    end;
  Check('�צ��צ ����� � ����� 0..2', Bad = 0, Format('%d ���� ������', [Bad]));
end;

begin
  WriteLn('vy_ornament: ��������צ���');
  TestShape;
  TestOutside;
  TestTritRange;
  TestTrailingPaddingWhite;
  TestDeterministic;
  TestWorldPeriod;
  TestWorldRange;
  WriteLn;
  WriteLn(Format('����צ���: %d, ������: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('� �����ަ');
    Halt(1);
  end;
  WriteLn('WSM_ORNAMENT_SELFTEST_OK');
  Halt(0);
end.
