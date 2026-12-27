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

  Дві конфігурації з одного дерева:
    * нативна - шлях пакета береться з argv[1] і читається LoadFromFile, а
      кожен оголошений артефакт мусить існувати під коренем пакета;
    * WASI    - пакет доказів приходить на stdin і жодного файлу не
      відкривається. Рівень witness спільного профілю дозволяє fd_read,
      fd_write і proc_exit, а args_get/args_sizes_get і path_* відкладає, тому
      гілка argv, навіть недосяжна, лишила б імпорт args_get у модулі.

  Наслідок WASI-збирання названо вголос, а не приховано: дерева пакета там
  немає (path_filestat_get заборонений і у witness, і в collector), тому
  існування артефактів не перевіряється, і вихідний JSON каже
  "artifact_existence":"not-checked" замість того, щоб мовчати. Семантичні
  перевірки - версія схеми, безпека шляхів, дублікати, наявність pass -
  виконуються в обох конфігураціях.

  Охорона - явний дефінітив WSM_WASI, а не символ компілятора: нативне
  збирання не змінюється, а різниця видима у файлі.
}
program wsm_profile;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, fpjson, jsonparser
{$IFDEF WSM_WASI}
  , fpwidestring
{$ELSE}
  , cwstring
{$ENDIF}
  , wsm_utf8_locale;

const
  SupportedSchema = 'wsm-profile-evidence/2';

type
  TStringArray = array of string;

var
  Problems: TStringArray;
  ProblemCount: LongInt = 0;

procedure AddProblem(const Text: string);
begin
  SetLength(Problems, ProblemCount + 1);
  Problems[ProblemCount] := Text;
  Inc(ProblemCount);
end;

function Str(Obj: TJSONObject; const Key: string): string;
begin
  Str := '';
  if Obj.IndexOfName(Key) >= 0 then
    Str := Obj.Get(Key, '');
end;

function JsonEscape(const Value: string): string;
var
  I: LongInt;
  C: Char;
