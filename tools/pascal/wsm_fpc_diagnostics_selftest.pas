{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_fpc_diagnostics_selftest;
{$mode objfpc}{$H+}
uses SysUtils, wsm_pascal_ua, wsm_fpc_diagnostics;
var
  Fails, Checks: LongInt;
  D: TFpcDiag;
  Src, Gen, Msg: RawByteString;
  Map: TProjectionMap;
  Ids: TIdentifierMap;
  ErrAt: SizeInt;
  SOff, SLine, SCol: LongInt;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== ���¦� ������ FPC ==');

  Check('�������� �������',
    ParseFpcLine('prog.pas(12,34) Error: identifier not found', D) and
    (D.FileName = 'prog.pas') and (D.Line = 12) and (D.Column = 34) and
    (D.Kind = dkError) and (D.Message = 'identifier not found'));

  Check('���������� ����',
    ParseFpcLine('��������/�����.pas(3,7) Fatal: unexpected end', D) and
    (D.FileName = RawByteString('��������/�����.pas')) and (D.Line = 3) and
    (D.Kind = dkFatal));

  Check('��� �������',
    ParseFpcLine('a.pas(9) Warning: unused variable', D) and
    (D.Line = 9) and (D.Column = 0) and (D.Kind = dkWarning));

  Check('��� ����æ�',
    ParseFpcLine('Fatal: Can''t find unit system', D) and
    (D.Line = 0) and (D.Kind = dkFatal) and
    (D.Message = 'Can''t find unit system'));

  Check('�� Ħ��������� - ���������',
    not ParseFpcLine('Free Pascal Compiler version 3.3.1', D));

  Check('�����Φ� �����', not ParseFpcLine('', D));

  Check('Note � Hint',
    ParseFpcLine('x.pas(1,1) Note: ����', D) and (D.Kind = dkNote) and
    ParseFpcLine('x.pas(1,1) Hint: ����', D) and (D.Kind = dkHint));

  { �������� ��צ� FPC 3.3.1, ������ �� ������ �������:
    ����������� ProjectPascalUA, ڦ����� fpc, ��� �� צ� ����������. }
  Check('������Φ� FPC: ������� � ����æ��',
    ParseFpcLine('gen.pas(3,3) Error: Identifier not found "wsmua_x"', D) and
    (D.FileName = 'gen.pas') and (D.Line = 3) and (D.Column = 3) and
    (D.Kind = dkError));
  Check('������Φ� FPC: Fatal �� ����æ�� ��� �������',
    ParseFpcLine('gen.pas(5) Fatal: There were 1 errors compiling module, stopping', D) and
    (D.Line = 5) and (D.Column = 0) and (D.Kind = dkFatal));
  Check('������Φ� FPC: Fatal ��� ����æ�',
    ParseFpcLine('Fatal: Compilation aborted', D) and
    (D.Line = 0) and (D.Kind = dkFatal));

  { ������� �����: ������Φ� ����� fpc 'gen.pas(3,3)' -> ����������
    � ���� ������������ �����̦, � ����� צ� ������������. }
  Src := 'program ����;' + #10 + 'begin' + #10 + '  ��צ���� := 1;' + #10 + 'end.' + #10;
  if ProjectPascalUA(Src, Gen, Map, Ids, ErrAt, Msg) then
  begin
    if ParseFpcLine('gen.pas(3,3) Error: Identifier not found "wsmua_x"', D) then
    begin
      SOff := SourceOffsetForGeneratedLineColumn(Gen, Map, D.Line, D.Column, Length(Src));
      OffsetToLineColumn(Src, SOff, SLine, SCol);
      Check('�������� ������� fpc 3:3 -> ����� 3 ������������ �������',
        SLine = 3);
    end
    else
      Check('�������� ������� fpc ��ڦ�����', False);
  end
  else
    Check('��Ϥ�æ� ��� �������ϧ �����', False);

  { ���� -> ����� � �������� }
  D.Line := 0;
  OffsetToLineColumn('��' + #10 + '��', 1, D.Line, D.Column);
  Check('���� 1 -> 1:1', (D.Line = 1) and (D.Column = 1));
  OffsetToLineColumn('��' + #10 + '��', 6, D.Line, D.Column);
  Check('Ц��� �������� ����� -> 2:1', (D.Line = 2) and (D.Column = 1));
  OffsetToLineColumn('abc', 3, D.Line, D.Column);
  Check('���Ԧ� ���� -> 1:3', (D.Line = 1) and (D.Column = 3));

  { ���� ������: ���������� ������� -> ��Ϥ�æ� -> ~������� FPC~
    � ������������� -> ����� � ���������� ������������ �����. }
  Src := '���� ������ ��Ħ ˦����' + #10;
  if ProjectPascalUA(Src, Gen, Map, Ids, ErrAt, Msg) then
  begin
    SOff := SourceOffsetForGeneratedLineColumn(Gen, Map, 1, 1, Length(Src));
    OffsetToLineColumn(Src, SOff, SLine, SCol);
    Check('������: ������� ������������� -> ������� �������',
      (SLine = 1) and (SCol = 1));
  end
  else
    Check('������: ��Ϥ�æ� ������������ �������', False);

  WriteLn;
  WriteLn('����צ���: ', Checks, ', �����̦�: ', Fails);
  if Fails > 0 then begin WriteLn('���������: FAIL'); Halt(1); end;
  WriteLn('���������: OK');
end.
