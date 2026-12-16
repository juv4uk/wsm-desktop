{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вартовий: кожен ui/tests/*_selftest.lpr мусить бути досяжним із CI.

  Навіщо. Самотести реєструються у двох місцях — Makefile і
  .github/workflows/ui-core.yml — і вони розходяться. Дев'ятнадцять
  тестів лежали в Makefile, але не у workflow, і в CI не
  запускались жодного разу (#1419). Пізніше те саме сталося з
  тестом FitText (#1420).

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
function Dashed(const S: string): string;
var
  i: LongInt;
begin
  Result := S;
  for i := 1 to Length(Result) do
    if Result[i] = '_' then
      Result[i] := '-';
end;

var
  Wf, Base, Missing: string;
  Info: TSearchRec;
  rc: LongInt;
  Count, NotWired, D: LongInt;

begin
  Wf := ReadAll(Workflow);
  if Wf = '' then
  begin
    WriteLn(StdErr, 'wsm-selftest-coverage: не прочитав ', Workflow);
    Halt(2);
  end;

  Count := 0;
  NotWired := 0;
  Missing := '';
  { Тести лежать не лише в ui/tests: vy_install_selftest.lpr —
    у ui/src. Перевіряємо обидва каталоги. }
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
             (Pos(Dashed(Base), Wf) = 0) then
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

  WriteLn(Format('Тестів: %d, не підключено: %d', [Count, NotWired]));
  if NotWired > 0 then
  begin
    WriteLn(StdErr, '::error::ці тести не запускаються в CI:', Missing);
    WriteLn(StdErr, 'Додай їх у ', Workflow, ' — інакше вони мертвий вантаж.');
    Halt(1);
  end;

  WriteLn('Усі тести досяжні з ', Workflow);
end.
