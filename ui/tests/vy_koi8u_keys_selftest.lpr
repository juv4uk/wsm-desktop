{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ �������� ���������: ����-��� ���צۦ ������ ������ Ҧ��� ��� ����, ����
  ���������� ������� KOI8-U (RFC 2319) ��������� צ���צ�Φ� ̦��Ҧ. }
program vy_koi8u_keys_selftest;

{$mode objfpc}{$H+}


uses
  vy_koi8u_keys;

var
  Failures: LongInt;

procedure Expect(Code: LongInt; Shift: Boolean; Want: Byte; const Letter: ShortString);
var
  Got: Byte;
begin
  Got := Koi8uLetter(Code, Shift);
  if Got <> Want then
  begin
    WriteLn('FAIL: ����-��� ', Code, ' (', Letter, ') - ������ $',
      HexStr(Want, 2), ', �������� $', HexStr(Got, 2));
    Inc(Failures);
  end;
end;

{ ����� ���������ϧ ������: ����æ� ���צ� � xkb ua(legacy), ����� � KOI8-U. }
procedure CheckLayout;
begin
  Expect(16, False, $CA, '�'); Expect(16, True, $EA, '�');
  Expect(17, False, $C3, '�'); Expect(17, True, $E3, '�');
  Expect(18, False, $D5, '�'); Expect(18, True, $F5, '�');
  Expect(19, False, $CB, '�'); Expect(19, True, $EB, '�');
  Expect(20, False, $C5, '�'); Expect(20, True, $E5, '�');
  Expect(21, False, $CE, '�'); Expect(21, True, $EE, '�');
  Expect(22, False, $C7, '�'); Expect(22, True, $E7, '�');
  Expect(23, False, $DB, '�'); Expect(23, True, $FB, '�');
  Expect(24, False, $DD, '�'); Expect(24, True, $FD, '�');
  Expect(25, False, $DA, '�'); Expect(25, True, $FA, '�');
  Expect(26, False, $C8, '�'); Expect(26, True, $E8, '�');
  Expect(27, False, $A7, '�'); Expect(27, True, $B7, '�');

  Expect(30, False, $C6, '�'); Expect(30, True, $E6, '�');
  Expect(31, False, $A6, '�'); Expect(31, True, $B6, '�');
  Expect(32, False, $D7, '�'); Expect(32, True, $F7, '�');
  Expect(33, False, $C1, '�'); Expect(33, True, $E1, '�');
  Expect(34, False, $D0, '�'); Expect(34, True, $F0, '�');
  Expect(35, False, $D2, '�'); Expect(35, True, $F2, '�');
  Expect(36, False, $CF, '�'); Expect(36, True, $EF, '�');
  Expect(37, False, $CC, '�'); Expect(37, True, $EC, '�');
  Expect(38, False, $C4, '�'); Expect(38, True, $E4, '�');
  Expect(39, False, $D6, '�'); Expect(39, True, $F6, '�');
  Expect(40, False, $A4, '�'); Expect(40, True, $B4, '�');

  Expect(44, False, $D1, '�'); Expect(44, True, $F1, '�');
  Expect(45, False, $DE, '�'); Expect(45, True, $FE, '�');
  Expect(46, False, $D3, '�'); Expect(46, True, $F3, '�');
  Expect(47, False, $CD, '�'); Expect(47, True, $ED, '�');
  Expect(48, False, $C9, '�'); Expect(48, True, $E9, '�');
  Expect(49, False, $D4, '�'); Expect(49, True, $F4, '�');
  Expect(50, False, $D8, '�'); Expect(50, True, $F8, '�');
  Expect(51, False, $C2, '�'); Expect(51, True, $E2, '�');
  Expect(52, False, $C0, '�'); Expect(52, True, $E0, '�');
  Expect(43, False, $AD, '�'); Expect(43, True, $BD, '�');
end;

{ ���������Ԧ ���ϧ �����æ KOI8-U, � �� ���������� ���צ�. }
procedure CheckTableProperties;
var
  Code, Other: LongInt;
  Lo, Up: Byte;
  Seen: LongInt;
begin
  { ���� Ħ�������� � �� ���������� ���צ��� - 0, � �� ���������� ����. }
  if Koi8uLetter(-1, False) <> 0 then
  begin WriteLn('FAIL: צ�~����� ����-��� ��� ����'); Inc(Failures); end;
  if Koi8uLetter(Koi8uKeyMax + 1, False) <> 0 then
  begin WriteLn('FAIL: ����-��� ���� �������� ��� ����'); Inc(Failures); end;
  if Koi8uLetter(1, False) <> 0 then
  begin WriteLn('FAIL: Esc ��� ̦����'); Inc(Failures); end;

  Seen := 0;
  for Code := 0 to Koi8uKeyMax do
  begin
    Lo := Koi8uLetter(Code, False);
    Up := Koi8uLetter(Code, True);
    if Lo = 0 then
    begin
      if Up <> 0 then
      begin WriteLn('FAIL: ����-��� ', Code, ' ��� Shift-̦���� ��� ���ϧ'); Inc(Failures); end;
      Continue;
    end;
    Inc(Seen);
    { KOI8-U: ���Φ 128 - ASCII identity, �������� ���� � ����Φ� ������Φ. }
    if (Lo < $80) or (Up < $80) then
    begin WriteLn('FAIL: ����-��� ', Code, ' ��� ASCII-����'); Inc(Failures); end;
    { ������ ̦���� צ�Ҧ��Ѥ���� Ҧ��� �� $20, �Ҧ� �������� �����������,
      �˦ �������� ������� � $A4/$A6/$A7/$AD � $B4/$B6/$B7/$BD. }
    if (Up - Lo <> $20) and (Up - Lo <> $10) then
    begin WriteLn('FAIL: ����-��� ', Code, ' - Ҧ����� ��Ǧ��Ҧ� $',
      HexStr(Up - Lo, 2)); Inc(Failures); end;
    if not Koi8uIsLetterByte(Lo) or not Koi8uIsLetterByte(Up) then
    begin WriteLn('FAIL: ���� ����-���� ', Code, ' �� ���Ц����� �� ̦����'); Inc(Failures); end;
    for Other := Code + 1 to Koi8uKeyMax do
      if Koi8uLetter(Other, False) = Lo then
      begin WriteLn('FAIL: ���� $', HexStr(Lo, 2), ' ������� ��� ����-����'); Inc(Failures); end;
  end;

  { ���������� ������ - 33 ̦����, � ����� ��� ���� ���צ��. }
  if Seen <> 33 then
  begin WriteLn('FAIL: ̦��� � �������æ ', Seen, ', ������ 33'); Inc(Failures); end;

  if Koi8uIsLetterByte(Ord('A')) then
  begin WriteLn('FAIL: ASCII-���� ������� ̦����� KOI8-U'); Inc(Failures); end;
  if Koi8uIsLetterByte(0) then
  begin WriteLn('FAIL: �������� ���� ������� ̦�����'); Inc(Failures); end;
end;

begin
  Failures := 0;
  CheckLayout;
  CheckTableProperties;
  if Failures > 0 then
  begin
    WriteLn('vy_koi8u_keys_selftest: FAIL ', Failures);
    Halt(1);
  end;
  WriteLn('vy_koi8u_keys_selftest: PASS 33 ̦����, ������� KOI8-U');
end.
