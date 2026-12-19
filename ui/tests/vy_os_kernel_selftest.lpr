{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������צ��� ������ ���̦��æ� ���� vy_os (K3, #1326).

  ��צ�� ������� ����. vy_os_selftest ����צ�Ѥ vy_os �� ��������
  ���̦��æ��. ��� � ��Ҧ (-dWSM_KERNEL) ������ vy_os_kernel - �����
  ���, � ��Ӧ ���� �� ����צ��� Φ���. ���� �����צ � �����צ ����æ�
  �� �������� צ� ���������, ���� �� ����� �������� ��������� FPC ��
  ���Ԧ, ��� QEMU.

  �� ��� ���Ҧ�����:

    - IntToStr �� �����: 0, -1, High(LongInt);
    - IntToStr64 �� Low(Int64) - ���, �� ������ ����������� ���������;
    - Trim �� ަ��� ��������;
    - ��Ǧ��� �ͦ��� ���� ASCII: �������� ������ �������� �� �;
    - Format: %d, %s, %%, � ��צ����� �����Ʀ����� �� ������;
    - StrToIntDef ����ͦ� $ � 0x, � �ͦ��� ��� Def;
    - ClockNow ��� ���� - False � ��̦, � ����� - Ц�������Φ �����;
    - �����צ �����æ� � ��Ҧ ������ osNotSupported, � �� ~��� ������~;
    - GetEnv � ��Ҧ - �����Φ� �����, � �� �� �������.
}

program vy_os_kernel_selftest;

{$mode objfpc}{$H+}

uses
  { cwstring: ��� ����� �����צ ̦������ ������ UnicodeString, � ���
    �������� AnsiString - � ��Ҧ������ ~���צ�~ = ~���צ�~ �����, ���
    ����� Ԧ ��ͦ. ���� ��� ������ ��� ����צ��� �� ������æ. }
  {$ifdef unix}cwstring,{$endif}
  vy_os_types, vy_os_kernel;

var
  Failures: LongInt;

procedure Check(Ok: Boolean; const What: string);
begin
  if not Ok then
  begin
    WriteLn('FAIL: ', What);
    Inc(Failures);
  end;
end;

function HookOk(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
begin
  Y := 2026; Mo := 12; D := 16; H := 9; Mi := 41; S := 7;
  Result := True;
end;

function HookFail(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
begin
  Y := 0; Mo := 0; D := 0; H := 0; Mi := 0; S := 0;
  Result := False;
end;

var
  Y, Mo, D, H, Mi, S: LongInt;
begin
  Failures := 0;

  { 1. �����. }
  Check(ImplIntToStr(0) = '0', 'IntToStr(0)');
  Check(ImplIntToStr(-1) = '-1', 'IntToStr(-1)');
  Check(ImplIntToStr(12345) = '12345', 'IntToStr(12345)');
  { LongInt � FPC - 32-¦���� ��צ�� �� x86_64, ���� ���� ���� ����. }
  Check(ImplIntToStr(High(LongInt)) = '2147483647',
        'IntToStr(High(LongInt))');
  Check(ImplIntToStr(Low(LongInt)) = '-2147483648',
        'IntToStr(Low(LongInt))');

  Check(ImplIntToStr64(0) = '0', 'IntToStr64(0)');
  Check(ImplIntToStr64(Low(Int64)) = '-9223372036854775808',
        'IntToStr64(Low(Int64)) - ������ -Value ��� ��������������');
  Check(ImplIntToStr64(High(Int64)) = '9223372036854775807',
        'IntToStr64(High(Int64))');

  { 2. Trim. }
  Check(ImplTrim('  abc  ') = 'abc', 'Trim �Φ��� � ���� ��˦�');
  Check(ImplTrim('a b') = 'a b', 'Trim �� ަ��� ��������');
  Check(ImplTrim('') = '', 'Trim ����������');
  Check(ImplTrim('   ') = '', 'Trim ����� ���¦̦�');
  Check(ImplTrimLeft('  ab  ') = 'ab  ', 'TrimLeft');
  Check(ImplTrimRight('  ab  ') = '  ab', 'TrimRight');

  { 3. ��Ǧ���: ���� ASCII. }
  Check(ImplLowerCase('AbC') = 'abc', 'LowerCase ASCII');
  Check(ImplUpperCase('AbC') = 'ABC', 'UpperCase ASCII');
  Check(ImplLowerCase('���צ�') = '���צ�', 'LowerCase �� ަ��� ��������');
  Check(ImplUpperCase('���צ�') = '���צ�', 'UpperCase �� ަ��� ��������');

  { 4. Format. }
  Check(ImplFormat('%d', [42]) = '42', 'Format %d');
  Check(ImplFormat('%s', ['ok']) = 'ok', 'Format %s');
  Check(ImplFormat('%%', []) = '%', 'Format %%');
  Check(ImplFormat('a%db%sc', [1, 'x']) = 'a1bxc', 'Format �ͦ�����');
  Check(ImplFormat('��� �����Ʀ����Ҧ�', []) = '��� �����Ʀ����Ҧ�',
        'Format ��� �������Ԧ�');

  { 5. StrToIntDef. }
  Check(ImplStrToIntDef('42', -1) = 42, 'StrToIntDef ���������');
  Check(ImplStrToIntDef('-7', 0) = -7, 'StrToIntDef צ�''����');
  Check(ImplStrToIntDef('$FF', 0) = 255, 'StrToIntDef $FF');
  Check(ImplStrToIntDef('0x10', 0) = 16, 'StrToIntDef 0x10');
  Check(ImplStrToIntDef('�ͦ���', 99) = 99, 'StrToIntDef �ͦ��� ��� Def');
  Check(ImplStrToIntDef('', 5) = 5, 'StrToIntDef ���������� ��� Def');

  { 6. IntToHex. }
  Check(ImplIntToHex(255, 2) = 'FF', 'IntToHex(255,2)');
  Check(ImplIntToHex(255, 4) = '00FF', 'IntToHex �������� ������');
  Check(ImplIntToHex(0, 1) = '0', 'IntToHex(0,1)');

  { 7. ��������: ��� ���� - False � ��̦. }
  ImplSetClockHook(nil);
  Check(not ImplClockNow(Y, Mo, D, H, Mi, S), '��� ���� ClockNow = False');
  Check((Y = 0) and (Mo = 0) and (D = 0) and (H = 0) and (Mi = 0) and (S = 0),
        '��� ���� �Ӧ ���� ��̦');

  { 8. ��������: � ����� - Ц�������Φ �����. }
  ImplSetClockHook(@HookOk);
  Check(ImplClockNow(Y, Mo, D, H, Mi, S), '� ����� ClockNow = True');
  Check((Y = 2026) and (Mo = 12) and (D = 16) and (H = 9) and (Mi = 41) and (S = 7),
        '� ����� ���� Ц�������Φ');

  { 9. ��������: ��� ���� צ�������. }
  ImplSetClockHook(@HookFail);
  Check(not ImplClockNow(Y, Mo, D, H, Mi, S), '��� צ������ - False');

  { 10. ����� � ��Ҧ - ����� ~�� Ц�����դ����~. }
  ImplSetClockHook(nil);
  Check(ImplFileExists('/etc/passwd') = osNotSupported,
        'FileExists � ��Ҧ = osNotSupported, � �� osOk');
  Check(ImplDirExists('/') = osNotSupported, 'DirExists � ��Ҧ = osNotSupported');
  Check(ImplDeleteFile('/tmp/x') = osNotSupported, 'DeleteFile � ��Ҧ = osNotSupported');
  Check(ImplForceDirs('/tmp/x') = osNotSupported, 'ForceDirs � ��Ҧ = osNotSupported');

  { 11. �������� � ��Ҧ �����. }
  Check(ImplGetEnv('PATH') = '', 'GetEnv � ��Ҧ �����Φ�');
  Check(ImplGetEnv('') = '', 'GetEnv ���������� ���Φ');

  { 12. ����� - ���Ԧ, ��� ������ϧ �������. }
  Check(ImplExtractFileName('/a/b/c.txt') = 'c.txt', 'ExtractFileName');
  Check(ImplExtractFileName('c.txt') = 'c.txt', 'ExtractFileName ��� ����');
  Check(ImplExtractFileDir('/a/b/c.txt') = '/a/b', 'ExtractFileDir');
  Check(ImplIncludeTrailingPathDelimiter('/a/b') = '/a/b/', 'TrailingDelimiter �����');
  Check(ImplIncludeTrailingPathDelimiter('/a/b/') = '/a/b/', 'TrailingDelimiter �� �������');
  Check(ImplIncludeTrailingPathDelimiter('') = '', 'TrailingDelimiter ����������');

  if Failures = 0 then
    WriteLn('PASS: ������ ���̦��æ� ���� vy_os - �������� ��������')
  else
  begin
    WriteLn('vy_os_kernel selftest: ', Failures, ' ��ϧ�');
    Halt(1);
  end;
end.
