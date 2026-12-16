{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Каркас програми (ADR 0035). Програма оголошує назву, дії та як себе намалювати;
  вікно, стрічку меню, клавіші й вуса дає система. Той самий код працює у «Вишні»
  на хості й у власному ядрі: файлів, SysUtils і динамічної пам'яті тут нема.

  Два види програм. Нова (AppDefine) не має нічого свого, крім дій і малювання.
  Наявна з власним вікном (AppAdopt: редактор, Командер) оголошує дії як команди,
  які вже вміє виконувати, і дістає з них ту саму стрічку меню та вуса.

  Зразок: vy_lichylnyk. Нова програма реєструється у vy_programs.
}
unit vy_app;

{$mode objfpc}{$H+}

interface

uses
  vy_actions_search,
  vy_region, vy_cells, vy_actions, vy_wm;

const
  AppFirstUser = 8;      { номери програм у TWm.Apps: перші вісім зайняті системою }
  AppUserMax = AppMax - AppFirstUser;
  AppSearchMax = 64;
  AppActionMax = 32;     { дій у однієї програми }
  CmdLaunch = 300;       { CmdLaunch + P: відкрити програму P }

type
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

{ Реєстр дій програми назовні: системні дії реєструє vy_actions_system,
  а каркас показує їх у меню після AppActionBind. }
type
  PActionRegistry = ^TActionRegistry;

{ Нова програма: її номер або -1, якщо місця нема чи назва порожня. }
function AppDefine(const Name: string; Cols, Rows: LongInt; Draw: TAppDraw): LongInt;
procedure AppOnKey(P: LongInt; OnKey: TAppKey);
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

