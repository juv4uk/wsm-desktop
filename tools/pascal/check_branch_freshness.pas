{ SPDX-License-Identifier: LicenseRef-Volnist }
program check_branch_freshness;

{$mode objfpc}{$H+}

{
  Звітує про відставання локальної гілки від її бази.
  Програма читає лише граф уже наявного локального Git-репозиторію:
  мережевих запитів, запису в робоче дерево чи змін гілок немає.
}

uses
  Classes, Process, SysUtils;

const
  DefaultBase = 'origin/main';
  DefaultHead = 'HEAD';
  DefaultSoftLimit = 20;
  PipeBufferSize = 4096;

type
  TPipeBuffer = array[0..PipeBufferSize - 1] of Char;

function RunGit(const Root: string; const Arguments: array of string): string;
var
  P: TProcess;
  I: Integer;
  Count, OldLength: LongInt;
  Buffer: TPipeBuffer;
begin
  Result := '';
  P := TProcess.Create(nil);
  try
    P.Executable := 'git';
    P.CurrentDirectory := ExpandFileName(Root);
    for I := Low(Arguments) to High(Arguments) do
      P.Parameters.Add(Arguments[I]);
    P.Options := [poUsePipes, poWaitOnExit, poStderrToOutPut];
    P.Execute;

    while P.Output.NumBytesAvailable > 0 do
    begin
      Count := P.Output.Read(Buffer, SizeOf(Buffer));
      if Count <= 0 then
        Break;
      OldLength := Length(Result);
      SetLength(Result, OldLength + Count);
      Move(Buffer[0], Result[OldLength + 1], Count);
    end;

    if P.ExitStatus <> 0 then
      raise Exception.CreateFmt('git %s: %s',
        [Arguments[0], Trim(Result)]);
  finally
    P.Free;
  end;
end;

function GitCount(const Root, Base, Head: string;
  const ReverseRange: Boolean): LongInt;
var
  RangeValue, OutputText: string;
begin
  if ReverseRange then
    RangeValue := Head + '..' + Base
  else
    RangeValue := Base + '..' + Head;

  OutputText := Trim(RunGit(Root, ['rev-list', '--count', RangeValue]));
  if OutputText = '' then
    Exit(0);
  if not TryStrToInt(OutputText, Result) then
    raise Exception.Create('git rev-list returned a non-integer count');
end;

function BehindCount(const Root, Base, Head: string): LongInt;
begin
  { Commits on BASE that are not reachable from HEAD. }
  Result := GitCount(Root, Base, Head, True);
end;

function AheadCount(const Root, Base, Head: string): LongInt;
begin
  Result := GitCount(Root, Base, Head, False);
end;

function Verdict(const Behind, Ahead, SoftLimit: LongInt): string;
begin
  if Behind = 0 then
    Exit('up to date with the base branch');
  if Behind <= SoftLimit then
    Exit(IntToStr(Behind) +
      ' commits behind: rebase before marking ready');
  Result := IntToStr(Behind) +
    ' commits behind: this branch predates ' + IntToStr(Behind) +
    ' commits of the base and will conflict. Rebase onto the base and ' +
    're-run the suite before asking for review';
end;

function Report(const Root, Base, Head: string;
  const SoftLimit: LongInt): LongInt;
var
  Behind, Ahead: LongInt;
begin
  try
    Behind := BehindCount(Root, Base, Head);
    Ahead := AheadCount(Root, Base, Head);
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'check-branch-freshness: cannot measure drift: ',
        E.Message);
      Exit(2);
    end;
  end;

  WriteLn('check-branch-freshness: ', Ahead, ' ahead, ', Behind,
    ' behind ', Base);
  WriteLn('check-branch-freshness: ', Verdict(Behind, Ahead, SoftLimit));
  Result := 0;
end;

procedure Check(const Name: string; const Condition: Boolean;
  var Checks: LongInt);
begin
  Inc(Checks);
  if not Condition then
    raise Exception.Create('самоперевірка не пройдена: ' + Name);
end;

procedure WriteTextFile(const Path, Value: string);
var
  Lines: TStringList;
begin
  Lines := TStringList.Create;
  try
    Lines.Text := Value;
    Lines.SaveToFile(Path);
  finally
    Lines.Free;
  end;
end;

procedure BuildTestRepository(const Root: string);
var
  Name: string;
begin
  if not ForceDirectories(Root) then
    raise Exception.Create('не вдалося створити тимчасовий каталог');
  RunGit(Root, ['init', '-q', '-b', 'main']);
  RunGit(Root, ['config', 'user.name', 'WSM self-test']);
  RunGit(Root, ['config', 'user.email', 'wsm-selftest@example.invalid']);

  WriteTextFile(IncludeTrailingPathDelimiter(Root) + 'a', '1');
  RunGit(Root, ['add', '-A']);
  RunGit(Root, ['commit', '-q', '-m', 'початковий коміт']);
  RunGit(Root, ['branch', 'topic']);

  Name := 'b';
  WriteTextFile(IncludeTrailingPathDelimiter(Root) + Name, 'x');
  RunGit(Root, ['add', '-A']);
  RunGit(Root, ['commit', '-q', '-m', 'оновлення ' + Name]);

  Name := 'c';
  WriteTextFile(IncludeTrailingPathDelimiter(Root) + Name, 'x');
  RunGit(Root, ['add', '-A']);
  RunGit(Root, ['commit', '-q', '-m', 'оновлення ' + Name]);

  Name := 'd';
  WriteTextFile(IncludeTrailingPathDelimiter(Root) + Name, 'x');
  RunGit(Root, ['add', '-A']);
  RunGit(Root, ['commit', '-q', '-m', 'оновлення ' + Name]);

  RunGit(Root, ['branch', 'fresh', 'main']);
  RunGit(Root, ['checkout', '-q', '-b', 'ahead', 'topic']);
  WriteTextFile(IncludeTrailingPathDelimiter(Root) + 'ahead-file', 'ahead');
  RunGit(Root, ['add', '-A']);
  RunGit(Root, ['commit', '-q', '-m', 'коміт лише в гілці']);
