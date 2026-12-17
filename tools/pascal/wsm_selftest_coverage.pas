{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вартовий: кожен ui/*_selftest.lpr мусить бути досяжним із CI.

  Навіщо. Самотести реєструються у двох місцях — Makefile і
  .github/workflows/ui-core.yml — і вони розходяться. Тести, які
  лежать у Makefile, але не запускаються workflow, мають бути видимі.

  Тест вважається підключеним, якщо у workflow згадано його базове
  ім'я або ім'я файлу. Для ui/tests також приймається загальний glob
  ui/tests/vy_*_selftest.lpr, але лише коли цикл і компілює кожен "$t",
  і запускає зібраний "$name" через timeout.

  Використання: wsm-selftest-coverage [--selftest] }

program wsm_selftest_coverage;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes;

const
  TestDirs: array[0..2] of string = ('ui/tests', 'ui/src', 'ui/tools');
  Suffix = '_selftest.lpr';
  Workflow = '.github/workflows/ui-core.yml';

function ReadAll(const Path: string): string;
var
  S: TFileStream;
  Raw: RawByteString;
begin
  Result := '';
  if not FileExists(Path) then
    Exit;
  S := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Raw, S.Size);
    if S.Size > 0 then
      S.ReadBuffer(Raw[1], S.Size);
  finally
    S.Free;
  end;
  Result := string(Raw);
end;

{ Міняє підкреслення на дефіс: vy_seed -> vy-seed. }
{ Пошук підрядка з позиції. Своє, щоб не тягнути StrUtils заради
  одного виклику. }
function FindFrom(const Sub, S: string; Start: LongInt): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  if Start < 1 then Start := 1;
  for I := Start to Length(S) - Length(Sub) + 1 do
    if Copy(S, I, Length(Sub)) = Sub then Exit(I);
end;

{ Зворотний бік: імена у списку workflow, для яких тесту НЕМАЄ.
  Прямий бік (тест без підключення) ловився й раніше, а зворотний — ні.
  Через це vy_actions_system висів у списку, не маючи жодного тесту. }
function NamesWithoutTests(const Wf: string; out List: string): LongInt;
var
  P, Q, I: LongInt;
  Blk, Name: string;
  Found: Boolean;
  D: LongInt;
  Info: TSearchRec;
begin
  Result := 0;
  List := '';
  P := Pos('for t in', Wf);
  while P > 0 do
  begin
    Q := FindFrom(';', Wf, P);
    if Q = 0 then Break;
    Blk := Copy(Wf, P + 8, Q - P - 8);
    I := 1;
    while I <= Length(Blk) do
    begin
      while (I <= Length(Blk)) and (Blk[I] in [' ', #10, #13, '\', #9]) do Inc(I);
      Name := '';
      while (I <= Length(Blk)) and not (Blk[I] in [' ', #10, #13, '\', #9]) do
      begin
        Name := Name + Blk[I];
        Inc(I);
      end;
      if (Name <> '') and (Pos('*', Name) = 0) then
      begin
        Found := False;
        for D := Low(TestDirs) to High(TestDirs) do
        begin
          if FileExists(TestDirs[D] + '/' + Name + '_selftest.lpr') then
            Found := True;
        end;
        if not Found then
        begin
          WriteLn('  У СПИСКУ БЕЗ ТЕСТУ: ', Name);
          List := List + ' ' + Name;
          Inc(Result);
        end;
      end;
    end;
    P := FindFrom('for t in', Wf, Q);
  end;
end;

function Dashed(const S: string): string;
var
  i: LongInt;
begin
  Result := S;
  for i := 1 to Length(Result) do
    if Result[i] = '_' then
      Result[i] := '-';
end;

function LeadingSpaces(const S: string): LongInt;
begin
  Result := 0;
  while (Result < Length(S)) and (S[Result + 1] = ' ') do
    Inc(Result);
end;

function IsShellComment(const S: string): Boolean;
begin
  Result := (Length(S) > 0) and (S[1] = '#');
end;

{ Перевіряємо командні рядки, а не коментарі або випадкові збіги тексту. }
function HasShellLine(const Block, Prefix, RequiredFragment: string): Boolean;
var
  LineAt, LineEnd: LongInt;
  LineText: string;
begin
  Result := False;
  LineAt := 1;
  while LineAt <= Length(Block) do
  begin
    LineEnd := LineAt;
    while LineEnd <= Length(Block) do
    begin
      if Block[LineEnd] = #10 then
        Break;
      Inc(LineEnd);
    end;

    LineText := Trim(Copy(Block, LineAt, LineEnd - LineAt));
    if not IsShellComment(LineText) and
       (Copy(LineText, 1, Length(Prefix)) = Prefix) and
       ((RequiredFragment = '') or (Pos(RequiredFragment, LineText) > 0)) then
      Exit(True);

    if LineEnd > Length(Block) then
      Break;
    LineAt := LineEnd + 1;
  end;
end;

{ Один активний shell-цикл має містити і компіляцію, і запуск того самого $name. }
function RunBlockCoversVyTestGlob(const RunBlock: string): Boolean;
const
  LoopStart = 'for t in ui/tests/vy_*_selftest.lpr; do';
var
  LineAt, LineEnd, LoopBodyAt, LoopEnd: LongInt;
  LineText, LoopBody: string;
begin
  Result := False;
  LineAt := 1;
  LoopBodyAt := 0;
  LoopEnd := 0;

  while LineAt <= Length(RunBlock) do
  begin
    LineEnd := LineAt;
    while LineEnd <= Length(RunBlock) do
    begin
      if RunBlock[LineEnd] = #10 then
        Break;
      Inc(LineEnd);
    end;

    LineText := Trim(Copy(RunBlock, LineAt, LineEnd - LineAt));
    if not IsShellComment(LineText) and (LineText = LoopStart) then
    begin
      LoopBodyAt := LineEnd + 1;
      Break;
    end;

    if LineEnd > Length(RunBlock) then
      Break;
    LineAt := LineEnd + 1;
  end;

  if LoopBodyAt = 0 then
    Exit;

  LineAt := LoopBodyAt;
  while LineAt <= Length(RunBlock) do
  begin
    LineEnd := LineAt;
    while LineEnd <= Length(RunBlock) do
    begin
      if RunBlock[LineEnd] = #10 then
        Break;
      Inc(LineEnd);
    end;

    LineText := Trim(Copy(RunBlock, LineAt, LineEnd - LineAt));
    if not IsShellComment(LineText) and (LineText = 'done') then
    begin
      LoopEnd := LineAt;
      Break;
    end;

    if LineEnd > Length(RunBlock) then
      Break;
    LineAt := LineEnd + 1;
  end;

  if LoopEnd = 0 then
    Exit;

  LoopBody := Copy(RunBlock, LoopBodyAt, LoopEnd - LoopBodyAt);
  Result :=
    HasShellLine(LoopBody, 'name=$(basename "$t" .lpr)', '') and
    HasShellLine(LoopBody, 'if ! fpc -Mobjfpc',
      '-o"ui/build/all/$name" "$t"') and
    HasShellLine(LoopBody, 'if ! timeout 60 "ui/build/all/$name"',
      'timeout 60 "ui/build/all/$name"');
end;

{ Вартовий приймає лише доказ з одного YAML run: | блоку.
  Коментарі, інші кроки та сусідні run-блоки не можуть скласти хибний доказ. }
function WorkflowCoversVyTestGlob(const WorkflowText: string): Boolean;
var
  LineAt, LineEnd, RunIndent: LongInt;
  RawLine, LineText, RunBlock: string;
begin
  Result := False;
  LineAt := 1;
  while LineAt <= Length(WorkflowText) do
  begin
    LineEnd := LineAt;
    while LineEnd <= Length(WorkflowText) do
    begin
      if WorkflowText[LineEnd] = #10 then
        Break;
      Inc(LineEnd);
    end;

    RawLine := Copy(WorkflowText, LineAt, LineEnd - LineAt);
    LineText := Trim(RawLine);
    if LineText = 'run: |' then
    begin
      RunIndent := LeadingSpaces(RawLine);
      RunBlock := '';

      if LineEnd > Length(WorkflowText) then
        Exit(False);
      LineAt := LineEnd + 1;

      while LineAt <= Length(WorkflowText) do
      begin
        LineEnd := LineAt;
        while LineEnd <= Length(WorkflowText) do
        begin
          if WorkflowText[LineEnd] = #10 then
            Break;
          Inc(LineEnd);
        end;

        RawLine := Copy(WorkflowText, LineAt, LineEnd - LineAt);
        LineText := Trim(RawLine);
        if LineText <> '' then
        begin
          if LeadingSpaces(RawLine) <= RunIndent then
            Break;
          RunBlock := RunBlock + LineText + LineEnding;
        end
        else
          RunBlock := RunBlock + LineEnding;

        if LineEnd > Length(WorkflowText) then
        begin
          LineAt := Length(WorkflowText) + 1;
          Break;
        end;
        LineAt := LineEnd + 1;
      end;

      if RunBlockCoversVyTestGlob(RunBlock) then
        Exit(True);
      { На dedent LineAt вказує на наступний YAML-рядок поза цим run-блоком. }
      Continue;
    end;

    if LineEnd > Length(WorkflowText) then
      Break;
    LineAt := LineEnd + 1;
  end;
end;



{ Активні команди workflow: path-фільтри й коментарі не є доказом запуску. }
function ExtractWorkflowCommands(const WorkflowText: string): string;
var
  LineAt, LineEnd, RunIndent: LongInt;
  RawLine, LineText, Tail: string;
begin
  Result := '';
  LineAt := 1;
  while LineAt <= Length(WorkflowText) do
  begin
    LineEnd := LineAt;
    while LineEnd <= Length(WorkflowText) do
    begin
      if WorkflowText[LineEnd] = #10 then Break;
      Inc(LineEnd);
    end;
    RawLine := Copy(WorkflowText, LineAt, LineEnd - LineAt);
    LineText := Trim(RawLine);
    if Copy(LineText, 1, 4) = 'run:' then
    begin
      RunIndent := LeadingSpaces(RawLine);
      Tail := Trim(Copy(LineText, 5, Length(LineText)));
      if Tail = '|' then
      begin
        if LineEnd > Length(WorkflowText) then Exit;
        LineAt := LineEnd + 1;
        while LineAt <= Length(WorkflowText) do
        begin
          LineEnd := LineAt;
          while LineEnd <= Length(WorkflowText) do
          begin
            if WorkflowText[LineEnd] = #10 then Break;
            Inc(LineEnd);
          end;
          RawLine := Copy(WorkflowText, LineAt, LineEnd - LineAt);
          LineText := Trim(RawLine);
          if LineText <> '' then
          begin
            if LeadingSpaces(RawLine) <= RunIndent then Break;
            if not IsShellComment(LineText) then
              Result := Result + LineText + LineEnding;
          end;
          if LineEnd > Length(WorkflowText) then
          begin
            LineAt := Length(WorkflowText) + 1;
            Break;
          end;
          LineAt := LineEnd + 1;
        end;
        Continue;
      end;
      if (Tail <> '') and (Tail <> '>') and not IsShellComment(Tail) then
        Result := Result + Tail + LineEnding;
    end;
    if LineEnd > Length(WorkflowText) then Break;
    LineAt := LineEnd + 1;
  end;
end;

function CommandLines(const Source: string): string;
var
  LineAt, LineEnd: LongInt;
  LineText: string;
begin
  Result := '';
  LineAt := 1;
  while LineAt <= Length(Source) do
  begin
    LineEnd := LineAt;
    while LineEnd <= Length(Source) do
    begin
      if Source[LineEnd] = #10 then Break;
      Inc(LineEnd);
    end;
    LineText := Trim(Copy(Source, LineAt, LineEnd - LineAt));
    if (LineText <> '') and not IsShellComment(LineText) then
      Result := Result + LineText + LineEnding;
    if LineEnd > Length(Source) then Break;
    LineAt := LineEnd + 1;
  end;
end;

function ReadRunnerCorpus: string;
const
  Makefiles: array[0..2] of string =
    ('Makefile', 'ui/Makefile', 'tools/pascal/Makefile');
  ScriptDirs: array[0..1] of string = ('tests', 'scripts');
var
  Info: TSearchRec;
  rc, I: LongInt;
  WorkflowCommands, Path: string;
begin
  WorkflowCommands := '';
  rc := FindFirst('.github/workflows/*.yml', faAnyFile, Info);
  try
    while rc = 0 do
    begin
      Path := '.github/workflows/' + Info.Name;
      WorkflowCommands := WorkflowCommands +
        ExtractWorkflowCommands(ReadAll(Path)) + LineEnding;
      rc := FindNext(Info);
    end;
  finally
    FindClose(Info);
  end;

  Result := WorkflowCommands;
  for I := Low(Makefiles) to High(Makefiles) do
    Result := Result + CommandLines(ReadAll(Makefiles[I])) + LineEnding;

  for I := Low(ScriptDirs) to High(ScriptDirs) do
  begin
    rc := FindFirst(ScriptDirs[I] + '/*.sh', faAnyFile, Info);
    try
      while rc = 0 do
      begin
        Path := ScriptDirs[I] + '/' + Info.Name;
        if Pos(Path, WorkflowCommands) > 0 then
          Result := Result + CommandLines(ReadAll(Path)) + LineEnding;
        rc := FindNext(Info);
      end;
    finally
      FindClose(Info);
    end;
  end;
end;

function HasRunnerEvidence(const FileName, Base, RunnerText: string): Boolean;
begin
  Result := (Pos(FileName, RunnerText) > 0) and
    ((Pos(Base, RunnerText) > 0) or (Pos(Dashed(Base), RunnerText) > 0));
end;

procedure RunSelfTest;
const
  ValidLoop =
    'run: |' + LineEnding +
    '  for t in ui/tests/vy_*_selftest.lpr; do' + LineEnding +
    '    name=$(basename "$t" .lpr)' + LineEnding +
    '    if ! fpc -Mobjfpc -o"ui/build/all/$name" "$t"; then' + LineEnding +
    '      exit 1' + LineEnding +
    '    fi' + LineEnding +
    '    if ! timeout 60 "ui/build/all/$name" --selftest; then' + LineEnding +
    '      exit 1' + LineEnding +
    '    fi' + LineEnding +
    '  done' + LineEnding;
  CompileOnlyLoop =
    'run: |' + LineEnding +
    '  for t in ui/tests/vy_*_selftest.lpr; do' + LineEnding +
    '    name=$(basename "$t" .lpr)' + LineEnding +
    '    if ! fpc -Mobjfpc -o"ui/build/all/$name" "$t"; then' + LineEnding +
    '      exit 1' + LineEnding +
    '    fi' + LineEnding +
    '  done' + LineEnding;
  SplitLoop =
    'run: |' + LineEnding +
    '  for t in ui/tests/vy_*_selftest.lpr; do' + LineEnding +
    '    name=$(basename "$t" .lpr)' + LineEnding +
    '    if ! fpc -Mobjfpc -o"ui/build/all/$name" "$t"; then' + LineEnding +
    '      exit 1' + LineEnding +
    '    fi' + LineEnding +
    '  done' + LineEnding +
    '  timeout 60 "ui/build/all/$name" --selftest' + LineEnding;
  CommentOnlyLoop =
    'run: |' + LineEnding +
    '  for t in ui/tests/vy_*_selftest.lpr; do' + LineEnding +
    '    name=$(basename "$t" .lpr)' + LineEnding +
    '    # if ! fpc -Mobjfpc -o"ui/build/all/$name" "$t"; then' + LineEnding +
    '    # if ! timeout 60 "ui/build/all/$name" --selftest; then' + LineEnding +
    '  done' + LineEnding;
  CommentedHeader =
    'run: |' + LineEnding +
    '  # for t in ui/tests/vy_*_selftest.lpr; do' + LineEnding +
    '  if ! fpc -Mobjfpc -o"ui/build/all/$name" "$t"; then' + LineEnding +
    '  if ! timeout 60 "ui/build/all/$name" --selftest' + LineEnding +
    '  done' + LineEnding;
  SplitRunBlocks =
    'run: |' + LineEnding +
    '  for t in ui/tests/vy_*_selftest.lpr; do' + LineEnding +
    '    name=$(basename "$t" .lpr)' + LineEnding +
    '    if ! fpc -Mobjfpc -o"ui/build/all/$name" "$t"; then' + LineEnding +
    '    fi' + LineEnding +
    '  done' + LineEnding +
    'run: |' + LineEnding +
    '  if ! timeout 60 "ui/build/all/$name" --selftest; then' + LineEnding;


  WorkflowFixture =
    '  paths:' + LineEnding +
    '    - ui/tests/vy_fake_selftest.lpr' + LineEnding +
    '  run: |' + LineEnding +
    '    # ui/tests/vy_comment_selftest.lpr' + LineEnding +
    '    fpc -Mobjfpc -o"ui/build/vy-probe-selftest" ui/tests/vy_probe_selftest.lpr' + LineEnding +
    '    ui/build/vy-probe-selftest --selftest' + LineEnding;
  ScriptFixture =
    '# "$HOST_TEST" is not an invocation' + LineEnding +
    'HOST_TEST="$ROOT/ui/build/vy-packages-host-selftest"' + LineEnding +
    '"$HOST_TEST" --selftest' + LineEnding;
var
  ActiveCommands, ScriptCommands: string;
begin
  if not WorkflowCoversVyTestGlob(ValidLoop) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL valid compile+run glob not accepted');
    Halt(1);
  end;
  if WorkflowCoversVyTestGlob(CompileOnlyLoop) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL compile-only glob accepted');
    Halt(1);
  end;
  if WorkflowCoversVyTestGlob(SplitLoop) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL run outside loop accepted');
    Halt(1);
  end;
  if WorkflowCoversVyTestGlob(CommentOnlyLoop) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL commented commands accepted');
    Halt(1);
  end;
  if WorkflowCoversVyTestGlob(CommentedHeader) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL commented loop header accepted');
    Halt(1);
  end;
  if WorkflowCoversVyTestGlob(SplitRunBlocks) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL commands across run blocks accepted');
    Halt(1);
  end;
  ActiveCommands := ExtractWorkflowCommands(WorkflowFixture);
  if (Pos('vy_fake_selftest', ActiveCommands) > 0) or
     (Pos('vy_comment_selftest', ActiveCommands) > 0) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL path filter or comment counted as a runner');
    Halt(1);
  end;
  if (Pos('ui/tests/vy_probe_selftest.lpr', ActiveCommands) = 0) or
     (Pos('ui/build/vy-probe-selftest --selftest', ActiveCommands) = 0) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL active workflow commands lost');
    Halt(1);
  end;
  ScriptCommands := CommandLines(ScriptFixture);
  if (Pos('HOST_TEST=', ScriptCommands) = 0) or
     (Pos('"$HOST_TEST" --selftest', ScriptCommands) = 0) or
     (Pos('is not an invocation', ScriptCommands) > 0) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL script invocation parsing');
    Halt(1);
  end;
  WriteLn('WSM-SELFTEST-COVERAGE-SELFTEST-PASS checks=9');
end;

var
  Wf, RunnerText, Base, Missing: string;
  Info: TSearchRec;
  rc: LongInt;
  Count, NotWired, Orphan, D: LongInt;
  OrphanList: string;
  HasUiTestGlob: Boolean;

begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    RunSelfTest;
    Halt(0);
  end;
  if ParamCount <> 0 then
  begin
    WriteLn(StdErr, 'Використання: wsm-selftest-coverage [--selftest]');
    Halt(2);
  end;

  { Звичайний CI-виклик спершу виконує чотири self-check-и самого вартового. }
  RunSelfTest;

  Wf := ReadAll(Workflow);
  if Wf = '' then
  begin
    WriteLn(StdErr, 'wsm-selftest-coverage: не прочитав ', Workflow);
    Halt(2);
  end;

  RunnerText := ReadRunnerCorpus;
  if RunnerText = '' then
  begin
    WriteLn(StdErr, 'wsm-selftest-coverage: не знайдено активних команд запуску');
    Halt(2);
  end;
  Count := 0;
  NotWired := 0;
  Missing := '';
  { Тести лежать не лише в ui/tests: vy_install_selftest.lpr —
    у ui/src. Glob у workflow покриває тільки ui/tests/vy_*; інші
    каталоги й імена й далі вимагають явної згадки. }
  for D := Low(TestDirs) to High(TestDirs) do
  begin
    rc := FindFirst(TestDirs[D] + '/*' + Suffix, faAnyFile, Info);
    try
      while rc = 0 do
      begin
        if (Info.Name <> '.') and (Info.Name <> '..') then
        begin
          Inc(Count);
          Base := Copy(Info.Name, 1, Length(Info.Name) - Length(Suffix));
          if (Pos(Info.Name, Wf) = 0) and
             (Pos(Base, Wf) = 0) and
             (Pos(Dashed(Base), Wf) = 0) and
             not ((TestDirs[D] = 'ui/tests') and
                  (Copy(Base, 1, 3) = 'vy_') and
                  WorkflowCoversVyTestGlob(Wf)) and
             not HasRunnerEvidence(Info.Name, Base, RunnerText) then
          begin
            WriteLn('  НЕ ПІДКЛЮЧЕНО: ', TestDirs[D], '/', Info.Name);
            Missing := Missing + ' ' + Base;
            Inc(NotWired);
          end;
        end;
        rc := FindNext(Info);
      end;
    finally
      FindClose(Info);
    end;
  end;

  if Count = 0 then
  begin
    WriteLn(StdErr, 'wsm-selftest-coverage: не знайдено жодного *', Suffix,
      ' — щось не так із шляхами');
    Halt(2);
  end;

  { Зворотний бік: імена у списку, для яких тесту не існує. }
  Orphan := NamesWithoutTests(Wf, OrphanList);

  WriteLn(Format('Тестів: %d, не підключено: %d, у списку без тесту: %d',
    [Count, NotWired, Orphan]));
  if Orphan > 0 then
  begin
    WriteLn(StdErr, '::error::у списку є тести, яких не існує:', OrphanList);
    WriteLn(StdErr, 'Або створи тест, або прибери імʼя зі списку ', Workflow);
    Halt(1);
  end;

  if NotWired > 0 then
  begin
    WriteLn(StdErr, '::error::ці тести не запускаються в CI:', Missing);
    WriteLn(StdErr, 'Додай тест до реального CI-runner: workflow, Makefile або викликаного shell-скрипту.');
    Halt(1);
  end;

  WriteLn('Усі тести досяжні з ', Workflow);
end.