{ Реєстр дій будь-якого оголошеного застосунку: AppDefine і системного AppAdopt.
  Спільний пошук читає звідси ідентифікатори, підписи та доступність дій.
  Зовнішні реєстратори можуть додавати дії; для AppDefine їх треба
  прив'язати через AppActionBind, перш ніж каркас покаже їх у меню. }
function AppActionRegistry(P: LongInt): PActionRegistry;
{ Дає вже зареєстрованій ззовні дії заголовок меню й обробник.
  Повертає False і пояснення в AppError, якщо дії нема чи вона вже прив'язана. }
function AppActionBind(P: LongInt; const Id, Menu: string; Run: TAppProc): Boolean;
{ Кладе стрічку меню програми у Wm. Для програм AppDefine це робить AppOpen. }
procedure AppBuildMenu(var Wm: TWm; P: LongInt);

{ Пошук дії в усіх зареєстрованих програмах каркаса.

  Включає AppDefine і AppAdopt. Повертає лише прив'язані до меню дії:
  незавершені декларації зовнішніх реєстраторів не є командами UI.
  Порядок — за оцінкою; при рівних оцінках порядок слотів програм
  і реєстру зберігається, тож результат стабільний між запусками. }
function AppSearchActions(const Query: string): TAppSearchResult;
{ Безпечне читання знайденої дії для UI: назва програми, специфікація й команда.
  Віддає копію, а не mutable pointer до внутрішнього реєстру. }
function AppSearchActionInfo(const Hit: TAppSearchHit; out ProgramName: string;
  out Action: TActionSpec; out Command: LongInt): Boolean;
{ Кількість програм AppDefine; вони мають номери AppFirstUser .. AppFirstUser+AppCount-1. }
function AppCount: LongInt;
function AppTitle(P: LongInt): string;
{ Чи належить вікно з цим AppId каркасу. }
function AppOwns(App: LongInt): Boolean;

{ Відкриває вікно програми або виносить наявне наперед. }
function AppOpen(var Wm: TWm; P: LongInt; var Damage: TRegion): Boolean;
{ Клавіша для активної програми каркасу: дія з меню або власна клавіша. }
function AppKeyEvent(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
{ Права кнопка в активному вікні програми: вуса з її доступними діями. }
function AppContextMenu(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
{ Виконує команди програм каркасу з черги віконного менеджера. }
procedure AppDispatch(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_frame, vy_events, vy_cmd, vy_star, vy_actions_menu, vy_actions_system;

type
  TProgram = record
    Declared: Boolean;
    Kind: LongInt;
    Name: string[31];
    Cmd: array[0..AppActionMax - 1] of LongInt;
    Separated: array[0..AppActionMax - 1] of Boolean;
    PendingSeparator: Boolean;
    Whisker: array[0..StarAppMax - 1] of LongInt;
    Whiskers: LongInt;
    Draw: TAppDraw;
    OnKey: TAppKey;
    Grid: TCellGrid;
    Actions: TActionRegistry;
    Run: array[0..AppActionMax - 1] of TAppProc;
    Menu: array[0..AppActionMax - 1] of string[31];
    Changed: Boolean;    { стан дій змінився: меню треба скласти наново }
  end;

var
  Programs: array[0..AppMax - 1] of TProgram;   { індекс це AppId }
  Count: LongInt = 0;
  LastError: string[127] = '';

function AppSearchActions(const Query: string): TAppSearchResult;
var
  P, I, S, K, ActionIndex: LongInt;
  Local: TActionSearchResult;
begin
  Result.Count := 0;
  if Query = '' then
    Exit;
  { AppAdopt займає системні слоти нижче AppFirstUser, тому не можна
    виводити діапазон пошуку лише з лічильника AppDefine. }
  for P := 0 to AppMax - 1 do
    if Programs[P].Declared then
    begin
      Local := ActionSearch(Programs[P].Actions, Query);
      for I := 0 to Local.Count - 1 do
      begin
        ActionIndex := Local.Hits[I].Index;
        { Зовнішній реєстр може містити ще не прив'язані дії або більше
          записів, ніж має місць віконний каркас. Вони не є командами UI. }
        if (ActionIndex < 0) or (ActionIndex >= AppActionMax) then
          Continue;
        if Programs[P].Menu[ActionIndex] = '' then
          Continue;
        S := Local.Hits[I].Score;
        { ActionSearch уже знижує оцінку недоступної дії рівно на одиницю.
          Не штрафуємо вдруге на рівні глобального об'єднання. }
        { Буфер містить top-N з усіх програм: пізніший кращий збіг має
          витіснити найгірший ранній, а рівний не порушує порядок слотів. }
        if (Result.Count = AppSearchMax) and
           (S <= Result.Hits[AppSearchMax - 1].Score) then
          Continue;
        K := Result.Count;
        if K = AppSearchMax then
          Dec(K); { вставляємо в останню позицію, відкидаючи колишній мінімум }
        while (K > 0) and (Result.Hits[K - 1].Score < S) do
        begin
          Result.Hits[K] := Result.Hits[K - 1];
          Dec(K);
        end;
        Result.Hits[K].App := P;
        Result.Hits[K].ActionIndex := ActionIndex;
        Result.Hits[K].Score := S;
        if Result.Count < AppSearchMax then
          Inc(Result.Count);
      end;
    end;
end;

function AppSearchActionInfo(const Hit: TAppSearchHit; out ProgramName: string;
  out Action: TActionSpec; out Command: LongInt): Boolean;
var
  P, I: LongInt;
begin
  Result := False;
  ProgramName := '';
  Action := Default(TActionSpec);
  Command := -1;
  P := Hit.App;
  I := Hit.ActionIndex;
  if (P < 0) or (P >= AppMax) or not Programs[P].Declared then
    Exit;
  if (I < 0) or (I >= Programs[P].Actions.Count) or (I >= AppActionMax) then
    Exit;
  if Programs[P].Menu[I] = '' then
    Exit;
  ProgramName := Programs[P].Name;
  Action := Programs[P].Actions.Items[I];
  Command := Programs[P].Cmd[I];
  Result := True;
end;

function AppError: string;
begin
  Result := LastError;
end;

function Valid(P: LongInt): Boolean;
begin
  Result := (P >= 0) and (P < AppMax) and Programs[P].Declared;
end;

function AppDeclared(App: LongInt): Boolean;
begin
  Result := Valid(App);
end;

function AppCount: LongInt;
begin
  Result := Count;
end;

function AppTitle(P: LongInt): string;
begin
  if Valid(P) then Result := Programs[P].Name else Result := '';
end;

function AppOwns(App: LongInt): Boolean;
begin
  Result := (App >= AppFirstUser) and Valid(App);
end;

function HasMenuTitle(P: LongInt; const Menu: string): Boolean;
var
  I: LongInt;
begin
  Result := False;
  for I := 0 to Programs[P].Actions.Count - 1 do
    if Programs[P].Menu[I] = Menu then
      Exit(True);
end;

function MenuTitleCount(P: LongInt): LongInt;
var
  I, J: LongInt;
  Seen: Boolean;
begin
  Result := 0;
  for I := 0 to Programs[P].Actions.Count - 1 do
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
        Inc(Result);
    end;
end;

{ Кількість пунктів після реєстрації нової дії, включно з рисками.
  «Файл» резервує риску й «Закрити вікно»; «Вікно» зарезервоване повністю. }
function MenuItemsAfterAppend(P: LongInt; const Menu: string): LongInt;
var
  I, Seen: LongInt;
begin
  Result := 0;
  Seen := 0;
  for I := 0 to Programs[P].Actions.Count - 1 do
    if Programs[P].Menu[I] = Menu then
    begin
      if Programs[P].Separated[I] and (Seen > 0) then
        Inc(Result);
      Inc(Result);
      Inc(Seen);
    end;
  if Programs[P].PendingSeparator and (Seen > 0) then
    Inc(Result);
  Inc(Result);  { нова дія }
  if Menu = 'Файл' then
    Inc(Result, 5);  { глобальна група: риска, 2 дії, риска й «Закрити вікно» }
end;

procedure Init(P, Kind: LongInt; const Name: string);
begin
  Programs[P].Declared := True;
  Programs[P].Kind := Kind;
  Programs[P].Name := Name;
  Programs[P].Draw := nil;
  Programs[P].OnKey := nil;
  Programs[P].PendingSeparator := False;
  Programs[P].Whiskers := 0;
  Programs[P].Changed := False;
  ActionRegistryInit(Programs[P].Actions);
end;

function AppAdopt(const Name: string; AppId, Kind: LongInt): LongInt;
begin
  LastError := '';
  if (Name = '') or (Length(Name) > 31) or (AppId < 0) or
     (AppId >= AppFirstUser) or Valid(AppId) then
  begin
    LastError := 'потрібна назва до 31 байта й вільний системний номер';
    Exit(-1);
  end;
  Init(AppId, Kind, Name);
  Result := AppId;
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
  Result := AppFirstUser + Count;
  Inc(Count);
  Init(Result, 6, Name);
  Programs[Result].Draw := Draw;
  GridInit(Programs[Result].Grid, Cols, Rows);
end;

procedure AppOnKey(P: LongInt; OnKey: TAppKey);
begin
  if Valid(P) then
    Programs[P].OnKey := OnKey;
end;

{ Спільне оголошення; Cmd < 0 означає власний обробник Run. }
function Declare(P: LongInt; const Id, Menu, Caption, Shortcut: string; Run: TAppProc;
  Cmd: LongInt): Boolean;
var
  Spec: TActionSpec;
  Err: TActionError;
  Key, Mods, I: LongInt;
begin
  Result := False;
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
    LastError := 'забагато заголовків меню: максимум 8, крім «Файл» і «Вікно»'
  else if MenuItemsAfterAppend(P, Menu) > MenuItemMax then
    LastError := 'меню «' + Menu + '» заповнене: максимум 16 пунктів з розділювачами'
  else if Programs[P].Actions.Count >= AppActionMax then
    LastError := 'забагато дій в одній програмі';
  if LastError <> '' then
    Exit;
  Spec := Default(TActionSpec);
  Spec.Identifier := Id;
  Spec.Caption := Caption;
  Spec.Group := 'app';
  Spec.Order := Programs[P].Actions.Count;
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
  I := Programs[P].Actions.Count;
  if not ActionRegistryRegister(Programs[P].Actions, Spec, Err) then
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
  Result := True;
end;

function AppAction(P: LongInt; const Id, Menu, Caption, Shortcut: string; Run: TAppProc): Boolean;
begin
  if (not AppOwns(P)) or (not Assigned(Run)) then
  begin
    LastError := 'дії потрібні програма й обробник';
    Exit(False);
  end;
  Result := Declare(P, Id, Menu, Caption, Shortcut, Run, -1);
end;

function AppCommand(P: LongInt; const Id, Menu, Caption, Shortcut: string; Cmd: LongInt): Boolean;
begin
  if (not Valid(P)) or AppOwns(P) or (Cmd < 0) then
  begin
    LastError := 'команди оголошує лише програма з власним вікном';
    Exit(False);
  end;
  Result := Declare(P, Id, Menu, Caption, Shortcut, nil, Cmd);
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
  I := ActionRegistryFindId(Programs[P].Actions, Id);
  if I < 0 then
    Exit;
  Programs[P].Whisker[Programs[P].Whiskers] := I;
  Inc(Programs[P].Whiskers);
end;

function AppEnable(P: LongInt; const Id: string; Enabled: Boolean; const Reason: string): Boolean;
var
  Err: TActionError;
  A: TActionAvailability;
  I: LongInt;
begin
  Result := False;
  if not Valid(P) then
    Exit;
  I := ActionRegistryFindId(Programs[P].Actions, Id);
  if Enabled then A := aaEnabled else A := aaDisabled;
  if (I >= 0) and (Programs[P].Actions.Items[I].Availability = A) then
    Exit(True);
  if Enabled then
    Result := ActionRegistrySetState(Programs[P].Actions, Id, A, '', False, Err)
  else
    Result := ActionRegistrySetState(Programs[P].Actions, Id, A, Reason, False, Err);
  if Result then
    Programs[P].Changed := True
  else
    LastError := Err;
end;

function AppActionRegistry(P: LongInt): PActionRegistry;
begin
  Result := nil;
  { Системні програми AppAdopt мають той самий реєстр для глобального пошуку.
    AppOwns лишається окремою перевіркою для операцій лише користувацьких програм. }
  if Valid(P) then
    Result := @Programs[P].Actions;
end;

function AppActionBind(P: LongInt; const Id, Menu: string; Run: TAppProc): Boolean;
var
  I: LongInt;
begin
  Result := False;
  LastError := '';
  if (not AppOwns(P)) or (Menu = '') or (Menu = 'Вікно') or (not Assigned(Run)) then
  begin
    LastError := 'прив’язці потрібні програма, власний заголовок меню й обробник';
    Exit;
  end;
  if Length(Menu) > 31 then
  begin
    LastError := 'заголовок меню перевищує 31 байт';
    Exit;
  end;
  I := ActionRegistryFindId(Programs[P].Actions, Id);
  if I < 0 then
  begin
    LastError := 'дію не зареєстровано в програмі: ' + Id;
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
    LastError := 'дію вже прив’язано до меню: ' + Id;
    Exit;
  end;
  if (Menu <> 'Файл') and (not HasMenuTitle(P, Menu)) and
     (MenuTitleCount(P) >= MenuTitles - 2) then
  begin
    LastError := 'забагато заголовків меню: максимум 8, крім «Файл» і «Вікно»';
    Exit;
  end;
  if MenuItemsAfterAppend(P, Menu) > MenuItemMax then
  begin
    LastError := 'меню «' + Menu + '» заповнене: максимум 16 пунктів з розділювачами';
    Exit;
  end;
  Programs[P].Run[I] := Run;
  Programs[P].Menu[I] := Menu;
  Programs[P].Cmd[I] := CmdAppBase + I;
  Programs[P].Separated[I] := Programs[P].PendingSeparator;
  Programs[P].PendingSeparator := False;
  Programs[P].Changed := True;
  Result := True;
end;


{ Усі вікна каркасу бачать глобальні дії живлення з тієї самої моделі.
  Виконавця поки немає, тому обидві дії лишаються disabled у хост-режимі.
  Якщо програма вже прив'язала обидві системні дії до свого меню, зберігаємо
  її прив'язки (наприклад, окремий заголовок «Система» у застосунку столу). }
procedure AppendSystemPowerActions(var Wm: TWm; P: LongInt);
var
  RebootIndex, ShutdownIndex, Existing, Required, I: LongInt;
  Registry: TActionRegistry;
  Model: TMenuModel;
  Capability: TPowerCapability;
  Error: TActionError;
  Entry: TMenuEntry;
  Hint: string;
begin
  RebootIndex := ActionRegistryFindId(Programs[P].Actions, SystemActionReboot);
  ShutdownIndex := ActionRegistryFindId(Programs[P].Actions, SystemActionShutdown);

  if (RebootIndex >= 0) or (ShutdownIndex >= 0) then
  begin
    if (RebootIndex >= 0) and (ShutdownIndex >= 0) and
       (Programs[P].Menu[RebootIndex] <> '') and
       (Programs[P].Menu[ShutdownIndex] <> '') then
      Exit;
    LastError := 'системні дії мають бути прив’язані обидві або жодна';
    Exit;
  end;

  Capability.CanShutdown := False;
  Capability.CanReboot := False;
  ActionRegistryInit(Registry);
  if not RegisterSystemActions(Registry, Capability, Error) then
  begin
    LastError := 'не вдалося скласти глобальні дії живлення: ' + Error;
    Exit;
  end;

  Model := BuildMenu(Registry, acWindow);
  if Model.Count <> 2 then
  begin
    LastError := 'глобальне меню живлення має містити дві дії';
    Exit;
  end;

  Existing := Wm.Apps[P].MenuCount[0];
  if (Existing < 0) or (Existing > MenuItemMax) then
  begin
    LastError := 'пошкоджена кількість пунктів меню «Файл»';
    Exit;
  end;

  Required := Model.Count;
  if Existing > 0 then
    Inc(Required);
  if Existing > MenuItemMax - Required then
  begin
    LastError := 'у меню «Файл» не вистачає місця для глобальних дій';
    Exit;
  end;

  if Existing > 0 then
    if not WmAppAddItem(Wm, P, 0, '-', '', MiSeparator) then
    begin
      LastError := 'не вдалося додати розділювач глобальних дій';
      Exit;
    end;

  for I := 0 to Model.Count - 1 do
  begin
    Entry := Model.Entries[I];
    if Entry.Enabled then
    begin
      LastError := 'power-backend не підключено; глобальні дії мають лишатися disabled';
      Exit;
    end;
    if Entry.DisabledReason = ReasonHostMode then
      Hint := 'Потрібне ядро'
    else if Entry.DisabledReason = ReasonNoKernel then
      Hint := 'Немає ядра'
    else
      Hint := 'Недоступно';
    if not WmAppAddItem(Wm, P, 0, Entry.Caption, Hint, MiDisabled) then
    begin
      LastError := 'не вдалося додати глобальну дію: ' + Entry.Caption;
      Exit;
    end;
  end;
end;

{ Стрічка: «Файл», далі заголовки програми в порядку оголошення, останнім «Вікно». }
procedure AppBuildMenu(var Wm: TWm; P: LongInt);
var
  Titles: array[0..MenuTitles - 1] of string[31];
  N, I, M, App, Cmd: LongInt;
  Hint: string;
begin
  if not Valid(P) then
    Exit;
  App := P;
  Wm.Apps[App] := Default(TAppMenu);
  WmAppSetName(Wm, App, Programs[P].Name);
  Titles[0] := 'Файл';
  N := 1;
  WmAppSetMenuName(Wm, App, 0, Titles[0]);
  for I := 0 to Programs[P].Actions.Count - 1 do
  begin
    { Дія в реєстрі без прив'язки (AppActionBind не викликали) не має ні
      заголовка, ні обробника: краще не показувати її зовсім. }
    if Programs[P].Menu[I] = '' then
      Continue;
    M := 0;
    while (M < N) and (Titles[M] <> Programs[P].Menu[I]) do
      Inc(M);
    if M = N then
    begin
      if N >= MenuTitles - 1 then
        M := 0        { забагато заголовків: дія не губиться, а йде у «Файл» }
      else
      begin
        Titles[N] := Programs[P].Menu[I];
        WmAppSetMenuName(Wm, App, N, Titles[N]);
        Inc(N);
      end;
    end;
    with Programs[P].Actions.Items[I] do
    begin
      if Shortcut.Present then Hint := BindingText(Shortcut.Key, Shortcut.Modifiers) else Hint := '';
      if Availability = aaEnabled then Cmd := Programs[P].Cmd[I] else Cmd := MiDisabled;
      if Programs[P].Separated[I] and (Wm.Apps[App].MenuCount[M] > 0) then
        WmAppAddItem(Wm, App, M, '-', '', MiSeparator);
      WmAppAddItem(Wm, App, M, Caption, Hint, Cmd);
    end;
  end;
  AppendSystemPowerActions(Wm, P);
  if Wm.Apps[App].MenuCount[0] > 0 then
    WmAppAddItem(Wm, App, 0, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, 0, 'Закрити вікно', 'Alt+F4', cmClose);
  WmAppSetMenuName(Wm, App, N, 'Вікно');
  WmAppAddItem(Wm, App, N, 'Розгорнути', 'Super+Up', cmZoom);
  WmAppAddItem(Wm, App, N, 'Наступне вікно', 'Alt+Tab', cmNextWindow);
  WmAppAddItem(Wm, App, N, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, N, 'Увага...', 'Ctrl+Alt+Del', cmAttention);
  WmAppAddItem(Wm, App, N, 'Стіл на місце', '', cmHomeView);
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
    Result := True
  else
  begin
    X := (Wm.ScreenW - GridPixelW(Programs[P].Grid)) div 2 + 12 * (P - AppFirstUser);
    Y := (Wm.ScreenH - GridPixelH(Programs[P].Grid)) div 3 + 12 * (P - AppFirstUser);
    Result := WmAddSurface(Wm, X, Y, @Programs[P].Grid, Programs[P].Name, P);
  end;
  WmMenuReload(Wm);
  RgnAddRect(Damage, MakeRect(0, 0, Wm.ScreenW, Wm.ScreenH));
end;

procedure RunAction(var Wm: TWm; P, I: LongInt; var Damage: TRegion);
begin
  if (I < 0) or (I >= Programs[P].Actions.Count) or
     (Programs[P].Actions.Items[I].Availability <> aaEnabled) then
    Exit;
  { Дія ззовні може бути без обробника: каркас лише доставляє її команді. }
  if Assigned(Programs[P].Run[I]) then
    Programs[P].Run[I]();
  Refresh(Wm, P, Damage);
end;

function AppKeyEvent(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
var
  P, I: LongInt;
begin
  Result := False;
  P := ActiveApp(Wm);
  if not AppOwns(P) then
    Exit;
  I := ActionRegistryFindShortcut(Programs[P].Actions, Key, Mods);
  if I >= 0 then
  begin
    RunAction(Wm, P, I, Damage);
    Exit(True);
  end;
  if Assigned(Programs[P].OnKey) and Programs[P].OnKey(Key, Mods) then
  begin
    Refresh(Wm, P, Damage);
    Result := True;
  end;
end;

function AppContextMenu(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
var
  P, K, I, N, Top, Total: LongInt;
begin
  Result := False;
  P := ActiveApp(Wm);
  Top := ActiveTop(Wm);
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
    Total := Programs[P].Actions.Count;
  for K := 0 to Total - 1 do
  begin
    if Programs[P].Whiskers > 0 then I := Programs[P].Whisker[K] else I := K;
    if (N < StarAppMax) and (Programs[P].Actions.Items[I].Availability = aaEnabled) then
    begin
      StarAppAdd(Programs[P].Actions.Items[I].Caption, saApp + Programs[P].Cmd[I]);
      Inc(N);
    end;
  end;
  WmStarOpen(Wm, X, Y, Damage);
  if Wm.StarOpen then
    Wm.StarMenu[0] := stMenuApp;
  Result := Wm.StarOpen;
end;

procedure AppDispatch(var Wm: TWm; var Damage: TRegion);
var
  App, Cmd: LongInt;
begin
  while (Wm.AppCmdN > 0) and AppOwns(Wm.AppCmdApp[0]) and WmTakeAppCmd(Wm, App, Cmd) do
    RunAction(Wm, App, Cmd - CmdAppBase, Damage);
end;

end.