end;

procedure RemoveTree(const Root: string);
var
  Search: TSearchRec;
  ItemPath: string;
begin
  if not DirectoryExists(Root) then
    Exit;
  if FindFirst(IncludeTrailingPathDelimiter(Root) + '*',
    faAnyFile, Search) = 0 then
  begin
    try
      repeat
        if (Search.Name = '.') or (Search.Name = '..') then
          Continue;
        ItemPath := IncludeTrailingPathDelimiter(Root) + Search.Name;
        if (Search.Attr and faDirectory) <> 0 then
          RemoveTree(ItemPath)
        else
          DeleteFile(ItemPath);
      until FindNext(Search) <> 0;
    finally
      FindClose(Search);
    end;
  end;
  RemoveDir(Root);
end;

function NewTemporaryRoot: string;
var
  Suffix: LongInt;
begin
  Suffix := 0;
  repeat
    Result := IncludeTrailingPathDelimiter(GetTempDir(False)) +
      'wsm-branch-freshness-' + IntToStr(GetTickCount64) +
      '-' + IntToStr(Suffix);
    Inc(Suffix);
  until not DirectoryExists(Result) and not FileExists(Result);
end;

procedure RunSelfTests;
var
  Root: string;
  Checks, MissingBaseExit: LongInt;
  MissingBaseReported: Boolean;
begin
  Checks := 0;
  Root := NewTemporaryRoot;
  try
    BuildTestRepository(Root);

    Check('відставання рахується з боку базової гілки',
      BehindCount(Root, 'main', 'topic') = 3, Checks);
    Check('гілка topic не має власних комітів',
      AheadCount(Root, 'main', 'topic') = 0, Checks);
    Check('свіжа гілка має нульове відставання',
      BehindCount(Root, 'main', 'fresh') = 0, Checks);
    Check('гілка з окремим комітом випереджає базу на один',
      AheadCount(Root, 'main', 'ahead') = 1, Checks);
    Check('розбіжна гілка зберігає три коміти відставання',
      BehindCount(Root, 'main', 'ahead') = 3, Checks);
    Check('актуальна гілка має правильний висновок',
      Pos('up to date', Verdict(0, 5, 20)) > 0, Checks);
    Check('мале відставання просить синхронізувати гілку',
      Pos('rebase before', Verdict(5, 1, 20)) > 0, Checks);
    Check('велике відставання попереджає про конфлікт',
      (Pos('148', Verdict(148, 2, 20)) > 0) and
      (Pos('will conflict', Verdict(148, 2, 20)) > 0), Checks);

    MissingBaseReported := False;
    try
      MissingBaseExit := Report(Root, 'no-such-branch', 'topic', 20);
    except
      on E: Exception do
        MissingBaseReported := True;
    end;
    Check('відсутня база повідомляється без аварійного завершення',
      MissingBaseReported or (MissingBaseExit = 2), Checks);

    WriteLn('PASS: check-branch-freshness (', Checks,
      ' перевірок)');
  finally
    RemoveTree(Root);
  end;
end;

procedure Usage;
begin
  WriteLn('Використання: check-branch-freshness [параметри]');
  WriteLn('  --root PATH       корінь локального Git-репозиторію (.)');
  WriteLn('  --base REF        базове посилання (origin/main)');
  WriteLn('  --head REF        перевірюване посилання (HEAD)');
  WriteLn('  --soft-limit N    поріг малого відставання (20)');
  WriteLn('  --self-test       самоперевірка на тимчасовому локальному Git-дереві');
  WriteLn('  --help            ця довідка');
end;

function Main: LongInt;
var
  Root, Base, Head, OptionName, Value: string;
  SoftLimit, Index: LongInt;
begin
  Root := GetCurrentDir;
  Base := DefaultBase;
  Head := DefaultHead;
  SoftLimit := DefaultSoftLimit;
  Index := 1;

  while Index <= ParamCount do
  begin
    OptionName := ParamStr(Index);
    if (OptionName = '--help') or (OptionName = '-h') then
    begin
      Usage;
      Exit(0);
    end;

    if Index = ParamCount then
    begin
      WriteLn(StdErr, 'check-branch-freshness: бракує значення для ',
        OptionName);
      Exit(2);
    end;

    Inc(Index);
    Value := ParamStr(Index);
    if OptionName = '--root' then
      Root := Value
    else if OptionName = '--base' then
      Base := Value
    else if OptionName = '--head' then
      Head := Value
    else if OptionName = '--soft-limit' then
    begin
      if not TryStrToInt(Value, SoftLimit) then
      begin
        WriteLn(StdErr, 'check-branch-freshness: некоректний --soft-limit: ',
          Value);
        Exit(2);
      end;
    end
    else
    begin
      WriteLn(StdErr, 'check-branch-freshness: невідомий параметр: ',
        OptionName);
      Exit(2);
    end;
    Inc(Index);
  end;

  Result := Report(Root, Base, Head, SoftLimit);
end;

begin
  if (ParamCount = 1) and (ParamStr(1) = '--self-test') then
    RunSelfTests
  else
    Halt(Main);
end.
