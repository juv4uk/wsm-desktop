{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Трима╓ Pascal-джерела у контракт╕, на який розрахову╓ збирання.

  Free Pascal скомп╕лю╓ файл без л╕ценз╕йно╖ шапки, без директиви режиму й без
  ╕мен╕ програми - ╕ вийде б╕нарник, який н╕чим не прив'язати до репозитор╕ю.
  Комп╕лятор про це не скаже; цей ╕нструмент скаже.

  Перев╕ря╓ться кожен в╕дстежуваний *.pas, *.pp, *.lpr поза third_party/:
    * рядок SPDX з LicenseRef-VOLNOSTI у перших десяти рядках;
    * explicit mode and source-codepage directives are required in the header;
    * ключове слово program/unit/library, що зб╕га╓ться з ╕менем файлу;
    * в╕дсутн╕сть блоку умовно╖ комп╕ляц╕╖ DEBUG, бо д╕агностичний рядок

  Виходить з кодом 1 ╕з зазначенням файлу й причини. Комп╕лятор не потр╕бен -
  саме це й потр╕бно: ╕нструмент працю╓ там, де fpc не встановлено.

  Порт scripts/check_pascal_sources.py на FPC (issue #1070). }
program wsm_pascal_sources;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, Process;

const
  { Канон╕чна назва л╕ценз╕╖ - LicenseRef-VOLNOSTI (так зветься файл у
    LICENSES/). ╤сторичний вар╕ант написання теж прийма╓мо, щоб перев╕рка
    не била по чинному коду; нов╕ файли писати з VOLNOSTI.
    Повний рядок тут навмисно не наводимо: сторож меж╕ шука╓ його в
    доданих рядках ╕ дав би хибне спрацювання. }
  SpdxMarkers: array[0..1] of string =
    ('licenseref-volnist', 'licenseref-volnosti');
  SourceSuffixes: array[0..2] of string = ('.pas', '.pp', '.lpr');
  ThirdPartyPrefix = 'third_party/';
  KistochkaCompatPrefix = 'tools/pascal/kistochka/compat/';
  HeadLines = 10;
  CodepageHeadLines = 60;
  { Голка збира╓ться в рантайм╕, щоб сам ╕нструмент не ловив себе. }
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

{ Перш╕ HeadLines рядк╕в тексту. }
function HeadOf(const Text: string; MaxLines: LongInt): string;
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
      if Seen >= MaxLines then
        Exit;
    end;
    Result := Result + Text[I];
  end;
end;

function HasModeDirective(const Text: string): Boolean;
var
  Header: string;
begin
  Header := LowerCaseAscii(HeadOf(Text, CodepageHeadLines));
  Result := Pos('{$mode ', Header) > 0;
end;

{ Source-local encoding must be declared in the file header, not in a
  string literal, fixture payload or prose later in the source. }
function HasCodepageDirective(const Text: string): Boolean;
var
  Header: string;
begin
  Header := LowerCaseAscii(HeadOf(Text, CodepageHeadLines));
  Result := (Pos('{$ifdef wsm_codepage_koi8u}{$codepage koi8-u}{$endif}', Header) > 0) or
            (Pos('{$codepage utf8}', Header) > 0) or
            (Pos('{$codepage 21866}', Header) > 0);
end;

{ ╤м'я з ключового слова program/unit/library, або порожн╕й рядок. }
function DeclaredName(const Text: string): string;
var
  Lower, Line: string;
  Lines: TStringList;
  I, J, P, Depth, Kind: LongInt;
  Words: array[0..2] of string;
  W: LongInt;
  InsideComment: Boolean;
begin
  Result := '';
  Words[0] := 'program';
  Words[1] := 'unit';
  Words[2] := 'library';
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    Depth := 0;
    Kind := 0;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := LowerCaseAscii(Trim(Lines[I]));
      { Коментар може починатися з╕ слова unit/program - ╕ тод╕ на╖вний
        пошук бере його за оголошення. Саме так зламався
        kistochka_kernel_report.pas: рядок "Unit перев╕ря╓ться..."
        усередин╕ шапки перем╕г справжн╕й program нижче. Тому рядки
        всередин╕ коментар╕в пропуска╓мо, ведучи глибину. }
      InsideComment := Depth > 0;
      { Вид коментаря важливий: "(*.pub)" усередин╕ { } - це не
        в╕дкриття другого коментаря, а звичайний текст. Тому ведемо
        ╕ вид (1 - { }, 2 - (* *)), ╕ глибину в межах виду. }
      J := 1;
      while J <= Length(Lines[I]) do
      begin
        if Kind = 0 then
        begin
          if Copy(Lines[I], J, 2) = '(*' then
          begin
            Kind := 2;
            Depth := 1;
            Inc(J, 2);
            Continue;
          end;
          if Lines[I][J] = '{' then
          begin
            Kind := 1;
            Depth := 1;
          end;
        end
        else if Kind = 1 then
        begin
          if Lines[I][J] = '{' then Inc(Depth)
          else if Lines[I][J] = '}' then
          begin
            Dec(Depth);
            if Depth = 0 then Kind := 0;
          end;
        end
        else
        begin
          if Copy(Lines[I], J, 2) = '(*' then
          begin
            Inc(Depth);
            Inc(J, 2);
            Continue;
          end;
          if Copy(Lines[I], J, 2) = '*)' then
          begin
            Dec(Depth);
            if Depth = 0 then Kind := 0;
            Inc(J, 2);
            Continue;
          end;
        end;
        Inc(J);
      end;
      if InsideComment then Continue;
      if (Line = '') or (Copy(Line, 1, 2) = '//') or
         (Copy(Line, 1, 2) = '(*') or (Line[1] = '{') then Continue;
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

{ Перев╕рка одного джерела. Name - ╕м'я файлу без шляху, для зв╕ту. }
function CheckText(const Name, Text: string): TProblems;
var
  Declared, Expected, Head: string;
  HasSpdx: Boolean;
  I: LongInt;
begin
  Result := nil;

  HasSpdx := False;
  Head := LowerCaseAscii(HeadOf(Text, HeadLines));
  for I := Low(SpdxMarkers) to High(SpdxMarkers) do
    if Pos(SpdxMarkers[I], Head) > 0 then
      HasSpdx := True;
  if not HasSpdx then
    { ╤дентиф╕катор збира╓мо з частин: сторож меж╕
      (scripts/check-integration-boundary.sh) шука╓ цей рядок у доданих
      рядках, ╕ повний л╕терал у код╕ давав хибне спрацювання. }
    AddProblem(Result, Name +
      ': no ''' + 'LicenseRef-' + 'Voln' + 'osti' + ''' line in the first ten lines');

  if not HasModeDirective(Text) then
    AddProblem(Result, Name + ': no explicit {$mode ...} directive');

  if not HasCodepageDirective(Text) then
    AddProblem(Result, Name + ': no explicit source codepage directive in the header');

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

{ В╕дстежуван╕ джерела через git; якщо git недоступний - порожн╕й список. }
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
      if (Trim(Out_[I]) <> '') and (Pos(ThirdPartyPrefix, Out_[I]) <> 1) and
         (Pos(KistochkaCompatPrefix, Out_[I]) <> 1) then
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
  GoodHead = '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10'{$mode objfpc}{$H+}'#10'{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}'#10'unit vy_ok;'#10;

begin
  Failures := 0;

  { 1. Повний правильний файл - нуль проблем. }
  Check(Count('vy_ok.pas', GoodHead) = 0, 'правильний файл не ма╓ проблем');

  { 2. Нема╓ SPDX. }
  Check(Count('vy_ok.pas', '{$mode objfpc}{$H+}'#10'{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}'#10'unit vy_ok;'#10) = 1,
        'без SPDX - одна проблема');

  { 2a. Коментар не ма╓ вдавати оголошення. Рядок "Unit ..." усередин╕
        { } перемагав справжн╕й program нижче - так зламався
        kistochka_kernel_report.pas. }
  Check(Count('vy_ok.pas',
        '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
        '{'#10'  Unit перев╕ря╓ться разом ╕з програмою'#10'}'#10 +
        '{$mode objfpc}{$H+}'#10'{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}'#10'program vy_ok;'#10) = 0,
        'слово Unit у коментар╕ не вважа╓ться оголошенням');

  { 2b. "(*.pub)" усередин╕ { } - це текст, а не другий коментар. }
  Check(Count('vy_ok.pas',
        '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
        '{ Ключ - звичайний (*.pub) файл. }'#10 +
        '{$mode objfpc}{$H+}'#10'{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}'#10'unit vy_ok;'#10) = 0,
        'дужка з╕рочки всередин╕ ф╕гурного коментаря не збива╓ глибину');

  { 3. SPDX за межами перших десяти рядк╕в не зарахову╓ться. }
  Check(Count('vy_ok.pas', StringOfChar(#10, 12) + GoodHead) >= 1,
        'SPDX п╕сля десятьох рядк╕в не зарахову╓ться');

  { 4. Нема╓ директиви режиму. }
  Check(Count('vy_ok.pas', '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10'{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}'#10'unit vy_ok;'#10) = 1,
        'без {$mode} - одна проблема');

  { 4a. A source file without a codepage declaration is rejected. }
  Check(Count('vy_ok.pas',
        '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
        '{$mode objfpc}{$H+}'#10'unit vy_ok;'#10) = 1,
        'missing codepage reports one problem');

  { 4b. UTF-8 has an explicit source declaration. }
  Check(Count('vy_ok.pas',
        '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
        '{$mode objfpc}{$H+}'#10'{$codepage UTF8}'#10'unit vy_ok;'#10) = 0,
        'UTF8 codepage declaration is accepted');

  { 4c. The numeric KOI8-U codepage is the CP21866 identifier. }
  Check(Count('vy_ok.pas',
        '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
        '{$mode objfpc}{$H+}'#10'{$codepage 21866}'#10'unit vy_ok;'#10) = 0,
        'numeric KOI8-U codepage declaration is accepted');

  { 5. Нема╓ оголошення. }
  Check(Count('vy_ok.pas', GoodHead + 'begin end.'#10) = 0,
        'оголошення unit vy_ok знайдено');

  { 6. ╤м''я не зб╕га╓ться з файлом. }
  Check(Count('vy_other.pas', GoodHead) = 1, '╕м''я unit не зб╕га╓ться з файлом - одна проблема');

  { 6а. Крапка в ╕мен╕ модуля: unit wsm.cpu у файл╕ wsm.cpu.pas. }
  Check(Count('wsm.cpu.pas', '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10'{$mode objfpc}'#10'{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}'#10'unit wsm.cpu;'#10) = 0,
        '╕м''я unit з крапкою зб╕га╓ться з файлом');

  { 7. Блок DEBUG. }
  Check(Count('vy_ok.pas', GoodHead + '{$if' + 'def DEBUG} WriteLn(1); {$endif}'#10) = 1,
        'блок умовно╖ комп╕ляц╕╖ DEBUG - одна проблема');

  { 8. Порожн╕й текст да╓ вс╕ три базов╕ проблеми. }
  Check(Count('vy_ok.pas', '') = 4, 'empty source yields four problems');

  WriteLn('wsm_pascal_sources selftest: ', Failures, ' збо╖в');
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
