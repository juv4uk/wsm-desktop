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
      end
      else if (Tail <> '') and not IsShellComment(Tail) then
        Result := Result + Tail + LineEnding;
    end;
    if LineEnd > Length(WorkflowText) then Break;
    LineAt := LineEnd + 1;
  end;
end;

function CommandLines(const Text: string): string;
var
  LineAt, LineEnd: LongInt;
  LineText: string;
begin
  Result := '';
  LineAt := 1;
  while LineAt <= Length(Text) do
  begin
    LineEnd := LineAt;
    while LineEnd <= Length(Text) do
    begin
      if Text[LineEnd] = #10 then Break;
      Inc(LineEnd);
    end;
    LineText := Trim(Copy(Text, LineAt, LineEnd - LineAt));
    if (LineText <> '') and not IsShellComment(LineText) then
      Result := Result + LineText + LineEnding;
    if LineEnd > Length(Text) then Break;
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
  WorkflowCommands, WorkflowText, Path: string;
begin
  WorkflowCommands := '';
  rc := FindFirst('.github/workflows/*.yml', faAnyFile, Info);
  try
    while rc = 0 do
    begin
      Path := '.github/workflows/' + Info.Name;
      WorkflowText := ReadAll(Path);
      WorkflowCommands := WorkflowCommands +
        ExtractWorkflowCommands(WorkflowText) + LineEnding;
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

function CompilerOutput(const Command: string): string;
var
  P, I: LongInt;
