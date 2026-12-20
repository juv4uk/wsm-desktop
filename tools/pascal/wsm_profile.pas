{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  wsm-profile, FPC edition: decide whether an evidence bundle is acceptable.

  Scope, stated plainly because the boundary is the point: this unit performs
  the SEMANTIC checks only.

    * the schema version must be exactly the supported one - a reader that
      silently upgrades an unknown bundle version would accept evidence it does
      not understand;
    * every declared path must be relative and must not climb out of the bundle
      (absolute paths and `..` are rejected before anything is opened);
    * at least one verified function must have status `pass' - a bundle of only
      not-assessed entries is a hypothesis, not evidence;
    * duplicate artifact paths are rejected: one path, one manifest entry;
    * every declared artifact file must exist - native build only: the WASI
      build has no bundle directory to look at, and says so in its output.

  NOT performed here: digest verification. Comparing a recorded SHA-256 with
  the bytes on disk needs a hash implementation, and shipping an unverified
  SHA-256 in Pascal would be worse than delegating. The output says so in
  `digest_verification`, so no caller can mistake this for a full check.

  It reads only. It never writes and never executes anything.

  Дв╕ конф╕гурац╕╖ з одного дерева:
    * нативна - шлях пакета береться з argv[1] ╕ чита╓ться LoadFromFile, а
      кожен оголошений артефакт мусить ╕снувати п╕д коренем пакета;
    * WASI    - пакет доказ╕в приходить на stdin ╕ жодного файлу не
      в╕дкрива╓ться. Р╕вень witness сп╕льного проф╕лю дозволя╓ fd_read,
      fd_write ╕ proc_exit, а args_get/args_sizes_get ╕ path_* в╕дклада╓, тому
      г╕лка argv, нав╕ть недосяжна, лишила б ╕мпорт args_get у модул╕.

  Насл╕док WASI-збирання названо вголос, а не приховано: дерева пакета там
  нема╓ (path_filestat_get заборонений ╕ у witness, ╕ в collector), тому
  ╕снування артефакт╕в не перев╕ря╓ться, ╕ вих╕дний JSON каже
  "artifact_existence":"not-checked" зам╕сть того, щоб мовчати. Семантичн╕
  перев╕рки - верс╕я схеми, безпека шлях╕в, дубл╕кати, наявн╕сть pass -
  виконуються в обох конф╕гурац╕ях.

  Охорона - явний деф╕н╕тив WSM_WASI, а не символ комп╕лятора: нативне
  збирання не зм╕ню╓ться, а р╕зниця видима у файл╕.
}
program wsm_profile;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, fpjson, jsonparser;

const
  SupportedSchema = 'wsm-profile-evidence/2';

type
  TStringArray = array of string;

var
  Problems: TStringArray;
  ProblemCount: Integer = 0;

procedure AddProblem(const Text: string);
begin
  SetLength(Problems, ProblemCount + 1);
  Problems[ProblemCount] := Text;
  Inc(ProblemCount);
end;

function Str(Obj: TJSONObject; const Key: string): string;
begin
  Result := '';
  if Obj.IndexOfName(Key) >= 0 then
    Result := Obj.Get(Key, '');
end;

function JsonEscape(const Value: string): string;
var
  I: Integer;
  C: Char;
begin
  Result := '';
  for I := 1 to Length(Value) do
  begin
    C := Value[I];
    case C of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #8: Result := Result + '\b';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #12: Result := Result + '\f';
      #13: Result := Result + '\r';
    else
      if C < #32 then
        Result := Result + '\u' + IntToHex(Ord(C), 4)
      else
        Result := Result + C;
    end;
  end;
end;

{ Absolute paths and `..' segments are rejected before any file is opened:
  a bundle that points outside itself is not a bundle, and following it would
  turn a data file into a filesystem instruction. }
function PathProblem(const RawPath, FieldName: string): string;
var
  Part: string;
  Rest: string;
