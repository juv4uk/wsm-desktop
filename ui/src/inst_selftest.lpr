{ SPDX-License-Identifier: LicenseRef-Volnist }
{ Test-only runner для моделі інсталятора.

  --selftest виконує незалежні regression assertions.
  --replay FILE читає декларативний сценарій із тестової теки й виводить
  детермінований журнал/знімок моделі. Він не є runtime entrypoint Вишні:
  тут немає графіки, системного event loop, process spawn або disk access. }

program inst_selftest;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, inst_steps;

var
  Checks: Integer = 0;
  Failures: Integer = 0;

procedure Check(const AName: string; ACondition: Boolean);
begin
  Inc(Checks);
  if ACondition then
    WriteLn('PASS ', AName)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', AName);
  end;
end;

function DefaultState: TInstallerState;
begin
  Result.Step := stWelcome;
  Result.ReportState := hrsMissing;
  Result.ProfileState := pesNotSelected;
  Result.ReportId := '';
  Result.ProfileSlug := '';
  Result.ProfileVendor := '';
  Result.ProfileModel := '';
  Result.VerifiedFunctions := 'не оцінювалося';
  Result.KnownLimitations := 'не встановлені';
  Result.NotAssessed := 'усі функції';
  Result.PlanDigest := '';
  Result.TargetSelected := False;
  Result.PlanAvailable := False;
  Result.Cancelled := False;
end;

function FirstWord(const AText: string): string;
var
  P: SizeInt;
begin
  P := Pos(' ', Trim(AText));
  if P = 0 then
    Exit(LowerCase(Trim(AText)));
  Result := LowerCase(Copy(Trim(AText), 1, P - 1));
end;

function RestText(const AText: string): string;
var
  P: SizeInt;
begin
  P := Pos(' ', Trim(AText));
  if P = 0 then
    Exit('');
  Result := Trim(Copy(Trim(AText), P + 1, MaxInt));
end;

function ReplayLine(var AState: TInstallerState; const ALine: string;
  AJournal: TStrings): Boolean;
var
  S, Action, Args, Value, Detail: string;
