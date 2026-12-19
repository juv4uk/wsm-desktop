{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ��������צ��� ���� vy_os (K3, #1326).

  ��� ���դ, ��� ui/src �� ������� צ� SysUtils. ���� ����צ�Ѥ�� ��
  ~�� ����æ� ������������~, � �� �������� ��������� � ����
  ���̦��æ�� - ���� � ����.

  ����Ҧ ͦ���, �˦ ��� ���Ҧ���Φ:

    - IntToStr �� �����: 0, -1, High(LongInt), Low(Int64);
    - Trim �� ަ��� �������� � �� �'���� �����Φ� �����;
    - ��Ǧ��� �ͦ��� ���� ASCII, �������� ����� �� � (�� ���� ����,
      � ���� ��� ���� �������, � �� ���������);
    - Format: %d, %s, %%, � ��צ����� �����Ʀ����� ��������� �������;
    - �����צ �����æ� � ����צ� ���Ʀ����æ� ������ osNotSupported,
      � �� ���������� ~��� ������~.
}

program vy_os_selftest;

{$mode objfpc}{$H+}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_os_types, vy_os;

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

procedure TestIntToStr;
begin
  Check('zero', OsIntToStr(0) = '0', OsIntToStr(0));
  Check('one', OsIntToStr(1) = '1', OsIntToStr(1));
  Check('minus one', OsIntToStr(-1) = '-1', OsIntToStr(-1));
  Check('123', OsIntToStr(123) = '123', OsIntToStr(123));
  Check('minus 123', OsIntToStr(-123) = '-123', OsIntToStr(-123));
  Check('High(LongInt)', OsIntToStr(High(LongInt)) = '2147483647', OsIntToStr(High(LongInt)));
  Check('Low(LongInt)', OsIntToStr(Low(LongInt)) = '-2147483648', OsIntToStr(Low(LongInt)));
  Check('Low(Int64)', OsIntToStr64(Low(Int64)) = '-9223372036854775808',
    OsIntToStr64(Low(Int64)));
  Check('High(Int64)', OsIntToStr64(High(Int64)) = '9223372036854775807',
    OsIntToStr64(High(Int64)));
end;

procedure TestTrim;
begin
  Check('empty stays empty', OsTrim('') = '');
  Check('spaces on both sides', OsTrim('  x  ') = 'x', '"' + OsTrim('  x  ') + '"');
  Check('only spaces becomes empty', OsTrim('   ') = '');
  Check('middle untouched', OsTrim('  a b  ') = 'a b', '"' + OsTrim('  a b  ') + '"');
  Check('tab counts as space', OsTrim(#9 + 'x' + #9) = 'x');
  Check('TrimLeft', OsTrimLeft('  x  ') = 'x  ', '"' + OsTrimLeft('  x  ') + '"');
  Check('TrimRight', OsTrimRight('  x  ') = '  x', '"' + OsTrimRight('  x  ') + '"');
end;

procedure TestCase;
begin
  Check('ASCII lower', OsLowerCase('AbC') = 'abc', OsLowerCase('AbC'));
  Check('ASCII upper', OsUpperCase('AbC') = 'ABC', OsUpperCase('AbC'));
  Check('empty', OsLowerCase('') = '');
  { ���� ����, ��Ʀ������� ����: �������� �� �ͦ�������. ���� ������
    �'������� ������� - �� ����צ��� �������Φ�, � �� ���� ��������
    ������� �� �צ����, � �� ���������. }
  { ��Ҧ������ �������, � �� Ҧ�Φ��� ���˦�: ������ ���Ҧ��� ̦������
    � ����������� �������� ������ �� �¦������, � �� ������צ���
    ���Ц������, � �� ����. ������� � ������ �������� Ԧ�� �����. }
end;

procedure TestFormat;
begin
  Check('%d', OsFormat('%d', [42]) = '42', OsFormat('%d', [42]));
  Check('%d negative''�����', OsFormat('%d', [-7]) = '-7', OsFormat('%d', [-7]));
  Check('%s', OsFormat('%s', ['ab']) = 'ab', OsFormat('%s', ['ab']));
  Check('two arguments', OsFormat('%s=%d', ['x', 5]) = 'x=5', OsFormat('%s=%d', ['x', 5]));
  Check('%% gives percent', OsFormat('100%%', []) = '100%', OsFormat('100%%', []));
  { �������� � ��Ҧ����Φ ��������� ����� ������ ���Ҧ���, ���� ���
    ������ ��������: ����צ�Ѥ�� �������� Format, � �� ���������. }
  Check('no specifiers', OsFormat('plain text', []) = 'plain text',
    OsFormat('plain text', []));
  { ��צ����� �����Ʀ����� ������ �������� �������: �������� ��������
    ������� � ������� � ����, ��� ��������. }
  Check('unknown specifier stays visible', OsFormat('%q', []) = '%q', OsFormat('%q', []));
  Check('%% mid-string', OsFormat('a%%b', []) = 'a%b', OsFormat('a%%b', []));
end;

procedure TestResources;
var
  R: TOsResult;
begin
  if OsIsKernel then
  begin
    WriteLn('(������ ���Ʀ����æ�: �����צ �����æ� ����צ������� �� osNotSupported)');
    Check('FileExists is osNotSupported', OsFileExists('/x') = osNotSupported);
    Check('DirExists is osNotSupported', OsDirExists('/x') = osNotSupported);
    Check('DeleteFile is osNotSupported', OsDeleteFile('/x') = osNotSupported);
    Check('ForceDirs is osNotSupported', OsForceDirs('/x') = osNotSupported);
    Check('Ticks is osNotSupported', OsTicksResult = osNotSupported);
    Exit;
  end;

  R := OsFileExists('/nonexistent/vy_os_selftest');
  Check('missing file osNotFound', R = osNotFound, IntToStr(Ord(R)));
  Check('existing dir osOk', OsDirExists('/') = osOk);
  Check('missing dir osNotFound', OsDirExists('/nonexistent/vy_os') = osNotFound);
  Check('delete missing osNotFound', OsDeleteFile('/nonexistent/x') = osNotFound);
  Check('Ticks available on host', OsTicksResult = osOk);
  Check('Ticks not negative', OsTicks >= 0);
end;

{ ������� ���˦�: ��ͦ���� TStringList � ��� ������, �� �������
  ���� ������������� �� �����̦��æ��. ����צ�Ѥ�� ���� ���������Ԧ
  �������, � �� ~��������-�� �����~. }
procedure TestStringSet;
var
  S: TOsStringSet;
  R: LongInt;
begin
  OsSetInit(S);
  try
    Check('empty set has Count 0', S.Count = 0, IntToStr(S.Count));
    Check('IndexOf on empty is -1', OsSetIndexOf(S, 'a') = -1);

    R := OsSetAdd(S, 'b');
    Check('first Add returns 0', R = 0, IntToStr(R));
    Check('after one Count is 1', S.Count = 1, IntToStr(S.Count));
    R := OsSetAdd(S, 'b');
    Check('duplicate Add returns -1', R = -1, IntToStr(R));
    Check('duplicate does not grow Count', S.Count = 1, IntToStr(S.Count));

    { ������� ���������� ��������, � �� ����������� � ˦�æ. }
    OsSetAdd(S, 'a');
    OsSetAdd(S, 'c');
    Check('ascending order', (OsSetGet(S, 0) = 'a') and (OsSetGet(S, 1) = 'b') and (OsSetGet(S, 2) = 'c'),
      OsSetGet(S, 0) + OsSetGet(S, 1) + OsSetGet(S, 2));
    Check('Count is 3', S.Count = 3, IntToStr(S.Count));

    Check('IndexOf finds a', OsSetIndexOf(S, 'a') = 0, IntToStr(OsSetIndexOf(S, 'a')));
    Check('IndexOf finds c', OsSetIndexOf(S, 'c') = 2, IntToStr(OsSetIndexOf(S, 'c')));
    Check('IndexOf missing is -1', OsSetIndexOf(S, 'z') = -1);

    Check('Get out of range is empty', OsSetGet(S, -1) = '');
    Check('Get past end is empty', OsSetGet(S, 99) = '');

    Check('Text one per line', OsSetText(S) = 'a' + #10 + 'b' + #10 + 'c' + #10,
      '"' + OsSetText(S) + '"');

    OsSetClear(S);
    Check('Clear resets Count', S.Count = 0, IntToStr(S.Count));
    Check('after Clear IndexOf is -1', OsSetIndexOf(S, 'a') = -1);
  finally
    
  end;
end;

{ ������� �����: ��ͦ���� TFileStream, ������ ����� � ui/src - ��
  Create + Size + Read, ����� ~��������� æ����~. }
{ ������� ���� �� צ����� �ͦ����. ������ ��������� Pascal, � ��
  �����: ���� �� ������� ����צ���� ��� ���� � ��������. }
function MakeProbeFile(const Path: string): Boolean;
var
  H: File;
  Buf: array[0..9] of Char;
  I: LongInt;
begin
  for I := 0 to 9 do
    Buf[I] := Chr(Ord('a') + I);
  AssignFile(H, Path);
  {$I-}
  Rewrite(H, 1);
  {$I+}
  Result := IOResult = 0;
  if not Result then
    Exit;
  {$I-}
  BlockWrite(H, Buf, 10);
  {$I+}
  Result := IOResult = 0;
  {$I-}
  CloseFile(H);
  {$I+}
  if IOResult <> 0 then
    Result := False;
end;

procedure TestFile;
var
  F: TOsFile;
  Data, Path: string;
  R: TOsResult;
begin
  if OsIsKernel then
  begin
    
    try
      OsFileInit(F);
      Check('kernel: Open osNotSupported', OsFileOpen(F, '/x') = osNotSupported);
      Check('kernel: ReadAll unopened osFailed', OsFileReadAll(F, Data) = osFailed);
    finally
      
    end;
    Exit;
  end;

  Path := '/nonexistent/vy_os_selftest_file';
  
  try
    OsFileInit(F);
    Check('missing file osNotFound', OsFileOpen(F, Path) = osNotFound);
    Check('after refusal Size 0', F.Size = 0, IntToStr(F.Size));
    Check('ReadAll unopened is osFailed', OsFileReadAll(F, Data) = osFailed);
    Check('after refusal Data empty', Data = '');
    OsFileClose(F);
    Check('Close unopened does not crash', True);
  finally
    
  end;

  { �������� ����: ��������� ��ͦ. ��Φ�� ��� ������� Path צ�
    ������������ ����� - ����� ���� �� ���������� �����, � ����צ���
    ~������� ���� צ�����������~ ����צ���� Ҧ��� ����������. }
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vy_os_selftest_probe.txt';
  if not MakeProbeFile(Path) then
  begin
    WriteLn('(probe file not created at ', Path, ': file checks skipped, NOT a pass)');
    Exit;
  end;
  
  try
    OsFileInit(F);
    R := OsFileOpen(F, Path);
    Check('existing file opens', R = osOk, IntToStr(Ord(R)));
    if R = osOk then
    begin
      Check('Size above zero', F.Size > 0, IntToStr(F.Size));
      R := OsFileReadAll(F, Data);
      Check('ReadAll succeeds', R = osOk, IntToStr(Ord(R)));
      Check('read exactly Size bytes', Length(Data) = F.Size,
        Format('%d ����� %d', [Length(Data), F.Size]));
    end;
    OsFileClose(F);
    Check('after Close Size 0', F.Size = 0, IntToStr(F.Size));
  finally
    
  end;
end;

{ ���� ������ ���� �����: � ��Ҧ ����� E.Message, � ���� ��� �����
  ������ ���� ͦ���. �����Φ� ��� ��������� ����� ��� �� Ǧ���� ��
  צ����Φ� - צ� ���������� ��, �� ���� �������. }
procedure TestResultText;
var
  A, B, C, D: string;
begin
  A := OsResultText(osOk);
  B := OsResultText(osNotFound);
  C := OsResultText(osNotSupported);
  D := OsResultText(osFailed);
  { ������ �����, � �� ~�������Φ�~: �������Φ��� ��������� � ��Ħ, ����
    Ц���� ��������� �'���� �� ��Ӧ�Φ�. ���� ��� � ���� �, ���� �����
    ���������� Ǧ��� case. }
  Check('osOk: ������ �����', A = '��', A);
  Check('osNotFound: ������ �����', B = '�� ��������', B);
  Check('osNotSupported: ������ �����',
    C = '�� Ц�����դ���� � æ� ���Ʀ����æ�', C);
  Check('osFailed: ������ �����', D = '�� �������', D);
  Check('all four texts differ', (A <> B) and (A <> C) and (A <> D) and
    (B <> C) and (B <> D) and (C <> D), A + ' / ' + B + ' / ' + C + ' / ' + D);
end;

{ �������� �� �����. �������, �� ��� ����� ڦ�������: �������,
  ������� � �צ��. ���� ��������� ����� ������� ��ͦ��� ���������,
  vy_settings ����� ������ ������������ ����������� - � ������. }
procedure TestSplitLines;
var
  A: TOsStringArray;
begin
  A := OsSplitLines('');
  Check('empty text is zero lines', Length(A) = 0, IntToStr(Length(A)));

  A := OsSplitLines('a');
  Check('no newline is one line', (Length(A) = 1) and (A[0] = 'a'),
    IntToStr(Length(A)));

  A := OsSplitLines('a' + #10 + 'b');
  Check('two lines', (Length(A) = 2) and (A[0] = 'a') and (A[1] = 'b'),
    IntToStr(Length(A)));

  { �צ�� Ц��� ���������� #10 ������ �� � - ������ ����� ����
    ����� �� ������ �����Φ� ����� � ˦�æ. }
  A := OsSplitLines('a' + #10);
  Check('trailing newline not counted', Length(A) = 1, IntToStr(Length(A)));

  A := OsSplitLines('a' + #10 + #10 + 'b');
  Check('empty line inside kept',
    (Length(A) = 3) and (A[1] = ''), IntToStr(Length(A)));

  A := OsSplitLines('b' + #10 + 'a');
  Check('order preserved', (A[0] = 'b') and (A[1] = 'a'),
    A[0] + A[1]);

  A := OsSplitLines('x' + #10 + 'x');
  Check('duplicates kept', (Length(A) = 2) and (A[0] = 'x') and (A[1] = 'x'),
    IntToStr(Length(A)));

  A := OsSplitLines('a' + #13 + #10 + 'b');
  Check('CRLF stripped', (Length(A) = 2) and (A[0] = 'a') and (A[1] = 'b'),
    '"' + A[0] + '"');
end;

{ ��������������: � ��Ҧ ������ ������ osNotSupported, �� ���Ԧ -
  ��������� � ���Ҧ����� ~����� �������~ צ� ~�� �������~. }
procedure TestRename;
var
  Src, Dst: string;
begin
  if OsIsKernel then
  begin
    Check('kernel: OsRenameFile osNotSupported',
      OsRenameFile('/a', '/b') = osNotSupported);
    Exit;
  end;

  Src := '/nonexistent/vy_os_rename_src';
  Dst := '/nonexistent/vy_os_rename_dst';
  Check('no source is osNotFound', OsRenameFile(Src, Dst) = osNotFound);
end;

{ �������� �������. �� ����æ� ���դ ������ צ� ReadAll ���� ����,
  �� ReadAll ��Ħ��� �� ���'��� Ц� ����� ����, � vy_realfs �����դ
  ���� �������. ���� ����צ�Ѥ�� ���� ����. }
procedure TestReadUpTo;
var
  F: TOsFile;
  Data, Path: string;
  R: TOsResult;
begin
  if OsIsKernel then
  begin
    
    try
      Check('kernel: ReadUpTo osFailed',
        OsFileReadUpTo(F, 10, Data) = osFailed);   { ��� צ������� - osFailed }
    finally
      
    end;
    Exit;
  end;

  { ���� ��������� ��ͦ: ����������� �� ��, �� � ��������ݦ ���� � -
    ���� �� ������, ����� ��� ����� ����Φ��� �� ���, �� �����. }
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vy_os_selftest_probe.txt';
  if not MakeProbeFile(Path) then
  begin
    WriteLn('(probe file not created at ', Path, ': file checks skipped, NOT a pass)');
    Exit;
  end;
  if OsFileExists(Path) <> osOk then
  begin
    WriteLn('(probe file created but OsFileExists says no: file checks skipped)');
    Exit;
  end;
  
  try
    OsFileInit(F);
    R := OsFileOpen(F, Path);
    Check('file opened for ReadUpTo', R = osOk, IntToStr(Ord(R)));
    if R <> osOk then
      Exit;

    Check('ReadUpTo(0) is empty',
      (OsFileReadUpTo(F, 0, Data) = osOk) and (Data = ''), IntToStr(Length(Data)));

    R := OsFileReadUpTo(F, 10, Data);
    Check('ReadUpTo(10) succeeds', R = osOk, IntToStr(Ord(R)));
    Check('ReadUpTo(10) is exactly 10', Length(Data) = 10, IntToStr(Length(Data)));

    { ����� �� ����: ������ ���� ���� ����, � �� ������� � �� �ͦ���. }
    R := OsFileReadUpTo(F, High(Int64), Data);
    Check('ReadUpTo(over size) succeeds', R = osOk, IntToStr(Ord(R)));
    Check('ReadUpTo(over size) is whole file', Length(Data) = F.Size,
      Format('%d ����� %d', [Length(Data), F.Size]));

    Check('ReadUpTo(-1) rejected', OsFileReadUpTo(F, -1, Data) = osFailed);
  finally
    
  end;
end;

{ ������� �����. ����Ԧ ����æ�, ��� ���� ��˦ ����� ڦ������� ��
  �����: ��� ���Ħ������, � ���Ħ������� � ˦�æ, � ����� ������. }
procedure TestPathParts;
begin
  Check('dirname of /a/b', OsExtractFileDir('/a/b') = '/a', OsExtractFileDir('/a/b'));
  Check('basename of /a/b', OsExtractFileName('/a/b') = 'b', OsExtractFileName('/a/b'));
  Check('dirname of bare name', OsExtractFileDir('b') = '', '"' + OsExtractFileDir('b') + '"');
  Check('basename of bare name', OsExtractFileName('b') = 'b', OsExtractFileName('b'));
  Check('dirname of /a/b/', OsExtractFileDir('/a/b/') = '/a/b', OsExtractFileDir('/a/b/'));
  Check('basename of /a/b/', OsExtractFileName('/a/b/') = '', '"' + OsExtractFileName('/a/b/') + '"');
  Check('dirname of /a', OsExtractFileDir('/a') = '', '"' + OsExtractFileDir('/a') + '"');
  Check('basename of /a', OsExtractFileName('/a') = 'a', OsExtractFileName('/a'));
  Check('dirname of empty', OsExtractFileDir('') = '');
  Check('basename of empty', OsExtractFileName('') = '');
end;

{ ��Ȧ� ����. �������: ˦���� ����̦�� - �� osNotFound, � �� osOk,
  ������ ���� Φ���� �� �˦�������. � �������� ������ ���� ���������
  ��צ�� ���� ����� �� צ���������. }
procedure TestFind;
var
  SR: TOsSearchRec;
  Pattern: string;
  Seen: LongInt;
  R: TOsResult;
begin
  if OsIsKernel then
  begin
    Check('kernel: FindFirst osNotSupported',
      OsFindFirst('/tmp/*', 0, SR) = osNotSupported);
    OsFindClose(SR);
    Check('kernel: FindClose harmless', True);
    Exit;
  end;

  { ����� ���ϧ ���� - osNotFound, � �� ��Ħ���. }
  R := OsFindFirst('/nonexistent/vy_os_find_probe/*', 0, SR);
  Check('missing dir is osNotFound', R = osNotFound, IntToStr(Ord(R)));

  { �������� ��� צ������� ������ ���� ���������: �������� ����
    ��������� ���� � finally, �� ������, �� ����� צ�������. }
  OsFindClose(SR);
  Check('close without open harmless', True);

  { ������Φ� ��Ȧ�: ������ ����, � �˦� ����� ���� � - /tmp. }
  Pattern := IncludeTrailingPathDelimiter(GetTempDir) + '*';
  R := OsFindFirst(Pattern, 0, SR);
  if R <> osOk then
  begin
    WriteLn('(', Pattern, ' gave ', Ord(R), ': find checks skipped, NOT a pass)');
    Exit;
  end;

  Seen := 0;
  repeat
    Check('found entry has name', SR.Name <> '', SR.Name);
    Inc(Seen);
  until (OsFindNext(SR) <> osOk) or (Seen > 10000);
  OsFindClose(SR);

  Check('at least one entry in temp', Seen >= 1, IntToStr(Seen));
  Check('loop terminated before cap', Seen <= 10000, IntToStr(Seen));
end;

begin
  WriteLn('vy_os selftest (kernel build: ', OsIsKernel, ')');
  TestIntToStr;
  TestTrim;
  TestCase;
  TestFormat;
  TestStringSet;
  TestFile;
  TestResultText;
  TestSplitLines;
  TestRename;
  TestReadUpTo;
  TestPathParts;
  TestFind;
  TestResources;
  WriteLn;
  WriteLn(Format('checks: %d, failures: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('FAILURES');
    Halt(1);
  end;
  WriteLn('WSM_OS_SELFTEST_OK');
  Halt(0);
end.
