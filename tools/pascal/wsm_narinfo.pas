{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Переписування URL у Guix narinfo для статичних метаданих substitute cache.
  Змінюється лише поле URL; NarHash, NarSize і References перевіряються як
  підписані поля та мають лишитися побайтно незмінними.

  Це інструмент збірки/публікації, не системна програма й не ціль WASI.
  Він працює тільки з локальними файлами у явно переданих каталогах.

  Використання:
    wsm-narinfo --source DIR --destination DIR --base-url URL [--keep-path]
    wsm-narinfo --selftest
}

program wsm_narinfo;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils;

type
  TNarinfoResult = record
    Count: LongInt;
  end;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

function NormalizeNewlines(const Value: string): string;
begin
  Result := StringReplace(Value, #13#10, #10, [rfReplaceAll]);
  Result := StringReplace(Result, #13, #10, [rfReplaceAll]);
end;

function IsWhitespace(Ch: Char): Boolean;
begin
  Result := (Ch = ' ') or (Ch = #9) or (Ch = #10) or
    (Ch = #11) or (Ch = #12) or (Ch = #13);
end;

function TryUrlValue(const Line: string; out Value: string): Boolean;
var
  P, StartAt: LongInt;
begin
  Result := False;
  Value := '';
  if Copy(Line, 1, 4) <> 'URL:' then
    Exit;

  P := 5;
  while (P <= Length(Line)) and IsWhitespace(Line[P]) do
    Inc(P);
  StartAt := P;
  while (P <= Length(Line)) and (not IsWhitespace(Line[P])) do
    Inc(P);
  if P = StartAt then
    Exit;

  Value := Copy(Line, StartAt, P - StartAt);
  while (P <= Length(Line)) and IsWhitespace(Line[P]) do
    Inc(P);
  Result := P > Length(Line);
end;

function StripTrailingSlashes(const Value: string): string;
begin
  Result := Value;
  while (Length(Result) > 0) and (Result[Length(Result)] = '/') do
    Delete(Result, Length(Result), 1);
end;

function RewriteUrl(const Source, BaseUrl: string; KeepPath: Boolean): string;
var
  TextValue, Line, Original, Suffix, TargetBase: string;
  LineStart, LineEnd, SlashAt: LongInt;
begin
  TextValue := NormalizeNewlines(Source);
  LineStart := 1;
  while LineStart <= Length(TextValue) + 1 do
  begin
    LineEnd := LineStart;
    while (LineEnd <= Length(TextValue)) and
      (TextValue[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(TextValue, LineStart, LineEnd - LineStart);

    if TryUrlValue(Line, Original) then
    begin
      if KeepPath then
        Suffix := Original
      else
      begin
        SlashAt := LastDelimiter('/', Original);
        Suffix := Copy(Original, SlashAt + 1, Length(Original));
      end;
      TargetBase := StripTrailingSlashes(BaseUrl);
      Result := Copy(TextValue, 1, LineStart - 1) +
        'URL: ' + TargetBase + '/' + Suffix +
        Copy(TextValue, LineEnd, Length(TextValue) - LineEnd + 1);
      Exit;
    end;

    LineStart := LineEnd + 1;
  end;

  raise Exception.Create('narinfo has no URL: field');
end;

procedure CollectSignedFields(const TextValue: string; Fields: TStrings);
var
  Normalized, Line: string;
  P, LineEnd: LongInt;
begin
  Normalized := NormalizeNewlines(TextValue);
  P := 1;
  while P <= Length(Normalized) + 1 do
  begin
    LineEnd := P;
    while (LineEnd <= Length(Normalized)) and
      (Normalized[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(Normalized, P, LineEnd - P);
    if (Copy(Line, 1, 8) = 'NarHash:') or
       (Copy(Line, 1, 8) = 'NarSize:') or
       (Copy(Line, 1, 11) = 'References:') then
      Fields.Add(Line);
    P := LineEnd + 1;
  end;
end;

function SameSignedFields(const Before, After: string): Boolean;
var
  BeforeFields, AfterFields: TStringList;
  I: LongInt;
begin
  BeforeFields := TStringList.Create;
  AfterFields := TStringList.Create;
  try
    CollectSignedFields(Before, BeforeFields);
    CollectSignedFields(After, AfterFields);
    Result := BeforeFields.Count = AfterFields.Count;
    if not Result then
      Exit;
    for I := 0 to BeforeFields.Count - 1 do
      if BeforeFields[I] <> AfterFields[I] then
        Exit(False);
  finally
    AfterFields.Free;
    BeforeFields.Free;
  end;
end;

function ReadUtf8File(const FileName: string): string;
var
  Stream: TFileStream;
  Size: Int64;
begin
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    Size := Stream.Size;
    if Size > High(LongInt) then
      raise Exception.Create('narinfo file is too large: ' + FileName);
    SetLength(Result, LongInt(Size));
    if Size > 0 then
      Stream.ReadBuffer(Result[1], LongInt(Size));
  finally
    Stream.Free;
  end;
  Result := NormalizeNewlines(Result);
end;

procedure WriteUtf8File(const FileName, Content: string);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(FileName, fmCreate);
  try
    if Length(Content) > 0 then
      Stream.WriteBuffer(Content[1], Length(Content));
  finally
    Stream.Free;
  end;
end;

procedure CollectNarinfo(const Directory: string; Files: TStrings);
var
  Search: TSearchRec;
  SearchPath, Entry: string;
  Code: LongInt;
begin
  SearchPath := IncludeTrailingPathDelimiter(Directory) + '*';
  Code := FindFirst(SearchPath, faAnyFile, Search);
  if Code <> 0 then
    Exit;
  try
    repeat
      if (Search.Name <> '.') and (Search.Name <> '..') then
      begin
        Entry := IncludeTrailingPathDelimiter(Directory) + Search.Name;
        if (Search.Attr and faDirectory) <> 0 then
          CollectNarinfo(Entry, Files)
        else if ExtractFileExt(Search.Name) = '.narinfo' then
          Files.Add(Entry);
      end;
      Code := FindNext(Search);
    until Code <> 0;
  finally
    FindClose(Search);
  end;
end;

function ConvertDirectory(const SourceDir, DestinationDir, BaseUrl: string;
  KeepPath: Boolean): LongInt;
var
  Files: TStringList;
  I: LongInt;
  Before, After, Target: string;
begin
  if not DirectoryExists(DestinationDir) then
    if not ForceDirectories(DestinationDir) then
      raise Exception.Create('cannot create destination: ' + DestinationDir);

  Files := TStringList.Create;
  try
    CollectNarinfo(SourceDir, Files);
    Files.Sort;
    Result := 0;
    for I := 0 to Files.Count - 1 do
    begin
      Before := ReadUtf8File(Files[I]);
      After := RewriteUrl(Before, BaseUrl, KeepPath);
      if not SameSignedFields(Before, After) then
        raise Exception.Create('refusing to rewrite signed fields of ' +
          ExtractFileName(Files[I]));
      Target := IncludeTrailingPathDelimiter(DestinationDir) +
        ExtractFileName(Files[I]);
      WriteUtf8File(Target, After);
      Inc(Result);
    end;
  finally
    Files.Free;
  end;
end;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

procedure RemoveTree(const Directory: string);
var
  Search: TSearchRec;
  SearchPath, Entry: string;
  Code: LongInt;
begin
  if not DirectoryExists(Directory) then
    Exit;
  SearchPath := IncludeTrailingPathDelimiter(Directory) + '*';
  Code := FindFirst(SearchPath, faAnyFile, Search);
  if Code = 0 then
  begin
    try
      repeat
        if (Search.Name <> '.') and (Search.Name <> '..') then
        begin
          Entry := IncludeTrailingPathDelimiter(Directory) + Search.Name;
          if (Search.Attr and faDirectory) <> 0 then
            RemoveTree(Entry)
          else
            DeleteFile(Entry);
        end;
        Code := FindNext(Search);
      until Code <> 0;
    finally
      FindClose(Search);
    end;
  end;
  RemoveDir(Directory);
end;

function CreateTempRoot: string;
var
  I: LongInt;
  Candidate: string;
begin
  for I := 0 to 99 do
  begin
    Candidate := IncludeTrailingPathDelimiter(GetTempDir(False)) +
      'wsm-narinfo-' + IntToStr(Int64(GetTickCount64)) + '-' + IntToStr(I);
    if CreateDir(Candidate) then
      Exit(Candidate);
  end;
  raise Exception.Create('cannot create a temporary self-test directory');
end;

procedure TestRewrite;
const
  Fixture =
    'StorePath: /gnu/store/example-package' + #10 +
    'URL: nar/archive.nar.zst' + #10 +
    'Compression: zstd' + #10 +
    'NarHash: sha256:0123456789abcdef' + #10 +
    'NarSize: 8388608' + #10 +
    'References: example-reference' + #10 +
    'Sig: 1;example-key;AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA' + #10;
var
  Rewritten, Kept, TwoUrls: string;
  Raised: Boolean;
begin
  Rewritten := RewriteUrl(Fixture,
    'https://example.invalid/releases/cache///', False);
  Check('URL points at the release asset',
    Pos('URL: https://example.invalid/releases/cache/archive.nar.zst',
      Rewritten) > 0);
  Check('default rewrite removes the nar/ prefix',
    Pos('URL: nar/', Rewritten) = 0);
  Check('signed fields remain byte-for-byte unchanged',
    SameSignedFields(Fixture, Rewritten));

  Kept := RewriteUrl(Fixture, 'https://example.invalid/c/', True);
  Check('--keep-path retains the nar/ prefix',
    Pos('URL: https://example.invalid/c/nar/archive.nar.zst', Kept) > 0);

  TwoUrls := 'URL: nar/first.nar.zst' + #10 +
    'URL: nar/second.nar.zst' + #10;
  Rewritten := RewriteUrl(TwoUrls, 'https://example.invalid/asset', False);
  Check('only the first URL field is rewritten',
    (Pos('URL: https://example.invalid/asset/first.nar.zst', Rewritten) > 0) and
    (Pos('URL: nar/second.nar.zst', Rewritten) > 0));

  Raised := False;
  try
    Rewritten := RewriteUrl('StorePath: /gnu/store/no-url' + #10,
      'https://example.invalid', False);
  except
    on E: Exception do
      Raised := True;
  end;
  Check('narinfo without URL is rejected', Raised);

  Raised := False;
  try
    Rewritten := RewriteUrl('URL: ' + #10,
      'https://example.invalid', False);
  except
    on E: Exception do
      Raised := True;
  end;
  Check('empty URL value is rejected', Raised);
end;

procedure TestDirectoryConversion;
const
  Fixture =
    'StorePath: /gnu/store/example-package' + #10 +
    'URL: nar/archive.nar.zst' + #10 +
    'NarHash: sha256:0123456789abcdef' + #10 +
    'NarSize: 8388608' + #10 +
    'References: example-reference' + #10 +
    'Sig: 1;example-key;AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA' + #10;
var
  RootDir, SourceDir, NestedDir, DestinationDir: string;
  OutputA, OutputB: string;
  Count: LongInt;
begin
  RootDir := CreateTempRoot;
  try
    SourceDir := IncludeTrailingPathDelimiter(RootDir) + 'source';
    NestedDir := IncludeTrailingPathDelimiter(SourceDir) + 'nested';
    DestinationDir := IncludeTrailingPathDelimiter(RootDir) + 'site';
    if not ForceDirectories(NestedDir) then
      raise Exception.Create('cannot create source fixture directory');

    WriteUtf8File(IncludeTrailingPathDelimiter(SourceDir) + 'a.narinfo',
      Fixture);
    WriteUtf8File(IncludeTrailingPathDelimiter(NestedDir) + 'b.narinfo',
      Fixture);
    WriteUtf8File(IncludeTrailingPathDelimiter(SourceDir) + 'ignored.txt',
      'not a narinfo' + #10);

    Count := ConvertDirectory(SourceDir, DestinationDir,
      'https://example.invalid/cache', False);
    Check('recursive conversion processes both narinfo files', Count = 2);

    Check('destination contains the top-level narinfo',
      FileExists(IncludeTrailingPathDelimiter(DestinationDir) + 'a.narinfo'));
    Check('destination flattens the nested narinfo filename',
      FileExists(IncludeTrailingPathDelimiter(DestinationDir) + 'b.narinfo'));
    Check('non-narinfo files are ignored',
      not FileExists(IncludeTrailingPathDelimiter(DestinationDir) + 'ignored.txt'));

    OutputA := ReadUtf8File(
      IncludeTrailingPathDelimiter(DestinationDir) + 'a.narinfo');
    OutputB := ReadUtf8File(
      IncludeTrailingPathDelimiter(DestinationDir) + 'b.narinfo');
    Check('top-level file has the release URL',
      Pos('URL: https://example.invalid/cache/archive.nar.zst', OutputA) > 0);
    Check('nested file has the release URL',
      Pos('URL: https://example.invalid/cache/archive.nar.zst', OutputB) > 0);
    Check('directory conversion preserves signed fields',
      SameSignedFields(Fixture, OutputA) and SameSignedFields(Fixture, OutputB));
  finally
    RemoveTree(RootDir);
  end;
end;

function RunSelfTest: LongInt;
begin
  Checks := 0;
  Failures := 0;
  WriteLn('wsm-narinfo: самоперевірка');
  try
    TestRewrite;
    TestDirectoryConversion;
  except
    on E: Exception do
    begin
      Inc(Failures);
      WriteLn(StdErr, '  FAIL  неочікувана помилка самоперевірки: ', E.Message);
    end;
  end;

  WriteLn('Перевірок: ', Checks, ', невдач: ', Failures);
  if Failures = 0 then
  begin
    WriteLn('WSM_NARINFO_SELFTEST_OK');
    Result := 0;
  end
  else
  begin
    WriteLn('WSM_NARINFO_SELFTEST_FAIL');
    Result := 1;
  end;
end;

procedure PrintUsage;
begin
  WriteLn(StdErr,
    'Використання: wsm-narinfo --source DIR --destination DIR --base-url URL [--keep-path]');
  WriteLn(StdErr, '             wsm-narinfo --selftest');
end;

function Main: LongInt;
var
  SourceDir, DestinationDir, BaseUrl, Option: string;
  HaveSource, HaveDestination, HaveBaseUrl, KeepPath: Boolean;
  I, Written: LongInt;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Exit(RunSelfTest);
  if (ParamCount = 1) and (ParamStr(1) = '--help') then
  begin
    PrintUsage;
    Exit(0);
  end;

  SourceDir := '';
  DestinationDir := '';
  BaseUrl := '';
  HaveSource := False;
  HaveDestination := False;
  HaveBaseUrl := False;
  KeepPath := False;

  I := 1;
  while I <= ParamCount do
  begin
    Option := ParamStr(I);
    if Option = '--source' then
    begin
      if I = ParamCount then
      begin
        PrintUsage;
        Exit(2);
      end;
      Inc(I);
      SourceDir := ParamStr(I);
      HaveSource := True;
    end
    else if Option = '--destination' then
    begin
      if I = ParamCount then
      begin
        PrintUsage;
        Exit(2);
      end;
      Inc(I);
      DestinationDir := ParamStr(I);
      HaveDestination := True;
    end
    else if Option = '--base-url' then
    begin
      if I = ParamCount then
      begin
        PrintUsage;
        Exit(2);
      end;
      Inc(I);
      BaseUrl := ParamStr(I);
      HaveBaseUrl := True;
    end
    else if Option = '--keep-path' then
      KeepPath := True
    else
    begin
      WriteLn(StdErr, 'wsm-narinfo: невідомий аргумент: ', Option);
      PrintUsage;
      Exit(2);
    end;
    Inc(I);
  end;

  if (not HaveSource) or (not HaveDestination) or (not HaveBaseUrl) then
  begin
    PrintUsage;
    Exit(2);
  end;

  try
    Written := ConvertDirectory(SourceDir, DestinationDir, BaseUrl, KeepPath);
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'wsm-narinfo: ', E.Message);
      Exit(2);
    end;
  end;

  WriteLn('narinfo-to-release-urls: rewrote ', Written, ' files');
  Result := 0;
end;

begin
  Halt(Main);
end.
