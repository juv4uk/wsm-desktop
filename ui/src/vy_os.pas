{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ������� ��� ��� �������� (K3, #1326).

  ����̦ ui/src ������ �� SysUtils � Classes. � צ������ ��������ݦ ��
  �����, ���� ���, �� �����Ħ ���Ҧ���, ڦ����� ��� Ц� ������� �
  ���Ʀ���� Os. ���Ʀ�� �� ���������: ���� � ���� ������ `uses`
  ������ � SysUtils, � vy_os, ���� ��'� ������� SysUtils - � ���
  ����ͦ��� �������� ���� �����.

  ����� ����� �� � ������, � � ��������� docs/K3-DEPENDENCIES.md: ����
  System � ui/src ��������� 16 ����, � 60% � ��� �� OsIntToStr ��
  OsTrim. ��� ���� ����, � �� ~���, �� ���� �����������~.

  �צ ���̦��æ�, ���� API:
    vy_os_host.pas    - Linux, �����, �������� �¦���;
    vy_os_kernel.pas  - ���� (K0-K2), ��� SysUtils.

  ��¦� - ��ƦΦæ�� WSM_KERNEL, � �� �Ԧ������ � ����̦-�������ަ.
}

unit vy_os;

{$mode objfpc}{$H+}

interface

uses
  vy_os_types;

const
  { ��Φ������� ��¦� �����Ʀ����Ҧ�: � ui/src ���������� ���� æ ���.
    ������ � ���Φ��� �� Ц����������� �������� - �� Φ��� �� ������,
    � �������� Ц������� ~�� ���� �������~ �� ��, צ� ���� ��� ���
    ��������. }
  OsFormatMaxArgs = 8;

type
  TOsStringArray = array of string;

  { ��ͦ���� TStringList ��� ��� ���̦�, �� �������� ���� ��
    ������������ �������: Sorted + Duplicates (��������
    docs/K3-DEPENDENCIES.md). ���� �� �� ������, � �������: Add ��
    ����� �����Ҧ� � ������ �������, � IndexOf ��� ¦������ �������.

    ���� �� ����� ���˦�: IndexOf �� ����צ ��� �� ̦Φ���� �� �����
    �������, � Add � ���̦ ��� �� �������. }
  { ������� ���˦� ��� ���Ӧ�: ����� � ������Φ ���������.

    ���� �� ����: ���, �� �������Ѥ � ����� �������, ������ ����
    �����ͦ�� �������Ȧ����� ���Ц������ (ADR 0043). ���� �����
    VMT � צ�������� ������æ�; ����� �� ����������� - Φ.

    ����Ħ��� �� ����: ������� ���������, ����� �צ������,
    Add �������� ������ ��� -1, ���� ����� ��� �. }
  TOsStringSet = record
    Items: array of string;
    Count: LongInt;
  end;

procedure OsSetInit(var S: TOsStringSet);
function OsSetAdd(var S: TOsStringSet; const V: string): LongInt;
function OsSetIndexOf(const S: TOsStringSet; const V: string): LongInt;
function OsSetGet(const S: TOsStringSet; Index: LongInt): string;
procedure OsSetClear(var S: TOsStringSet);
function OsSetText(const S: TOsStringSet): string;

type
  { ��ͦ���� TFileStream. �������� ������� ����� ������: Create �
    fmOpenRead, ��Ԧ� .Size � .Read - ����� ������� ����� æ����.
    ���� ��� �� ��Ԧ� �� ����æ�� � �������, � ~צ������ � ���������~:
    Ҧ��� ��, �� ���Ҧ���, � Φ���� �����.

    � ��Ҧ ����� �� ���� �� K5 (#1328): ��� ����� �� ����� � ������
    ������� �������, � �� ���� � ����צ. }
  { ������� ����� ��� �����: ����� � ������Φ ���������.
    �� ����, �� � TOsStringSet: ���, �� ��� � �����, ������ ����
    �����ͦ�� �������Ȧ����� ���Ц������ (ADR 0043). }
  TOsFile = record
    Handle: File;
    IsOpen: Boolean;
    Size: Int64;
  end;



{ --- ����� 1: ���Ԧ ������������, ����צ ���̦��æ� �������Φ --- }

{ �����Ѥ �����. ����'������ ����� ������ �������.

  ������ �������� ����->�����: ��������� ����� �����������
  ���������, � �������� �ͦ���-����� ͦ����� �ͦ���. ���� ���
  ��������� ~צ������~, Close ��̦�� ��������� ����, ����� ��
  צ��������, � Ħ����� EInOutError. }
procedure OsFileInit(var F: TOsFile);
function OsFileOpen(var F: TOsFile; const Path: string): TOsResult;
function OsFileReadAll(var F: TOsFile; out Data: string): TOsResult;
function OsFileReadUpTo(var F: TOsFile; Max: Int64; out Data: string): TOsResult;
procedure OsFileClose(var F: TOsFile);

function OsIntToStr(Value: LongInt): string;
function OsIntToStr64(Value: Int64): string;
function OsTrim(const S: string): string;
function OsTrimLeft(const S: string): string;
function OsTrimRight(const S: string): string;
function OsLowerCase(const S: string): string;
function OsUpperCase(const S: string): string;

{ ������դ ���� %d � %s. �� ������ �����Ʀ����Ҧ ����� ���� �� �,
  ��� ������� ���� ������ � ����Ħ, � �� ���������. }
function OsFormat(const Fmt: string; const Args: array of const): string;

{ ���¦� æ���� � ����������� ������, ���� �� ������. ���Ҧ��� ���, ��
  ��Φ�� ����� StrToIntDef: ������ ��� ����� �� �����, �� ����� �����,
  � �� ������� ����� �� ������. }
function OsStrToIntDef(const S: string; Def: LongInt): LongInt;

{ �������������� ������� � ͦΦ������� ˦��˦��� ����. ���Ҧ��� ���, ��
  ��Φ�� ����� CreateFmt � %.4X: ��צ�������� ��� ������� �� ���
  �������� צ� ���������, ����� � ��Ҧ �����. }
function OsIntToHex(Value: LongInt; Digits: LongInt): string;

{ �������� ����� �� ����� �� #10, �Φ����� #13.

  �� �� TOsStringSet � �� ��ͦ���� TStringList ~�����̦~: ��� ���Ҧ���
  ���� ������� � �������. �� ����� ��� ����� ���� � �Ц�������� -
  vy_settings.SettingsParse ����� ���� ����������� ����� �� ������, �
  ������� ������������� � �� �� �������� � ������Φ ���ަ. }
function OsSplitLines(const Text: string): TOsStringArray;

{ ��������� ���� ���� - ��� ��ͦ���� E.Message ���, �� ��Φ�� ������
  �������. � ��Ҧ �����˦� �����, ��� ��צ�������� ������ ��������� �
  ����, � �� � ��'���� �������. }
function OsResultText(R: TOsResult): string;

{ --- ����� 2: ��� --- }

{ ��̦������� צ� �������. � ��Ҧ - � PIT/TSC (K1, #1324).
  �� ���� ������ ���̦��æ� �������� 0 � ������� osNotSupported. }
{ ������� ����: ���� ���� ���������, ���� - ��, �� Ц��������.
  ���� ������� �����, �������� False � ��̦ - �� �� �������, � ~���������
  �� �� ������~. }
procedure OsSetClockHook(H: TOsClockHook);
function OsClockNow(out Y, Mo, D, H, Mi, S: LongInt): Boolean;

{ ����� ����� Index (0..OsStorageLines - 1) ��� ����� ��� ���Ҧ��� ~�������~. ��� ���� ��� ���� ���
  ������� ��� ��� �����, �������� False. }
const
  OsStorageLines = 4;

procedure OsSetStorageHook(H: TOsStorageHook);
function OsStorageLine(Index: LongInt; out Line: string): Boolean;

{ ����� ��� צ��� ~�����~. ���� �������. ��� ��˦� (����, Ʀ����� ������ � ����ͦ ������) ���˦� ����,
  � OsDiskRead �������� OsDiskOff, � �� �����դ ��Φ. }
const
  OsDiskMax = 8;
  OsDiskOk = 0;
  OsDiskNone = 1;     { ������ ����� ���� }
  OsDiskRange = 2;    { ������ �� ������ ����� }
  OsDiskFail = 3;     { ������� �� �ͦ� ��������� }
  OsDiskOff = 4;      { ������� ���˦� ���������� � æ� �¦�æ �� ����ͦ }

procedure OsSetDiskHooks(Info: TOsDiskInfoHook; Read: TOsDiskReadHook);
function OsDiskInfo(Index: LongInt; out Name: string; out Sectors: QWord): Boolean;
function OsDiskRead(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;
function OsDiskCount: LongInt;

function OsTicks: Int64;
function OsTicksResult: TOsResult;


{ --- ����� 3: ������� --- }

function OsFileExists(const Path: string): TOsResult;
function OsDirExists(const Path: string): TOsResult;
function OsDeleteFile(const Path: string): TOsResult;
function OsRenameFile(const Src, Dst: string): TOsResult;
function OsForceDirs(const Path: string): TOsResult;

{ ���� ������� �����. �����Φ� ��������� ������� ~� �����Φ� ��æ~ -
  ��� ����, �� ExtractFileDir � SysUtils. }
function OsExtractFileDir(const Path: string): string;

function OsExtractFileName(const Path: string): string;

{ �������� �ͦ��ϧ ��������; �����Φ� �����, ���� �� �����. � ��Ҧ
  �������� ����� - �������� ��������, � �� �� �������. }
function OsGetEnv(const Name: string): string;

{ ����� '/' � ˦����, ���� ���� ��� �����. �����Φ� ���� ���������
  �����Φ�: �������� ���Ħ����� �� Φ���� �������� � ������� ~��Ҧ��~
  � ����, �� ������� �� �. }
function OsIncludeTrailingPathDelimiter(const Path: string): string;

{ --- ��Ȧ� ���� --- }

{ ������ FindFirst/FindNext/FindClose. �������� osOk, ���� � ��
  ��������, � osNotFound, ���� ������ �˦������� - ����� ˦���� �� ��
  �������, � ������� �� �� �����. }
function OsFindFirst(const Pattern: string; Attr: LongInt;
  out Rec: TOsSearchRec): TOsResult;
function OsFindNext(var Rec: TOsSearchRec): TOsResult;
procedure OsFindClose(var Rec: TOsSearchRec);

{ �� ��� ڦ����� � ����צ� ���Ʀ����æ�. ���Ҧ��� ������, ��� ����
  ����� ���������� ��, ���� � æ� ���Ʀ����æ� �����, � ������� ��� ��
  ������, � �� �������, �� ����צ����. }
function OsIsKernel: Boolean;

implementation

{$IFDEF WSM_KERNEL}
uses
  vy_os_kernel;
{$ELSE}
uses
  vy_os_host;
{$ENDIF}

{ --- TOsStringSet --- }

{ �צ������ ����� � צ������������ ����צ. �������� True, ����
  ��������; Index - ��� ����æ� ����������, ��� ͦ��� �������. }
function OsSetFind(const S: TOsStringSet; const V: string;
  out Index: LongInt): Boolean;
var
  Lo, Hi, Mid: LongInt;
begin
  Lo := 0;
  Hi := S.Count - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if S.Items[Mid] = V then
    begin
      Index := Mid;
      Exit(True);
    end;
    if S.Items[Mid] < V then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Index := Lo;
  Result := False;
end;

procedure OsSetInit(var S: TOsStringSet);
begin
  S.Count := 0;
  SetLength(S.Items, 0);
end;

function OsSetAdd(var S: TOsStringSet; const V: string): LongInt;
var
  At, I: LongInt;
begin
  if OsSetFind(S, V, At) then
    Exit(-1);
  if S.Count >= Length(S.Items) then
    SetLength(S.Items, Length(S.Items) * 2 + 8);
  for I := S.Count downto At + 1 do
    S.Items[I] := S.Items[I - 1];
  S.Items[At] := V;
  Inc(S.Count);
  Result := At;
end;

function OsSetIndexOf(const S: TOsStringSet; const V: string): LongInt;
begin
  if not OsSetFind(S, V, Result) then
    Result := -1;
end;

function OsSetGet(const S: TOsStringSet; Index: LongInt): string;
begin
  if (Index < 0) or (Index >= S.Count) then
    Exit('');
  Result := S.Items[Index];
end;

procedure OsSetClear(var S: TOsStringSet);
begin
  S.Count := 0;
end;

function OsSetText(const S: TOsStringSet): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to S.Count - 1 do
    Result := Result + S.Items[I] + #10;
end;

{ --- TOsFile --- }

procedure OsFileInit(var F: TOsFile);
begin
  F.IsOpen := False;
  F.Size := 0;
end;

function OsFileOpen(var F: TOsFile; const Path: string): TOsResult;
begin
  if F.IsOpen then
    OsFileClose(F);
  F.Size := 0;
  Result := ImplFileOpen(F.Handle, Path, F.Size);
  F.IsOpen := Result = osOk;
end;

function OsFileReadAll(var F: TOsFile; out Data: string): TOsResult;
begin
  Data := '';
  if not F.IsOpen then
    Exit(osFailed);
  Result := ImplFileReadAll(F.Handle, F.Size, Data);
end;

function OsFileReadUpTo(var F: TOsFile; Max: Int64; out Data: string): TOsResult;
begin
  Data := '';
  if not F.IsOpen then
    Exit(osFailed);
  if Max < 0 then
    Exit(osFailed);
  Result := ImplFileReadUpTo(F.Handle, F.Size, Max, Data);
end;

procedure OsFileClose(var F: TOsFile);
begin
  if F.IsOpen then
    ImplFileClose(F.Handle);
  F.IsOpen := False;
  F.Size := 0;
end;

{ --- צ��Φ ����æ� --- }

function OsIntToStr(Value: LongInt): string;
begin
  Result := ImplIntToStr(Value);
end;

function OsIntToStr64(Value: Int64): string;
begin
  Result := ImplIntToStr64(Value);
end;

function OsTrim(const S: string): string;
begin
  Result := ImplTrim(S);
end;

function OsTrimLeft(const S: string): string;
begin
  Result := ImplTrimLeft(S);
end;

function OsTrimRight(const S: string): string;
begin
  Result := ImplTrimRight(S);
end;

function OsLowerCase(const S: string): string;
begin
  Result := ImplLowerCase(S);
end;

function OsUpperCase(const S: string): string;
begin
  Result := ImplUpperCase(S);
end;

function OsFormat(const Fmt: string; const Args: array of const): string;
begin
  Result := ImplFormat(Fmt, Args);
end;

function OsStrToIntDef(const S: string; Def: LongInt): LongInt;
begin
  Result := ImplStrToIntDef(S, Def);
end;

function OsIntToHex(Value: LongInt; Digits: LongInt): string;
begin
  Result := ImplIntToHex(Value, Digits);
end;

function OsSplitLines(const Text: string): TOsStringArray;
var
  I, N: LongInt;
  Cur: string;
begin
  Result := nil;
  N := 0;
  Cur := '';
  for I := 1 to Length(Text) do
  begin
    if Text[I] = #10 then
    begin
      if N >= Length(Result) then
        SetLength(Result, Length(Result) * 2 + 8);
      Result[N] := Cur;
      Inc(N);
      Cur := '';
    end
    else if Text[I] <> #13 then
      Cur := Cur + Text[I];
  end;
  { �����Φ� ����� ��� #10 ��� �����, ��� �����Φ� �צ�� Ц���
    ���������� #10 ������ �� � - ������ ���� ~a#10~ ����� �� ��� �����. }
  if Cur <> '' then
  begin
    if N >= Length(Result) then
      SetLength(Result, Length(Result) * 2 + 8);
    Result[N] := Cur;
    Inc(N);
  end;
  SetLength(Result, N);
end;

function OsResultText(R: TOsResult): string;
begin
  case R of
    osOk: Result := '��';
    osNotFound: Result := '�� ��������';
    osNotSupported: Result := '�� Ц�����դ���� � æ� ���Ʀ����æ�';
    osFailed: Result := '�� �������';
  else
    Result := '��צ����� ��� ' + ImplIntToStr(Ord(R));
  end;
end;

procedure OsSetClockHook(H: TOsClockHook);
begin
  ImplSetClockHook(H);
end;

function OsClockNow(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
begin
  Result := ImplClockNow(Y, Mo, D, H, Mi, S);
end;

var
  StorageHook: TOsStorageHook = nil;

procedure OsSetStorageHook(H: TOsStorageHook);
begin
  StorageHook := H;
end;

function OsStorageLine(Index: LongInt; out Line: string): Boolean;
begin
  Line := '';
  Result := Assigned(StorageHook) and (Index >= 0) and (Index < OsStorageLines) and
    StorageHook(Index, Line);
  if not Result then
    Line := '';
end;

var
  DiskInfoHook: TOsDiskInfoHook = nil;
  DiskReadHook: TOsDiskReadHook = nil;

procedure OsSetDiskHooks(Info: TOsDiskInfoHook; Read: TOsDiskReadHook);
begin
  DiskInfoHook := Info;
  DiskReadHook := Read;
end;

function OsDiskInfo(Index: LongInt; out Name: string; out Sectors: QWord): Boolean;
begin
  Name := '';
  Sectors := 0;
  Result := Assigned(DiskInfoHook) and (Index >= 0) and (Index < OsDiskMax) and
    DiskInfoHook(Index, Name, Sectors);
  if not Result then
  begin
    Name := '';
    Sectors := 0;
  end;
end;

function OsDiskCount: LongInt;
var
  N: LongInt;
  Name: string;
  Sectors: QWord;
begin
  N := 0;
  while (N < OsDiskMax) and OsDiskInfo(N, Name, Sectors) do
    Inc(N);
  Result := N;
end;

{ ������� ����צ�Ѥ ��� ���, � �� ���: ��� �������� �� ������ ���� ������ ��������. }
function OsDiskRead(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;
var
  Name: string;
  Sectors: QWord;
begin
  FillChar(Data, SizeOf(Data), 0);
  if (not Assigned(DiskInfoHook)) or (not Assigned(DiskReadHook)) then
    Exit(OsDiskOff);
  if not OsDiskInfo(Index, Name, Sectors) then
    Exit(OsDiskNone);
  if Lba >= Sectors then
    Exit(OsDiskRange);
  Result := DiskReadHook(Index, Lba, Data);
  if Result <> OsDiskOk then
    FillChar(Data, SizeOf(Data), 0);
end;

function OsTicks: Int64;
begin
  Result := ImplTicks;
end;

function OsTicksResult: TOsResult;
begin
  Result := ImplTicksResult;
end;

function OsFileExists(const Path: string): TOsResult;
begin
  Result := ImplFileExists(Path);
end;

function OsDirExists(const Path: string): TOsResult;
begin
  Result := ImplDirExists(Path);
end;

function OsDeleteFile(const Path: string): TOsResult;
begin
  Result := ImplDeleteFile(Path);
end;

function OsRenameFile(const Src, Dst: string): TOsResult;
begin
  Result := ImplRenameFile(Src, Dst);
end;

function OsForceDirs(const Path: string): TOsResult;
begin
  Result := ImplForceDirs(Path);
end;

function OsExtractFileDir(const Path: string): string;
begin
  Result := ImplExtractFileDir(Path);
end;

function OsExtractFileName(const Path: string): string;
begin
  Result := ImplExtractFileName(Path);
end;

function OsGetEnv(const Name: string): string;
begin
  Result := ImplGetEnv(Name);
end;

function OsIncludeTrailingPathDelimiter(const Path: string): string;
begin
  Result := ImplIncludeTrailingPathDelimiter(Path);
end;

function OsFindFirst(const Pattern: string; Attr: LongInt;
  out Rec: TOsSearchRec): TOsResult;
begin
  Result := ImplFindFirst(Pattern, Attr, Rec);
end;

function OsFindNext(var Rec: TOsSearchRec): TOsResult;
begin
  Result := ImplFindNext(Rec);
end;

procedure OsFindClose(var Rec: TOsSearchRec);
begin
  ImplFindClose(Rec);
end;

function OsIsKernel: Boolean;
begin
{$IFDEF WSM_KERNEL}
  Result := True;
{$ELSE}
  Result := False;
{$ENDIF}
end;

end.
