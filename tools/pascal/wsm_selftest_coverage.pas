{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вартовий: кожен ui/tests/*_selftest.lpr мусить бути досяжним із CI.

  Самотести можуть належати різним вузьким workflows. Перевірка шукає
  їхні імена в усіх GitHub Actions workflow-файлах, а не лише в ui-core.yml:
  окремий контрактний workflow є такою ж реальною CI-воротою, якщо він
  збирає й запускає відповідний тест.

  Тест вважається підключеним, якщо у workflow згадано його базове
  ім'я (vy_seed) або ім'я файлу (vy_seed_selftest.lpr). Перше
  ловить цикл `for t in ...`, друге — окремі блоки.

  Використання: wsm-selftest-coverage }

program wsm_selftest_coverage;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes;

const
  TestDirs: array[0..2] of string = ('ui/tests', 'ui/src', 'ui/tools');
  Suffix = '_selftest.lpr';
  WorkflowDir = '.github/workflows';
  WorkflowPatterns: array[0..1] of string = ('*.yml', '*.yaml');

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
function Dashed(const S: string): string;
var
  i: LongInt;
begin
  Result := S;
  for i := 1 to Length(Result) do
    if Result[i] = '_' then
      Result[i] := '-';
end;

{ Шукає посилання на тест у будь-якому workflow-файлі.
  Лічильник потрібен, щоб відрізнити «не підключено» від порожньої теки. }
function IsWired(const FileName, Base: string;
  var WorkflowCount: LongInt; out MatchedWorkflow: string): Boolean;
var
  Info: TSearchRec;
  PatternIndex, rc: LongInt;
  Path, Wf: string;
begin
  Result := False;
  MatchedWorkflow := '';
  for PatternIndex := Low(WorkflowPatterns) to High(WorkflowPatterns) do
  begin
    rc := FindFirst(WorkflowDir + '/' + WorkflowPatterns[PatternIndex],
      faAnyFile, Info);
    if rc = 0 then
    begin
      try
        while rc = 0 do
        begin
          if (Info.Name <> '.') and (Info.Name <> '..') and
             ((Info.Attr and faDirectory) = 0) then
          begin
            Path := WorkflowDir + '/' + Info.Name;
            Wf := ReadAll(Path);
            Inc(WorkflowCount);
            if (Pos(FileName, Wf) > 0) or
               (Pos(Base, Wf) > 0) or
               (Pos(Dashed(Base), Wf) > 0) then
            begin
              MatchedWorkflow := Path;
              Result := True;
              Break;
            end;
          end;
          rc := FindNext(Info);
        end;
      finally
        FindClose(Info);
      end;
    end;
    if Result then
      Break;
  end;
end;

var
  Base, Missing, MatchedWorkflow: string;
  Info: TSearchRec;
  rc: LongInt;
  Count, NotWired, D, WorkflowCount: LongInt;

begin
  Count := 0;
  NotWired := 0;
  WorkflowCount := 0;
  Missing := '';

  { Тести лежать не лише в ui/tests: vy_install_selftest.lpr —
    у ui/src. Перевіряємо всі три каталоги. }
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
          if not IsWired(Info.Name, Base, WorkflowCount, MatchedWorkflow) then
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

  if WorkflowCount = 0 then
  begin
    WriteLn(StdErr, 'wsm-selftest-coverage: не знайдено YAML workflows у ',
      WorkflowDir);
    Halt(2);
  end;

  WriteLn(Format('Тестів: %d, не підключено: %d, workflow-файлів: %d',
    [Count, NotWired, WorkflowCount]));
  if NotWired > 0 then
  begin
    WriteLn(StdErr, '::error::ці тести не запускаються в CI:', Missing);
    WriteLn(StdErr, 'Додай їх у відповідний файл у ', WorkflowDir,
      ' — інакше вони мертвий вантаж.');
    Halt(1);
  end;

  WriteLn('Усі тести досяжні з GitHub Actions workflows.');
end.