begin
  JsonEscape := '';
  for I := 1 to Length(Value) do
  begin
    C := Value[I];
    case C of
      '"': JsonEscape := JsonEscape + '\"';
      '\': JsonEscape := JsonEscape + '\\';
      #8: JsonEscape := JsonEscape + '\b';
      #9: JsonEscape := JsonEscape + '\t';
      #10: JsonEscape := JsonEscape + '\n';
      #12: JsonEscape := JsonEscape + '\f';
      #13: JsonEscape := JsonEscape + '\r';
    else
      if C < #32 then
        JsonEscape := JsonEscape + '\u' + IntToHex(Ord(C), 4)
      else
        JsonEscape := JsonEscape + C;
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
  PathProblem := '';
  if RawPath = '' then
  begin
    PathProblem := FieldName + ': empty path';
    Exit;
  end;
  if (RawPath[1] = '/') or (Copy(RawPath, 1, 3) = '..\') or (Copy(RawPath, 1, 3) = '../') then
  begin
    PathProblem := FieldName + ': ' + RawPath + ' is not a safe relative path';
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
      PathProblem := FieldName + ': ' + RawPath + ' escapes the bundle directory';
      Exit;
    end;
  end;
end;

function CheckBundle(const Document: TJSONObject; const ArtifactRoot: string): Boolean;
var
  Version: string;
  Source: TJSONObject;
  Artifacts, Functions: TJSONArray;
  I, J: LongInt;
  Item: TJSONObject;
  Seen: TStringList;
  DeclaredPath, Issue: string;
  AnyPass: Boolean;
  {$ifdef WSM_WASI}
  { У WASI-збиранні жодного файлу не відкривається, тому шляху пакета немає і
    FullPath не потрібен. }
  {$else}
  FullPath: string;
  {$endif}
begin
  Version := Str(Document, 'schema');
  if Version <> SupportedSchema then
  begin
    AddProblem('schema-version: ''' + Version + ''' is not ''' + SupportedSchema +
               '''; this reader does not upgrade an unknown bundle version');
    begin
      CheckBundle := False;
      Exit;
    end;
  end;

  { Path safety first: the actionable reason is a filesystem one, not a shape one. }
  if Document.IndexOfName('profile_source') >= 0 then
    if (Document.Find('profile_source') <> nil) and
       (Document.Find('profile_source').JSONType = jtObject) then
    begin
      Source := TJSONObject(Document.Find('profile_source'));
      Issue := PathProblem(Str(Source, 'path'), 'profile_source');
      if Issue <> '' then
        AddProblem(Issue);
    end;

  Seen := TStringList.Create;
  Seen.Sorted := True;
  Seen.Duplicates := dupIgnore;

  if Document.IndexOfName('artifacts') >= 0 then
    if (Document.Find('artifacts') <> nil) and
       (Document.Find('artifacts').JSONType = jtArray) then
    begin
      Artifacts := TJSONArray(Document.Find('artifacts'));
      for I := 0 to Artifacts.Count - 1 do
      begin
        if ((Artifacts.Items[I] = nil) or (Artifacts.Items[I].JSONType <> jtObject)) then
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
        { WASI-збирання не бачить дерева пакета: шляху до нього немає, а
          path_filestat_get заборонений в обох рівнях. Тому існування тут не
          перевіряється - і вихід каже про це прямо, бо мовчазний пропуск
          виглядав би як перевірка, що пройшла. }
        {$else}
        FullPath := IncludeTrailingPathDelimiter(ArtifactRoot) + DeclaredPath;
        if not FileExists(FullPath) then
          AddProblem('artifacts/' + IntToStr(I) + ': ' + DeclaredPath +
                     ' does not exist under the bundle directory');
        {$endif}
      end;
    end;
  Seen.Free;

  AnyPass := False;
  if Document.IndexOfName('verified_functions') >= 0 then
    if (Document.Find('verified_functions') <> nil) and
       (Document.Find('verified_functions').JSONType = jtArray) then
    begin
      Functions := TJSONArray(Document.Find('verified_functions'));
      for J := 0 to Functions.Count - 1 do
      begin
        if ((Functions.Items[J] = nil) or (Functions.Items[J].JSONType <> jtObject)) then
          Continue;
        Item := TJSONObject(Functions.Items[J]);
        if Str(Item, 'status') = 'pass' then
          AnyPass := True;
      end;
    end;

  if not AnyPass then
    AddProblem('no function passed: a bundle with only not-assessed entries is a ' +
               'hypothesis, not evidence');

  CheckBundle := ProblemCount = 0;
end;

var
  Text: TStringList;
  {$ifdef WSM_WASI}
  { У WASI-збиранні пакет приходить на stdin, тому читаємо рядок за рядком. }
  Line: string;
  {$endif}
  Parser: TJSONParser;
  Root: TJSONObject;
  Ok: Boolean;
  I: LongInt;
begin
  {$ifndef WSM_WASI}
  { Нативне збирання: рівно один аргумент - шлях пакета, як і раніше. У
    WASI-збиранні аргументів немає взагалі, тому й перевіряти нема чого.
    Порядок рядків у нативній гілці збережено дослівно: перевірка стоїть до
    створення списку, як стояла. }
  if ParamCount <> 1 then
  begin
    WriteLn(StdErr, 'usage: wsm-profile EVIDENCE.json');
    Halt(2);
  end;
  {$endif}

  Text := TStringList.Create;
  {$ifdef WSM_WASI}
  { WASI-збирання: рівень witness дозволяє fd_read, fd_write і proc_exit, а
    args_get/args_sizes_get і path_* відкладає. Тому argv тут не читається
    взагалі й жодного файлу не відкривається: пакет доказів приходить на
    stdin. Гілка argv, навіть недосяжна, лишила б імпорт args_get у модулі. }
  while not EOF(Input) do
  begin
    ReadLn(Input, Line);
    Text.Add(Line);
  end;
  {$else}
  if not FileExists(ParamStr(1)) then
  begin
    WriteLn(StdErr, 'wsm-profile: cannot read ', ParamStr(1));
    Halt(3);
  end;
  Text.LoadFromFile(ParamStr(1));
  {$endif}

  Parser := TJSONParser.Create(Text.Text);
  if ((Parser.Parse = nil) or (Parser.Parse.JSONType <> jtObject)) then
  begin
    WriteLn(StdErr, 'wsm-profile: evidence is not a JSON object');
    Halt(4);
  end;
  Root := TJSONObject(Parser.Parse);

  {$ifdef WSM_WASI}
  { Кореня пакета немає: у WASI-збиранні жодного шляху не читається. }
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
  { Існування артефактів у WASI-збиранні не перевірялося (див. CheckBundle).
    "Не перевірено" і "перевірено" - різні твердження, тому вихід називає
    перше. У нативному збиранні цього поля немає: там перевірка є. }
  Write(',"artifact_existence":"not-checked"');
  {$endif}
  Write(',"problems":[');
  for I := 0 to ProblemCount - 1 do
  begin
    if I > 0 then Write(',');
    Write('"', JsonEscape(Problems[I]), '"');
  end;
  WriteLn(']}');

  Parser.Free;
  Text.Free;
  if not Ok then
    Halt(5);
end.