begin
  Result := True;
  S := Trim(ALine);
  if (S = '') or (S[1] = '#') then
    Exit;

  Action := FirstWord(S);
  Args := RestText(S);

  if Action = 'report' then
  begin
    Value := FirstWord(Args);
    Detail := RestText(Args);
    if Value = 'missing' then AState.ReportState := hrsMissing
    else if Value = 'invalid' then AState.ReportState := hrsInvalid
    else if Value = 'inventory-only' then AState.ReportState := hrsInventoryOnly
    else if Value = 'schema-validated' then AState.ReportState := hrsSchemaValidated
    else Exit(False);
    AState.ReportId := Detail;
    AJournal.Add('report=' + Value + ' id=' + Detail);
  end
  else if Action = 'profile' then
  begin
    Value := FirstWord(Args);
    Detail := RestText(Args);
    if Value = 'none' then AState.ProfileState := pesNotSelected
    else if Value = 'no-evidence' then AState.ProfileState := pesSelectedNoEvidence
    else if Value = 'invalid' then AState.ProfileState := pesEvidenceInvalid
    else if Value = 'verified' then AState.ProfileState := pesEvidenceValidated
    else Exit(False);
    AState.ProfileSlug := Detail;
    if Value = 'verified' then
    begin
      { Ці значення — synthetic fixture, не доказ реального обладнання. }
      AState.ProfileVendor := 'Fixture';
      AState.ProfileModel := 'Synthetic profile';
      AState.VerifiedFunctions := 'synthetic functional fixture';
      AState.KnownLimitations := 'не є доказом реального обладнання';
      AState.NotAssessed := 'усі фізичні функції';
    end
    else
    begin
      AState.ProfileVendor := '';
      AState.ProfileModel := '';
      AState.VerifiedFunctions := 'не оцінювалося';
      AState.KnownLimitations := 'не встановлені';
      AState.NotAssessed := 'усі функції';
    end;
    AJournal.Add('profile=' + Value + ' slug=' + Detail);
  end
  else if Action = 'target' then
  begin
    Value := FirstWord(Args);
    if Value = 'selected' then AState.TargetSelected := True
    else if Value = 'none' then AState.TargetSelected := False
    else Exit(False);
    AJournal.Add('target=' + Value);
  end
  else if Action = 'plan' then
  begin
    Value := FirstWord(Args);
    Detail := RestText(Args);
    if Value = 'available' then AState.PlanAvailable := True
    else if Value = 'none' then AState.PlanAvailable := False
    else Exit(False);
    AState.PlanDigest := Detail;
    AJournal.Add('plan=' + Value + ' digest=' + Detail);
  end
  else if Action = 'next' then
  begin
    if Advance(AState) then
      AJournal.Add('next -> ' + StepCode(AState.Step))
    else
      AJournal.Add('blocked next: ' + UnavailableReason(AState, cmdNext));
  end
  else if Action = 'back' then
  begin
    if GoBack(AState) then
      AJournal.Add('back -> ' + StepCode(AState.Step))
    else
      AJournal.Add('blocked back: ' + UnavailableReason(AState, cmdBack));
  end
  else if Action = 'preview' then
  begin
    if CommandAvailable(AState, cmdPreview) then
      AJournal.Add('preview: ' + PreviewReason(AState))
    else
      AJournal.Add('blocked preview: ' + UnavailableReason(AState, cmdPreview));
  end
  else if Action = 'journal' then
    AJournal.Add('journal: read-only snapshot at ' + StepCode(AState.Step))
  else if Action = 'cancel' then
  begin
    if RequestCancel(AState) then
      AJournal.Add('cancel: module session marked cancelled')
    else
      AJournal.Add('blocked cancel: ' + UnavailableReason(AState, cmdCancel));
  end
  else
    Result := False;
end;

function RunSelfTests: Integer;

{ --- Відтворення сценарію ---

  Сценарій — текстовий файл, по одному рядку на подію:
    step <welcome|hardware|profile|target|partition|consent|apply|verify|done>
    profile <yes|no>
    evidence <yes|no>
    plan <yes|no>
    apply <yes|no>
    expect <back,next,cancel,preview,journal>

  Відтворення детерміноване: той самий файл завжди дає той самий
  результат. Це і є еталонний кадр — набір команд, який мусить
  збігатися після будь-якої зміни в моделі. }

function ParseStep(const s: string; out aStep: TStepId): Boolean;
var
  i: Integer;
begin
  Result := True;
  if s = 'welcome' then aStep := stWelcome
  else if s = 'hardware' then aStep := stHardware
  else if s = 'profile' then aStep := stProfile
  else if s = 'target' then aStep := stTarget
  else if s = 'partition' then aStep := stPartition
  else if s = 'consent' then aStep := stConsent
  else if s = 'apply' then aStep := stApply
  else if s = 'verify' then aStep := stVerify
  else if s = 'done' then aStep := stDone
  else
    Result := False;
end;

function CommandsToString(aSet: TCommandSet): string;
const
  Names: array[TCommandId] of string =
    ('back', 'next', 'cancel', 'preview', 'journal');
var
  c: TCommandId;
  first: Boolean;
begin
  Result := '';
  first := True;
  for c := Low(TCommandId) to High(TCommandId) do
    if c in aSet then
    begin
      if not first then Result := Result + ',';
      Result := Result + Names[c];
      first := False;
    end;
end;

function ReplayFile(const aPath: string): Integer;
var
  f: TextFile;
  line, key, val, expect: string;
  S: TInstallerState;
  p: Integer;
  ok: Boolean;
