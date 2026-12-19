{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ������� ���̦��æ� ���� vy_os: Linux, �������� �¦���, �����.

  ��� ����� SysUtils - �� �� ����. �������� �� SysUtils ����դ����
  vy_os_kernel.pas, � ���� ���� ����צ ���̦��æ� �������Φ �� Ҧ����
  �Φ���: ������ ���� $IFDEF �������Φ �Ц������ ����� ������� �
  ���������� ����צ����, �� ������ Ǧ��� �� ����� SysUtils.

  ����� � ���Ʀ���� Impl, ��� �� ڦ�������� �� SysUtils � ���� ������
  `uses`.
}

unit vy_os_host;

{$mode objfpc}{$H+}

interface

uses
  vy_os_types;

function ImplIntToStr(Value: LongInt): string;
function ImplIntToStr64(Value: Int64): string;
function ImplTrim(const S: string): string;
function ImplTrimLeft(const S: string): string;
function ImplTrimRight(const S: string): string;
function ImplLowerCase(const S: string): string;
function ImplUpperCase(const S: string): string;
function ImplFormat(const Fmt: string; const Args: array of const): string;
function ImplStrToIntDef(const S: string; Def: LongInt): LongInt;
function ImplIntToHex(Value: LongInt; Digits: LongInt): string;


