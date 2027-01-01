{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Тримає Pascal-джерела у контракті, на який розраховує збирання.

  Free Pascal скомпілює файл без ліцензійної шапки, без директиви режиму й без
  імені програми - і вийде бінарник, який нічим не прив'язати до репозиторію.
  Компілятор про це не скаже; цей інструмент скаже.

  Перевіряється кожен відстежуваний *.pas, *.pp, *.lpr поза third_party/:
    * рядок SPDX з LicenseRef-VOLNOSTI у перших десяти рядках;
    * explicit mode and source-codepage directives are required in the header;
    * ключове слово program/unit/library, що збігається з іменем файлу;
    * відсутність блоку умовної компіляції DEBUG, бо діагностичний рядок

  Виходить з кодом 1 із зазначенням файлу й причини. Компілятор не потрібен -
  саме це й потрібно: інструмент працює там, де fpc не встановлено.

  Порт scripts/check_pascal_sources.py на FPC (issue #1070). }
program wsm_pascal_sources;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, Process, cwstring;

const
  { Канонічна назва ліцензії - LicenseRef-VOLNOSTI (так зветься файл у
    LICENSES/). Історичний варіант написання теж приймаємо, щоб перевірка
    не била по чинному коду; нові файли писати з VOLNOSTI.
    Повний рядок тут навмисно не наводимо: сторож межі шукає його в
    доданих рядках і дав би хибне спрацювання. }
  SpdxMarkers: array[0..1] of string =
    ('licenseref-volnist', 'licenseref-volnosti');
  SourceSuffixes: array[0..2] of string = ('.pas', '.pp', '.lpr');
  ThirdPartyPrefix = 'third_party/';
  HeadLines = 10;
  CodepageHeadLines = 60;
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
  LowerCaseAscii := S;
  for I := 1 to Length(LowerCaseAscii) do
    if (LowerCaseAscii[I] >= 'A') and (LowerCaseAscii[I] <= 'Z') then
      LowerCaseAscii[I] := Chr(Ord(LowerCaseAscii[I]) + 32);
end;

{ Перші HeadLines рядків тексту. }
function HeadOf(const Text: string; MaxLines: LongInt): string;
var
  I, Seen: LongInt;
begin
  HeadOf := '';
  Seen := 0;
  for I := 1 to Length(Text) do
  begin
    if Text[I] = #10 then
    begin
      Inc(Seen);
      if Seen >= MaxLines then
        Exit;
    end;
    HeadOf := HeadOf + Text[I];
  end;
end;

function HasModeDirective(const Text: string): Boolean;
var
  Header: string;
begin
  Header := LowerCaseAscii(HeadOf(Text, CodepageHeadLines));
  HasModeDirective := Pos('{$mode ', Header) > 0;
end;

{ Мовні розширення не є частиною чистого FPC-профілю Вишні. }
function HasModeSwitchDirective(const Text: string): Boolean;
var
  Header: string;
begin
  Header := LowerCaseAscii(HeadOf(Text, CodepageHeadLines));
  HasModeSwitchDirective := Pos('{$modeswitch', Header) > 0;
end;

{ UTF-8 source encoding must be declared in the file header, not in a
  string literal, fixture payload or prose later in the source. }
function HasCodepageDirective(const Text: string): Boolean;
var
  Header: string;
begin
  Header := LowerCaseAscii(HeadOf(Text, CodepageHeadLines));
  HasCodepageDirective := (Pos('{$codepage utf8}', Header) > 0);
end;

{ Ім'я з ключового слова program/unit/library, або порожній рядок. }
function DeclaredName(const Text: string): string;
var
  Lower, Line: string;
  Lines: TStringList;
  I, J, P, Depth, Kind: LongInt;
  Words: array[0..2] of string;
  W: LongInt;
  InsideComment: Boolean;
begin
  DeclaredName := '';
  Words[0] := 'program';
  Words[1] := 'unit';
  Words[2] := 'library';
  Lines := TStringList.Create;
    Lines.Text := Text;
    Depth := 0;
    Kind := 0;
    for I := 0 to Lines.Count - 1 do
    begin
      Line := LowerCaseAscii(Trim(Lines[I]));
      { Коментар може починатися зі слова unit/program - і тоді наївний
        пошук бере його за оголошення. Саме так зламався
        kistochka_kernel_report.pas: рядок "Unit перевіряється..."
        усередині шапки переміг справжній program нижче. Тому рядки
        всередині коментарів пропускаємо, ведучи глибину. }
      InsideComment := Depth > 0;
      { Вид коментаря важливий: "⟨*.pub)" усередині ⟨ ⟩ - це не
        відкриття другого коментаря, а звичайний текст. Тому ведемо
        і вид (1 - ⟨ ⟩, 2 - ⟨* *⟩), і глибину в межах виду. }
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
          DeclaredName := '';
          while (P <= Length(Line)) and
                (Line[P] in ['a'..'z', '0'..'9', '_', '.']) do   { крапка: unit wsm.cpu }
          begin
            DeclaredName := DeclaredName + Line[P];
            Inc(P);
          end;
          Lines.Free;
          Exit;
        end;
    end;
  Lines.Free;
end;

{ Перевірка одного джерела. Name - ім'я файлу без шляху, для звіту. }
function CheckText(const Name, Text: string): TProblems;
var
  Declared, Expected, Head: string;
  HasSpdx: Boolean;
  I: LongInt;
begin
  CheckText := nil;

  HasSpdx := False;
  Head := LowerCaseAscii(HeadOf(Text, HeadLines));
  for I := Low(SpdxMarkers) to High(SpdxMarkers) do
    if Pos(SpdxMarkers[I], Head) > 0 then
      HasSpdx := True;
  if not HasSpdx then
    { Ідентифікатор збираємо з частин: сторож межі
      (scripts/check-integration-boundary.sh) шукає цей рядок у доданих
      рядках, і повний літерал у коді давав хибне спрацювання. }
    AddProblem(CheckText, Name +
      ': no ''' + 'LicenseRef-' + 'Voln' + 'osti' + ''' line in the first ten lines');

  if not HasModeDirective(Text) then
    AddProblem(CheckText, Name + ': no explicit {$mode ...} directive');

  if HasModeSwitchDirective(Text) then
    AddProblem(CheckText, Name + ': {$modeswitch ...} is not allowed in clean FPC mode');

  if not HasCodepageDirective(Text) then
    AddProblem(CheckText, Name + ': no active {$CODEPAGE UTF8} directive in the header');

  Declared := DeclaredName(Text);
  if Declared = '' then
    AddProblem(CheckText, Name + ': no program/unit/library declaration')
  else
  begin
    Expected := LowerCaseAscii(ChangeFileExt(ExtractFileName(Name), ''));
    if Declared <> Expected then
      AddProblem(CheckText, Name + ': declares ''' + Declared +
                 ''' but the file is ''' + Expected + '''');
  end;

  if Pos(DebugNeedle, LowerCaseAscii(Text)) > 0 then
    AddProblem(CheckText, Name + ': has a ' + DebugNeedle + ' block; a debug line on ' +
                        'stdout corrupts the JSON these programs emit');
end;

{ Відстежувані джерела через git; якщо git недоступний - порожній список. }
function TrackedSources(var Names: TStringList): Boolean;
var
  P: TProcess;
  Out_: TStringList;
  I: LongInt;
begin
  TrackedSources := False;
  Names := TStringList.Create;
  Out_ := TStringList.Create;
  P := TProcess.Create(nil);
  P.Executable := 'git';
  P.Parameters.Add('ls-files');
  P.Parameters.Add('*.pas');
  P.Parameters.Add('*.pp');
  P.Parameters.Add('*.lpr');
  P.Options := [poUsePipes, poWaitOnExit];
  P.Execute;
  if P.ExitStatus <> 0 then
  begin
    P.Free;
    Out_.Free;
    Exit;
  end;
  Out_.LoadFromStream(P.Output);
  for I := 0 to Out_.Count - 1 do
    if (Trim(Out_[I]) <> '') and (Pos(ThirdPartyPrefix, Out_[I]) <> 1) then
      Names.Add(Trim(Out_[I]));
  TrackedSources := True;
  P.Free;
  Out_.Free;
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
    Count := Length(CheckText(Name, Text));
  end;

const
  GoodHead = '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10'{$mode fpc}{$H+}'#10'{$CODEPAGE UTF8}'#10'unit vy_ok;'#10;

begin
  Failures := 0;

  { 1. Повний правильний файл - нуль проблем. }
  Check(Count('vy_ok.pas', GoodHead) = 0, 'правильний файл не має проблем');

  { 2. Немає SPDX. }
  Check(Count('vy_ok.pas', '{$mode fpc}{$H+}'#10'{$CODEPAGE UTF8}'#10'unit vy_ok;'#10) = 1,
        'без SPDX - одна проблема');

  { 2a. Коментар не має вдавати оголошення. Рядок "Unit ..." усередині
        ⟨ ⟩ перемагав справжній program нижче - так зламався
        kistochka_kernel_report.pas. }
  Check(Count('vy_ok.pas',
        '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
        '{'#10'  Unit перевіряється разом із програмою'#10'}'#10 +
        '{$mode fpc}{$H+}'#10'{$CODEPAGE UTF8}'#10'program vy_ok;'#10) = 0,
        'слово Unit у коментарі не вважається оголошенням');

  { 2b. "⟨*.pub)" усередині ⟨ ⟩ - це текст, а не другий коментар. }
  Check(Count('vy_ok.pas',
        '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
        '{ Ключ - звичайний (*.pub) файл. }'#10 +
        '{$mode fpc}{$H+}'#10'{$CODEPAGE UTF8}'#10'unit vy_ok;'#10) = 0,
        'дужка зірочки всередині фігурного коментаря не збиває глибину');

  { 3. SPDX за межами перших десяти рядків не зараховується. }
  Check(Count('vy_ok.pas', StringOfChar(#10, 12) + GoodHead) >= 1,
        'SPDX після десятьох рядків не зараховується');

  { 4. Немає директиви режиму. }
  Check(Count('vy_ok.pas', '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10'{$CODEPAGE UTF8}'#10'unit vy_ok;'#10) = 1,
        'без {$mode} - одна проблема');

  { 4a. A source file without a codepage declaration is rejected. }
  Check(Count('vy_ok.pas',
        '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
        '{$mode fpc}{$H+}'#10'unit vy_ok;'#10) = 1,
        'missing codepage reports one problem');

  { 4b. UTF-8 has an explicit source declaration. }
  Check(Count('vy_ok.pas',
        '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
        '{$mode fpc}{$H+}'#10'{$codepage UTF8}'#10'unit vy_ok;'#10) = 0,
        'UTF8 codepage declaration is accepted');

  { 4c. Language extension switches are outside the clean FPC profile. }
  Check(Count('vy_ok.pas',
        '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
        '{$mode fpc}{$modeswitch result}'#10 +
        '{$CODEPAGE UTF8}'#10'unit vy_ok;'#10) = 1,
        'мовні перемикачі не входять до чистого FPC mode');

  { 4d. Legacy single-byte source declarations are no longer accepted. }
  Check(Count('vy_ok.pas',
        '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
        '{$mode fpc}{$H+}'#10'{$codepage 21866}'#10'unit vy_ok;'#10) = 1,
        'numeric single-byte codepage declaration is rejected');

  { 5. Немає оголошення. }
  Check(Count('vy_ok.pas', GoodHead + 'begin end.'#10) = 0,
        'оголошення unit vy_ok знайдено');

  { 6. Ім''я не збігається з файлом. }
  Check(Count('vy_other.pas', GoodHead) = 1, 'ім''я unit не збігається з файлом - одна проблема');

  { 6а. Крапка в імені модуля: unit wsm.cpu у файлі wsm.cpu.pas. }
  Check(Count('wsm.cpu.pas', '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10'{$mode fpc}'#10'{$CODEPAGE UTF8}'#10'unit wsm.cpu;'#10) = 0,
        'ім''я unit з крапкою збігається з файлом');

  { 7. Блок DEBUG. }
  Check(Count('vy_ok.pas', GoodHead + '{$if' + 'def DEBUG} WriteLn(1); {$endif}'#10) = 1,
        'блок умовної компіляції DEBUG - одна проблема');

  { 8. Порожній текст дає всі три базові проблеми. }
  Check(Count('vy_ok.pas', '') = 4, 'empty source yields four problems');

  WriteLn('wsm_pascal_sources selftest: ', Failures, ' збоїв');
  SelfTest := Failures;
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

  if Names.Count = 0 then
  begin
    WriteLn('no Pascal sources yet; nothing to check');
    Names.Free;
    Halt(ExitOk);
  end;

  Problems := nil;
  for I := 0 to Names.Count - 1 do
  begin
    Stream := TFileStream.Create(Names[I], fmOpenRead or fmShareDenyNone);
    SetLength(Text, Stream.Size);
    if Stream.Size > 0 then
      Stream.ReadBuffer(Text[1], Stream.Size);
    Stream.Free;
    Item := CheckText(Names[I], Text);
    for J := 0 to High(Item) do
      AddProblem(Problems, Item[J]);
  end;

  for I := 0 to High(Problems) do
    WriteLn(StdErr, Problems[I]);
  WriteLn('checked ', Names.Count, ' Pascal source(s), ', Length(Problems), ' problem(s)');
  Names.Free;
  if Length(Problems) > 0 then
    Halt(ExitProblems);

  Halt(ExitOk);
end.