begin
  Result := 0;
  S.Step := stWelcome;
  S.HasProfile := False;
  S.ProfileHasEvidence := False;
  S.EvidenceLevel := elNone;
  S.ApplyInProgress := False;
  S.PlanAvailable := False;
  expect := '';

  AssignFile(f, aPath);
  Reset(f);
  try
    while not Eof(f) do
    begin
      ReadLn(f, line);
      line := Trim(line);
      if (line = '') or (line[1] = '#') then Continue;
      p := Pos(' ', line);
      if p = 0 then Continue;
      key := Copy(line, 1, p - 1);
      val := Trim(Copy(line, p + 1, Length(line)));

      if key = 'step' then
        if not ParseStep(val, S.Step) then
        begin
          WriteLn('  FAIL  невідомий крок: ', val);
          Inc(Result);
        end;
      if key = 'profile' then S.HasProfile := (val = 'yes');
      if key = 'evidence' then S.ProfileHasEvidence := (val = 'yes');
      if key = 'plan' then S.PlanAvailable := (val = 'yes');
      if key = 'apply' then S.ApplyInProgress := (val = 'yes');
      if key = 'expect' then expect := val;
    end;
  finally
    CloseFile(f);
  end;

  ok := (expect = '') or (CommandsToString(AvailableCommands(S)) = expect);
  Inc(Checks);
  if ok then
    WriteLn('  PASS  відтворення: ', CommandsToString(AvailableCommands(S)))
  else
  begin
    WriteLn('  FAIL  відтворення: чекали ', expect,
            ', отримали ', CommandsToString(AvailableCommands(S)));
    Inc(Result);
  end;
end;

var
  S: TInstallerState;
begin
  Checks := 0;
  Failures := 0;

  WriteLn('== Початковий стан ==');
  S := DefaultState;
  Check('welcome не має команди Назад', not CommandAvailable(S, cmdBack));
  Check('welcome дозволяє Далі', CommandAvailable(S, cmdNext));
  Check('Журнал доступний відразу', CommandAvailable(S, cmdJournal));
  Check('без report немає Попереднього перегляду', not CommandAvailable(S, cmdPreview));
  Check('APPLY завжди лишається вимкненим', IsPreviewOnly(S));

  WriteLn('== Звіт обладнання ==');
  Check('можна перейти до обладнання', Advance(S));
  Check('без report Далі заблоковане', not CommandAvailable(S, cmdNext));
  Check('причина блокування названа', Pos('звіт wsm_hwcheck', UnavailableReason(S, cmdNext)) > 0);
  S.ReportState := hrsInventoryOnly;
  S.ReportId := 'fixture-hw-001';
  Check('inventory-only звіт дозволяє продовжити діагностику', Advance(S));
  Check('report id зберігається', S.ReportId = 'fixture-hw-001');

  WriteLn('== Профіль і режим перегляду ==');
  Check('профіль без доказів веде до preview', Advance(S));
  Check('без профілю режим лишається preview-only', IsPreviewOnly(S));
  Check('без профілю немає Target/Partition path', S.Step = stPreview);
  Check('preview command доступна за наявності report', CommandAvailable(S, cmdPreview));
  Check('причина preview повідомляє про відсутність профілю',
    Pos('Апаратний профіль', PreviewReason(S)) > 0);

  S := DefaultState;
  S.ReportState := hrsSchemaValidated;
  S.ProfileState := pesSelectedNoEvidence;
  S.ProfileSlug := 'vendor/model-without-evidence';
  S.Step := stProfile;
  Check('профіль без evidence веде до preview', Advance(S));
  Check('профіль без evidence не потрапляє на target', S.Step = stPreview);
  Check('профіль без evidence не відкриває APPLY', IsPreviewOnly(S));

  S := DefaultState;
  S.ReportState := hrsSchemaValidated;
  S.ProfileState := pesEvidenceInvalid;
  S.Step := stProfile;
  Check('невалідний evidence bundle веде лише до preview', Advance(S));
  Check('невалідний evidence bundle не відкриває APPLY', IsPreviewOnly(S));

  WriteLn('== Валідований профіль і план ==');
  S := DefaultState;
  S.ReportState := hrsInventoryOnly;
  S.ProfileState := pesEvidenceValidated;
  S.ProfileSlug := 'gigabyte/ga-h170-gaming-3';
  S.ProfileVendor := 'Gigabyte';
  S.ProfileModel := 'GA-H170-Gaming 3';
  S.VerifiedFunctions := 'контрольований тест fixture';
  S.KnownLimitations := 'QEMU fixture, не фізичне обладнання';
  S.NotAssessed := 'audio, suspend';
  S.Step := stProfile;
  Check('валідований профіль веде до target', Advance(S));
  Check('без вибраної цілі Далі заблоковане', not CommandAvailable(S, cmdNext));
  S.TargetSelected := True;
  Check('вибрана ціль веде до partition', Advance(S));
  Check('без plan Далі заблоковане', not CommandAvailable(S, cmdNext));
  S.PlanAvailable := True;
  S.PlanDigest := 'sha256:fixture-plan';
  Check('план веде до consent review', Advance(S));
  Check('consent review не створює APPLY', IsPreviewOnly(S));
  Check('згода переходить лише до preview', Advance(S));
  Check('навіть повний profile/plan залишається preview-only', IsPreviewOnly(S));
  Check('digest плану показується в стані', S.PlanDigest = 'sha256:fixture-plan');
  Check('назад з preview повертає до огляду згоди', GoBack(S));
  Check('попередній перегляд доступний для report', CommandAvailable(S, cmdPreview));

  WriteLn('== Завершення і скасування ==');
  S.Step := stDone;
  Check('на завершенні Далі недоступне', not CommandAvailable(S, cmdNext));
  Check('на завершенні скасування недоступне', not CommandAvailable(S, cmdCancel));
  Check('Журнал залишається доступним на завершенні', CommandAvailable(S, cmdJournal));
  S := DefaultState;
  Check('сеанс можна скасувати', RequestCancel(S));
  Check('після скасування навігація заблокована', not CommandAvailable(S, cmdNext));
  Check('після скасування Журнал доступний', CommandAvailable(S, cmdJournal));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
    Result := 1
  else
  begin
    WriteLn('РЕЗУЛЬТАТ: PASS');
    Result := 0;
  end;
