{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������צ��� ����� ������ ~�������~ (ui/src/vy_fontdata.pas).

  ���� ������������ ui/tools/gen_font.py, ��� ������ ���� �� �����.
  �� ����צ��� ������ ���� ��, �� ��������� ���� ������� ������:

    - ������ ��ڦ������ � GlyphCount (������ �̦�, ������ ���������);
    - ���� ��������� �������� (����� ��� ������������ �������);
    - ������ ���������� ̦���� - ����� ��� �ŧ �� ����� ~���Φ~;
    - �̦� ���� �����Φ� (����������� ����� � �����̦);
    - ������ ������� (�̦� ���������).

  ����� ����צ��� ��� צ���צ����� ����� ����� �������.
}

program vy_fontdata_selftest;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cwstring,{$endif}
  vy_fontdata;

var
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

function HasCode(Code: LongInt): Boolean;
var
  I: LongInt;
begin
  for I := 0 to GlyphCount - 1 do
    if GlyphCode[I] = Code then
      Exit(True);
  HasCode := False;
end;

{ �̦� �����Φ�, ���� �Ӧ FontCellH ���Ԧ� �����צ. }
function GlyphIsBlank(Index: LongInt): Boolean;
var
  R: LongInt;
begin
  for R := 0 to FontCellH - 1 do
    if GlyphBits[Index * FontCellH + R] <> 0 then
      Exit(False);
  GlyphIsBlank := True;
end;

var
  I: LongInt;
  StrictlyIncreasing: Boolean;
  BlankCount: LongInt;
  SpaceIndex: LongInt;
  MinWidth, MaxWidth: LongInt;

begin
  { 1. ������ �¦������� � ����������. }
  Check('GlyphCode ��� Ҧ��� GlyphCount ������Ԧ�',
    Length(GlyphCode) = GlyphCount);
  Check('GlyphWidth ��� Ҧ��� GlyphCount ������Ԧ�',
    Length(GlyphWidth) = GlyphCount);
  Check('GlyphBits ��� GlyphCount * FontCellH ���Ԧ�',
    Length(GlyphBits) = GlyphCount * FontCellH);

  { 2. ���� ������ ��������� - ��� ���̦� � ��� ������������. }
  StrictlyIncreasing := True;
  for I := 1 to GlyphCount - 1 do
    if GlyphCode[I] <= GlyphCode[I - 1] then
      StrictlyIncreasing := False;
  Check('���� �̦Ʀ� ������ ��������� (��� ���̦�)', StrictlyIncreasing);

  { 3. ���������� ������ �� ͦ�æ. ��� ��� ̦��� ����� �� ���. }
  Check('� ���������� � (U+0456)', HasCode($0456));
  Check('� ���������� � (U+0457)', HasCode($0457));
  Check('� ���������� � (U+0454)', HasCode($0454));
  Check('� ���������� � (U+0491)', HasCode($0491));
  Check('� ��������-����� (U+2019)', HasCode($2019));

  { 4. �����Φ� �̦� ��� ���� Ҧ��� ���� - ���¦�. }
  BlankCount := 0;
  SpaceIndex := -1;
  for I := 0 to GlyphCount - 1 do
  begin
    if GlyphCode[I] = $0020 then
      SpaceIndex := I;
    if GlyphIsBlank(I) then
      Inc(BlankCount);
  end;
  Check('���¦� (U+0020) � � ����Ҧ', SpaceIndex >= 0);
  Check('�����Φ� �̦� Ҧ��� ����', BlankCount = 1);
  Check('�����Φ� �̦� - �� ���¦�',
    (SpaceIndex >= 0) and GlyphIsBlank(SpaceIndex));

  { 5. ����� ������� �̦� �� �����Φ�. }
  BlankCount := 0;
  for I := 0 to GlyphCount - 1 do
    if (GlyphCode[I] <> $0020) and GlyphIsBlank(I) then
      Inc(BlankCount);
  Check('�Ӧ ��-���¦��Φ �̦�� ����� ��� ���� �������Φ� �����',
    BlankCount = 0);

  { 6. ������ � ����� ��ͦ���. }
  MinWidth := 255;
  MaxWidth := 0;
  for I := 0 to GlyphCount - 1 do
  begin
    if GlyphWidth[I] < MinWidth then
      MinWidth := GlyphWidth[I];
    if GlyphWidth[I] > MaxWidth then
      MaxWidth := GlyphWidth[I];
  end;
  Check('����� �̦Ʀ� ������ϧ ������', MinWidth > 0);
  Check('������ �� �������դ ��ͦ���', MaxWidth <= 8);

  if Failures = 0 then
  begin
    WriteLn('RESULT: PASS');
    WriteLn('WSM_FONTDATA_SELFTEST_OK');
    Halt(0);
  end;
  WriteLn('RESULT: FAIL ', Failures);
  Halt(1);
end.
