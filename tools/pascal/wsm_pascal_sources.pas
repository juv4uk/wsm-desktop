{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Тримає Pascal-джерела у контракті, на який розраховує збирання.

  Free Pascal скомпілює файл без ліцензійної шапки, без директиви режиму й без
  імені програми — і вийде бінарник, який нічим не прив'язати до репозиторію.
  Компілятор про це не скаже; цей інструмент скаже.

  Перевіряється кожен відстежуваний *.pas, *.pp, *.lpr поза third_party/:
    * рядок SPDX з LicenseRef-VOLNOSTI у перших десяти рядках;
    * явна директива {$mode ...};
    * ключове слово program/unit/library, що збігається з іменем файлу;
    * відсутність блоку умовної компіляції DEBUG, бо діагностичний рядок

  Виходить з кодом 1 із зазначенням файлу й причини. Компілятор не потрібен —
  саме це й потрібно: інструмент працює там, де fpc не встановлено.

  Порт scripts/check_pascal_sources.py на FPC (issue #1070). }
program wsm_pascal_sources;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, Process;

const
  { Єдиний чинний ідентифікатор за AGENTS.md та політикою репозиторію.
    LicenseRef-Volnist — застарілий міграційний напис і не приймається. }
  SpdxMarkers: array[0..0] of string =
    ('licenseref-volnosti');
  SourceSuffixes: array[0..2] of string = ('.pas', '.pp', '.lpr');
  ThirdPartyPrefix = 'third_party/';
  HeadLines = 10;
  { Голка збирається в рантаймі, щоб сам інструмент не ловив себе. }
  DebugNeedle = '{$if' + 'def debug}';
  ExitProblems = 1;
  ExitOk = 0;

type
  TProblems = array of string;

procedure AddProblem(var List: TProblems; const Text: string);
begin
  SetLength(List, Length(List) + 1);
  List[High(List)] := Text;
end;

function LowerCaseAscii(const S: string): string;
var
  I: LongInt;
begin
  Result := S;
  for I := 1 to Length(Result) do
    if (Result[I] >= 'A') and (Result[I] <= 'Z') then
      Result[I] := Chr(Ord(Result[I]) + 32);
end;

{ Перші HeadLines рядків тексту. }
function HeadOf(const Text: string): string;
var
  I, Seen: LongInt;
begin
  Result := '';
  Seen := 0;
  for I := 1 to Length(Text) do
  begin
    if Text[I] = #10 then
    begin
      Inc(Seen);
      if Seen >= HeadLines then
        Exit;
    end;
    Result := Result + Text[I];
  end;
end;

function HasModeDirective(const Text: string): Boolean;
begin
  Result := Pos('{$mode ', LowerCaseAscii(Text)) > 0;
end;

{ Ім'я з ключового слова program/unit/library, або порожній рядок. }
function DeclaredName(const Text: string): string;
var
  Lower, Line: string;
  Lines: TStringList;
  I, P: LongInt;
  Words: array[0..2] of string;
  W: LongInt;
begin
  Result := '';
  Words[0] := 'program';
  Words[1] := 'unit';
  Words[2] := 'library';
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := LowerCaseAscii(Trim(Lines[I]));
      for W := 0 to 2 do
        if Pos(Words[W] + ' ', Line) = 1 then
        begin
          P := Length(Words[W]) + 2;
          while (P <= Length(Line)) and (Line[P] = ' ') do
            Inc(P);
          Result := '';
          while (P <= Length(Line)) and
                (Line[P] in ['a'..'z', '0'..'9', '_', '.']) do   { крапка: unit wsm.cpu }
          begin
            Result := Result + Line[P];
            Inc(P);
          end;
          Exit;
        end;
    end;
  finally
    Lines.Free;
  end;
end;

{ Перевірка одного джерела. Name — ім'я файлу без шляху, для звіту. }
function CheckText(const Name, Text: string): TProblems;
var
  Declared, Expected, Head: string;
  HasSpdx: Boolean;
  I: LongInt;
begin
  Result := nil;

  HasSpdx := False;
  Head := LowerCaseAscii(HeadOf(Text));
  for I := Low(SpdxMarkers) to High(SpdxMarkers) do
    if Pos(SpdxMarkers[I], Head) > 0 then
      HasSpdx := True;
  if not HasSpdx then
    AddProblem(Result, Name +
      ': no ''LicenseRef-VOLNOSTI'' line in the first ten lines');

  if not HasModeDirective(Text) then
    AddProblem(Result, Name + ': no explicit {$mode ...} directive');

  Declared := DeclaredName(Text);
  if Declared = '' then
    AddProblem(Result, Name + ': no program/unit/library declaration')
  else
  begin
    Expected := LowerCaseAscii(ChangeFileExt(ExtractFileName(Name), ''));
    if Declared <> Expected then
      AddProblem(Result, Name + ': declares ''' + Declared +
                 ''' but the file is ''' + Expected + '''');
  end;

  if Pos(DebugNeedle, LowerCaseAscii(Text)) > 0 then
    AddProblem(Result, Name + ': has a ' + DebugNeedle + ' block; a debug line on ' +
                        'stdout corrupts the JSON these programs emit');
end;

{ Відстежувані джерела через git; якщо git недоступний — порожній список. }
function TrackedSources(out Names: TStringList): Boolean;
var
  P: TProcess;
  Out_: TStringList;
  I: LongInt;
begin
  Result := False;
  Names := TStringList.Create;
  Out_ := TStringList.Create;
  P := TProcess.Create(nil);
  try
    P.Executable := 'git';
    P.Parameters.Add('ls-files');
    P.Parameters.Add('*.pas');
    P.Parameters.Add('*.pp');
    P.Parameters.Add('*.lpr');
    P.Options := [poUsePipes, poWaitOnExit];
    try
      P.Execute;
    except
      Exit;
    end;
    if P.ExitStatus <> 0 then
      Exit;
    Out_.LoadFromStream(P.Output);
    for I := 0 to Out_.Count - 1 do
      if (Trim(Out_[I]) <> '') and (Pos(ThirdPartyPrefix, Out_[I]) <> 1) then
        Names.Add(Trim(Out_[I]));
    Result := True;
  finally
    P.Free;
    Out_.Free;
  end;
end;

function SelfTest: LongInt;
var
  Failures: LongInt;

  procedure Check(const Cond: Boolean; const What: string);
  begin
    if not Cond then
    begin
      Inc(Failures);
      WriteLn('FAIL ', What);
    end;
  end;

  function Count(const Name, Text: string): LongInt;
  begin
    Result := Length(CheckText(Name, Text));
  end;

const
  GoodHead = '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10'{$mode objfpc}{$H+}'#10'unit vy_ok;'#10;

begin
  Failures := 0;

  { 1. Повний правильний файл — нуль проблем. }
  Check(Count('vy_ok.pas', GoodHead) = 0, 'правильний файл не має проблем');

  { Старий міграційний маркер більше не є чинним ідентифікатором. }
  Check(Count('vy_ok.pas',
    '{ SPDX-License-Identifier: LicenseRef-Volnist }'#10'{$mode objfpc}'#10'unit vy_ok;'#10) = 1,
    'застарілий LicenseRef-Volnist відхиляється');

  { Підкреслення в Pascal-імені мусить збігатися з basename джерела. }
  Check(Count('initialized_variables.pas',
    '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10'{$mode objfpc}'#10'program initialized_variables;'#10) = 0,
    'program identifier з підкресленням збігається з іменем файла');

  { 2. Немає SPDX. }
  Check(Count('vy_ok.pas', '{$mode objfpc}{$H+}'#10'unit vy_ok;'#10) = 1,
        'без SPDX — одна проблема');

  { 3. SPDX за межами перших десяти рядків не зараховується. }
  Check(Count('vy_ok.pas', StringOfChar(#10, 12) + GoodHead) >= 1,
        'SPDX після десятьох рядків не зараховується');

  { 4. Немає директиви режиму. }
  Check(Count('vy_ok.pas', '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10'unit vy_ok;'#10) = 1,
        'без {$mode} — одна проблема');

  { 5. Немає оголошення. }
  Check(Count('vy_ok.pas', GoodHead + 'begin end.'#10) = 0,
        'оголошення unit vy_ok знайдено');

  { 6. Ім''я не збігається з файлом. }
  Check(Count('vy_other.pas', GoodHead) = 1, 'ім''я unit не збігається з файлом — одна проблема');

  { 6а. Крапка в імені модуля: unit wsm.cpu у файлі wsm.cpu.pas. }
  Check(Count('wsm.cpu.pas', '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10'{$mode objfpc}'#10'unit wsm.cpu;'#10) = 0,
        'ім''я unit з крапкою збігається з файлом');

  { 7. Блок DEBUG. }
  Check(Count('vy_ok.pas', GoodHead + '{$if' + 'def DEBUG} WriteLn(1); {$endif}'#10) = 1,
        'блок умовної компіляції DEBUG — одна проблема');

  { 8. Порожній текст дає всі три базові проблеми. }
  Check(Count('vy_ok.pas', '') = 3, 'порожній файл — три проблеми');

  WriteLn('wsm_pascal_sources selftest: ', Failures, ' збоїв');
  Result := Failures;
end;

var
  Names: TStringList;
  Text: string;
  Stream: TFileStream;
  Problems: TProblems;
  I, J: LongInt;
  Item: TProblems;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(SelfTest);

  if not TrackedSources(Names) then
  begin
    WriteLn(StdErr, 'wsm-pascal-sources: cannot list tracked sources (git unavailable)');
    Halt(2);
  end;

  try
    if Names.Count = 0 then
    begin
      WriteLn('no Pascal sources yet; nothing to check');
      Halt(ExitOk);
    end;

    Problems := nil;
    for I := 0 to Names.Count - 1 do
    begin
      Stream := TFileStream.Create(Names[I], fmOpenRead or fmShareDenyNone);
      try
        SetLength(Text, Stream.Size);
        if Stream.Size > 0 then
          Stream.ReadBuffer(Text[1], Stream.Size);
      finally
        Stream.Free;
      end;
      Item := CheckText(Names[I], Text);
      for J := 0 to High(Item) do
        AddProblem(Problems, Item[J]);
    end;

    for I := 0 to High(Problems) do
      WriteLn(StdErr, Problems[I]);
    WriteLn('checked ', Names.Count, ' Pascal source(s), ', Length(Problems), ' problem(s)');
    if Length(Problems) > 0 then
      Halt(ExitProblems);
  finally
    Names.Free;
  end;

  Halt(ExitOk);
end.