end;

function RunReplay(const APath: string): Integer;
var
  Input, Journal: TStringList;
  S: TInstallerState;
  I: Integer;
  Snapshot: string;
begin
  Input := TStringList.Create;
  Journal := TStringList.Create;
  try
    try
      Input.LoadFromFile(APath);
    except
      on E: Exception do
      begin
        WriteLn('Не вдалося прочитати replay: ', E.Message);
        Exit(2);
      end;
    end;

    S := DefaultState;
    for I := 0 to Input.Count - 1 do
      if not ReplayLine(S, Input[I], Journal) then
      begin
        WriteLn('Невідома replay-команда у рядку ', I + 1, ': ', Input[I]);
        Exit(1);
      end;

    WriteLn('# SPDX-License-Identifier: LicenseRef-Volnist');
    WriteLn('ЖУРНАЛ ВІДТВОРЕННЯ');
    for I := 0 to Journal.Count - 1 do
      WriteLn(Journal[I]);
    WriteLn('---');
    WriteLn('ЗНІМОК СТАНУ');
    Snapshot := RenderSnapshot(S);
    WriteLn(Snapshot);
    WriteLn('Жодної системної команди, запису на диск чи APPLY не виконано.');
    Result := 0;
  finally
    Journal.Free;
    Input.Free;
  end;
end;

begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(RunSelfTests);

  if (ParamCount = 2) and (ParamStr(1) = '--replay') then
    Halt(RunReplay(ParamStr(2)));

  WriteLn('Використання: inst_selftest --selftest | --replay FILE');
  Halt(2);
end.