begin
  Result := '';
  P := FindFrom('-o', Command, 1);
  if P = 0 then Exit;
  Inc(P, 2);
  while (P <= Length(Command)) and (Command[P] in [' ', #9]) do Inc(P);
  if P > Length(Command) then Exit;
  if Command[P] = '"' then
  begin
    Inc(P);
    I := FindFrom('"', Command, P);
    if I = 0 then Exit;
    Result := Copy(Command, P, I - P);
  end
  else
  begin
    I := P;
    while (I <= Length(Command)) and
          not (Command[I] in [' ', #9, #13, '\', ';']) do Inc(I);
    Result := Copy(Command, P, I - P);
  end;
end;

function StripCommandPrefix(const Line: string): string;
var
  P: LongInt;
  Token: string;
begin
  Result := Trim(Line);
  if Copy(Result, 1, 5) = 'if ! ' then Delete(Result, 1, 5);
  if Copy(Result, 1, 2) = '! ' then Delete(Result, 1, 2);
  if Copy(Result, 1, 8) = 'timeout ' then
  begin
    Delete(Result, 1, 8);
    P := Pos(' ', Result);
    if P > 0 then Delete(Result, 1, P);
  end;
  if Copy(Result, 1, 4) = 'env ' then Delete(Result, 1, 4);
  while True do
  begin
    P := Pos(' ', Result);
    if P = 0 then Break;
    Token := Copy(Result, 1, P - 1);
    if Pos('=', Token) = 0 then Break;
    Delete(Result, 1, P);
  end;
  Result := Trim(Result);
  if (Length(Result) > 0) and (Result[1] = '"') then
    Delete(Result, 1, 1);
  if Copy(Result, 1, 2) = './' then Delete(Result, 1, 2);
end;

function IsDirectOutputInvocation(const Line, Output: string): Boolean;
var
  Command, Base: string;
  L: LongInt;
begin
  Result := False;
  if (Output = '') or IsShellComment(Trim(Line)) then Exit;
  Command := StripCommandPrefix(Line);
  if Command = '' then Exit;
  if (Pos('fpc', LowerCase(Command)) > 0) or
     (Pos('-o', Command) > 0) then Exit;
  if (Copy(Command, 1, 5) = 'echo ') or
     (Copy(Command, 1, 8) = 'printf ') or
     (Copy(Command, 1, 5) = 'test ') or
     (Copy(Command, 1, 3) = '[[ ') or
     (Copy(Command, 1, 5) = 'grep ') or
     (Copy(Command, 1, 3) = 'ls ') then Exit;
  L := Length(Output);
  if (L > 0) and (Copy(Command, 1, L) = Output) then
  begin
    if Length(Command) = L then Exit(True);
    if Command[L + 1] in [' ', #9, '"', '''', ';', '|'] then Exit(True);
  end;
  Base := ExtractFileName(Output);
  L := Length(Base);
  if (L = 0) or (Copy(Command, 1, L) <> Base) then Exit;
  if Length(Command) = L then Exit(True);
  Result := Command[L + 1] in [' ', #9, '"', '''', ';', '|'];
end;

function VariableRunsOutput(const Output: string; const RunnerText: string): Boolean;
var
  LineAt, LineEnd, Eq, I, CallAt: LongInt;
  LineText, VarName, Candidate: string;
  ValidName: Boolean;
begin
  Result := False;
  if Output = '' then Exit;
  LineAt := 1;
  while LineAt <= Length(RunnerText) do
  begin
    LineEnd := LineAt;
    while LineEnd <= Length(RunnerText) do
    begin
      if RunnerText[LineEnd] = #10 then Break;
      Inc(LineEnd);
    end;
    LineText := Trim(Copy(RunnerText, LineAt, LineEnd - LineAt));
    Eq := Pos('=', LineText);
    if (Eq > 1) and (Pos(ExtractFileName(Output), LineText) > 0) and
       not IsShellComment(LineText) then
    begin
      VarName := Trim(Copy(LineText, 1, Eq - 1));
      ValidName := VarName <> '';
      for I := 1 to Length(VarName) do
        if not (VarName[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
          ValidName := False;
      if ValidName then
      begin
        Candidate := '"  ValidLoop =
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

  ExplicitLoop =
    'run: |' + LineEnding +
    '  for t in vy_seed vy_probe; do' + LineEnding +
    '    name="' + Chr(36) + '{t//_/-}"' + LineEnding +
    '    fpc -Mobjfpc -Sh -O2 -vewn \' + LineEnding +
    '      -oui/build/$name-selftest ui/tests/' + Chr(36) + '{t}_selftest.lpr' + LineEnding +
    '    ui/build/$name-selftest --selftest' + LineEnding +
    '  done' + LineEnding;
  ExplicitCompileOnly =
    'run: |' + LineEnding +
    '  for t in vy_seed vy_probe; do' + LineEnding +
    '    name="' + Chr(36) + '{t//_/-}"' + LineEnding +
    '    fpc -Mobjfpc -Sh -O2 -vewn \' + LineEnding +
    '      -oui/build/$name-selftest ui/tests/' + Chr(36) + '{t}_selftest.lpr' + LineEnding +
    '  done' + LineEnding;
  LiteralCompileRun =
    'fpc -Mobjfpc -o"ui/build/vy-probe-selftest" ui/tests/vy_probe_selftest.lpr' + LineEnding +
    'ui/build/vy-probe-selftest --selftest' + LineEnding;
  LiteralCompileOnly =
    'fpc -Mobjfpc -o"ui/build/vy-probe-selftest" ui/tests/vy_probe_selftest.lpr' + LineEnding;
  VariableCompileRun =
    'fpc -Mobjfpc -o"ui/build/vy-packages-host-selftest" ui/tests/vy_packages_host_selftest.lpr' + LineEnding +
    'HOST_TEST="$ROOT/ui/build/vy-packages-host-selftest"' + LineEnding +
    '"$HOST_TEST" --selftest' + LineEnding;
  VariableAssignmentOnly =
    'fpc -Mobjfpc -o"ui/build/vy-packages-host-selftest" ui/tests/vy_packages_host_selftest.lpr' + LineEnding +
    'HOST_TEST="$ROOT/ui/build/vy-packages-host-selftest"' + LineEnding +
    'echo "$HOST_TEST"' + LineEnding;
  CommentOnlyCompile =
    '# fpc -Mobjfpc -o"ui/build/vy-probe-selftest" ui/tests/vy_probe_selftest.lpr' + LineEnding +
    '# ui/build/vy-probe-selftest --selftest' + LineEnding;
  FileCheckOnly =
    'fpc -Mobjfpc -o"ui/build/vy-probe-selftest" ui/tests/vy_probe_selftest.lpr' + LineEnding +
    'test -x ui/build/vy-probe-selftest' + LineEnding;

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
  if not RunBlockCoversVyTestName(ExplicitLoop, 'vy_probe') then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL explicit list compile+run not accepted');
    Halt(1);
  end;
  if RunBlockCoversVyTestName(ExplicitLoop, 'vy_missing') then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL absent explicit test accepted');
    Halt(1);
  end;
  if RunBlockCoversVyTestName(ExplicitCompileOnly, 'vy_probe') then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL explicit compile-only loop accepted');
    Halt(1);
  end;
  if not HasCompiledAndRun('vy_probe_selftest.lpr', LiteralCompileRun) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL literal compile+run not accepted');
    Halt(1);
  end;
  if HasCompiledAndRun('vy_probe_selftest.lpr', LiteralCompileOnly) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL compile-only test accepted');
    Halt(1);
  end;
  if not HasCompiledAndRun('vy_packages_host_selftest.lpr', VariableCompileRun) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL shell variable run not accepted');
    Halt(1);
  end;
  if HasCompiledAndRun('vy_packages_host_selftest.lpr', VariableAssignmentOnly) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL variable assignment without run accepted');
    Halt(1);
  end;
  if HasCompiledAndRun('vy_probe_selftest.lpr', CommentOnlyCompile) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL commented test accepted');
    Halt(1);
  end;
  if HasCompiledAndRun('vy_probe_selftest.lpr', FileCheckOnly) then
  begin
    WriteLn(StdErr, 'WSM-SELFTEST-COVERAGE-SELFTEST-FAIL executable existence check accepted');
    Halt(1);
  end;
  WriteLn('WSM-SELFTEST-COVERAGE-SELFTEST-PASS checks=14');
end;

var
  Wf, RunnerText, Base, Missing: string;
  Info: TSearchRec;
  rc: LongInt;
  Count, NotWired, Orphan, D: LongInt;
  OrphanList: string;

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
          if not ((TestDirs[D] = 'ui/tests') and
                  WorkflowCoversVyTestName(Wf, Base)) and
             not HasCompiledAndRun(Info.Name, RunnerText) then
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
    WriteLn(StdErr, 'Додай реальну компіляцію та запуск у workflow, Makefile або викликаний тестовий скрипт.');
    Halt(1);
  end;

  WriteLn('Усі тести досяжні з ', Workflow);
end.
 + VarName + '"';
        CallAt := FindFrom(Candidate, RunnerText, LineEnd + 1);
        if CallAt > 0 then
        begin
          I := CallAt - 1;
          while (I > 0) and (RunnerText[I] in [' ', #9]) do Dec(I);
          if (I = 0) or (RunnerText[I] in [#10, #13, ';']) then
            Exit(True);
        end;
      end;
    end;
    if LineEnd > Length(RunnerText) then Break;
    LineAt := LineEnd + 1;
  end;
end;

function OutputIsRun(const Output, RunnerText: string): Boolean;
var
  LineAt, LineEnd: LongInt;
  LineText: string;
begin
  Result := False;
  LineAt := 1;
  while LineAt <= Length(RunnerText) do
  begin
    LineEnd := LineAt;
    while LineEnd <= Length(RunnerText) do
    begin
      if RunnerText[LineEnd] = #10 then Break;
      Inc(LineEnd);
    end;
    LineText := Trim(Copy(RunnerText, LineAt, LineEnd - LineAt));
    if IsDirectOutputInvocation(LineText, Output) then Exit(True);
    if LineEnd > Length(RunnerText) then Break;
    LineAt := LineEnd + 1;
  end;
  Result := VariableRunsOutput(Output, RunnerText);
end;

function HasCompiledAndRun(const SourceFile, RunnerText: string): Boolean;
var
  LineAt, LineEnd: LongInt;
  LineText, Command, Output: string;
begin
  Result := False;
  LineAt := 1;
  Command := '';
  while LineAt <= Length(RunnerText) do
  begin
    LineEnd := LineAt;
    while LineEnd <= Length(RunnerText) do
    begin
      if RunnerText[LineEnd] = #10 then Break;
      Inc(LineEnd);
    end;
    LineText := Trim(Copy(RunnerText, LineAt, LineEnd - LineAt));
    if LineText <> '' then
    begin
      if Command <> '' then Command := Command + ' ';
      Command := Command + LineText;
      if (Length(LineText) > 0) and
         (LineText[Length(LineText)] = '\') then
        Delete(Command, Length(Command), 1)
      else
      begin
        if (Pos(SourceFile, Command) > 0) and
           (Pos('fpc', LowerCase(Command)) > 0) then
        begin
          Output := CompilerOutput(Command);
          if (Output <> '') and OutputIsRun(Output, RunnerText) then
            Exit(True);
        end;
        Command := '';
      end;
    end;
    if LineEnd > Length(RunnerText) then Break;
    LineAt := LineEnd + 1;
  end;
end;

function RunBlockCoversVyTestName(const RunBlock, TestName: string): Boolean;
var
  P, Q, I, DoneAt: LongInt;
  Header, Name, LoopBody: string;
  Found: Boolean;
begin
  Result := False;
  P := Pos('for t in', RunBlock);
  while P > 0 do
  begin
    Q := FindFrom(';', RunBlock, P);
    if Q = 0 then Break;
    Header := Copy(RunBlock, P + 8, Q - P - 8);
    I := 1;
    Found := False;
    while I <= Length(Header) do
    begin
      while (I <= Length(Header)) and
            (Header[I] in [' ', #9, #10, #13, '\']) do Inc(I);
      Name := '';
      while (I <= Length(Header)) and
            not (Header[I] in [' ', #9, #10, #13, '\']) do
      begin
        Name := Name + Header[I];
        Inc(I);
      end;
      if Name = TestName then Found := True;
    end;
    DoneAt := FindFrom('done', RunBlock, Q + 1);
    if Found and (DoneAt > 0) then
    begin
      LoopBody := Copy(RunBlock, Q + 1, DoneAt - Q - 1);
      if HasShellLine(LoopBody, 'name="' + Chr(36) + '{t//_/-}"', '') and
         HasShellLine(LoopBody, 'fpc -Mobjfpc', '') and
         HasShellLine(LoopBody, '-oui/build/$name-selftest',
           'ui/tests/' + Chr(36) + '{t}_selftest.lpr') and
         HasShellLine(LoopBody, 'ui/build/$name-selftest --selftest', '') then
        Exit(True);
    end;
    P := FindFrom('for t in', RunBlock, Q + 1);
  end;
end;

function WorkflowCoversVyTestName(const WorkflowText, TestName: string): Boolean;
var
  LineAt, LineEnd, RunIndent: LongInt;
  RawLine, LineText, RunBlock: string;
begin
  Result := False;
  if (Copy(TestName, 1, 3) = 'vy_') and
     WorkflowCoversVyTestGlob(WorkflowText) then Exit(True);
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
    if LineText = 'run: |' then
    begin
      RunIndent := LeadingSpaces(RawLine);
      RunBlock := '';
      if LineEnd > Length(WorkflowText) then Exit(False);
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
          RunBlock := RunBlock + LineText + LineEnding;
        end;
        if LineEnd > Length(WorkflowText) then
        begin
          LineAt := Length(WorkflowText) + 1;
          Break;
        end;
        LineAt := LineEnd + 1;
      end;
      if RunBlockCoversVyTestName(RunBlock, TestName) then Exit(True);
      Continue;
    end;
    if LineEnd > Length(WorkflowText) then Break;
    LineAt := LineEnd + 1;
  end;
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
  WriteLn('WSM-SELFTEST-COVERAGE-SELFTEST-PASS checks=6');
end;

var
  Wf, Base, Missing: string;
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

  HasUiTestGlob := WorkflowCoversVyTestGlob(Wf);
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
                  (Copy(Base, 1, 3) = 'vy_') and HasUiTestGlob) then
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
    WriteLn(StdErr, 'Додай їх у ', Workflow, ' — інакше вони мертвий вантаж.');
    Halt(1);
  end;

  WriteLn('Усі тести досяжні з ', Workflow);
end.
