{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Аудит усіх дій системи (#1700).

  Модель дій перевіряє кожну декларацію окремо: ідентифікатор унікальний у межах
  джерела, сполучення унікальне в реєстрі. Та ніхто не зводив усі джерела в одне
  місце, тому два джерела могли взяти той самий ідентифікатор, а пошук дії тоді
  поверне першого, хто встиг.

  Самотест робить те, що вимагає #1700: перелічує всі дії системи - програми
  каркаса, стандартні команди стола й дії встановлених пакетів - в одному
  реєстрі, а тоді проганяє по ньому власні детектори конфліктів.

  Навіщо власні детектори, якщо реєстратор і сам відмовляє? Бо реєстратор - це
  перша лінія, а не доказ: він бачить лише те, що через нього пройшло, і
  мовчить про джерела, зібрані інакше. Детектори дивляться на вже зібраний
  реєстр і не залежать від того, хто його наповнював.

  І головне: детектори перевіряються на навмисних двійниках. Самотест, який
  проходить і на зламаних даних, нічого не вартий, тому кожен детектор нижче
  спершу мусить знайти підкинутий йому конфлікт, і лише потім йому вірять на
  справжніх даних.
}
program vy_actions_audit_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, vy_actions, vy_actions_desk, vy_actions_package, vy_card,
  vy_app, vy_programs, vy_cmd;

const
  { Самотест запускають і з кореня дерева, і з ui/. Корінь шукаємо за ознакою
    самого репозиторію, а не за поточною текою: інакше чужа тека packages/ у
    робочій теці підмінила б картки репозиторію, і аудит пройшов би зеленим на
    чужому дереві. }
  RepoMarker = 'ui/src/vy_actions.pas';
  PackageSubdir = 'ui/packages/';
  CardFileName = 'package.card';

var
  Fails, Checks: LongInt;
  Registry: TActionRegistry;
  Origin: array[0..ActionMax - 1] of ShortString;  { звідки прийшла дія }

{ Усі повідомлення йдуть через параметр-константу: прямий WriteLn з не-ASCII
  літералом FPC віддає як '?', і тоді від діагностики лишаються знаки питання. }
procedure Say(const Line: string);
begin
  WriteLn(Line);
end;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    Say('  PASS  ' + Name)
  else
  begin
    Say('  FAIL  ' + Name);
    Inc(Fails);
  end;
end;

procedure Note(const Line: string);
begin
  Say('  ' + Line);
end;

{ Склеює частини й друкує. Кожен не-ASCII літерал передається окремим
  параметром: усередині виразу FPC віддає такий літерал як '?', і саме через це
  діагностика раніше перетворювалась на знаки питання. }
procedure SayJoin(const Parts: array of string);
var
  I: LongInt;
  Line: string;
begin
  Line := '';
  for I := 0 to High(Parts) do
    Line := Line + Parts[I];
  Say(Line);
end;

function SourceName(const Source: TActionSource): ShortString;
begin
  case Source.Kind of
    askApplication: SourceName := 'app';
    askKernel: SourceName := 'kernel';
    askDevice: SourceName := 'device';
    askService: SourceName := 'service';
  else
    SourceName := 'unowned';
  end;
  if Source.Identifier <> '' then
    SourceName := SourceName + ':' + Source.Identifier;
end;

{ Той самий ідентифікатор у двох різних джерелах - мовчазна підміна дії. }
function CrossSourceIdentifierClashes(const Subject: TActionRegistry;
  const Where: array of ShortString; var FirstClash: string): LongInt;
var
  I, J: LongInt;
  Left, Right: ShortString;
begin
  CrossSourceIdentifierClashes := 0;
  FirstClash := '';
  for I := 0 to Subject.Count - 1 do
    for J := I + 1 to Subject.Count - 1 do
      if (Subject.Items[I].Identifier = Subject.Items[J].Identifier) and
         not ActionSourceEqual(Subject.Items[I].Source, Subject.Items[J].Source) then
      begin
        Inc(CrossSourceIdentifierClashes);
        if FirstClash = '' then
        begin
          Left := '';
          Right := '';
          if (I <= High(Where)) then
            Left := Where[I];
          if (J <= High(Where)) then
            Right := Where[J];
          FirstClash := Subject.Items[I].Identifier + ' (' + Left + ' / ' + Right + ')';
        end;
      end;
end;

{ Те саме сполучення в двох дій - людина натискає одну клавішу й отримує
  невідомо що. }
function ShortcutClashes(const Subject: TActionRegistry;
  var FirstClash: string): LongInt;
var
  I, J: LongInt;
begin
  ShortcutClashes := 0;
  FirstClash := '';
  for I := 0 to Subject.Count - 1 do
    for J := I + 1 to Subject.Count - 1 do
      if Subject.Items[I].Shortcut.Present and Subject.Items[J].Shortcut.Present and
         (Subject.Items[I].Shortcut.Key = Subject.Items[J].Shortcut.Key) and
         (Subject.Items[I].Shortcut.Modifiers = Subject.Items[J].Shortcut.Modifiers) then
      begin
        Inc(ShortcutClashes);
        if FirstClash = '' then
          FirstClash := Subject.Items[I].Identifier + ' / ' +
            Subject.Items[J].Identifier;
      end;
end;

{ Скільки стандартних команд стола справді дійшло до моделі. }
function CountStandardInModel: LongInt;
var
  I: LongInt;
begin
  CountStandardInModel := 0;
  for I := 0 to StandardCount - 1 do
    if ActionRegistryFindId(Registry, DeskActionPrefix + StandardId(I)) >= 0 then
      Inc(CountStandardInModel);
end;

{ --- Докази, що детектори не порожні -------------------------------------
  Обидві перевірки будують маленький реєстр із навмисним двійником і вимагають,
  щоб детектор його знайшов. Якщо детектор зламають, ці перевірки впадуть
  раніше, ніж комусь спаде на думку, що «конфліктів немає». }

function MakeSpec(const Identifier: string; Key, Mods: LongInt): TActionSpec;
begin
  MakeSpec := Default(TActionSpec);
  MakeSpec.Identifier := Identifier;
  MakeSpec.Caption := 'audit ' + Identifier;
  MakeSpec.Group := 'audit';
  MakeSpec.Contexts := [acWindow];
  MakeSpec.Availability := aaEnabled;
  MakeSpec.Shortcut.Present := Key > 0;
  MakeSpec.Shortcut.Key := Key;
  MakeSpec.Shortcut.Modifiers := Mods;
end;

{ Два різні джерела можуть узяти один ідентифікатор: модель це дозволяє, і саме
  тому детектор потрібен. Тут двійник реєструється чесно, через реєстратор. }
function DetectorFindsCrossSourceClash: Boolean;
var
  Subject: TActionRegistry;
  Left, Right: TActionSource;
  Error: TActionError;
  Clashes: LongInt;
  FirstClash: string;
begin
  DetectorFindsCrossSourceClash := False;
  ActionRegistryInit(Subject);
  if not ActionSourceCreate(askApplication, 'audit-left', Left, Error) then
    Exit;
  if not ActionSourceCreate(askApplication, 'audit-right', Right, Error) then
    Exit;
  if not ActionRegistryRegisterFromSource(Subject, Left,
    MakeSpec('audit.shared', 0, 0), Error) then
    Exit;
  if not ActionRegistryRegisterFromSource(Subject, Right,
    MakeSpec('audit.shared', 0, 0), Error) then
    Exit;
  Clashes := CrossSourceIdentifierClashes(Subject, ['left', 'right'], FirstClash);
  DetectorFindsCrossSourceClash := Clashes = 1;
end;

{ Два двійники за сполученням реєстратор не пропустить, тому детектор
  перевіряється на реєстрі, складеному в обхід реєстратора: детектор мусить
  бачити конфлікт і там. }
function DetectorFindsShortcutClash: Boolean;
var
  Subject: TActionRegistry;
  Clashes: LongInt;
  FirstClash: string;
begin
  DetectorFindsShortcutClash := False;
  ActionRegistryInit(Subject);
  Subject.Items[0] := MakeSpec('audit.first', 65, ActionModCtrl);
  Subject.Items[1] := MakeSpec('audit.second', 65, ActionModCtrl);
  Subject.Count := 2;
  Clashes := ShortcutClashes(Subject, FirstClash);
  DetectorFindsShortcutClash := Clashes = 1;
end;

{ --- Збирання справжніх дій ---------------------------------------------- }

function MergeIntoAudit(const Source: TActionRegistry; const Who: string;
  var Added: LongInt): Boolean;
var
  I: LongInt;
  Error: TActionError;
begin
  Added := 0;
  MergeIntoAudit := True;
  for I := 0 to Source.Count - 1 do
  begin
    if not ActionRegistryRegisterFromSource(Registry, Source.Items[I].Source,
      Source.Items[I], Error) then
    begin
      SayJoin(['  відмова ', Who, ' / ', Source.Items[I].Identifier, ': ', Error]);
      Exit(False);
    end;
    Origin[Registry.Count - 1] := SourceName(Source.Items[I].Source);
    Inc(Added);
  end;
end;

function AddProgramActions(App: LongInt; var Added: LongInt): Boolean;
var
  Snapshot: TActionRegistry;
begin
  Added := 0;
  AddProgramActions := AppActionSnapshot(App, Snapshot);
  if not AddProgramActions then
    Exit;
  AddProgramActions := MergeIntoAudit(Snapshot, AppTitle(App), Added);
end;

{ Текст картки без класів: картка маленька, рядкового читання досить. }
function ReadTextFile(const Path: string; var Text: string): Boolean;
var
  F: Text;
  Line: string;
begin
  Text := '';
  ReadTextFile := False;
  {$I-} Assign(F, Path); Reset(F); {$I+}
  if IOResult <> 0 then
    Exit;
  while not Eof(F) do
  begin
    ReadLn(F, Line);
    Text := Text + Line + #10;
  end;
  Close(F);
  ReadTextFile := True;
end;

{ Корінь репозиторію: найближча тека вгору, у якій лежить модель дій.
  Порожній рядок означає, що ми не в дереві - і тоді картки не перевіряються. }
function FindRepoRoot: string;
var
  Dir, Parent: string;
begin
  FindRepoRoot := '';
  Dir := GetCurrentDir;
  while Dir <> '' do
  begin
    if FileExists(Dir + PathDelim + RepoMarker) then
      Exit(Dir);
    Parent := ExtractFileDir(Dir);
    if (Parent = '') or (Parent = Dir) then
      Exit('');
    Dir := Parent;
  end;
end;

{ Дії встановлених пакетів: справжні картки з дерева, а не вигадані.
  Truncated стає True, коли реєстр упирається в стелю: це не конфлікт, і
  мовчати про нього не можна - інакше «0 конфліктів» означало б «не дивились». }
function AddPackageCards(var Added, Cards: LongInt; var Truncated: Boolean): Boolean;
var
  Info: TSearchRec;
  Card: TCard;
  Text, Error, Root: string;
  Before, I: LongInt;
  PackageError: TActionError;
begin
  Added := 0;
  Cards := 0;
  Truncated := False;
  AddPackageCards := True;
  Root := FindRepoRoot;
  if Root = '' then
  begin
    SayJoin(['  не знайдено корінь репозиторію (ознака ', RepoMarker, ')']);
    Exit;
  end;
  Root := Root + PathDelim + PackageSubdir;
  if FindFirst(Root + '*', faDirectory, Info) <> 0 then
    Exit;
  repeat
    if (Info.Name = '') or (Info.Name = '.') or (Info.Name = '..') or
       ((Info.Attr and faDirectory) = 0) then
      Continue;
    if not ReadTextFile(Root + Info.Name + PathDelim + CardFileName, Text) then
      Continue;
    if Registry.Count + 16 > ActionMax then
    begin
      Truncated := True;
      Continue;
    end;
    if not CardParse(Text, Card, Error) then
    begin
      SayJoin(['  картка ', Info.Name, ' не розібрана: ', Error]);
      AddPackageCards := False;
      Continue;
    end;
    Inc(Cards);
    Before := Registry.Count;
    if not CardMenuActionsRegister(Registry, Card, PackageError) then
    begin
      { Відкату немає за побудовою, тож походження дописуємо і для того, що
        встигло увійти: інакше конфлікт назве порожнє джерело. }
      for I := Before to Registry.Count - 1 do
        Origin[I] := 'pkg:' + string(Card.Id);
      SayJoin(['  картка ', Info.Name, ' відкинута: ', PackageError]);
      AddPackageCards := False;
      Continue;
    end;
    for I := Before to Registry.Count - 1 do
      Origin[I] := 'pkg:' + string(Card.Id);
    Inc(Added, Registry.Count - Before);
  until FindNext(Info) <> 0;
  FindClose(Info);
end;

var
  App, AppTotal, ProgramActions, DeskActions, PackageActions, PackageCards: LongInt;
  Added, Before: LongInt;
  Error: TActionError;
  Clashes: LongInt;
  FirstClash: string;
  Truncated: Boolean;
  Ok: Boolean;

begin
  Fails := 0;
  Checks := 0;
  ActionRegistryInit(Registry);

  Say('== Аудит дій системи ==');

  { Спершу - чи вірити детекторам. }
  Check('детектор знаходить ідентифікатор у двох джерелах',
    DetectorFindsCrossSourceClash);
  Check('детектор знаходить сполучення у двох дій', DetectorFindsShortcutClash);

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
    SayJoin(['  відмова стандартних команд: ', Error]);
  Check('стандартні команди стола прийнято моделлю', Ok and (DeskActions > 0));

  PackageActions := 0;
  PackageCards := 0;
  Truncated := False;
  Ok := AddPackageCards(PackageActions, PackageCards, Truncated);
  Check('дії встановлених пакетів прийнято моделлю', Ok and (PackageCards > 0));
  if Truncated then
    SayJoin(['  SKIP  реєстр заповнений (ActionMax=', IntToStr(ActionMax),
      '), частину карток не перевірено']);

  Clashes := CrossSourceIdentifierClashes(Registry, Origin, FirstClash);
  if Clashes > 0 then
    SayJoin(['  конфлікт ідентифікаторів: ', FirstClash]);
  Check('той самий ідентифікатор не належить двом джерелам', Clashes = 0);

  Clashes := ShortcutClashes(Registry, FirstClash);
  if Clashes > 0 then
    SayJoin(['  конфлікт сполучень: ', FirstClash]);
  Check('те саме сполучення не належить двом діям', Clashes = 0);

  Check('усі стандартні команди є в моделі', CountStandardInModel = StandardCount);
  Check('реєстр не порожній', Registry.Count > 0);

  Say('');
  SayJoin(['Перевірок: ', IntToStr(Checks), ', провалів: ', IntToStr(Fails),
    ', дій у реєстрі: ', IntToStr(Registry.Count)]);
  if Fails > 0 then
  begin
    Say('VY_ACTIONS_AUDIT_FAIL');
    Halt(1);
  end;
  Say('VY_ACTIONS_AUDIT_OK');
end.
