{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Каркас програми (ADR 0035). Програма оголошу╓ назву, д╕╖ та як себе намалювати;
  в╕кно, стр╕чку меню, клав╕ш╕ й вуса да╓ система. Той самий код працю╓ у "Вишн╕"
  на хост╕ й у власному ядр╕: файл╕в, SysUtils ╕ динам╕чно╖ пам'ят╕ тут нема.

  Два види програм. Нова (AppDefine) не ма╓ н╕чого свого, кр╕м д╕й ╕ малювання.
  Наявна з власним в╕кном (AppAdopt: редактор, Командер) оголошу╓ д╕╖ як команди,
  як╕ вже вм╕╓ виконувати, ╕ д╕ста╓ з них ту саму стр╕чку меню та вуса.

  Зразок: vy_lichylnyk. Нова програма ре╓стру╓ться у vy_programs.
}
unit vy_app;

{$mode objfpc}{$H+}

interface

uses
  vy_actions_search,
  vy_region, vy_cells, vy_actions, vy_action_dispatch, vy_krona, vy_wm;

const
  AppFirstUser = 8;      { номери програм у TWm.Apps: перш╕ в╕с╕м зайнят╕ системою }
  AppUserMax = AppMax - AppFirstUser;
  AppSearchMax = 64;
  AppActionMax = 32;     { д╕й у одн╕╓╖ програми }
  AppSourceMax = 4;      { основне джерело програми та системн╕ джерела ╖╖ в╕кна }
  CmdLaunch = 300;       { CmdLaunch + P: в╕дкрити програму P }

type
  { Тимчасовий перех╕дний тип для старих читач╕в; новий код використову╓ коп╕╖. }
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
  { True, якщо програма взяла клав╕шу (наб╕р тексту, стр╕лки). Д╕╖ з меню сюди не входять. }
  TAppKey = function(Key, Mods: LongInt): Boolean;


{ Нова програма: ╖╖ номер або -1, якщо м╕сця нема чи назва порожня. }
function AppDefine(const Name: string; Cols, Rows: LongInt; Draw: TAppDraw): LongInt;
procedure AppOnKey(P: LongInt; OnKey: TAppKey);
{ Д╕я програми. Menu це заголовок у стр╕чц╕, Shortcut '' або затверджена комб╕нац╕я
  (docs/UI-SHORTCUTS.md). False ╕ пояснення в AppError, якщо оголошення негодяще. }
function AppAction(P: LongInt; const Id, Menu, Caption, Shortcut: string; Run: TAppProc): Boolean;
{ Вмика╓ або вимика╓ д╕ю; для вимкнено╖ потр╕бна причина. }
function AppEnable(P: LongInt; const Id: string; Enabled: Boolean; const Reason: string): Boolean;
function AppError: string;

{ Програма з власним в╕кном: AppId це ╖╖ номер у TWm.Apps, Kind вид ╖╖ в╕кна.
  Поверта╓ AppId або -1. Дал╕ вс╕ виклики приймають цей номер. }
function AppAdopt(const Name: string; AppId, Kind: LongInt): LongInt;
function AppDeclared(App: LongInt): Boolean;
{ Д╕я, яку викону╓ наявна команда Cmd (системна cm... або програмна CmdAppBase + N). }
function AppCommand(P: LongInt; const Id, Menu, Caption, Shortcut: string; Cmd: LongInt): Boolean;
{ Риска перед наступною оголошеною д╕╓ю. }
procedure AppSeparator(P: LongInt);
{ Д╕я йде на вуса (у порядку виклик╕в). Без жодного виклику беруться перш╕ доступн╕. }
procedure AppWhisker(P: LongInt; const Id: string);

{ Безпечна про╓кц╕я д╕й програми з ╓диного ре╓стру Крони. Поверта╓ коп╕╖,
  не mutable pointer; локальний порядок в╕дпов╕да╓ ╕ндексам меню й вус╕в. }
