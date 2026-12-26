(* SPDX-License-Identifier: LicenseRef-VOLNOSTI *)
program wsm_branch_freshness;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  Classes, SysUtils, Process, cwstring;

function RunGit(const Root: string; const Args: array of string): string;
var
  P: TProcess;
  I, N: LongInt;
  Data: RawByteString;
  CommandText: string;
begin
  P := TProcess.Create(nil);
  try
    P.Executable := 'git';
    P.CurrentDirectory := Root;
    for I := 0 to High(Args) do
      P.Parameters.Add(Args[I]);
    P.Options := [poUsePipes, poWaitOnExit, poStderrToOutPut];
    P.Execute;
    N := P.Output.NumBytesAvailable;
    SetLength(Data, N);
    if N > 0 then
      P.Output.Read(Data[1], N);
    if P.ExitStatus <> 0 then
    begin
      CommandText := Trim(string(Data));
      if CommandText = '' then
        CommandText := 'git exited with status ' + IntToStr(P.ExitStatus);
      raise Exception.Create(CommandText);
    end;
    Result := string(Data);
  finally
    P.Free;
  end;
end;

function CommitCount(const Root, Range: string): LongInt;
var
  Output: string;
begin
  Output := Trim(RunGit(Root, ['rev-list', '--count', Range]));
  if (Output = '') or (not TryStrToInt(Output, Result)) or (Result < 0) then
    raise EConvertError.Create('git rev-list returned an invalid commit count: ' + Output);
end;

function BehindCount(const Root, Base, Head: string): LongInt;
begin
  Result := CommitCount(Root, Head + '..' + Base);
end;

function AheadCount(const Root, Base, Head: string): LongInt;
begin
  Result := CommitCount(Root, Base + '..' + Head);
end;

function Verdict(Behind, Ahead, SoftLimit: LongInt): string;
begin
  if Behind = 0 then
    Result := 'up to date with the base branch'
  else if Behind <= SoftLimit then
    Result := IntToStr(Behind) + ' commits behind: rebase before marking ready'
  else
    Result := IntToStr(Behind) + ' commits behind: this branch predates ' +
      IntToStr(Behind) + ' commits of the base and will conflict. Rebase onto the base and re-run the suite before asking for review';
end;

function HelpInvocationWorks(const Option: string): Boolean;
var
  P: TProcess;
  Output, ErrorOutput: string;
  ExitStatus, RunError: LongInt;
begin
  Result := False;
  P := TProcess.Create(nil);
  try
    P.Executable := ExpandFileName(ParamStr(0));
    P.Parameters.Add(Option);
    { RunCommandLoop читає канали під час роботи процесу. poWaitOnExit тут
      заборонений: дочірній процес може заповнити pipe і чекати читача. }
    P.Options := [poUsePipes];
    RunError := P.RunCommandLoop(Output, ErrorOutput, ExitStatus);
    Result := (RunError = 0) and (ExitStatus = 0) and
      (Pos('Використання', Output) > 0);
  finally
    P.Free;
  end;
end;

procedure WriteTextFile(const Path, Content: string);
var
  F: TextFile;
begin
  Assign(F, Path);
  Rewrite(F);
  try
    Write(F, Content);
  finally
    Close(F);
  end;
end;

procedure RemoveTree(const Path: string);
var
  Search: TSearchRec;
  Child: string;
begin
  if not DirectoryExists(Path) then
    Exit;
  if FindFirst(IncludeTrailingPathDelimiter(Path) + '*', faAnyFile, Search) = 0 then
  begin
    repeat
      if (Search.Name <> '.') and (Search.Name <> '..') then
      begin
        Child := IncludeTrailingPathDelimiter(Path) + Search.Name;
        if (Search.Attr and faDirectory) <> 0 then
          RemoveTree(Child)
        else
          DeleteFile(Child);
      end;
    until FindNext(Search) <> 0;
    FindClose(Search);
  end;
  RemoveDir(Path);
end;

