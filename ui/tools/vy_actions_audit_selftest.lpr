{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Аудит усіх дій системи (#1700).

  Модель дій перевіряє кожну декларацію окремо: ідентифікатор унікальний у межах
  джерела, сполучення унікальне в усьому реєстрі. Та ніхто не зводив усі джерела
  в один реєстр, тому два джерела могли мовчки взяти той самий ідентифікатор, а
  пакет - ту саму клавішу, що й стандартна команда: пошук дії за ідентифікатором
  тоді повертає першого, хто встиг.

  Цей самотест робить те, що вимагає #1700: перелічує всі дії системи - програми
  каркаса, стандартні команди стола й дії встановлених пакетів - в одному
  реєстрі й шукає конфлікти.

  Перевіряється не лише «немає конфліктів», а й те, що аудит узагалі здатен
  знайти конфлікт: нижче навмисно додаються двійники, і кожен мусить бути
  відкинутий. Самотест, який проходить і на зламаних даних, нічого не вартий.
}
program vy_actions_audit_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, vy_actions, vy_actions_desk, vy_actions_package, vy_card,
  vy_package_id, vy_app, vy_programs, vy_cmd;

const
  { Самотест запускають і з кореня дерева, і з ui/: корінь пакетів шукаємо,
    а не вгадуємо, щоб той самий бінарник працював з обох місць. }
  PackageRootUi = 'packages/';
  PackageRootTree = 'ui/packages/';
  CardFileName = 'package.card';

var
  Fails, Checks: LongInt;
  Registry: TActionRegistry;
  Origin: array[0..ActionMax - 1] of ShortString;  { звідки прийшла дія }

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Fails);
  end;
end;

function SourceName(const Source: TActionSource): ShortString;
begin
  case Source.Kind of
    askApplication: Result := 'app';
    askKernel: Result := 'kernel';
    askDevice: Result := 'device';
    askService: Result := 'service';
  else
    Result := 'unowned';
  end;
  if Source.Identifier <> '' then
    Result := Result + ':' + Source.Identifier;
end;