function AppActionCount(P: LongInt): LongInt;
function AppActionSnapshot(P: LongInt; out Snapshot: TActionRegistry): Boolean;
{ Дода╓ власну д╕ю програми до Крони без автоматично╖ прив'язки до меню. }
function AppActionRegister(P: LongInt; const Action: TActionSpec;
  out Error: TActionError): Boolean;
{ Знаходить д╕ю у локальн╕й про╓кц╕╖ програми. }
function AppActionFind(P: LongInt; const Id: string): LongInt;
{ Чита╓ коп╕ю д╕╖ з локально╖ про╓кц╕╖ програми. }
function AppActionAt(P, Index: LongInt; out Action: TActionSpec): Boolean;
{ Тимчасовий snapshot-pointer для застар╕лого ╤нсталятора.
  Не зм╕нювати й не збер╕гати п╕сля наступного виклику AppActionRegistry;
  новий код ма╓ використовувати AppActionSnapshot/AppActionAt. }
function AppActionRegistry(P: LongInt): PActionRegistry;
{ Дода╓ системне джерело до про╓кц╕╖ в╕кна, не зм╕нюючи його власника. }
function AppAddSource(P: LongInt; const Source: TActionSource): Boolean;

{ Сп╕льн╕ операц╕╖ для системних джерел, драйвер╕в ╕ служб Крони.
  Жодна з них не поверта╓ зм╕нюваного доступу до внутр╕шн╕х ре╓стр╕в. }
function AppKronaConnectSource(const Source: TActionSource;
  const Specs: array of TActionSpec; OwnerContext: LongInt;
  Execute: TActionExecutorProc; out Error: TActionError): Boolean;
function AppKronaRegisterSource(const Source: TActionSource;
  OwnerContext: LongInt; Execute: TActionExecutorProc;
  out Error: TActionError): Boolean;
function AppKronaRegisterAction(const Source: TActionSource;
  const Action: TActionSpec; out Error: TActionError): Boolean;
function AppKronaSetActionState(const Source: TActionSource;
  const Identifier: string; Availability: TActionAvailability;
  const DisabledReason: string; Checked: Boolean;
  out Error: TActionError): Boolean;
function AppKronaFindAction(const Identifier: string): LongInt;
function AppKronaReadAction(Index: LongInt; out Action: TActionSpec): Boolean;

{ Перев╕ря╓ команду AppAdopt через той самий диспетчер Крони перед передачею
  до наявного системного обробника у vy_run. }
function AppCommandDispatch(P, Cmd: LongInt): Boolean;
{ Да╓ заре╓строван╕й д╕╖ заголовок меню. Для власно╖ д╕╖ програми потр╕бен Run;
  зовн╕шню д╕ю викону╓ власник джерела Крони, тому Run для не╖ ма╓ бути nil.
  Поверта╓ False ╕ пояснення в AppError, якщо д╕я непридатна чи вже прив'язана. }
function AppActionBind(P: LongInt; const Id, Menu: string; Run: TAppProc): Boolean;
{ Кладе стр╕чку меню програми у Wm. Для програм AppDefine це робить AppOpen. }
procedure AppBuildMenu(var Wm: TWm; P: LongInt);

{ Пошук д╕╖ в ус╕х заре╓строваних програмах каркаса.

  Включа╓ AppDefine ╕ AppAdopt. Поверта╓ лише прив'язан╕ до меню д╕╖:
  незавершен╕ декларац╕╖ зовн╕шн╕х ре╓стратор╕в не ╓ командами UI.
  Порядок - за оц╕нкою; при р╕вних оц╕нках порядок слот╕в програм
  ╕ ре╓стру збер╕га╓ться, тож результат стаб╕льний м╕ж запусками. }
function AppSearchActions(const Query: ShortString): TAppSearchResult;
{ Безпечне читання знайдено╖ д╕╖ для UI: назва програми, специф╕кац╕я й команда.
  В╕дда╓ коп╕ю, а не mutable pointer до внутр╕шнього ре╓стру. }
function AppSearchActionInfo(const Hit: TAppSearchHit; out ProgramName: ShortString;
  out Action: TActionSpec; out Command: LongInt): Boolean;
{ К╕льк╕сть програм AppDefine; вони мають номери AppFirstUser .. AppFirstUser+AppCount-1. }
function AppCount: LongInt;
function AppTitle(P: LongInt): string;
{ Чи належить в╕кно з цим AppId каркасу. }
function AppOwns(App: LongInt): Boolean;

{ В╕дкрива╓ в╕кно програми або виносить наявне наперед. }
function AppOpen(var Wm: TWm; P: LongInt; var Damage: TRegion): Boolean;
{ Клав╕ша для активно╖ програми каркасу: д╕я з меню або власна клав╕ша. }
function AppKeyEvent(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
{ Системне сполучення ма╓ перевагу над сполученням активно╖ програми
  (docs/UI-SHORTCUTS.md). Шука╓ в ре╓страх ус╕х програм д╕ю групи 'system'
  з такою клав╕шею; поверта╓ номер програми або -1. }
function AppSystemShortcut(Key, Mods: LongInt; out ActionIndex: LongInt): LongInt;
{ Права кнопка в активному в╕кн╕ програми: вуса з ╖╖ доступними д╕ями. }
function AppContextMenu(var Wm: TWm; X, Y: LongInt; var Damage: TRegion): Boolean;
{ Викону╓ команди програм каркасу з черги в╕конного менеджера. }
procedure AppDispatch(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_frame, vy_events, vy_cmd, vy_star, vy_actions_system, vy_actions_power_menu;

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
    Source: TActionSource;
    Sources: array[0..AppSourceMax - 1] of TActionSource;
    SourceCount: LongInt;
    ActionCount: LongInt;
    Run: array[0..AppActionMax - 1] of TAppProc;
    Menu: array[0..AppActionMax - 1] of string[31];
    Changed: Boolean;    { стан д╕й зм╕нився: меню треба скласти наново }
  end;

var
  Programs: array[0..AppMax - 1] of TProgram;   { ╕ндекс це AppId }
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
    Krona.Init;
    KronaReady := True;
  end;
  Result := True;
end;

function ProgramSourceCreate(P: LongInt; out Source: TActionSource;
  out Error: TActionError): Boolean;
var
  Number: ShortString;
begin
  Str(P, Number);
  Result := ActionSourceCreate(askApplication, 'program-' + Number,
    Source, Error);
end;

function ExecuteProgramAction(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
begin
  Result := False;
  if not Valid(OwnerContext) then
    Exit;
  if not Krona.ReadAction(ActionIndex, Action) then
    Exit;
  Result := ActionSourceEqual(Action.Source, Programs[OwnerContext].Source);
end;

procedure RefreshLegacyActionSnapshot(P: LongInt); forward;

function ProgramActionSnapshot(P: LongInt; out Snapshot: TActionRegistry): Boolean;
var
  SourceIndex, I, SourceCount, GlobalIndex: LongInt;
  Action: TActionSpec;
begin
  ActionRegistryInit(Snapshot);
  Result := False;
  if not Valid(P) or (Programs[P].SourceCount < 1) or
     (Programs[P].SourceCount > AppSourceMax) then
    Exit;
  for SourceIndex := 0 to Programs[P].SourceCount - 1 do
  begin
    SourceCount := Krona.SourceActionCount(Programs[P].Sources[SourceIndex]);
    if (SourceCount < 0) or (SourceCount > ActionMax - Snapshot.Count) then
      Exit;
    for I := 0 to SourceCount - 1 do
    begin
      if not Krona.ReadSourceAction(Programs[P].Sources[SourceIndex],
        I, Action, GlobalIndex) then
        Exit;
      Snapshot.Items[Snapshot.Count] := Action;
      Inc(Snapshot.Count);
    end;
  end;
  Result := Snapshot.Count = Programs[P].ActionCount;
end;

function ProgramActionShortcut(P, Key, Mods: LongInt; SystemOnly: Boolean;
  out ActionIndex: LongInt): Boolean;
var
  I: LongInt;
  Action: TActionSpec;
begin
  Result := False;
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

function AppSystemShortcut(Key, Mods: LongInt; out ActionIndex: LongInt): LongInt;
var
  P, I: LongInt;
begin
  Result := -1;
  ActionIndex := -1;
  for P := AppFirstUser to AppFirstUser + Count - 1 do
    if ProgramActionShortcut(P, Key, Mods, True, I) then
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
  Result.Count := 0;
  if Query = '' then
    Exit;
  { AppDefine й AppAdopt читають сво╖ про╓кц╕╖ з одного ре╓стру Крони. }
  for P := 0 to AppMax - 1 do
    if Programs[P].Declared and
       ProgramActionSnapshot(P, SearchProjectionSnapshot) then
    begin
      Local := ActionSearch(SearchProjectionSnapshot, Query);
      for I := 0 to Local.Count - 1 do
      begin
        ActionIndex := Local.Hits[I].Index;
        { Неприв'язан╕ декларац╕╖ не ╓ командами UI. }
        if (ActionIndex < 0) or (ActionIndex >= Programs[P].ActionCount) or
           (ActionIndex >= AppActionMax) then
          Continue;
        if Programs[P].Menu[ActionIndex] = '' then
          Continue;
        S := Local.Hits[I].Score;
        { ActionSearch уже знижу╓ оц╕нку недоступно╖ д╕╖ р╕вно на одиницю. }
        if (Result.Count = AppSearchMax) and
           (S <= Result.Hits[AppSearchMax - 1].Score) then
          Continue;
        K := Result.Count;
        if K = AppSearchMax then
          Dec(K);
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

function AppSearchActionInfo(const Hit: TAppSearchHit; out ProgramName: ShortString;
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
  if (I < 0) or (I >= Programs[P].ActionCount) or (I >= AppActionMax) then
    Exit;
  if Programs[P].Menu[I] = '' then
    Exit;
  if not AppActionAt(P, I, Action) then
    Exit;
  ProgramName := Programs[P].Name;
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
  for I := 0 to Programs[P].ActionCount - 1 do
    if Programs[P].Menu[I] = Menu then
      Exit(True);
end;

function MenuTitleCount(P: LongInt): LongInt;
var
  I, J: LongInt;
  Seen: Boolean;
begin
  Result := 0;
  for I := 0 to Programs[P].ActionCount - 1 do
    if Programs[P].Menu[I] <> #$E6#$C1#$CA#$CC'' then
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

{ К╕льк╕сть пункт╕в п╕сля ре╓страц╕╖ ново╖ д╕╖, включно з рисками.
  "Файл" резерву╓ риску й "Закрити в╕кно"; "В╕кно" зарезервоване повн╕стю. }
function MenuItemsAfterAppend(P: LongInt; const Menu: string): LongInt;
var
  I, Seen: LongInt;
begin
  Result := 0;
  Seen := 0;
  for I := 0 to Programs[P].ActionCount - 1 do
    if Programs[P].Menu[I] = Menu then
    begin
      if Programs[P].Separated[I] and (Seen > 0) then
        Inc(Result);
      Inc(Result);
      Inc(Seen);
    end;
  if Programs[P].PendingSeparator and (Seen > 0) then
    Inc(Result);
  Inc(Result);  { нова д╕я }
  if Menu = #$E6#$C1#$CA#$CC'' then
  begin
    { Повна системна група резерву╓ риску, дв╕ power-д╕╖, риску й закриття.
      Якщо програма вже оголосила обидв╕ д╕╖, лишаються лише риска й закриття. }
    if (AppActionFind(P, SystemActionShutdown) < 0) or
       (AppActionFind(P, SystemActionReboot) < 0) then
      Inc(Result, 5)
    else
      Inc(Result, 2);
  end;
end;

function Init(P, Kind: LongInt; const Name: string): Boolean;
var
  Error: TActionError;
begin
  Result := False;
  EnsureKrona;
  Programs[P].Declared := True;
  Programs[P].Kind := Kind;
  Programs[P].Name := Name;
  Programs[P].Draw := nil;
  Programs[P].OnKey := nil;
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
  if not Krona.RegisterSource(Programs[P].Source, P,
    @ExecuteProgramAction, Error) then
  begin
    Programs[P].Declared := False;
    LastError := Error;
    Exit;
  end;
  Programs[P].Sources[0] := Programs[P].Source;
  Programs[P].SourceCount := 1;
  Result := True;
end;

function AppAdopt(const Name: string; AppId, Kind: LongInt): LongInt;
begin
  LastError := '';
  if (Name = '') or (Length(Name) > 31) or (AppId < 0) or
     (AppId >= AppFirstUser) or Valid(AppId) then
  begin
    LastError := #$D0#$CF#$D4#$D2#$A6#$C2#$CE#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$C4#$CF' 31 '#$C2#$C1#$CA#$D4#$C1' '#$CA' '#$D7#$A6#$CC#$D8#$CE#$C9#$CA' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$CA' '#$CE#$CF#$CD#$C5#$D2'';
    Exit(-1);
  end;
  if not Init(AppId, Kind, Name) then
    Exit(-1);
  Result := AppId;
end;

function AppDefine(const Name: string; Cols, Rows: LongInt; Draw: TAppDraw): LongInt;
begin
  LastError := '';
  if (Name = '') or (Length(Name) > 31) or (not Assigned(Draw)) then
    LastError := #$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6' '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$A6' '#$CE#$C1#$DA#$D7#$C1' '#$C4#$CF' 31 '#$C2#$C1#$CA#$D4#$C1' '#$CA' '#$CD#$C1#$CC#$C0#$D7#$C1#$CE#$CE#$D1''
  else if Count >= AppUserMax then
    LastError := #$CE#$C5#$CD#$C1#$A4' '#$CD#$A6#$D3#$C3#$D1' '#$C4#$CC#$D1' '#$DD#$C5' '#$CF#$C4#$CE#$A6#$A4#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'';
  if LastError <> '' then
    Exit(-1);
  Result := AppFirstUser + Count;
  Inc(Count);
  if not Init(Result, 6, Name) then
  begin
    Dec(Count);
    Result := -1;
    Exit;
  end;
  Programs[Result].Draw := Draw;
  GridInit(Programs[Result].Grid, Cols, Rows);
end;

procedure AppOnKey(P: LongInt; OnKey: TAppKey);
begin
  if Valid(P) then
    Programs[P].OnKey := OnKey;
end;

{ Сп╕льне оголошення; Cmd < 0 означа╓ власний обробник Run. }
function Declare(P: LongInt; const Id, Menu, Caption, Shortcut: string; Run: TAppProc;
  Cmd: LongInt): Boolean;
var
  Spec: TActionSpec;
  Err: TActionError;
  Key, Mods, I: LongInt;
begin
  Result := False;
  LastError := '';
  if (not Valid(P)) or (Menu = '') or (Menu = #$F7#$A6#$CB#$CE#$CF'') then
    LastError := #$C4#$A6#$A7' '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$A6' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$CA' '#$D7#$CC#$C1#$D3#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CD#$C5#$CE#$C0''
  else if Length(Menu) > 31 then
    LastError := #$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CD#$C5#$CE#$C0' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$D5#$A4' 31 '#$C2#$C1#$CA#$D4''
  else if Length(Caption) > 63 then
    LastError := #$D0#$A6#$C4#$D0#$C9#$D3' '#$D0#$D5#$CE#$CB#$D4#$D5' '#$CD#$C5#$CE#$C0' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$D5#$A4' 63 '#$C2#$C1#$CA#$D4#$C9''
  else if Length(Id) > ActionIdentifierMax then
    LastError := #$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$C4#$A6#$A7' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$D5#$A4' 63 '#$C2#$C1#$CA#$D4#$C9''
  else if (Menu <> #$E6#$C1#$CA#$CC'') and (not HasMenuTitle(P, Menu)) and
          (MenuTitleCount(P) >= MenuTitles - 2) then
    LastError := #$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$A6#$D7' '#$CD#$C5#$CE#$C0': '#$CD#$C1#$CB#$D3#$C9#$CD#$D5#$CD' 8, '#$CB#$D2#$A6#$CD' "'#$E6#$C1#$CA#$CC'" '#$A6' "'#$F7#$A6#$CB#$CE#$CF'"'
  else if MenuItemsAfterAppend(P, Menu) > MenuItemMax then
    LastError := #$CD#$C5#$CE#$C0' "' + Menu + '" '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$C5': '#$CD#$C1#$CB#$D3#$C9#$CD#$D5#$CD' 16 '#$D0#$D5#$CE#$CB#$D4#$A6#$D7' '#$DA' '#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE#$C1#$CD#$C9''
  else if Programs[P].ActionCount >= AppActionMax then
    LastError := #$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$C4#$A6#$CA' '#$D7' '#$CF#$C4#$CE#$A6#$CA' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6'';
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
      LastError := #$CE#$C5#$DA#$C1#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$C1' '#$CB#$CF#$CD#$C2#$A6#$CE#$C1#$C3#$A6#$D1' '#$CB#$CC#$C1#$D7#$A6#$DB': ' + Shortcut;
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
  Result := True;
end;

function AppAction(P: LongInt; const Id, Menu, Caption, Shortcut: string; Run: TAppProc): Boolean;
begin
  if (not AppOwns(P)) or (not Assigned(Run)) then
  begin
    LastError := #$C4#$A6#$A7' '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$A6' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$CA' '#$CF#$C2#$D2#$CF#$C2#$CE#$C9#$CB'';
    Exit(False);
  end;
  Result := Declare(P, Id, Menu, Caption, Shortcut, Run, -1);
end;

function AppCommand(P: LongInt; const Id, Menu, Caption, Shortcut: string; Cmd: LongInt): Boolean;
begin
  if (not Valid(P)) or AppOwns(P) or (Cmd < 0) then
  begin
    LastError := #$CB#$CF#$CD#$C1#$CE#$C4#$C9' '#$CF#$C7#$CF#$CC#$CF#$DB#$D5#$A4' '#$CC#$C9#$DB#$C5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$DA' '#$D7#$CC#$C1#$D3#$CE#$C9#$CD' '#$D7#$A6#$CB#$CE#$CF#$CD'';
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
  Result := False;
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
    LastError := #$C4#$A6#$C0' '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$D5' '#$D0#$D2#$CF#$A4#$CB#$C3#$A6#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'';
    Exit(False);
  end;
  Result := Krona.SetActionState(Existing.Source, Id, A,
    EffectiveReason, Existing.Checked, Err);
  if Result then
  begin
    Programs[P].Changed := True;
    RefreshLegacyActionSnapshot(P);
  end
  else
    LastError := Err;
end;

function AppActionRegistry(P: LongInt): PActionRegistry;
begin
  Result := nil;
  if not ProgramActionSnapshot(P, LegacyActionSnapshot) then
    Exit;
  LegacyActionSnapshotOwner := P;
  Result := @LegacyActionSnapshot;
end;

procedure RefreshLegacyActionSnapshot(P: LongInt);
begin
  if LegacyActionSnapshotOwner = P then
    ProgramActionSnapshot(P, LegacyActionSnapshot);
end;
function AppActionCount(P: LongInt): LongInt;
begin
  Result := -1;
  if not Valid(P) then
    Exit;
  Result := Programs[P].ActionCount;
end;
function AppActionSnapshot(P: LongInt; out Snapshot: TActionRegistry): Boolean;
begin
  Result := ProgramActionSnapshot(P, Snapshot);
end;

function AppActionRegister(P: LongInt; const Action: TActionSpec;
  out Error: TActionError): Boolean;
begin
  Error := '';
  if not Valid(P) then
  begin
    Error := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'';
    Exit(False);
  end;
  if Programs[P].ActionCount >= AppActionMax then
  begin
    Error := #$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$C4#$A6#$CA' '#$D7' '#$CF#$C4#$CE#$A6#$CA' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6'';
    Exit(False);
  end;
  Result := Krona.RegisterAction(Programs[P].Source, Action, Error);
  if Result then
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
  Result := -1;
  if not Valid(P) or (Programs[P].SourceCount < 1) or
     (Programs[P].SourceCount > AppSourceMax) then
    Exit;
  LocalIndex := 0;
  for SourceIndex := 0 to Programs[P].SourceCount - 1 do
  begin
    SourceCount := Krona.SourceActionCount(Programs[P].Sources[SourceIndex]);
    if SourceCount < 0 then
      Exit(-1);
    for I := 0 to SourceCount - 1 do
    begin
      if not Krona.ReadSourceAction(Programs[P].Sources[SourceIndex],
        I, Action, GlobalIndex) then
        Exit(-1);
      if Action.Identifier = Id then
        Exit(LocalIndex);
      Inc(LocalIndex);
    end;
  end;
end;

function AppActionAt(P, Index: LongInt; out Action: TActionSpec): Boolean;
var
  SourceIndex, SourceCount, Remaining, GlobalIndex: LongInt;
begin
  Action := Default(TActionSpec);
  Result := False;
  if not Valid(P) or (Index < 0) or (Index >= Programs[P].ActionCount) or
     (Programs[P].SourceCount < 1) or
     (Programs[P].SourceCount > AppSourceMax) then
    Exit;
  Remaining := Index;
  for SourceIndex := 0 to Programs[P].SourceCount - 1 do
  begin
    SourceCount := Krona.SourceActionCount(Programs[P].Sources[SourceIndex]);
    if SourceCount < 0 then
      Exit;
    if Remaining < SourceCount then
      Exit(Krona.ReadSourceAction(Programs[P].Sources[SourceIndex],
        Remaining, Action, GlobalIndex));
    Dec(Remaining, SourceCount);
  end;
end;

function AppAddSource(P: LongInt; const Source: TActionSource): Boolean;
var
  I, SourceCount: LongInt;
begin
  Result := False;
  if not Valid(P) or not ActionSourceValid(Source) or
     (Programs[P].SourceCount < 1) or
     (Programs[P].SourceCount >= AppSourceMax) then
    Exit;
  for I := 0 to Programs[P].SourceCount - 1 do
    if ActionSourceEqual(Programs[P].Sources[I], Source) then
      Exit(True);
  SourceCount := Krona.SourceActionCount(Source);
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
  Result := True;
end;
function AppKronaConnectSource(const Source: TActionSource;
  const Specs: array of TActionSpec; OwnerContext: LongInt;
  Execute: TActionExecutorProc; out Error: TActionError): Boolean;
begin
  EnsureKrona;
  Result := Krona.ConnectSource(Source, Specs, OwnerContext, Execute, Error);
end;

function AppKronaRegisterSource(const Source: TActionSource;
  OwnerContext: LongInt; Execute: TActionExecutorProc;
  out Error: TActionError): Boolean;
begin
  EnsureKrona;
  Result := Krona.RegisterSource(Source, OwnerContext, Execute, Error);
end;

function AppKronaRegisterAction(const Source: TActionSource;
  const Action: TActionSpec; out Error: TActionError): Boolean;
begin
  EnsureKrona;
  Result := Krona.RegisterAction(Source, Action, Error);
end;

function AppKronaSetActionState(const Source: TActionSource;
  const Identifier: string; Availability: TActionAvailability;
  const DisabledReason: string; Checked: Boolean;
  out Error: TActionError): Boolean;
begin
  EnsureKrona;
  Result := Krona.SetActionState(Source, Identifier, Availability,
    DisabledReason, Checked, Error);
end;

function AppKronaFindAction(const Identifier: string): LongInt;
begin
  EnsureKrona;
  Result := Krona.FindAction(Identifier);
end;

function AppKronaReadAction(Index: LongInt; out Action: TActionSpec): Boolean;
begin
  EnsureKrona;
  Result := Krona.ReadAction(Index, Action);
end;

function AppActionBind(P: LongInt; const Id, Menu: string; Run: TAppProc): Boolean;
var
  I: LongInt;
  Action: TActionSpec;
begin
  Result := False;
  LastError := '';
  if (not AppOwns(P)) or (Menu = '') or (Menu = #$F7#$A6#$CB#$CE#$CF'') then
  begin
    LastError := #$D0#$D2#$C9#$D7''''#$D1#$DA#$C3#$A6' '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$A6' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$CA' '#$D7#$CC#$C1#$D3#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CD#$C5#$CE#$C0'';
    Exit;
  end;
  if Length(Menu) > 31 then
  begin
    LastError := #$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CD#$C5#$CE#$C0' '#$D0#$C5#$D2#$C5#$D7#$C9#$DD#$D5#$A4' 31 '#$C2#$C1#$CA#$D4'';
    Exit;
  end;
  I := AppActionFind(P, Id);
  if I < 0 then
  begin
    LastError := #$C4#$A6#$C0' '#$CE#$C5' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF' '#$D7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6': ' + Id;
    Exit;
  end;
  if not AppActionAt(P, I, Action) then
  begin
    LastError := #$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9' '#$C4#$A6#$C0' '#$DA' '#$EB#$D2#$CF#$CE#$C9': ' + Id;
    Exit;
  end;
  { Зовн╕шн╓ джерело ма╓ власного виконавця Крони: його д╕я може
    бути пунктом меню без локального обробника програми. }
  if (not Assigned(Run)) and
     (Action.Source.Kind in [askUnowned, askApplication]) then
  begin
    LastError := #$C4#$A6#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$D0#$CF#$D4#$D2#$A6#$C2#$C5#$CE' '#$D7#$CC#$C1#$D3#$CE#$C9#$CA' '#$CF#$C2#$D2#$CF#$C2#$CE#$C9#$CB'';
    Exit;
  end;
  if I >= AppActionMax then
  begin
    LastError := #$D5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$A6' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$C4#$A6#$CA', '#$CE#$A6#$D6' '#$CD#$C1#$A4' '#$CD#$A6#$D3#$C3#$D1' '#$CD#$C5#$CE#$C0'';
    Exit;
  end;
  { Масиви меню й обробник╕в каркасу йдуть в одному порядку з ре╓стром,
    тому зайняте м╕сце видно по заголовку меню. }
  if Programs[P].Menu[I] <> '' then
  begin
    LastError := #$C4#$A6#$C0' '#$D7#$D6#$C5' '#$D0#$D2#$C9#$D7''''#$D1#$DA#$C1#$CE#$CF' '#$C4#$CF' '#$CD#$C5#$CE#$C0': ' + Id;
    Exit;
  end;
  if (Menu <> #$E6#$C1#$CA#$CC'') and (not HasMenuTitle(P, Menu)) and
     (MenuTitleCount(P) >= MenuTitles - 2) then
  begin
    LastError := #$DA#$C1#$C2#$C1#$C7#$C1#$D4#$CF' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CB#$A6#$D7' '#$CD#$C5#$CE#$C0': '#$CD#$C1#$CB#$D3#$C9#$CD#$D5#$CD' 8, '#$CB#$D2#$A6#$CD' "'#$E6#$C1#$CA#$CC'" '#$A6' "'#$F7#$A6#$CB#$CE#$CF'"';
    Exit;
  end;
  if MenuItemsAfterAppend(P, Menu) > MenuItemMax then
  begin
    LastError := #$CD#$C5#$CE#$C0' "' + Menu + '" '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$C5': '#$CD#$C1#$CB#$D3#$C9#$CD#$D5#$CD' 16 '#$D0#$D5#$CE#$CB#$D4#$A6#$D7' '#$DA' '#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE#$C1#$CD#$C9'';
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

{ Стр╕чка: "Файл", дал╕ заголовки програми в порядку оголошення, останн╕м "В╕кно". }
procedure AppBuildMenu(var Wm: TWm; P: LongInt);
var
  Titles: array[0..MenuTitles - 1] of string[31];
  Action: TActionSpec;
  N, I, M, App, Cmd, ShutdownIndex, RebootIndex: LongInt;
  Hint: string;
  Capability: TPowerCapability;
  PowerError: TActionError;
begin
  if not Valid(P) then
    Exit;
  App := P;
  Wm.Apps[App] := Default(TAppMenu);
  WmAppSetName(Wm, App, Programs[P].Name);
  Titles[0] := #$E6#$C1#$CA#$CC'';
  N := 1;
  WmAppSetMenuName(Wm, App, 0, Titles[0]);
  for I := 0 to Programs[P].ActionCount - 1 do
  begin
    { Неприв'язана д╕я належить Крон╕, але ще не ╓ пунктом меню. }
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
    with Action do
    begin
      if Shortcut.Present then Hint := BindingText(Shortcut.Key, Shortcut.Modifiers) else Hint := '';
      if Availability = aaEnabled then Cmd := Programs[P].Cmd[I] else Cmd := MiDisabled;
      if Programs[P].Separated[I] and (Wm.Apps[App].MenuCount[M] > 0) then
        WmAppAddItem(Wm, App, M, '-', '', MiSeparator);
      WmAppAddItem(Wm, App, M, Caption, Hint, Cmd);
    end;
  end;

  { Power-група поки дода╓ться з т╕╓╖ само╖ декларативно╖ модел╕; ╖╖ власник
    kernel.power буде п╕д'╓днаний окремим системним адаптером Крони. }
  ShutdownIndex := AppActionFind(P, SystemActionShutdown);
  RebootIndex := AppActionFind(P, SystemActionReboot);
  if (ShutdownIndex >= 0) and (RebootIndex >= 0) then
  begin
    { програма вже показу╓ обидв╕ системн╕ д╕╖ у власн╕й груп╕ }
  end
  else if (ShutdownIndex >= 0) or (RebootIndex >= 0) then
    LastError := #$CE#$C5#$D0#$CF#$D7#$CE#$C1' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C1' power-'#$C7#$D2#$D5#$D0#$C1' '#$D5' '#$D0#$D2#$CF#$A4#$CB#$C3#$A6#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9''
  else
  begin
    Capability.CanShutdown := False;
    Capability.CanReboot := False;
    if not AppendSystemPowerActions(Wm, App, Capability, PowerError) then
      LastError := #$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C5' '#$CD#$C5#$CE#$C0': ' + PowerError;
  end;

  if Wm.Apps[App].MenuCount[0] > 0 then
    WmAppAddItem(Wm, App, 0, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, 0, #$FA#$C1#$CB#$D2#$C9#$D4#$C9' '#$D7#$A6#$CB#$CE#$CF'', 'Alt+F4', cmClose);
  WmAppSetMenuName(Wm, App, N, #$F7#$A6#$CB#$CE#$CF'');
  WmAppAddItem(Wm, App, N, #$F2#$CF#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C9'', 'Super+Up', cmZoom);
  WmAppAddItem(Wm, App, N, #$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C5' '#$D7#$A6#$CB#$CE#$CF'', 'Alt+Tab', cmNextWindow);
  WmAppAddItem(Wm, App, N, '-', '', MiSeparator);
  WmAppAddItem(Wm, App, N, #$F5#$D7#$C1#$C7#$C1'...', 'Ctrl+Alt+Del', cmAttention);
  WmAppAddItem(Wm, App, N, #$F3#$D4#$A6#$CC' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$C5'', '', cmHomeView);
  Programs[P].Changed := False;
end;

procedure Redraw(P: LongInt);
begin
  GridClear(Programs[P].Grid);
  Programs[P].Draw(Programs[P].Grid);
end;

{ П╕сля д╕╖ чи клав╕ш╕: в╕кно малю╓ться наново, меню склада╓ться, якщо зм╕нився стан. }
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
var
  Action: TActionSpec;
  GlobalIndex: LongInt;
begin
  if (not Valid(P)) or (I < 0) or (I >= Programs[P].ActionCount) or
     not AppActionAt(P, I, Action) then
    Exit;
  if Krona.Dispatch(Action.Source, Action.Identifier, acWindow,
    GlobalIndex) <> adrExecuted then
    Exit;
  { Обробник виклика╓ться лише п╕сля перев╕рки власника, контексту й стану Кроною. }
  if Assigned(Programs[P].Run[I]) then
    Programs[P].Run[I]();
  Refresh(Wm, P, Damage);
end;

function AppKeyEvent(var Wm: TWm; Key, Mods: LongInt; var Damage: TRegion): Boolean;
var
  P, I, G: LongInt;
begin
  Result := False;
  P := ActiveApp(Wm);
  if not AppOwns(P) then
    Exit;
  { Спершу системне сполучення: воно ма╓ перевагу над сполученням програми. }
  G := AppSystemShortcut(Key, Mods, I);
  if (G >= 0) and (I >= 0) then
  begin
    RunAction(Wm, G, I, Damage);
    Exit(True);
  end;
  if ProgramActionShortcut(P, Key, Mods, False, I) then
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
  Action: TActionSpec;
begin
  Result := False;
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
  Result := Wm.StarOpen;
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
  Result := False;
  if not Valid(P) or AppOwns(P) then
    Exit;
  for I := 0 to Programs[P].ActionCount - 1 do
    if Programs[P].Cmd[I] = Cmd then
    begin
      if not AppActionAt(P, I, Action) then
        Exit;
      Result := Krona.Dispatch(Action.Source, Action.Identifier,
        acWindow, GlobalIndex) = adrExecuted;
      Exit;
    end;
end;

end.