procedure ImplSetClockHook(H: TOsClockHook);
function ImplClockNow(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
function ImplTicks: Int64;
function ImplTicksResult: TOsResult;
procedure ImplSleep(Ms: LongInt);

function ImplFileExists(const Path: string): TOsResult;
function ImplDirExists(const Path: string): TOsResult;
function ImplDeleteFile(const Path: string): TOsResult;
function ImplForceDirs(const Path: string): TOsResult;
function ImplExtractFileDir(const Path: string): string;
function ImplExtractFileName(const Path: string): string;
function ImplGetEnv(const Name: string): string;
function ImplIncludeTrailingPathDelimiter(const Path: string): string;
function ImplFindFirst(const Pattern: string; Attr: LongInt;
  out Rec: TOsSearchRec): TOsResult;
function ImplFindNext(var Rec: TOsSearchRec): TOsResult;
procedure ImplFindClose(var Rec: TOsSearchRec);


function ImplRenameFile(const Src, Dst: string): TOsResult;

function ImplFileOpen(var H: File; const Path: string; out Size: Int64): TOsResult;
function ImplFileReadAll(var H: File; Size: Int64; out Data: string): TOsResult;
function ImplFileReadUpTo(var H: File; Size, Max: Int64; out Data: string): TOsResult;
procedure ImplFileClose(var H: File);


implementation

uses
  SysUtils;


var
  ClockHook: TOsClockHook = nil;

function ImplIntToStr(Value: LongInt): string;
begin
  Result := SysUtils.IntToStr(Value);
end;

function ImplIntToStr64(Value: Int64): string;
begin
  Result := SysUtils.IntToStr(Value);
end;

function ImplTrim(const S: string): string;
begin
  Result := SysUtils.Trim(S);
end;

function ImplTrimLeft(const S: string): string;
begin
  Result := SysUtils.TrimLeft(S);
end;

function ImplTrimRight(const S: string): string;
begin
  Result := SysUtils.TrimRight(S);
end;

function ImplLowerCase(const S: string): string;
begin
  Result := SysUtils.LowerCase(S);
end;

function ImplUpperCase(const S: string): string;
begin
  Result := SysUtils.UpperCase(S);
end;

{ �� �����դ SysUtils.Format ��������: SysUtils ����� ������� ��
  ��צ������ �����Ʀ����Ҧ, � �������� ���� - ������ ���� ������� �
  ����Ħ. �צ ���̦��æ� ������ ���������� ��������, ������ ��� ��
  ���, � ��� Ҧ�Φ ���� ڦ �Ц����� ��'��. ���� �������� ��� �����, ��
  � ����צ� ���Ӧ�. }
function ImplFormat(const Fmt: string; const Args: array of const): string;
var
  I, A: LongInt;
  C: Char;
begin
  Result := '';
  A := 0;
  I := 1;
  while I <= Length(Fmt) do
  begin
    C := Fmt[I];
    if (C = '%') and (I < Length(Fmt)) then
    begin
      Inc(I);
      C := Fmt[I];
      if C = '%' then
        Result := Result + '%'
      else if C = 's' then
      begin
        if A <= High(Args) then
        begin
          if Args[A].VType = vtAnsiString then
            Result := Result + AnsiString(Args[A].VAnsiString)
          else if Args[A].VType = vtString then
            Result := Result + AnsiString(Args[A].VString^)
          else if Args[A].VType = vtPChar then
            Result := Result + AnsiString(Args[A].VPChar)
          else if Args[A].VType = vtChar then
            Result := Result + Args[A].VChar;
          Inc(A);
        end
        else
          Result := Result + '%s';
      end
      else if C = 'd' then
      begin
        if A <= High(Args) then
        begin
          if Args[A].VType = vtInteger then
            Result := Result + ImplIntToStr64(Args[A].VInteger)
          else if Args[A].VType = vtInt64 then
            Result := Result + ImplIntToStr64(Args[A].VInt64^)
          else if Args[A].VType = vtQWord then
            Result := Result + ImplIntToStr64(Int64(Args[A].VQWord^));
          Inc(A);
        end
        else
          Result := Result + '%d';
      end
      else
        Result := Result + '%' + C;
    end
    else
      Result := Result + C;
    Inc(I);
  end;
end;

function ImplStrToIntDef(const S: string; Def: LongInt): LongInt;
begin
  Result := SysUtils.StrToIntDef(S, Def);
end;

function ImplTicks: Int64;
begin
  Result := SysUtils.GetTickCount64;
end;

function ImplTicksResult: TOsResult;
begin
  Result := osOk;
end;

procedure ImplSleep(Ms: LongInt);
begin
  SysUtils.Sleep(Ms);
end;

function ImplFileExists(const Path: string): TOsResult;
begin
  if SysUtils.FileExists(Path) then
    Result := osOk
  else
    Result := osNotFound;
end;

function ImplDirExists(const Path: string): TOsResult;
begin
  if SysUtils.DirectoryExists(Path) then
    Result := osOk
  else
    Result := osNotFound;
end;

function ImplDeleteFile(const Path: string): TOsResult;
begin
  if not SysUtils.FileExists(Path) then
    Exit(osNotFound);
  if SysUtils.DeleteFile(Path) then
    Result := osOk
  else
    Result := osFailed;
end;

function ImplForceDirs(const Path: string): TOsResult;
begin
  if Path = '' then
    Exit(osFailed);
  if SysUtils.DirectoryExists(Path) then
    Exit(osOk);
  if SysUtils.ForceDirectories(Path) then
    Result := osOk
  else
    Result := osFailed;
end;

function ImplFileOpen(var H: File; const Path: string; out Size: Int64): TOsResult;
begin
  Size := 0;
  if not SysUtils.FileExists(Path) then
    Exit(osNotFound);
  AssignFile(H, Path);
  {$I-}
  Reset(H, 1);
  {$I+}
  if IOResult <> 0 then
    Exit(osFailed);
  Size := FileSize(H);
  Result := osOk;
end;

function ImplFileReadAll(var H: File; Size: Int64; out Data: string): TOsResult;
var
  N: LongInt;
begin
  Data := '';
  if Size <= 0 then
    Exit(osOk);
  if Size > High(LongInt) then
    Exit(osFailed);
  SetLength(Data, Size);
  { ������� ������ ���� ������������: ��� ������������� ������
    ������ ����� �� � ͦ���, �� �������� ������. }
  {$I-}
  Seek(H, 0);
  BlockRead(H, Data[1], Size, N);
  {$I+}
  if IOResult <> 0 then
  begin
    Data := '';
    Exit(osFailed);
  end;
  if N <> Size then
    SetLength(Data, N);
  Result := osOk;
end;

procedure ImplFileClose(var H: File);
var
  Ignored: LongInt;
begin
  {$I-}
  CloseFile(H);
  {$I+}
  { IOResult ����� �����, ������ צ� ������ �� �������� ����צ���
    ������� � ���� ������ ����æ. }
  Ignored := IOResult;
end;

function ImplRenameFile(const Src, Dst: string): TOsResult;
begin
  if not SysUtils.FileExists(Src) then
    Exit(osNotFound);
  if SysUtils.RenameFile(Src, Dst) then
    Result := osOk
  else
    Result := osFailed;
end;

function ImplFileReadUpTo(var H: File; Size, Max: Int64; out Data: string): TOsResult;
var
  Want: Int64;
  N: LongInt;
begin
  Data := '';
  if Size <= 0 then
    Exit(osOk);
  { Want ������ ���� Int64: Max ��������� �� High(Int64), � �����Ϥ���
    ���� LongInt-� ���� � -1, ����� ~��������� ���� ���Ԧ�~. �� ���
    �������� ������ ReadUpTo(over size). }
  Want := Max;
  if Want > Size then
    Want := Size;
  if Want <= 0 then
    Exit(osOk);
  SetLength(Data, Want);
  { ������� ������ ���� ������������: ��� ������������� ������
    ������ ����� �� � ͦ���, �� �������� ������. }
  {$I-}
  Seek(H, 0);
  BlockRead(H, Data[1], LongInt(Want), N);
  {$I+}
  if IOResult <> 0 then
  begin
    Data := '';
    Exit(osFailed);
  end;
  if N <> Want then
    SetLength(Data, N);
  Result := osOk;
end;

function ImplExtractFileName(const Path: string): string;
var
  I: LongInt;
begin
  for I := Length(Path) downto 1 do
    if (Path[I] = '/') or (Path[I] = '\') then
      Exit(Copy(Path, I + 1, Length(Path) - I));
  Result := Path;
end;

function ImplExtractFileDir(const Path: string): string;
var
  I: LongInt;
begin
  Result := '';
  for I := Length(Path) downto 1 do
    if (Path[I] = '/') or (Path[I] = '\') then
    begin
      Result := Copy(Path, 1, I - 1);
      Exit;
    end;
end;

{ --- ��Ȧ� ���� --- }

{ SysUtils ���� ����� � ��Ϥ�� TSearchRec, � ���� �� ����� �������� �
  �Ц����� ���: צ� ����� SysUtils � ����. ���� ���� ������ ���������
  ��� ��ϧ� ����Ӧ�, � TOsSearchRec.Handle - �� ������ � ��̦.

  ������ �������Φ ������ - �� ��צ���� �����: vy_sysinfo צ�������
  ����, vy_realfs ����, � ¦���� Φ�� �� ���Ҧ���. ��� �����դ �'����,
  ������� osFailed, � �� ���� ڦ�������� ������. }
const
  OsFindSlots = 4;

var
  FindRecs: array[0..OsFindSlots - 1] of SysUtils.TSearchRec;
  FindUsed: array[0..OsFindSlots - 1] of Boolean;

function ImplFindFirst(const Pattern: string; Attr: LongInt;
  out Rec: TOsSearchRec): TOsResult;
var
  I, R: LongInt;
begin
  Rec.Name := '';
  Rec.Size := 0;
  Rec.Attr := 0;
  Rec.Handle := -1;
  for I := 0 to OsFindSlots - 1 do
    if not FindUsed[I] then
    begin
      R := SysUtils.FindFirst(Pattern, Attr, FindRecs[I]);
      if R <> 0 then
        Exit(osNotFound);
      FindUsed[I] := True;
      Rec.Name := FindRecs[I].Name;
      Rec.Size := FindRecs[I].Size;
      Rec.Attr := FindRecs[I].Attr;
      Rec.Handle := I;
      Exit(osOk);
    end;
  Result := osFailed;
end;

function ImplFindNext(var Rec: TOsSearchRec): TOsResult;
var
  R: LongInt;
begin
  if (Rec.Handle < 0) or (Rec.Handle >= OsFindSlots) or
     (not FindUsed[Rec.Handle]) then
    Exit(osFailed);
  R := SysUtils.FindNext(FindRecs[Rec.Handle]);
  if R <> 0 then
    Exit(osNotFound);
  Rec.Name := FindRecs[Rec.Handle].Name;
  Rec.Size := FindRecs[Rec.Handle].Size;
  Rec.Attr := FindRecs[Rec.Handle].Attr;
  Result := osOk;
end;

procedure ImplFindClose(var Rec: TOsSearchRec);
begin
  if (Rec.Handle >= 0) and (Rec.Handle < OsFindSlots) and
     FindUsed[Rec.Handle] then
  begin
    SysUtils.FindClose(FindRecs[Rec.Handle]);
    FindUsed[Rec.Handle] := False;
  end;
  Rec.Handle := -1;
end;

function ImplIntToHex(Value: LongInt; Digits: LongInt): string;
begin
  Result := SysUtils.IntToHex(Value, Digits);
end;

function ImplGetEnv(const Name: string): string;
begin
  Result := SysUtils.GetEnvironmentVariable(Name);
end;

function ImplIncludeTrailingPathDelimiter(const Path: string): string;
begin
  if Path = '' then
    Exit('');
  if (Path[Length(Path)] = '/') or (Path[Length(Path)] = '\\') then
    Result := Path
  else
    Result := Path + '/';
end;

procedure ImplSetClockHook(H: TOsClockHook);
begin
  { �����צ ��� �� ���Ҧ���: � ����� � ��������� ���. ��� ���� ����
    ��������� - ���������, �� ��� ������� ����צ��� ڦ ������ �����. }
  ClockHook := H;
end;

function ImplClockNow(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
var
  YY, MM, DD, HH, NN, SS, MS: Word;
begin
  if Assigned(ClockHook) then
    Exit(ClockHook(Y, Mo, D, H, Mi, S));
  DecodeDate(SysUtils.Now, YY, MM, DD);
  DecodeTime(SysUtils.Now, HH, NN, SS, MS);
  Y := YY; Mo := MM; D := DD; H := HH; Mi := NN; S := SS;
  Result := True;
end;

end.
