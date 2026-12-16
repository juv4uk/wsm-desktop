(* SPDX-License-Identifier: LicenseRef-VOLNOSTI *)
program wsm_channel_artifacts;

{$mode objfpc}{$H+}

{
  Read-only inventory of the legacy WSM channel bootstrap artefacts.

  This tool intentionally does not authenticate a channel. A file/branch
  inventory cannot replace "guix git authenticate" and must never be reported
  as cryptographic proof.
}

uses
  Classes, SysUtils, Process;

type
  TChannelState = record
    MetadataPresent: Boolean;
    AuthorizationsPresent: Boolean;
    DocumentationPresent: Boolean;
    AuthenticationStatus: string;
    KeyringBranches: TStringList;
    Missing: TStringList;
  end;

function RunGitBranches(const Root: string; out OutputText: string): Boolean;
var
  P: TProcess;
  N: LongInt;
  Data: RawByteString;
begin
  Result := False;
  OutputText := '';
  P := TProcess.Create(nil);
  try
    P.Executable := 'git';
    P.CurrentDirectory := Root;
    P.Parameters.Add('branch');
    P.Parameters.Add('-a');
    P.Parameters.Add('--format=%(refname:short)');
    P.Options := [poUsePipes, poWaitOnExit, poStderrToOutPut];
    try
      P.Execute;
      N := P.Output.NumBytesAvailable;
      SetLength(Data, N);
      if N > 0 then
        P.Output.Read(Data[1], N);
      OutputText := string(Data);
      Result := P.ExitStatus = 0;
    except
      Result := False;
    end;
  finally
    P.Free;
  end;
end;

procedure Inspect(const Root: string; out State: TChannelState);
var
  BranchText, Line, MetadataPath, AuthorizationsPath, DocPath: string;
  Lines: TStringList;
  I: LongInt;
begin
  State.KeyringBranches := TStringList.Create;
  State.Missing := TStringList.Create;
  State.AuthenticationStatus := 'unknown by design';

  MetadataPath := IncludeTrailingPathDelimiter(Root) + '.guix-channel';
  AuthorizationsPath := IncludeTrailingPathDelimiter(Root) + '.guix-authorizations';
  DocPath := IncludeTrailingPathDelimiter(Root) + 'docs' +
    PathDelim + 'GUIX-CHANNEL.md';

  State.MetadataPresent := FileExists(MetadataPath);
  State.AuthorizationsPresent := FileExists(AuthorizationsPath);
  State.DocumentationPresent := FileExists(DocPath);

  if not State.MetadataPresent then
    State.Missing.Add('channel-metadata');
  if not State.AuthorizationsPresent then
    State.Missing.Add('authorizations');
  if not State.DocumentationPresent then
    State.Missing.Add('channel-doc');

  if RunGitBranches(Root, BranchText) then
  begin
    Lines := TStringList.Create;
    try
      Lines.Text := BranchText;
      for I := 0 to Lines.Count - 1 do
      begin
        Line := Trim(Lines[I]);
        if (Length(Line) >= 7) and
           (Copy(Line, Length(Line) - 6, 7) = 'keyring') then
          State.KeyringBranches.Add(Line);
      end;
    finally
      Lines.Free;
    end;
  end;

  if State.KeyringBranches.Count = 0 then
    State.Missing.Add('keyring-branch');
end;

procedure ReleaseState(var State: TChannelState);
begin
  State.KeyringBranches.Free;
  State.Missing.Free;
end;

function BoolText(Value: Boolean): string;
begin
  if Value then
    Result := 'True'
  else
    Result := 'False';
end;

function BranchesText(Branches: TStrings): string;
var
  I: LongInt;
begin
  if Branches.Count = 0 then
    Exit('False');
  Result := '[';
  for I := 0 to Branches.Count - 1 do
  begin
    if I > 0 then
      Result := Result + ', ';
    Result := Result + QuotedStr(Branches[I]);
  end;
  Result := Result + ']';
end;

procedure Report(const State: TChannelState);
var
  I, N: LongInt;
  MissingText: string;
begin
  WriteLn('check-channel-artifacts: channel-metadata: ',
    BoolText(State.MetadataPresent));
  WriteLn('check-channel-artifacts: authorizations: ',
    BoolText(State.AuthorizationsPresent));
  WriteLn('check-channel-artifacts: channel-doc: ',
    BoolText(State.DocumentationPresent));
  WriteLn('check-channel-artifacts: keyring-branch: ',
    BranchesText(State.KeyringBranches));

  if State.Missing.Count > 0 then
  begin
    MissingText := '';
    for I := 0 to State.Missing.Count - 1 do
    begin
      if I > 0 then
        MissingText := MissingText + ', ';
      MissingText := MissingText + State.Missing[I];
    end;
    WriteLn('check-channel-artifacts: missing before any authentication claim: ',
      MissingText);
  end
  else
    WriteLn('check-channel-artifacts: all artefacts present; run ',
      '`guix git authenticate` to decide authentication');

  WriteLn('check-channel-artifacts: authenticated: ', State.AuthenticationStatus);
end;

procedure WriteTextFile(const Path, Content: string);
var
  F: TextFile;
begin
  AssignFile(F, Path);
  Rewrite(F);
  try
    Write(F, Content);
  finally
    CloseFile(F);
  end;
end;