{ Копіює дії з готового реєстру в аудитний, запам'ятовуючи походження. }
function MergeIntoAudit(const Source: TActionRegistry; const Who: string;
  out Added: LongInt): Boolean;
var
  I: LongInt;
  Error: TActionError;
begin
  Added := 0;
  Result := True;
  for I := 0 to Source.Count - 1 do
  begin
    if not ActionRegistryRegisterFromSource(Registry, Source.Items[I].Source,
      Source.Items[I], Error) then
    begin
      WriteLn('  відмова ', Who, ' / ', Source.Items[I].Identifier, ': ', Error);
      Exit(False);
    end;
    Origin[Registry.Count - 1] := SourceName(Source.Items[I].Source);
    Inc(Added);
  end;
end;

{ Дії однієї програми каркаса. }
function AddProgramActions(App: LongInt; out Added: LongInt): Boolean;
var
  Snapshot: TActionRegistry;
begin
  Added := 0;
  Result := AppActionSnapshot(App, Snapshot);
  if not Result then
    Exit;
  Result := MergeIntoAudit(Snapshot, AppTitle(App), Added);
end;

{ Текст картки без класів: картка маленька, рядкового читання досить. }
function ReadTextFile(const Path: string; out Text: string): Boolean;
var
  F: Text;
  Line: string;
begin
  Text := '';
  Result := False;
  {$I-} Assign(F, Path); Reset(F); {$I+}
  if IOResult <> 0 then
    Exit;
  while not Eof(F) do
  begin
    ReadLn(F, Line);
    Text := Text + Line + #10;
  end;
  Close(F);
  Result := True;
end;

{ Дії встановлених пакетів: справжні картки з дерева, а не вигадані. }
function AddPackageCards(out Added, Cards: LongInt): Boolean;
var
  Info: TSearchRec;
  Card: TCard;
  Text, Error, Root: string;
  Before, I: LongInt;
  PackageError: TActionError;
begin
  Added := 0;
  Cards := 0;
  Result := True;
  if DirectoryExists(PackageRootUi) then
    Root := PackageRootUi
  else if DirectoryExists(PackageRootTree) then
    Root := PackageRootTree
  else
  begin
    WriteLn('  не знайдено корінь пакетів (', PackageRootUi, ' або ', PackageRootTree, ')');
    Exit;
  end;
  if FindFirst(Root + '*', faDirectory, Info) <> 0 then
    Exit;
  repeat
    if (Info.Name = '') or (Info.Name = '.') or (Info.Name = '..') or
       ((Info.Attr and faDirectory) = 0) then
      Continue;
    if not ReadTextFile(Root + Info.Name + PathDelim + CardFileName, Text) then
      Continue;
    if not CardParse(Text, Card, Error) then
    begin
      WriteLn('  картка ', Info.Name, ' не розібрана: ', Error);
      Result := False;
      Continue;
    end;
    Inc(Cards);
    Before := Registry.Count;
    if not CardMenuActionsRegister(Registry, Card, PackageError) then
    begin
      WriteLn('  картка ', Info.Name, ' відкинута: ', PackageError);
      Result := False;
      Continue;
    end;
    for I := Before to Registry.Count - 1 do
      Origin[I] := 'pkg:' + string(Card.Id);
    Inc(Added, Registry.Count - Before);
  until FindNext(Info) <> 0;
  FindClose(Info);
end;

{ Той самий ідентифікатор у двох різних джерелах - мовчазна підміна дії. }
function CountIdentifierClashes(out FirstClash: string): LongInt;
var
  I, J: LongInt;
begin
  Result := 0;
  FirstClash := '';
  for I := 0 to Registry.Count - 1 do
    for J := I + 1 to Registry.Count - 1 do
      if (Registry.Items[I].Identifier = Registry.Items[J].Identifier) and
         not ActionSourceEqual(Registry.Items[I].Source, Registry.Items[J].Source) then
      begin
        Inc(Result);
        if FirstClash = '' then
          FirstClash := Registry.Items[I].Identifier + ' (' + Origin[I] + ' / ' +
            Origin[J] + ')';
      end;
end;

{ Те саме сполучення в двох дій - людина натискає одну клавішу й отримує
  невідомо що. }
function CountShortcutClashes(out FirstClash: string): LongInt;
var
  I, J: LongInt;
begin
  Result := 0;
  FirstClash := '';
  for I := 0 to Registry.Count - 1 do
    for J := I + 1 to Registry.Count - 1 do
      if Registry.Items[I].Shortcut.Present and Registry.Items[J].Shortcut.Present and
         (Registry.Items[I].Shortcut.Key = Registry.Items[J].Shortcut.Key) and
         (Registry.Items[I].Shortcut.Modifiers = Registry.Items[J].Shortcut.Modifiers) then
      begin
        Inc(Result);
        if FirstClash = '' then
          FirstClash := Registry.Items[I].Identifier + ' / ' +
            Registry.Items[J].Identifier;
      end;
end;

{ Скільки стандартних команд стола справді дійшло до моделі. }
function CountStandardInModel: LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to StandardCount - 1 do
    if ActionRegistryFindId(Registry, DeskActionPrefix + StandardId(I)) >= 0 then
      Inc(Result);
end;

{ Аудит мусить падати на двійниках: дві перевірки нижче - доказ, що він не
  порожній. Модель відкидає і чуже сполучення, і повторний ідентифікатор. }
function AuditRejectsDuplicateShortcut: Boolean;
var
  Spec: TActionSpec;
  Error: TActionError;
  Source: TActionSource;
  I: LongInt;
begin
  Result := False;
  I := -1;
  while (I < Registry.Count - 1) do
  begin
    Inc(I);
    if Registry.Items[I].Shortcut.Present then
      Break;
  end;
  if (I < 0) or (I >= Registry.Count) or not Registry.Items[I].Shortcut.Present then
    Exit;
  Spec := Registry.Items[I];
  Spec.Identifier := 'audit.duplicate.shortcut';
  if not ActionSourceCreate(askApplication, 'audit', Source, Error) then
    Exit;
  Result := not ActionRegistryRegisterFromSource(Registry, Source, Spec, Error) and
    (Error <> '');
end;

function AuditRejectsDuplicateIdentifier: Boolean;
var
  Spec: TActionSpec;
  Error: TActionError;
  Source: TActionSource;
begin
  Result := False;
  if Registry.Count = 0 then
    Exit;
  Spec := Registry.Items[0];
  Spec.Caption := Spec.Caption + ' (двійник)';
  Spec.Shortcut.Present := False;
  Spec.Shortcut.Key := 0;
  Spec.Shortcut.Modifiers := 0;
  Source := Registry.Items[0].Source;
  Result := not ActionRegistryRegisterFromSource(Registry, Source, Spec, Error) and
    (Error <> '');
end;

var
  App, AppTotal, ProgramActions, DeskActions, PackageActions, PackageCards: LongInt;
  Added, Before: LongInt;
  Error: TActionError;
  Clashes: LongInt;
  FirstClash: string;
  Ok: Boolean;

begin
  Fails := 0;
  Checks := 0;
  ActionRegistryInit(Registry);

  WriteLn('== Аудит дій системи ==');

  ProgramsRegister;
  AppTotal := AppCount;
  Check('програми каркаса зареєстровано', AppTotal > 0);

  ProgramActions := 0;
  Ok := True;
  for App := AppFirstUser to AppFirstUser + AppTotal - 1 do
  begin
    if not AddProgramActions(App, Added) then
      Ok := False;
    Inc(ProgramActions, Added);
  end;
  Check('дії всіх програм каркаса прийнято моделлю', Ok and (ProgramActions > 0));

  Before := Registry.Count;
  Ok := RegisterStandardActions(Registry, Error);
  DeskActions := 0;
  if Ok then
  begin
    DeskActions := Registry.Count - Before;
    for App := Before to Registry.Count - 1 do
      Origin[App] := 'desk';
  end
  else
    WriteLn('  відмова стандартних команд: ', Error);
  Check('стандартні команди стола прийнято моделлю', Ok and (DeskActions > 0));

  PackageActions := 0;
  PackageCards := 0;
  Ok := AddPackageCards(PackageActions, PackageCards);
  Check('дії встановлених пакетів прийнято моделлю', Ok and (PackageCards > 0));

  Clashes := CountIdentifierClashes(FirstClash);
  if Clashes > 0 then
    WriteLn('  конфлікт ідентифікаторів: ', FirstClash);
  Check('той самий ідентифікатор не належить двом джерелам', Clashes = 0);

  Clashes := CountShortcutClashes(FirstClash);
  if Clashes > 0 then
    WriteLn('  конфлікт сполучень: ', FirstClash);
  Check('те саме сполучення не належить двом діям', Clashes = 0);

  Check('усі стандартні команди є в моделі', CountStandardInModel = StandardCount);
  Check('реєстр не порожній', Registry.Count > 0);
  Check('аудит відкидає чуже сполучення', AuditRejectsDuplicateShortcut);
  Check('аудит відкидає повторний ідентифікатор', AuditRejectsDuplicateIdentifier);

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Fails);
  if Fails > 0 then
  begin
    WriteLn('VY_ACTIONS_AUDIT_FAIL');
    Halt(1);
  end;
  WriteLn('VY_ACTIONS_AUDIT_OK');
end.