procedure Check(const Name: string; Condition: Boolean; var Total, Failures: LongInt);
begin
  Inc(Total);
  if Condition then
    WriteLn('  PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn(StdErr, '  FAIL: ', Name);
  end;
end;

function MakeTestRepository: string;
var
  I: LongInt;
begin
  Result := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'wsm-branch-freshness-' + IntToStr(GetTickCount64) + '-' + IntToStr(Random(1000000));
  if not ForceDirectories(Result) then
    raise Exception.Create('cannot create temporary repository');
  RunGit(Result, ['init', '-q', '-b', 'main']);
  WriteTextFile(IncludeTrailingPathDelimiter(Result) + 'initial.txt', 'initial' + LineEnding);
  RunGit(Result, ['add', 'initial.txt']);
  RunGit(Result, ['-c', 'user.name=WSM Selftest', '-c',
    'user.email=wsm-selftest@example.invalid', 'commit', '-q', '-m', 'initial']);
  RunGit(Result, ['branch', 'topic']);
  for I := 1 to 3 do
  begin
    WriteTextFile(IncludeTrailingPathDelimiter(Result) + 'main-' + IntToStr(I) + '.txt',
      IntToStr(I) + LineEnding);
    RunGit(Result, ['add', 'main-' + IntToStr(I) + '.txt']);
    RunGit(Result, ['-c', 'user.name=WSM Selftest', '-c',
      'user.email=wsm-selftest@example.invalid', 'commit', '-q', '-m', 'main ' + IntToStr(I)]);
  end;
  RunGit(Result, ['checkout', '-q', 'topic']);
  WriteTextFile(IncludeTrailingPathDelimiter(Result) + 'topic.txt', 'topic' + LineEnding);
  RunGit(Result, ['add', 'topic.txt']);
  RunGit(Result, ['-c', 'user.name=WSM Selftest', '-c',
    'user.email=wsm-selftest@example.invalid', 'commit', '-q', '-m', 'topic']);
  RunGit(Result, ['checkout', '-q', 'main']);
end;

function SelfTest: LongInt;
var
  Root: string;
  Total, Failures: LongInt;
  Raised: Boolean;
begin
  Total := 0;
  Failures := 0;
  Randomize;
  WriteLn('WSM branch freshness - FPC self-test');
  try
    Check('нульове відставання', Pos('up to date', Verdict(0, 5, 20)) > 0, Total, Failures);
    Check('відставання в межах порогу',
      Pos('rebase before', Verdict(5, 1, 20)) > 0, Total, Failures);
    Check('точно на м''якій межі',
      Pos('rebase before', Verdict(20, 0, 20)) > 0, Total, Failures);
    Check('відставання понад поріг',
      Pos('will conflict', Verdict(21, 0, 20)) > 0, Total, Failures);
    Check('довідка через --help', HelpInvocationWorks('--help'), Total, Failures);
    Check('коротка довідка через -h', HelpInvocationWorks('-h'), Total, Failures);

    Root := MakeTestRepository;
    try
      Check('три коміти позаду', BehindCount(Root, 'main', 'topic') = 3, Total, Failures);
      Check('один коміт попереду', AheadCount(Root, 'main', 'topic') = 1, Total, Failures);
      Raised := False;
      try
        BehindCount(Root, 'no-such-base', 'topic');
      except
        on E: Exception do
          Raised := True;
      end;
      Check('відсутня базова гілка відхиляється', Raised, Total, Failures);
    finally
      RemoveTree(Root);
    end;
  except
    on E: Exception do
    begin
      Inc(Failures);
      Inc(Total);
      WriteLn(StdErr, '  FAIL: виняток самотесту: ', E.Message);
    end;
  end;
  if Failures = 0 then
  begin
    WriteLn('PASS: ', Total, ' перевірок');
    Result := 0;
  end
  else
  begin
    WriteLn(StdErr, 'FAIL: ', Failures, ' з ', Total, ' перевірок');
    Result := 1;
  end;
end;

procedure Usage;
begin
  WriteLn('Використання: wsm-branch-freshness [--root PATH] [--base REF] [--head REF] [--soft-limit N]');
  WriteLn('               wsm-branch-freshness --selftest');
end;

function Main: LongInt;
var
  Root, Base, Head, Arg: string;
  SoftLimit, Behind, Ahead, I: LongInt;
  ShowHelp: Boolean;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Exit(SelfTest);
  Root := GetCurrentDir;
  Base := 'origin/main';
  Head := 'HEAD';
  SoftLimit := 20;
  ShowHelp := False;
  I := 1;
  while I <= ParamCount do
  begin
    Arg := ParamStr(I);
    if (Arg = '--help') or (Arg = '-h') then
      ShowHelp := True
    else if Arg = '--root' then
    begin
      Inc(I);
      if I > ParamCount then
      begin
        WriteLn(StdErr, 'check-branch-freshness: --root потребує шлях');
        Exit(2);
      end;
      Root := ParamStr(I);
    end
    else if Arg = '--base' then
    begin
      Inc(I);
      if I > ParamCount then
      begin
        WriteLn(StdErr, 'check-branch-freshness: --base потребує посилання');
        Exit(2);
      end;
      Base := ParamStr(I);
    end
    else if Arg = '--head' then
    begin
      Inc(I);
      if I > ParamCount then
      begin
        WriteLn(StdErr, 'check-branch-freshness: --head потребує посилання');
        Exit(2);
      end;
      Head := ParamStr(I);
    end
    else if Arg = '--soft-limit' then
    begin
      Inc(I);
      if (I > ParamCount) or (not TryStrToInt(ParamStr(I), SoftLimit)) then
      begin
        WriteLn(StdErr, 'check-branch-freshness: --soft-limit потребує цілого числа');
        Exit(2);
      end;
    end
    else
    begin
      WriteLn(StdErr, 'check-branch-freshness: невідомий аргумент ', Arg);
      Usage;
      Exit(2);
    end;
    Inc(I);
  end;
  if ShowHelp then
  begin
    Usage;
    Exit(0);
  end;
  try
    Behind := BehindCount(Root, Base, Head);
    Ahead := AheadCount(Root, Base, Head);
    WriteLn('check-branch-freshness: ', Ahead, ' ahead, ', Behind, ' behind ', Base);
    WriteLn('check-branch-freshness: ', Verdict(Behind, Ahead, SoftLimit));
    Result := 0;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'check-branch-freshness: cannot measure drift: ', E.Message);
      Result := 2;
    end;
  end;
end;

begin
  Halt(Main);
end.