function RunGit(const Root: string; const Args: array of string): Boolean;
var
  P: TProcess;
  I, N: LongInt;
  Data: RawByteString;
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
    Result := P.ExitStatus = 0;
  finally
    P.Free;
  end;
end;

procedure RemoveTree(const Root: string);
var
  Search: TSearchRec;
  Child: string;
begin
  if not DirectoryExists(Root) then
    Exit;
  if FindFirst(IncludeTrailingPathDelimiter(Root) + '*', faAnyFile, Search) = 0 then
  begin
    repeat
      if (Search.Name <> '.') and (Search.Name <> '..') then
      begin
        Child := IncludeTrailingPathDelimiter(Root) + Search.Name;
        if (Search.Attr and faDirectory) <> 0 then
          RemoveTree(Child)
        else
          DeleteFile(Child);
      end;
    until FindNext(Search) <> 0;
    FindClose(Search);
  end;
  RemoveDir(Root);
end;

procedure Check(const Name: string; Condition: Boolean;
  var Total, Failures: LongInt);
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
begin
  Result := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'wsm-channel-artifacts-' + IntToStr(GetTickCount64);
  if not ForceDirectories(IncludeTrailingPathDelimiter(Result) + 'docs') then
    raise Exception.Create('cannot create temporary channel directory');
  WriteTextFile(IncludeTrailingPathDelimiter(Result) + '.guix-channel',
    '(channel)' + LineEnding);
  WriteTextFile(IncludeTrailingPathDelimiter(Result) + 'docs' +
    PathDelim + 'GUIX-CHANNEL.md', '# channel' + LineEnding);
  if not RunGit(Result, ['init', '-q', '-b', 'main']) then
    raise Exception.Create('cannot initialise temporary git repository');
  WriteTextFile(IncludeTrailingPathDelimiter(Result) + 'seed.txt', 'seed' + LineEnding);
  if not RunGit(Result, ['add', 'seed.txt']) then
    raise Exception.Create('cannot stage temporary git repository');
  if not RunGit(Result, ['-c', 'user.name=WSM Selftest', '-c',
      'user.email=wsm-selftest@example.invalid', 'commit', '-q', '-m', 'seed']) then
    raise Exception.Create('cannot commit temporary git repository');
end;

function SelfTest: LongInt;
var
  Root: string;
  State: TChannelState;
  Total, Failures: LongInt;
begin
  Total := 0;
  Failures := 0;
  Root := '';
  WriteLn('WSM channel artefact reporter — FPC self-test');
  try
    Root := MakeTestRepository;
    Inspect(Root, State);
    try
      Check('channel metadata is detected', State.MetadataPresent, Total, Failures);
      Check('missing authorizations are reported',
        State.Missing.IndexOf('authorizations') >= 0, Total, Failures);
      Check('missing keyring branch is reported',
        State.Missing.IndexOf('keyring-branch') >= 0, Total, Failures);
      Check('authentication remains explicitly unknown',
        State.AuthenticationStatus = 'unknown by design', Total, Failures);
    finally
      ReleaseState(State);
    end;

    if not RunGit(Root, ['branch', 'keyring']) then
      raise Exception.Create('cannot create keyring branch fixture');
    WriteTextFile(IncludeTrailingPathDelimiter(Root) + '.guix-authorizations',
      '()' + LineEnding);
    Inspect(Root, State);
    try
      Check('keyring branch is detected', State.KeyringBranches.IndexOf('keyring') >= 0,
        Total, Failures);
      Check('complete artefact inventory is recognised',
        State.Missing.Count = 0, Total, Failures);
      Check('complete inventory still makes no authentication claim',
        State.AuthenticationStatus = 'unknown by design', Total, Failures);
    finally
      ReleaseState(State);
    end;

    Inspect(IncludeTrailingPathDelimiter(Root) + 'does-not-exist', State);
    try
      Check('non-repository has no keyring proof',
        (State.KeyringBranches.Count = 0) and
        (State.Missing.IndexOf('keyring-branch') >= 0), Total, Failures);
    finally
      ReleaseState(State);
    end;
  except
    on E: Exception do
    begin
      Inc(Total);
      Inc(Failures);
      WriteLn(StdErr, '  FAIL: self-test exception: ', E.Message);
    end;
  end;

  if Root <> '' then
    RemoveTree(Root);

  if Failures = 0 then
  begin
    WriteLn('PASS: ', Total, ' checks');
    Result := 0;
  end
  else
  begin
    WriteLn(StdErr, 'FAIL: ', Failures, ' of ', Total, ' checks');
    Result := 1;
  end;
end;

procedure Usage;
begin
  WriteLn('Usage: wsm-channel-artifacts [ROOT]');
  WriteLn('       wsm-channel-artifacts --selftest');
end;

function Main: LongInt;
var
  Root: string;
  State: TChannelState;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Exit(SelfTest);
  if ParamCount > 1 then
  begin
    Usage;
    Exit(2);
  end;
  Root := GetCurrentDir;
  if ParamCount = 1 then
    Root := ExpandFileName(ParamStr(1));
  try
    Inspect(Root, State);
    try
      Report(State);
    finally
      ReleaseState(State);
    end;
    Result := 0;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'check-channel-artifacts: ', E.Message);
      Result := 2;
    end;
  end;
end;

begin
  Halt(Main);
end.