begin
  Result := '';
  if RawPath = '' then
  begin
    Result := FieldName + ': empty path';
    Exit;
  end;
  if (RawPath[1] = '/') or (Copy(RawPath, 1, 3) = '..\') or (Copy(RawPath, 1, 3) = '../') then
  begin
    Result := FieldName + ': ' + RawPath + ' is not a safe relative path';
    Exit;
  end;
  Rest := RawPath;
  while Rest <> '' do
  begin
    Part := Rest;
    if Pos('/', Rest) > 0 then
    begin
      Part := Copy(Rest, 1, Pos('/', Rest) - 1);
      Rest := Copy(Rest, Pos('/', Rest) + 1, Length(Rest));
    end
    else
      Rest := '';
    if Part = '..' then
    begin
      Result := FieldName + ': ' + RawPath + ' escapes the bundle directory';
      Exit;
    end;
  end;
end;

function CheckBundle(const Document: TJSONObject; const ArtifactRoot: string): Boolean;
var
  Version: string;
  Source: TJSONObject;
  Artifacts, Functions: TJSONArray;
  I, J: Integer;
  Item: TJSONObject;
  Seen: TStringList;
  DeclaredPath, Issue: string;
  AnyPass: Boolean;
  {$ifdef WSM_WASI}
  { У WASI-збиранн╕ жодного файлу не в╕дкрива╓ться, тому шляху пакета нема╓ ╕
    FullPath не потр╕бен. }
  {$else}
  FullPath: string;
  {$endif}
begin
  Version := Str(Document, 'schema');
  if Version <> SupportedSchema then
  begin
    AddProblem('schema-version: ''' + Version + ''' is not ''' + SupportedSchema +
               '''; this reader does not upgrade an unknown bundle version');
    Exit(False);
  end;

  { Path safety first: the actionable reason is a filesystem one, not a shape one. }
  if Document.IndexOfName('profile_source') >= 0 then
    if Document.Find('profile_source') is TJSONObject then
    begin
      Source := TJSONObject(Document.Find('profile_source'));
      Issue := PathProblem(Str(Source, 'path'), 'profile_source');
      if Issue <> '' then
        AddProblem(Issue);
    end;

  Seen := TStringList.Create;
  try
    Seen.Sorted := True;
    Seen.Duplicates := dupIgnore;

    if Document.IndexOfName('artifacts') >= 0 then
      if Document.Find('artifacts') is TJSONArray then
      begin
        Artifacts := TJSONArray(Document.Find('artifacts'));
        for I := 0 to Artifacts.Count - 1 do
        begin
          if not (Artifacts.Items[I] is TJSONObject) then
            Continue;
          Item := TJSONObject(Artifacts.Items[I]);
          DeclaredPath := Str(Item, 'path');
          Issue := PathProblem(DeclaredPath, 'artifacts/' + IntToStr(I));
          if Issue <> '' then
          begin
            AddProblem(Issue);
            Continue;
          end;
          if Seen.IndexOf(DeclaredPath) >= 0 then
            AddProblem('duplicate artifact path ''' + DeclaredPath +
                       '''; each path must have exactly one manifest entry')
          else
            Seen.Add(DeclaredPath);

          {$ifdef WSM_WASI}
          { WASI-збирання не бачить дерева пакета: шляху до нього нема╓, а
            path_filestat_get заборонений в обох р╕внях. Тому ╕снування тут не
            перев╕ря╓ться - ╕ вих╕д каже про це прямо, бо мовчазний пропуск
            виглядав би як перев╕рка, що пройшла. }
          {$else}
          FullPath := IncludeTrailingPathDelimiter(ArtifactRoot) + DeclaredPath;
          if not FileExists(FullPath) then
            AddProblem('artifacts/' + IntToStr(I) + ': ' + DeclaredPath +
                       ' does not exist under the bundle directory');
          {$endif}
        end;
      end;
  finally
    Seen.Free;
  end;

  AnyPass := False;
  if Document.IndexOfName('verified_functions') >= 0 then
    if Document.Find('verified_functions') is TJSONArray then
    begin
      Functions := TJSONArray(Document.Find('verified_functions'));
      for J := 0 to Functions.Count - 1 do
      begin
        if not (Functions.Items[J] is TJSONObject) then
          Continue;
        Item := TJSONObject(Functions.Items[J]);
        if Str(Item, 'status') = 'pass' then
          AnyPass := True;
      end;
    end;

  if not AnyPass then
    AddProblem('no function passed: a bundle with only not-assessed entries is a ' +
               'hypothesis, not evidence');

  Result := ProblemCount = 0;
end;

var
  Text: TStringList;
  {$ifdef WSM_WASI}
  { У WASI-збиранн╕ пакет приходить на stdin, тому чита╓мо рядок за рядком. }
  Line: string;
  {$endif}
  Parser: TJSONParser;
  Root: TJSONObject;
  Ok: Boolean;
  I: Integer;
begin
  {$ifndef WSM_WASI}
  { Нативне збирання: р╕вно один аргумент - шлях пакета, як ╕ ран╕ше. У
    WASI-збиранн╕ аргумент╕в нема╓ взагал╕, тому й перев╕ряти нема чого.
    Порядок рядк╕в у нативн╕й г╕лц╕ збережено досл╕вно: перев╕рка сто╖ть до
    створення списку, як стояла. }
  if ParamCount <> 1 then
  begin
    WriteLn(StdErr, 'usage: wsm-profile EVIDENCE.json');
    Halt(2);
  end;
  {$endif}

  Text := TStringList.Create;
  try
    {$ifdef WSM_WASI}
    { WASI-збирання: р╕вень witness дозволя╓ fd_read, fd_write ╕ proc_exit, а
      args_get/args_sizes_get ╕ path_* в╕дклада╓. Тому argv тут не чита╓ться
      взагал╕ й жодного файлу не в╕дкрива╓ться: пакет доказ╕в приходить на
      stdin. Г╕лка argv, нав╕ть недосяжна, лишила б ╕мпорт args_get у модул╕. }
    while not EOF(Input) do
    begin
      ReadLn(Input, Line);
      Text.Add(Line);
    end;
    {$else}
    try
      Text.LoadFromFile(ParamStr(1));
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'wsm-profile: cannot read ', ParamStr(1), ': ', E.Message);
        Halt(3);
      end;
    end;
    {$endif}

    Parser := nil;
    try
      try
        Parser := TJSONParser.Create(Text.Text);
        if not (Parser.Parse is TJSONObject) then
        begin
          WriteLn(StdErr, 'wsm-profile: evidence is not a JSON object');
          Halt(4);
        end;
        Root := TJSONObject(Parser.Parse);
      except
        on E: Exception do
        begin
          WriteLn(StdErr, 'wsm-profile: evidence is not valid JSON: ', E.Message);
          Halt(4);
        end;
      end;

      {$ifdef WSM_WASI}
      { Кореня пакета нема╓: у WASI-збиранн╕ жодного шляху не чита╓ться. }
      Ok := CheckBundle(Root, '');
      {$else}
      Ok := CheckBundle(Root, ExtractFileDir(ExpandFileName(ParamStr(1))));
      {$endif}

      if Ok then
        Write('{"ok":true,"schema":"', SupportedSchema, '"')
      else
        Write('{"ok":false,"schema":"', SupportedSchema, '"');
      Write(',"digest_verification":"delegated"');
      {$ifdef WSM_WASI}
      { ╤снування артефакт╕в у WASI-збиранн╕ не перев╕рялося (див. CheckBundle).
        "Не перев╕рено" ╕ "перев╕рено" - р╕зн╕ твердження, тому вих╕д назива╓
        перше. У нативному збиранн╕ цього поля нема╓: там перев╕рка ╓. }
      Write(',"artifact_existence":"not-checked"');
      {$endif}
      Write(',"problems":[');
      for I := 0 to ProblemCount - 1 do
      begin
        if I > 0 then Write(',');
        Write('"', JsonEscape(Problems[I]), '"');
      end;
      WriteLn(']}');

      if not Ok then
        Halt(5);
    finally
      Parser.Free;
    end;
  finally
    Text.Free;
  end;
end.
