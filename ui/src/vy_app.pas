{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Каркас програми (ADR 0035). Програма оголошує назву, дії та як себе намалювати;
  вікно, стрічку меню, клавіші й вуса дає система. Той самий код працює у "Вишні"
  на хості й у власному ядрі: файлів, SysUtils і динамічної пам'яті тут нема.

  Два види програм. Нова (AppDefine) не має нічого свого, крім дій і малювання.
  Наявна з власним вікном (AppAdopt: редактор, Командер) оголошує дії як команди,
  які вже вміє виконувати, і дістає з них ту саму стрічку меню та вуса.

  Зразок: vy_lichylnyk. Нова програма реєструється у vy_programs.
}
unit vy_app;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types,
  vy_actions_search,
  vy_region, vy_cells, vy_actions, vy_action_dispatch, vy_krona, vy_wm_menu, vy_wm_star, vy_wm_windows, vy_wm_core;

const
  AppFirstUser = 8;      { номери програм у TWm.Apps: перші вісім зайняті системою }
  AppUserMax = AppMax - AppFirstUser;
  AppSearchMax = 64;
  CmdLaunch = 300;       { CmdLaunch + P: відкрити програму P }

type
  { Тимчасовий перехідний тип для старих читачів; новий код використовує копії. }
  PActionRegistry = ^TActionRegistry;

  TAppSearchHit = record
    App: LongInt;
    ActionIndex: LongInt;
    Score: LongInt;
  end;

  TAppSearchResult = record
    Count: LongInt;
    Hits: array[0..AppSearchMax - 1] of TAppSearchHit;
  end;

  TAppProc = procedure;
  TAppDraw = procedure(var G: TCellGrid);
  { True, якщо програма взяла клавішу (набір тексту, стрілки). Дії з меню сюди не входять. }
  TAppKey = function(Key, Mods: LongInt): Boolean;
  { Єдиний обробник команд для наявного системного вікна. }
  TAppCommandProc = procedure(var Wm: TWm; App, Cmd: LongInt;
    var Damage: TRegion);


{ Нова програма: її номер або -1, якщо місця нема чи назва порожня. }
function AppDefine(const Name: string; Cols, Rows: LongInt; Draw: TAppDraw): LongInt;
procedure AppOnKey(P: LongInt; OnKey: TAppKey);
{ Прив'язує callback до AppAdopt. Він не визначає, чи команду спожито: це вирішує диспетчер після пошуку команди й перевірки Крони. }
procedure AppOnCommand(P: LongInt; Handler: TAppCommandProc);
{ Дія програми. Menu це заголовок у стрічці, Shortcut '' або затверджена комбінація
  (docs/UI-SHORTCUTS.md). False і пояснення в AppError, якщо оголошення негодяще. }
function AppAction(P: LongInt; const Id, Menu, Caption, Shortcut: string; Run: TAppProc): Boolean;
{ Вмикає або вимикає дію; для вимкненої потрібна причина. }
function AppEnable(P: LongInt; const Id: string; Enabled: Boolean; const Reason: string): Boolean;
function AppError: string;

{ Програма з власним вікном: AppId це її номер у TWm.Apps, Kind вид її вікна.
  Повертає AppId або -1. Далі всі виклики приймають цей номер. }
function AppAdopt(const Name: string; AppId, Kind: LongInt): LongInt;
function AppDeclared(App: LongInt): Boolean;
{ Дія, яку виконує наявна команда Cmd (системна cm... або програмна CmdAppBase + N). }
function AppCommand(P: LongInt; const Id, Menu, Caption, Shortcut: string; Cmd: LongInt): Boolean;
{ Риска перед наступною оголошеною дією. }
procedure AppSeparator(P: LongInt);
{ Дія йде на вуса (у порядку викликів). Без жодного виклику беруться перші доступні. }
procedure AppWhisker(P: LongInt; const Id: string);

{ Безпечна проєкція дій програми з єдиного реєстру Крони. Повертає копії,
  не mutable pointer; локальний порядок відповідає індексам меню й вусів. }
function AppActionCount(P: LongInt): LongInt;
function AppActionSnapshot(P: LongInt; var Snapshot: TActionRegistry): Boolean;
{ Додає власну дію програми до Крони без автоматичної прив'язки до меню. }
function AppActionRegister(P: LongInt; const Action: TActionSpec;
  var Error: TActionError): Boolean;
{ Знаходить дію у локальній проєкції програми. }
function AppActionFind(P: LongInt; const Id: string): LongInt;
{ Читає копію дії з локальної проєкції програми. }
function AppActionAt(P, Index: LongInt; var Action: TActionSpec): Boolean;
{ Тимчасовий snapshot-pointer для застарілого Інсталятора.
  Не змінювати й не зберігати після наступного виклику AppActionRegistry;
  новий код має використовувати AppActionSnapshot/AppActionAt. }
function AppActionRegistry(P: LongInt): PActionRegistry;
{ Додає системне джерело до проєкції вікна, не змінюючи його власника. }
function AppAddSource(P: LongInt; const Source: TActionSource): Boolean;

{ Спільні операції для системних джерел, драйверів і служб Крони.
  Жодна з них не повертає змінюваного доступу до внутрішніх реєстрів. }
function AppKronaConnectSource(const Source: TActionSource;
  const Specs: array of TActionSpec; OwnerContext: LongInt;
  Execute: TActionExecutorProc; var Error: TActionError): Boolean;
function AppKronaRegisterSource(const Source: TActionSource;
  OwnerContext: LongInt; Execute: TActionExecutorProc;
  var Error: TActionError): Boolean;
function AppKronaRegisterAction(const Source: TActionSource;
  const Action: TActionSpec; var Error: TActionError): Boolean;
function AppKronaSetActionState(const Source: TActionSource;
  const Identifier: string; Availability: TActionAvailability;
  const DisabledReason: string; Checked: Boolean;
  var Error: TActionError): Boolean;
function AppKronaReadAction(Index: LongInt; var Action: TActionSpec): Boolean;

{ Перевіряє команду AppAdopt через той самий диспетчер Крони перед передачею
  до наявного системного обробника у vy_run. }
function AppCommandDispatch(P, Cmd: LongInt): Boolean;
{ True означає, що команду AppAdopt розпізнано й спожито. Відома вимкнена команда також споживається, але callback не викликається. }
function AppDispatchCommand(var Wm: TWm; P, Cmd: LongInt;
  var Damage: TRegion): Boolean;
{ Дає зареєстрованій дії заголовок меню. Для власної дії програми потрібен Run;
  зовнішню дію виконує власник джерела Крони, тому Run для неї має бути nil.
  Повертає False і пояснення в AppError, якщо дія непридатна чи вже прив'язана. }
function AppActionBind(P: LongInt; const Id, Menu: string; Run: TAppProc): Boolean;
{ Кладе стрічку меню програми у Wm. Для програм AppDefine це робить AppOpen. }
procedure AppBuildMenu(var Wm: TWm; P: LongInt);

{ Пошук дії в усіх зареєстрованих програмах каркаса.

  Включає AppDefine і AppAdopt. Повертає лише прив'язані до меню дії:
  незавершені декларації зовнішніх реєстраторів не є командами UI.
  Порядок - за оцінкою; при рівних оцінках порядок слотів програм
  і реєстру зберігається, тож результат стабільний між запусками. }
function AppSearchActions(const Query: ShortString): TAppSearchResult;
{ Безпечне читання знайденої дії для UI: назва програми, специфікація й команда.
  Віддає копію, а не mutable pointer до внутрішнього реєстру. }
function AppSearchActionInfo(const Hit: TAppSearchHit; var ProgramName: ShortString;
  var Action: TActionSpec; var Command: LongInt): Boolean;
{ Кількість програм AppDefine; вони мають номери AppFirstUser .. AppFirstUser+AppCount-1. }
function AppCount: LongInt;
function AppTitle(P: LongInt): string;
{ Чи належить вікно з цим AppId каркасу. }
function AppOwns(App: LongInt): Boolean;

{ Відкриває вікно програми або виносить наявне наперед. }
function AppOpen(var Wm: TWm; P: LongInt; var Damage: TRegion): Boolean;
{ Клавіша для активної програми каркасу: дія з меню або власна клавіша. }
function AppKeyEvent(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
{ Системне сполучення має перевагу над сполученням активної програми
  (docs/UI-SHORTCUTS.md). Шукає в реєстрах усіх програм дію групи 'system'
  з такою клавішею; повертає номер програми або -1. }
function AppSystemShortcut(Key, Mods: LongInt; var ActionIndex: LongInt): LongInt;
{ Єдина точка виконання системного сполучення з будь-якого вікна. }
function AppHandleSystemShortcut(var Wm: TWm; Key, Mods: LongInt;
  var Damage: TRegion): Boolean;
{ Права кнопка в активному вікні програми: вуса з її доступними діями. }
function AppContextMenu(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
{ Виконує команди програм каркасу з черги віконного менеджера. }
procedure AppDispatch(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_events, vy_cmd, vy_star, vy_actions_system, vy_actions_power_menu,
  vy_actions_bazar, vy_utf8;

const
  { Перенесено з interface (#3390, менша видима поверхня): вживаються лише тут. }
  AppActionMax = 32;     { дій у однієї програми }
  AppSourceMax = 4;      { основне джерело програми та системні джерела її вікна }

type
  TProgram = record
    Declared: Boolean;
    Kind: LongInt;
    Name: string;
    Cmd: array[0..AppActionMax - 1] of LongInt;
    Separated: array[0..AppActionMax - 1] of Boolean;
    PendingSeparator: Boolean;
    Whisker: array[0..StarAppMax - 1] of LongInt;
    Whiskers: LongInt;
    Draw: TAppDraw;
    OnKey: TAppKey;
    OnCommand: TAppCommandProc;
    Grid: TCellGrid;
    Source: TActionSource;
    Sources: array[0..AppSourceMax - 1] of TActionSource;
    SourceCount: LongInt;
    ActionCount: LongInt;
    Run: array[0..AppActionMax - 1] of TAppProc;
    Menu: array[0..AppActionMax - 1] of string[31];
    Changed: Boolean;    { стан дій змінився: меню треба скласти наново }
  end;

var
  Programs: array[0..AppMax - 1] of TProgram;   { індекс це AppId }
  Count: LongInt = 0;
  LastError: string[127] = '';
  Krona: TKrona;
  KronaReady: Boolean = False;
  LegacyActionSnapshot: TActionRegistry;
  LegacyActionSnapshotOwner: LongInt = -1;
  SearchProjectionSnapshot: TActionRegistry;

function Valid(P: LongInt): Boolean; forward;

function EnsureKrona: Boolean;
begin
  if not KronaReady then
  begin
    KronaInit(Krona);
    KronaReady := True;
  end;
  EnsureKrona := True;
end;

function ProgramSourceCreate(P: LongInt; var Source: TActionSource;
  var Error: TActionError): Boolean;
var
  Number: ShortString;
begin
  Str(P, Number);
  ProgramSourceCreate := ActionSourceCreate(askApplication, 'program-' + Number,
    Source, Error);
end;

function ExecuteProgramAction(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
begin
  ExecuteProgramAction := False;
  if not Valid(OwnerContext) then
    Exit;
  if not KronaReadAction(Krona, ActionIndex, Action) then
    Exit;
  ExecuteProgramAction := ActionSourceEqual(Action.Source, Programs[OwnerContext].Source);
end;

procedure RefreshLegacyActionSnapshot(P: LongInt); forward;

function ProgramActionSnapshot(P: LongInt; var Snapshot: TActionRegistry): Boolean;
var
  SourceIndex, I, SourceCount, GlobalIndex: LongInt;
  Action: TActionSpec;
begin
  ActionRegistryInit(Snapshot);
  ProgramActionSnapshot := False;
  if not Valid(P) or (Programs[P].SourceCount < 1) or
     (Programs[P].SourceCount > AppSourceMax) then
    Exit;
  for SourceIndex := 0 to Programs[P].SourceCount - 1 do
  begin
    SourceCount := KronaSourceActionCount(Krona, Programs[P].Sources[SourceIndex]);
    if (SourceCount < 0) or (SourceCount > ActionMax - Snapshot.Count) then
      Exit;
    for I := 0 to SourceCount - 1 do
    begin
      if not KronaReadSourceAction(Krona, Programs[P].Sources[SourceIndex],
        I, Action, GlobalIndex) then
        Exit;
      Snapshot.Items[Snapshot.Count] := Action;
      Inc(Snapshot.Count);
    end;
  end;
  ProgramActionSnapshot := Snapshot.Count = Programs[P].ActionCount;
end;

function ProgramActionShortcut(P, Key, Mods: LongInt; SystemOnly: Boolean;
  var ActionIndex: LongInt): Boolean;
var
  I: LongInt;
  Action: TActionSpec;
begin
  ProgramActionShortcut := False;
  ActionIndex := -1;
  if not Valid(P) then
    Exit;
  for I := 0 to Programs[P].ActionCount - 1 do
    if AppActionAt(P, I, Action) and Action.Shortcut.Present and
       (Action.Shortcut.Key = Key) and (Action.Shortcut.Modifiers = Mods) and
       (not SystemOnly or (Action.Group = 'system')) then
    begin
      ActionIndex := I;
      Exit(True);
    end;
end;

function AppSystemShortcut(Key, Mods: LongInt; var ActionIndex: LongInt): LongInt;
var
  P, I: LongInt;
begin
  AppSystemShortcut := -1;
  ActionIndex := -1;
  for P := 0 to AppMax - 1 do
    if Valid(P) and ProgramActionShortcut(P, Key, Mods, True, I) then
    begin
      ActionIndex := I;
      Exit(P);
    end;
end;

function AppSearchActions(const Query: ShortString): TAppSearchResult;
var
  P, I, S, K, ActionIndex: LongInt;
  Local: TActionSearchResult;
begin
  AppSearchActions.Count := 0;
  if Query = '' then
    Exit;
  { AppDefine й AppAdopt читають свої проєкції з одного реєстру Крони. }
  for P := 0 to AppMax - 1 do
    if Programs[P].Declared and
       ProgramActionSnapshot(P, SearchProjectionSnapshot) then
    begin
      Local := ActionSearch(SearchProjectionSnapshot, Query);
      for I := 0 to Local.Count - 1 do
      begin
        ActionIndex := Local.Hits[I].Index;
        { Неприв'язані декларації не є командами UI. }
        if (ActionIndex < 0) or (ActionIndex >= Programs[P].ActionCount) or
           (ActionIndex >= AppActionMax) then
          Continue;
        if Programs[P].Menu[ActionIndex] = '' then
          Continue;
        S := Local.Hits[I].Score;
        { ActionSearch уже знижує оцінку недоступної дії рівно на одиницю. }
        if (AppSearchActions.Count = AppSearchMax) and
           (S <= AppSearchActions.Hits[AppSearchMax - 1].Score) then
          Continue;
        K := AppSearchActions.Count;
        if K = AppSearchMax then
          Dec(K);
        while (K > 0) and (AppSearchActions.Hits[K - 1].Score < S) do
        begin
          AppSearchActions.Hits[K] := AppSearchActions.Hits[K - 1];
          Dec(K);
        end;
        AppSearchActions.Hits[K].App := P;
        AppSearchActions.Hits[K].ActionIndex := ActionIndex;
        AppSearchActions.Hits[K].Score := S;
        if AppSearchActions.Count < AppSearchMax then
          Inc(AppSearchActions.Count);
      end;
    end;
end;

function AppSearchActionInfo(const Hit: TAppSearchHit; var ProgramName: ShortString;
  var Action: TActionSpec; var Command: LongInt): Boolean;
var
  P, I: LongInt;
begin
  AppSearchActionInfo := False;
  ProgramName := '';
  Action := Default(TActionSpec);
  Command := -1;
  P := Hit.App;
  I := Hit.ActionIndex;
  if (P < 0) or (P >= AppMax) or not Programs[P].Declared then
    Exit;
  if (I < 0) or (I >= Programs[P].ActionCount) or (I >= AppActionMax) then
    Exit;
  if Programs[P].Menu[I] = '' then
    Exit;
  if not AppActionAt(P, I, Action) then
    Exit;
  ProgramName := Programs[P].Name;
  Command := Programs[P].Cmd[I];
  AppSearchActionInfo := True;
end;

function AppError: string;
begin
  AppError := LastError;
end;

function Valid(P: LongInt): Boolean;
begin
  Valid := (P >= 0) and (P < AppMax) and Programs[P].Declared;
end;

function AppDeclared(App: LongInt): Boolean;
begin
  AppDeclared := Valid(App);
end;

function AppCount: LongInt;
begin
  AppCount := Count;
end;

function AppTitle(P: LongInt): string;
begin
  if Valid(P) then AppTitle := Programs[P].Name else AppTitle := '';
end;

function AppOwns(App: LongInt): Boolean;
begin
  AppOwns := (App >= AppFirstUser) and Valid(App);
end;

function HasMenuTitle(P: LongInt; const Menu: string): Boolean;
var
  I: LongInt;
begin
  HasMenuTitle := False;
  for I := 0 to Programs[P].ActionCount - 1 do
    if Programs[P].Menu[I] = Menu then
      Exit(True);
end;

function MenuTitleCount(P: LongInt): LongInt;
var
  I, J: LongInt;
  Seen: Boolean;
begin
  MenuTitleCount := 0;
  for I := 0 to Programs[P].ActionCount - 1 do
    if Programs[P].Menu[I] <> 'Файл' then
    begin
      Seen := False;
      for J := 0 to I - 1 do
        if Programs[P].Menu[J] = Programs[P].Menu[I] then
        begin
          Seen := True;
          Break;
        end;
      if not Seen then
        Inc(MenuTitleCount);
    end;
end;

{ Кількість пунктів після реєстрації нової дії, включно з рисками.
  "Файл" резервує риску й "Закрити вікно"; "Вікно" зарезервоване повністю. }
function MenuItemsAfterAppend(P: LongInt; const Menu: string): LongInt;
var
  I, Seen: LongInt;
begin
  MenuItemsAfterAppend := 0;
  Seen := 0;
  for I := 0 to Programs[P].ActionCount - 1 do
    if Programs[P].Menu[I] = Menu then
    begin
      if Programs[P].Separated[I] and (Seen > 0) then
        Inc(MenuItemsAfterAppend);
      Inc(MenuItemsAfterAppend);
      Inc(Seen);
    end;
  if Programs[P].PendingSeparator and (Seen > 0) then
    Inc(MenuItemsAfterAppend);
  Inc(MenuItemsAfterAppend);  { нова дія }
  if Menu = 'Файл' then
  begin
    { Повна системна група резервує риску, дві power-дії, риску й закриття.
      Якщо програма вже оголосила обидві дії, лишаються лише риска й закриття. }
    if (AppActionFind(P, SystemActionShutdown) < 0) or
       (AppActionFind(P, SystemActionReboot) < 0) then
      Inc(MenuItemsAfterAppend, 5)
    else
      Inc(MenuItemsAfterAppend, 2);
  end;
end;

function Init(P, Kind: LongInt; const Name: string): Boolean;
var
  Error: TActionError;
begin
  Init := False;
  EnsureKrona;
  Programs[P].Declared := True;
  Programs[P].Kind := Kind;
  Programs[P].Name := Name;
  Programs[P].Draw := nil;
  Programs[P].OnKey := nil;
  Programs[P].OnCommand := nil;
  Programs[P].PendingSeparator := False;
  Programs[P].Whiskers := 0;
  Programs[P].ActionCount := 0;
  Programs[P].SourceCount := 0;
  Programs[P].Changed := False;
  if not ProgramSourceCreate(P, Programs[P].Source, Error) then
  begin
    Programs[P].Declared := False;
    LastError := Error;
    Exit;
  end;
  if not KronaRegisterSource(Krona, Programs[P].Source, P,
    @ExecuteProgramAction, Error) then
  begin
    Programs[P].Declared := False;
    LastError := Error;
    Exit;
  end;
  Programs[P].Sources[0] := Programs[P].Source;
  Programs[P].SourceCount := 1;
  Init := True;
end;

{ Скільки ЛІТЕР у рядку UTF-8 (байтів у ньому буває вдвічі більше). }
function Utf8CharCount(const S: string): LongInt;
var
  P: LongInt;
begin
  Utf8CharCount := 0;
  P := 1;
  while P <= Length(S) do
  begin
    NextUtf8CodePoint(RawByteString(S), P);
    Inc(Utf8CharCount);
  end;
end;

function AppAdopt(const Name: string; AppId, Kind: LongInt): LongInt;
begin
  LastError := '';
  { Межа - 31 ЛІТЕРА, а не 31 байт: у UTF-8 кирилична літера займає два
    байти, і байтова межа вполовинила б довжину назви («Панель
    налаштувань» - 18 літер, 35 байтів, і раніше її відкидало). Поле Name
    тому більше не ShortString[31]: інакше воно мовчки різало б назву. }
  if (Name = '') or (Utf8CharCount(Name) > 31) or (AppId < 0) or
     (AppId >= AppFirstUser) or Valid(AppId) then
  begin
    LastError := 'потрібна назва до 31 літери й вільний системний номер';
    Exit(-1);
  end;
  if not Init(AppId, Kind, Name) then
    Exit(-1);
  AppAdopt := AppId;
end;

function AppDefine(const Name: string; Cols, Rows: LongInt; Draw: TAppDraw): LongInt;
begin
  LastError := '';
  if (Name = '') or (Length(Name) > 31) or (not Assigned(Draw)) then
    LastError := 'програмі потрібні назва до 31 байта й малювання'
  else if Count >= AppUserMax then
    LastError := 'немає місця для ще однієї програми';
  if LastError <> '' then
    Exit(-1);
  AppDefine := AppFirstUser + Count;
  Inc(Count);
  if not Init(AppDefine, 6, Name) then
  begin
    Dec(Count);
    AppDefine := -1;
    Exit;
  end;
  Programs[AppDefine].Draw := Draw;
  GridInit(Programs[AppDefine].Grid, Cols, Rows);
end;

procedure AppOnKey(P: LongInt; OnKey: TAppKey);
begin
  if Valid(P) then
    Programs[P].OnKey := OnKey;
end;

procedure AppOnCommand(P: LongInt; Handler: TAppCommandProc);
begin
  if Valid(P) and not AppOwns(P) then
    Programs[P].OnCommand := Handler;
end;

{ Спільне оголошення; Cmd < 0 означає власний обробник Run. }
function Declare(P: LongInt; const Id, Menu, Caption, Shortcut: string; Run: TAppProc;
  Cmd: LongInt): Boolean;
var
  Spec: TActionSpec;
  Err: TActionError;
  Key, Mods, I: LongInt;
begin
  Declare := False;
  LastError := '';
  if (not Valid(P)) or (Menu = '') or (Menu = 'Вікно') then
    LastError := 'дії потрібні програма й власний заголовок меню'
  else if Length(Menu) > 31 then
    LastError := 'заголовок меню перевищує 31 байт'
  else if Length(Caption) > 63 then
    LastError := 'підпис пункту меню перевищує 63 байти'
  else if Length(Id) > ActionIdentifierMax then
    LastError := 'ідентифікатор дії перевищує 63 байти'
  else if (Menu <> 'Файл') and (not HasMenuTitle(P, Menu)) and
          (MenuTitleCount(P) >= MenuTitles - 2) then
    LastError := 'забагато заголовків меню: максимум 8, крім "Файл" і "Вікно"'
  else if MenuItemsAfterAppend(P, Menu) > MenuItemMax then
    LastError := 'меню "' + Menu + '" заповнене: максимум 16 пунктів з розділювачами'
  else if Programs[P].ActionCount >= AppActionMax then
    LastError := 'забагато дій в одній програмі';
  if LastError <> '' then
    Exit;
  Spec := Default(TActionSpec);
  Spec.Identifier := Id;
  Spec.Caption := Caption;
  Spec.Group := 'app';
  Spec.Order := Programs[P].ActionCount;
  Spec.Contexts := [acWindow];
  if Shortcut <> '' then
  begin
    if not (ParseBinding(Shortcut, Key, Mods) and AppSpecApproved(Key, Mods)) then
    begin
      LastError := 'незатверджена комбінація клавіш: ' + Shortcut;
      Exit;
    end;
    Spec.Shortcut.Present := True;
    Spec.Shortcut.Key := Key;
    Spec.Shortcut.Modifiers := Mods;
  end;
  I := Programs[P].ActionCount;
  if not AppActionRegister(P, Spec, Err) then
  begin
    LastError := Err;
    Exit;
  end;
  Programs[P].Run[I] := Run;
  Programs[P].Menu[I] := Menu;
  if Cmd < 0 then
    Programs[P].Cmd[I] := CmdAppBase + I
  else
    Programs[P].Cmd[I] := Cmd;
  Programs[P].Separated[I] := Programs[P].PendingSeparator;
  Programs[P].PendingSeparator := False;
  Declare := True;
end;

function AppAction(P: LongInt; const Id, Menu, Caption, Shortcut: string; Run: TAppProc): Boolean;
begin
  if (not AppOwns(P)) or (not Assigned(Run)) then
  begin
    LastError := 'дії потрібні програма й обробник';
    Exit(False);
  end;
  AppAction := Declare(P, Id, Menu, Caption, Shortcut, Run, -1);
end;

function AppCommand(P: LongInt; const Id, Menu, Caption, Shortcut: string; Cmd: LongInt): Boolean;
begin
  if (not Valid(P)) or AppOwns(P) or (Cmd < 0) then
  begin
    LastError := 'команди оголошує лише програма з власним вікном';
    Exit(False);
  end;
  AppCommand := Declare(P, Id, Menu, Caption, Shortcut, nil, Cmd);
end;

procedure AppSeparator(P: LongInt);
begin
  if Valid(P) then
    Programs[P].PendingSeparator := True;
end;

procedure AppWhisker(P: LongInt; const Id: string);
var
  I: LongInt;
begin
  if (not Valid(P)) or (Programs[P].Whiskers >= StarAppMax) then
    Exit;
  I := AppActionFind(P, Id);
  if I < 0 then
    Exit;
  Programs[P].Whisker[Programs[P].Whiskers] := I;
  Inc(Programs[P].Whiskers);
end;

function AppEnable(P: LongInt; const Id: string; Enabled: Boolean; const Reason: string): Boolean;
var
  Err: TActionError;
  A: TActionAvailability;
  Existing: TActionSpec;
  EffectiveReason: TActionReason;
begin
  AppEnable := False;
  if not Valid(P) then
    Exit;
  if Enabled then
    A := aaEnabled
  else
    A := aaDisabled;
  if Enabled then
    EffectiveReason := ''
  else
    EffectiveReason := Reason;
  if AppActionAt(P, AppActionFind(P, Id), Existing) and
     (Existing.Availability = A) and
     (Existing.DisabledReason = EffectiveReason) then
    Exit(True);
  if not AppActionAt(P, AppActionFind(P, Id), Existing) then
  begin
    LastError := 'дію не знайдено у проєкції програми';
    Exit(False);
  end;
  AppEnable := KronaSetActionState(Krona, Existing.Source, Id, A,
    EffectiveReason, Existing.Checked, Err);
  if AppEnable then
  begin
    Programs[P].Changed := True;
    RefreshLegacyActionSnapshot(P);
  end
  else
    LastError := Err;
end;

function AppActionRegistry(P: LongInt): PActionRegistry;
begin
  AppActionRegistry := nil;
  if not ProgramActionSnapshot(P, LegacyActionSnapshot) then
    Exit;
  LegacyActionSnapshotOwner := P;
  AppActionRegistry := @LegacyActionSnapshot;
end;

procedure RefreshLegacyActionSnapshot(P: LongInt);
begin
  if LegacyActionSnapshotOwner = P then
    ProgramActionSnapshot(P, LegacyActionSnapshot);
end;
function AppActionCount(P: LongInt): LongInt;
begin
  AppActionCount := -1;
  if not Valid(P) then
    Exit;
  AppActionCount := Programs[P].ActionCount;
end;
function AppActionSnapshot(P: LongInt; var Snapshot: TActionRegistry): Boolean;
begin
  AppActionSnapshot := ProgramActionSnapshot(P, Snapshot);
end;

function AppActionRegister(P: LongInt; const Action: TActionSpec;
  var Error: TActionError): Boolean;
begin
  Error := '';
  if not Valid(P) then
  begin
    Error := 'невідома програма';
    Exit(False);
  end;
  if Programs[P].ActionCount >= AppActionMax then
  begin
    Error := 'забагато дій в одній програмі';
    Exit(False);
  end;
  AppActionRegister := KronaRegisterAction(Krona, Programs[P].Source, Action, Error);
  if AppActionRegister then
  begin
    Inc(Programs[P].ActionCount);
    Programs[P].Changed := True;
    RefreshLegacyActionSnapshot(P);
  end;
end;

function AppActionFind(P: LongInt; const Id: string): LongInt;
var
  SourceIndex, I, SourceCount, LocalIndex, GlobalIndex: LongInt;
  Action: TActionSpec;
begin
  AppActionFind := -1;
  if not Valid(P) or (Programs[P].SourceCount < 1) or
     (Programs[P].SourceCount > AppSourceMax) then
    Exit;
  LocalIndex := 0;
  for SourceIndex := 0 to Programs[P].SourceCount - 1 do
  begin
    SourceCount := KronaSourceActionCount(Krona, Programs[P].Sources[SourceIndex]);
    if SourceCount < 0 then
      Exit(-1);
    for I := 0 to SourceCount - 1 do
    begin
      if not KronaReadSourceAction(Krona, Programs[P].Sources[SourceIndex],
        I, Action, GlobalIndex) then
        Exit(-1);
      if Action.Identifier = Id then
        Exit(LocalIndex);
      Inc(LocalIndex);
    end;
  end;
end;

function AppActionAt(P, Index: LongInt; var Action: TActionSpec): Boolean;
var
  SourceIndex, SourceCount, Remaining, GlobalIndex: LongInt;
begin
  Action := Default(TActionSpec);
  AppActionAt := False;
  if not Valid(P) or (Index < 0) or (Index >= Programs[P].ActionCount) or
     (Programs[P].SourceCount < 1) or
     (Programs[P].SourceCount > AppSourceMax) then
    Exit;
  Remaining := Index;
  for SourceIndex := 0 to Programs[P].SourceCount - 1 do
  begin
    SourceCount := KronaSourceActionCount(Krona, Programs[P].Sources[SourceIndex]);
    if SourceCount < 0 then
      Exit;
    if Remaining < SourceCount then
      Exit(KronaReadSourceAction(Krona, Programs[P].Sources[SourceIndex],
        Remaining, Action, GlobalIndex));
    Dec(Remaining, SourceCount);
  end;
end;

function AppAddSource(P: LongInt; const Source: TActionSource): Boolean;
var
  I, SourceCount: LongInt;
begin
  AppAddSource := False;
  if not Valid(P) or not ActionSourceValid(Source) or
     (Programs[P].SourceCount < 1) or
     (Programs[P].SourceCount >= AppSourceMax) then
    Exit;
  for I := 0 to Programs[P].SourceCount - 1 do
    if ActionSourceEqual(Programs[P].Sources[I], Source) then
      Exit(True);
  SourceCount := KronaSourceActionCount(Krona, Source);
  if (SourceCount < 0) or (SourceCount > AppActionMax - Programs[P].ActionCount) then
    Exit;
  Programs[P].Sources[Programs[P].SourceCount] := Source;
  Inc(Programs[P].SourceCount);
  for I := 0 to SourceCount - 1 do
  begin
    Programs[P].Run[Programs[P].ActionCount] := nil;
    Programs[P].Menu[Programs[P].ActionCount] := '';
    Programs[P].Cmd[Programs[P].ActionCount] := -1;
    Programs[P].Separated[Programs[P].ActionCount] := False;
    Inc(Programs[P].ActionCount);
  end;
  Programs[P].Changed := True;
  AppAddSource := True;
end;
function AppKronaConnectSource(const Source: TActionSource;
  const Specs: array of TActionSpec; OwnerContext: LongInt;
  Execute: TActionExecutorProc; var Error: TActionError): Boolean;
begin
  EnsureKrona;
  AppKronaConnectSource := KronaConnectSource(Krona, Source, Specs, OwnerContext, Execute, Error);
end;

function AppKronaRegisterSource(const Source: TActionSource;
  OwnerContext: LongInt; Execute: TActionExecutorProc;
  var Error: TActionError): Boolean;
begin
  EnsureKrona;
  AppKronaRegisterSource := KronaRegisterSource(Krona, Source, OwnerContext, Execute, Error);
end;

function AppKronaRegisterAction(const Source: TActionSource;
  const Action: TActionSpec; var Error: TActionError): Boolean;
begin
  EnsureKrona;
  AppKronaRegisterAction := KronaRegisterAction(Krona, Source, Action, Error);
end;

function AppKronaSetActionState(const Source: TActionSource;
  const Identifier: string; Availability: TActionAvailability;
  const DisabledReason: string; Checked: Boolean;
  var Error: TActionError): Boolean;
begin
  EnsureKrona;
  AppKronaSetActionState := KronaSetActionState(Krona, Source, Identifier, Availability,
    DisabledReason, Checked, Error);
end;

function AppKronaFindAction(const Identifier: string): LongInt;
begin
  EnsureKrona;
  AppKronaFindAction := KronaFindAction(Krona, Identifier);
end;

function AppKronaReadAction(Index: LongInt; var Action: TActionSpec): Boolean;
begin
  EnsureKrona;
  AppKronaReadAction := KronaReadAction(Krona, Index, Action);
end;

function AppActionBind(P: LongInt; const Id, Menu: string; Run: TAppProc): Boolean;
var
  I: LongInt;
  Action: TActionSpec;
begin
  AppActionBind := False;
  LastError := '';
  if (not Valid(P)) or (Menu = '') or (Menu = 'Вікно') then
  begin
    LastError := 'прив''язці потрібне зареєстроване вікно й власний заголовок меню';
    Exit;
  end;
  if Length(Menu) > 31 then
  begin
    LastError := 'заголовок меню перевищує 31 байт';
    Exit;
  end;
  I := AppActionFind(P, Id);
  if I < 0 then
  begin
    LastError := 'дію не зареєстровано в програмі: ' + Id;
    Exit;
  end;
  if not AppActionAt(P, I, Action) then
  begin
    LastError := 'не вдалося прочитати дію з Крони: ' + Id;
    Exit;
  end;
  { Зовнішнє джерело має власного виконавця Крони: його дія може
    бути пунктом меню без локального обробника програми. }
  if (not Assigned(Run)) and
     (Action.Source.Kind in [askUnowned, askApplication]) then
  begin
    LastError := 'дії програми потрібен власний обробник';
    Exit;
  end;
  if I >= AppActionMax then
  begin
    LastError := 'у програмі більше дій, ніж має місця меню';
    Exit;
  end;
  { Масиви меню й обробників каркасу йдуть в одному порядку з реєстром,
    тому зайняте місце видно по заголовку меню. }
  if Programs[P].Menu[I] <> '' then
  begin
    LastError := 'дію вже прив''язано до меню: ' + Id;
    Exit;
  end;
  if (Menu <> 'Файл') and (not HasMenuTitle(P, Menu)) and
     (MenuTitleCount(P) >= MenuTitles - 2) then
  begin
    LastError := 'забагато заголовків меню: максимум 8, крім "Файл" і "Вікно"';
    Exit;
  end;
  if MenuItemsAfterAppend(P, Menu) > MenuItemMax then
  begin
    LastError := 'меню "' + Menu + '" заповнене: максимум 16 пунктів з розділювачами';
    Exit;
  end;
  Programs[P].Run[I] := Run;
  Programs[P].Menu[I] := Menu;
  Programs[P].Cmd[I] := CmdAppBase + I;
  Programs[P].Separated[I] := Programs[P].PendingSeparator;
  Programs[P].PendingSeparator := False;
  Programs[P].Changed := True;
  AppActionBind := True;
end;

{ Виконавця дій Bazar у Кроні ще немає: спроба виконати дію чесно
  відмовляє й нічого не робить. Дії однаково вимкнені, тож диспетчер
  до виконавця не доходить. }
function RefuseBazarAction(OwnerContext, ActionIndex: LongInt): Boolean;
begin
  RefuseBazarAction := False;
end;

{ Стрічка: "Файл", далі заголовки програми в порядку оголошення, останнім "Вікно". }
procedure AppBuildMenu(var Wm: TWm; P: LongInt);
var
  Titles: array[0..MenuTitles - 1] of string[31];
  Action: TActionSpec;
  N, I, M, S, App, Cmd, ShutdownIndex, RebootIndex: LongInt;
  Hint: string;
  Capability: TPowerCapability;
  PowerError: TActionError;
  BazarCapability: TBazarCapability;
  BazarSpecs: TBazarActionSpecs;
  BazarSource: TActionSource;
  BazarError: string;
begin
  if not Valid(P) then
    Exit;
  App := P;
  Wm.Apps[App] := Default(TAppMenu);
  WmAppSetName(Wm, App, Programs[P].Name);
  Titles[0] := 'Файл';
  N := 1;
  WmAppSetMenuName(Wm, App, 0, Titles[0]);
  for I := 0 to Programs[P].ActionCount - 1 do
  begin
    { Неприв'язана дія належить Кроні, але ще не є пунктом меню. }
    if (Programs[P].Menu[I] = '') or not AppActionAt(P, I, Action) then
      Continue;
    M := 0;
    while (M < N) and (Titles[M] <> Programs[P].Menu[I]) do
      Inc(M);
    if M = N then
    begin
      if N >= MenuTitles - 1 then
        M := 0
      else
      begin
        Titles[N] := Programs[P].Menu[I];
        WmAppSetMenuName(Wm, App, N, Titles[N]);
        Inc(N);
      end;
    end;
    if Action.Shortcut.Present then
      Hint := BindingText(Action.Shortcut.Key, Action.Shortcut.Modifiers)
    else
      Hint := '';
    if Action.Availability = aaEnabled then
      Cmd := Programs[P].Cmd[I]
    else
      Cmd := MiDisabled;
    if Programs[P].Separated[I] and (Wm.Apps[App].MenuCount[M] > 0) then
      WmAppAddItem(Wm, App, M, '-', '', MiSeparator);
    WmAppAddItem(Wm, App, M, Action.Caption, Hint, Cmd);
  end;

  { Power-група поки додається з тієї самої декларативної моделі; її власник
    kernel.power буде під'єднаний окремим системним адаптером Крони. }
  ShutdownIndex := AppActionFind(P, SystemActionShutdown);
  RebootIndex := AppActionFind(P, SystemActionReboot);
  if (ShutdownIndex >= 0) and (RebootIndex >= 0) then
  begin
    { програма вже показує обидві системні дії у власній групі }
  end
  else if (ShutdownIndex >= 0) or (RebootIndex >= 0) then
    LastError := 'неповна системна power-група у проєкції програми'
  else
  begin
    Capability.CanShutdown := False;
    Capability.CanReboot := False;
    if not AppendSystemPowerActions(Wm, App, Capability, PowerError) then
      LastError := 'системне меню: ' + PowerError;
  end;

  { Дії Bazar (ADR 0050, #3531) оголошуються в Кроні поруч із power-групою:
    поки можливості немає, усі шість вимкнені з причиною. У меню їх не
    додаємо: місце "Файлу" вже розписане під power-групу й закриття вікна. }
  if AppKronaFindAction(BazarActionCurrent) < 0 then
  begin
    BazarCapability := Default(TBazarCapability);
    BazarError := '';
    if not ActionSourceCreate(askService, BazarActionSourceId, BazarSource,
      PowerError) then
      BazarError := 'джерело bazar: '
    else if not BuildBazarActionSpecs(BazarCapability, BazarSpecs, PowerError) then
      BazarError := 'дії bazar: '
    else if not AppKronaConnectSource(BazarSource, BazarSpecs, App,
      @RefuseBazarAction, PowerError) then
      BazarError := 'джерело bazar не під''єдналося до Крони: ';
    if BazarError <> '' then
      LastError := BazarError + PowerError;
  end;

  { Стандартні пункти стрічки беруться з однієї таблиці vy_cmd (#1699):
    підпис, підказка й команда - з того самого запису, що дає клавіші реєстру
    та проєкцію в модель дій. Другої копії цих рядків тут немає. }
  for I := 0 to StandardRibbonCount(StdRibbonFile) - 1 do
  begin
    S := StandardRibbonItem(StdRibbonFile, I);
    if StandardAt(S).SeparatorBefore and (Wm.Apps[App].MenuCount[0] > 0) then
      WmAppAddItem(Wm, App, 0, '-', '', MiSeparator);
    WmAppAddItem(Wm, App, 0, StandardCaption(S), StandardHintText(S), StandardActionCode(S));
  end;
  WmAppSetMenuName(Wm, App, N, StdRibbonWindow);
  for I := 0 to StandardRibbonCount(StdRibbonWindow) - 1 do
  begin
    S := StandardRibbonItem(StdRibbonWindow, I);
    if StandardAt(S).SeparatorBefore then
      WmAppAddItem(Wm, App, N, '-', '', MiSeparator);
    WmAppAddItem(Wm, App, N, StandardCaption(S), StandardHintText(S), StandardActionCode(S));
  end;
  Programs[P].Changed := False;
end;

procedure Redraw(P: LongInt);
begin
  GridClear(Programs[P].Grid);
  Programs[P].Draw(Programs[P].Grid);
end;

{ Після дії чи клавіші: вікно малюється наново, меню складається, якщо змінився стан. }
procedure Refresh(var Wm: TWm; P: LongInt; var Damage: TRegion);
var
  W: LongInt;
begin
  Redraw(P);
  if Programs[P].Changed then
  begin
    AppBuildMenu(Wm, P);
    if ActiveApp(Wm) = P then
      WmMenuReload(Wm);
  end;
  W := WmFindApp(Wm, P);
  if W >= 0 then
      RgnAddRect(Damage, MakeRect(Wm.Win[W].X, Wm.Win[W].Y,
        Wm.Win[W].X + Wm.Win[W].W + ShadowPx, Wm.Win[W].Y + Wm.Win[W].H + ShadowPx));
end;

function AppOpen(var Wm: TWm; P: LongInt; var Damage: TRegion): Boolean;
var
  X, Y: LongInt;
begin
  if not AppOwns(P) then
    Exit(False);
  Redraw(P);
  AppBuildMenu(Wm, P);
  if WmRaiseApp(Wm, P, Damage) then
    AppOpen := True
  else
  begin
    X := (Wm.ScreenW - GridPixelW(Programs[P].Grid)) div 2 + 12 * (P - AppFirstUser);
    Y := (Wm.ScreenH - GridPixelH(Programs[P].Grid)) div 3 + 12 * (P - AppFirstUser);
    AppOpen := WmAddSurface(Wm, X, Y, @Programs[P].Grid, Programs[P].Name, P);
  end;
  WmMenuReload(Wm);
  RgnAddRect(Damage, MakeRect(0, 0, Wm.ScreenW, Wm.ScreenH));
end;

procedure RunAction(var Wm: TWm; P, I: LongInt; var Damage: TRegion);
var
  Action: TActionSpec;
  GlobalIndex: LongInt;
begin
  if (not Valid(P)) or (I < 0) or (I >= Programs[P].ActionCount) or
     not AppActionAt(P, I, Action) then
    Exit;
  if (not AppOwns(P)) and Assigned(Programs[P].OnCommand) then
    if AppDispatchCommand(Wm, P, Programs[P].Cmd[I], Damage) then
      Exit;
  if KronaDispatch(Krona, Action.Source, Action.Identifier, acWindow,
    GlobalIndex) <> adrExecuted then
    Exit;
  { Жоден локальний або системний обробник не обходить перевірку Крони. }
  if Assigned(Programs[P].Run[I]) then
    Programs[P].Run[I]()
  else if not AppOwns(P) then
    WmPostAppCmd(Wm, P, Programs[P].Cmd[I]);
  if AppOwns(P) then
    Refresh(Wm, P, Damage);
end;

function AppHandleSystemShortcut(var Wm: TWm; Key, Mods: LongInt;
  var Damage: TRegion): Boolean;
var
  App, ActionIndex: LongInt;
begin
  AppHandleSystemShortcut := False;
  App := AppSystemShortcut(Key, Mods, ActionIndex);
  if (App < 0) or (ActionIndex < 0) then
    Exit;
  { Знайдене системне скорочення поглинає клавішу навіть тоді,
    коли Крона відхилила вимкнену дію: клавіша не йде до іншого вікна. }
  RunAction(Wm, App, ActionIndex, Damage);
  AppHandleSystemShortcut := True;
end;

function AppKeyEvent(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
var
  P, I: LongInt;
begin
  AppKeyEvent := False;
  P := ActiveApp(Wm);
  if not AppOwns(P) then
    Exit;
  if ProgramActionShortcut(P, Key, Mods, False, I) then
  begin
    RunAction(Wm, P, I, Damage);
    Exit(True);
  end;
  if Assigned(Programs[P].OnKey) and Programs[P].OnKey(Key, Mods) then
  begin
    Refresh(Wm, P, Damage);
    AppKeyEvent := True;
  end;
end;

function AppContextMenu(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
var
  P, K, I, N, Top, Total: LongInt;
  Action: TActionSpec;
begin
  AppContextMenu := False;
  P := ActiveApp(Wm);
  Top := KeyTop(Wm);
  if (not Valid(P)) or (Top < 0) or (Wm.Win[Top].Kind <> Programs[P].Kind) then
    Exit;
  if (X < Wm.Win[Top].X) or (X >= Wm.Win[Top].X + Wm.Win[Top].W) or
     (Y < Wm.Win[Top].Y) or (Y >= Wm.Win[Top].Y + Wm.Win[Top].H) then
    Exit;
  StarAppClear;
  N := 0;
  if Programs[P].Whiskers > 0 then
    Total := Programs[P].Whiskers
  else
    Total := Programs[P].ActionCount;
  for K := 0 to Total - 1 do
  begin
    if Programs[P].Whiskers > 0 then I := Programs[P].Whisker[K] else I := K;
    if (I >= 0) and (I < Programs[P].ActionCount) and (N < StarAppMax) and
       AppActionAt(P, I, Action) and (Action.Availability = aaEnabled) then
    begin
      StarAppAdd(Action.Caption, saApp + Programs[P].Cmd[I]);
      Inc(N);
    end;
  end;
  WmStarOpen(Wm, X, Y, Damage);
  if Wm.StarOpen then
    Wm.StarMenu[0] := stMenuApp;
  AppContextMenu := Wm.StarOpen;
end;

procedure AppDispatch(var Wm: TWm; var Damage: TRegion);
var
  App, Cmd: LongInt;
begin
  while (Wm.AppCmdN > 0) and AppOwns(Wm.AppCmdApp[0]) and WmTakeAppCmd(Wm, App, Cmd) do
    RunAction(Wm, App, Cmd - CmdAppBase, Damage);
end;

function AppCommandDispatch(P, Cmd: LongInt): Boolean;
var
  I, GlobalIndex: LongInt;
  Action: TActionSpec;
begin
  AppCommandDispatch := False;
  if not Valid(P) or AppOwns(P) then
    Exit;
  for I := 0 to Programs[P].ActionCount - 1 do
    if Programs[P].Cmd[I] = Cmd then
    begin
      if not AppActionAt(P, I, Action) then
        Exit;
      AppCommandDispatch := KronaDispatch(Krona, Action.Source, Action.Identifier,
        acWindow, GlobalIndex) = adrExecuted;
      Exit;
    end;
end;

function AppDispatchCommand(var Wm: TWm; P, Cmd: LongInt;
  var Damage: TRegion): Boolean;
var
  I, GlobalIndex: LongInt;
  Action: TActionSpec;
begin
  AppDispatchCommand := False;
  if not Valid(P) or AppOwns(P) or not Assigned(Programs[P].OnCommand) then
    Exit;
  for I := 0 to Programs[P].ActionCount - 1 do
    if Programs[P].Cmd[I] = Cmd then
    begin
      { Розпізнану команду споживаємо навіть тоді, коли Крона відхиляє її стан. }
      AppDispatchCommand := True;
      if not AppActionAt(P, I, Action) then
        Exit;
      if KronaDispatch(Krona, Action.Source, Action.Identifier, acWindow,
        GlobalIndex) <> adrExecuted then
        Exit;
      Programs[P].OnCommand(Wm, P, Cmd, Damage);
      Exit;
    end;
end;

end.
