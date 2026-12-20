{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Повед╕нковий самотест в╕кна Bazar: ус╕ д╕╖ викликаються реальними DlgClick. }
program vy_packages_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_actions, vy_app, vy_region, vy_frame, vy_scene, vy_wm, vy_ctrl,
  vy_packages;

var
  Checks, Failures: LongInt;
  ListCalls, InstallCalls, RemoveCalls, VerifyCalls, GcCalls: LongInt;
  LastRoot, LastPath, LastPackage: string;
  FailRemove: Boolean;
  FakeInstallTrusted: Boolean;
  FakeInstallError: string;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

function FakeList(const Root: string; out Items: TPackagesItems;
  out Truncated: Boolean; out ErrorText: string): Boolean;
begin
  Inc(ListCalls);
  LastRoot := Root;
  SetLength(Items, 2);
  Items[0].Id := 'hello-1.0-abcdef0';
  Items[0].Title := 'Прив╕т';
  Items[0].Summary := 'Картка д╕йсна';
  Items[1].Id := 'other-1.0-1234567';
  Items[1].Title := '╤нший пакет';
  Items[1].Summary := 'Другий запис для перев╕рки вибору';
  Truncated := False;
  ErrorText := '';
  Result := True;
end;

function FakeEmptyList(const Root: string; out Items: TPackagesItems;
  out Truncated: Boolean; out ErrorText: string): Boolean;
begin
  Inc(ListCalls);
  LastRoot := Root;
  SetLength(Items, 0);
  Truncated := False;
  ErrorText := '';
  Result := True;
end;

function FakeManyList(const Root: string; out Items: TPackagesItems;
  out Truncated: Boolean; out ErrorText: string): Boolean;
var
  I: LongInt;
begin
  Inc(ListCalls);
  LastRoot := Root;
  SetLength(Items, 18);
  for I := 0 to High(Items) do
  begin
    Items[I].Id := 'pkg-' + IntToStr(I) + '-1234567';
    Items[I].Title := 'Пакет ' + IntToStr(I);
    Items[I].Summary := '';
  end;
  Truncated := False;
  ErrorText := '';
  Result := True;
end;

function FakeInstall(const Root, NarPath: string;
  out PackageId, SignerName, ErrorText: string): TPackagesResult;
begin
  Inc(InstallCalls);
  LastRoot := Root;
  LastPath := NarPath;
  PackageId := 'hello-1.0-abcdef0';
  if FakeInstallError <> '' then
  begin
    SignerName := '';
    ErrorText := FakeInstallError;
    Result := prsFailed;
    Exit;
  end;
  if FakeInstallTrusted then
    SignerName := 'test-signer'
  else
    SignerName := '';
  ErrorText := '';
  Result := prsChanged;
end;

function FakeRemove(const Root, PackageId: string;
  out ErrorText: string): Boolean;
begin
  Inc(RemoveCalls);
  LastRoot := Root;
  LastPackage := PackageId;
  if FailRemove then
    ErrorText := '╕м╕тац╕йна в╕дмова вилучення'
  else
    ErrorText := '';
  Result := not FailRemove;
end;

function FakeVerify(const Root, PackageId, ArchivePath: string;
  out Summary, SignerName, SignerFingerprint, ErrorText: string): Boolean;
begin
  Inc(VerifyCalls);
  LastRoot := Root;
  LastPackage := PackageId;
  LastPath := ArchivePath;
  Summary := 'NAR SHA-256 ╕ граф залежностей зб╕гаються';
  SignerName := 'test-signer';
  SignerFingerprint := StringOfChar('a', 64);
  ErrorText := '';
  Result := True;
end;

function FakeGc(const Root: string; out Report, ErrorText: string): Boolean;
begin
  Inc(GcCalls);
  LastRoot := Root;
  Report := 'GC вимкнено: коренев╕ пакети не визначен╕.';
  ErrorText := '';
  Result := False;
end;

function Dialog(var Wm: TWm): PDialog;
var
  I: LongInt;
begin
  Result := nil;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Dlg <> nil then
      if Wm.Win[I].Title = 'Менеджер пакет╕в Bazar' then
        Exit(Wm.Win[I].Dlg);
end;

function Click(var Wm: TWm; X, Y: LongInt): Boolean;
var
  D: PDialog;
begin
  D := Dialog(Wm);
  Result := (D <> nil) and DlgClick(D^, X, Y);
end;

function StatusContains(var Wm: TWm; const Needle: string): Boolean;
var
  D: PDialog;
begin
  D := Dialog(Wm);
  Result := (D <> nil) and
    ((Pos(Needle, D^.Ctl[13].Text) > 0) or
     (Pos(Needle, D^.Ctl[14].Text) > 0));
end;

function AppMenuHasCommand(const Wm: TWm; Cmd: LongInt): Boolean;
var
  MenuIndex, ItemIndex: LongInt;
begin
  Result := False;
  for MenuIndex := 0 to MenuTitles - 1 do
    for ItemIndex := 0 to Wm.Apps[AppPackages].MenuCount[MenuIndex] - 1 do
      if Wm.Apps[AppPackages].MenuItems[MenuIndex, ItemIndex].Cmd = Cmd then
        Exit(True);
end;

function AppMenuHasDisabledCaption(const Wm: TWm;
  const Caption: string): Boolean;
var
  MenuIndex, ItemIndex: LongInt;
begin
  Result := False;
  for MenuIndex := 0 to MenuTitles - 1 do
    for ItemIndex := 0 to Wm.Apps[AppPackages].MenuCount[MenuIndex] - 1 do
      if (Wm.Apps[AppPackages].MenuItems[MenuIndex, ItemIndex].Text = Caption) and
         (Wm.Apps[AppPackages].MenuItems[MenuIndex, ItemIndex].Cmd = MiDisabled) then
        Exit(True);
end;

function AppSearchHasAction(const Query, Identifier: ShortString): Boolean;
var
  Search: TAppSearchResult;
  I, Command: LongInt;
  ProgramName: ShortString;
  Action: TActionSpec;
begin
  Result := False;
  Search := AppSearchActions(Query);
  for I := 0 to Search.Count - 1 do
    if AppSearchActionInfo(Search.Hits[I], ProgramName, Action, Command) and
       (Action.Identifier = Identifier) then
      Exit(True);
end;

var
  Wm: TWm;
  Frame: TFrame;
  Damage: TRegion;
  D: PDialog;
  OtherDialog: TDialog;
  QueueApp, QueueCmd, BeforeDisabledInstallCalls,
  BeforeDisabledListCalls: LongInt;
  Registry, DesktopRegistry: TActionRegistry;
  Action: TActionSpec;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Failures := 0;
  ListCalls := 0;
  InstallCalls := 0;
  RemoveCalls := 0;
  VerifyCalls := 0;
  GcCalls := 0;
  LastRoot := '';
  LastPath := '';
  LastPackage := '';
  FailRemove := False;
  FakeInstallTrusted := True;
  FakeInstallError := '';

  BuildStartDesktop(Wm, Frame);
  SetLength(Damage, 0);
  PackagesSetRoot('/bazar');
  PackagesSetHandlers(@FakeList, @FakeInstall, @FakeRemove,
    @FakeVerify, @FakeGc);
  Check('команди запуску й керування Базаром лежать у черз╕ програм',
    (PackagesCmdOpen >= CmdAppBase) and
    (PackagesCmdInstall > PackagesCmdOpen) and
    (PackagesCmdGcPreview > PackagesCmdOpen));

  Check('Базар ╕ команда запуску ре╓струються в Крон╕',
    PackagesRegisterMenu(Wm, Damage));
  Check('ст╕л ╓ джерелом Крони з назвою "Робочий ст╕л"',
    AppDeclared(AppDesktop) and (AppTitle(AppDesktop) = 'Робочий ст╕л'));
  Check('запуск Базара оголошений окремою д╕╓ю Крони',
    AppActionSnapshot(AppDesktop, DesktopRegistry) and
    (DesktopRegistry.Count = 1) and
    (AppSearchHasAction('desktop.packages', 'desktop.packages')));
  Check('пункт запуску сто╖ть у меню "Програми"',
    (Wm.Apps[AppDesktop].MenuName[1] = 'Програми') and
    (Wm.Apps[AppDesktop].MenuCount[1] = 1) and
    (Wm.Apps[AppDesktop].MenuItems[1, 0].Cmd = PackagesCmdOpen) and
    (Wm.Apps[AppDesktop].MenuItems[1, 0].Text = 'Менеджер пакет╕в...'));

  { Запуск з╕ столу також проходить загальну чергу ╕ дозв╕л Крони. }
  Check('пункт запуску надходить у чергу стола',
    WmPostAppCmd(Wm, AppDesktop, PackagesCmdOpen));
  QueueApp := -1;
  QueueCmd := -1;
  Check('черга познача╓ власником запуску саме ст╕л',
    WmTakeAppCmd(Wm, QueueApp, QueueCmd) and
    (QueueApp = AppDesktop) and (QueueCmd = PackagesCmdOpen));
  Check('Крона дозволя╓ заре╓стрований запуск Базара',
    AppCommandDispatch(QueueApp, QueueCmd));
  Check('власник стола переда╓ запуск менеджеру пакет╕в',
    PackagesCommand(Wm, QueueApp, QueueCmd, Damage));
  D := Dialog(Wm);
  Check('Bazar заре╓стровано як системну програму Крони',
    AppDeclared(AppPackages) and (AppTitle(AppPackages) = 'Bazar'));
  Check('п''ять команд читаються без mutable pointer',
    AppActionSnapshot(AppPackages, Registry) and (Registry.Count = 5));
  Check('в╕кно Bazar ма╓ власний AppId ╕ власне меню',
    (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].AppId = AppPackages) and
    (ActiveApp(Wm) = AppPackages));
  Check('меню Крони м╕стить установлення й безпечний GC preview',
    AppMenuHasCommand(Wm, PackagesCmdInstall) and
    AppMenuHasCommand(Wm, PackagesCmdGcPreview));
  Check('глобальний пошук знаходить д╕ю за ID та укра╖нським п╕дписом',
    AppSearchHasAction('packages.install', 'packages.install') and
    AppSearchHasAction('Встановити', 'packages.install'));
  Check('встановлення в Крон╕ активне лише з host callback',
    AppActionAt(AppPackages, AppActionFind(AppPackages, 'packages.install'), Action) and
    (Action.Availability = aaEnabled));
  Check('в╕дкрива╓ться саме д╕алог менеджера', D <> nil);
  Check('заголовок показу╓ фактичний кор╕нь сховища', (D <> nil) and
    (Pos('/bazar', D^.Ctl[0].Text) > 0));
  Check('список завантажено через host callback',
    (ListCalls = 1) and (LastRoot = '/bazar'));
  Check('пакет показано в списку', (D <> nil) and
    (D^.Ctl[1].ItemCount = 2) and
    (Pos('hello-1.0', D^.Ctl[1].Items[0]) > 0));

  { Емуляц╕я черги vy_run: Krona спершу перев╕ря╓ д╕ю, пот╕м власник
    переводить ╖╖ до того самого PackagesTake, що й кнопка д╕алогу. }
  Check('оновлення потрапля╓ в чергу окремого AppId Базара',
    WmPostAppCmd(Wm, AppPackages, PackagesCmdRefresh));
  QueueApp := -1;
  QueueCmd := -1;
  Check('черга збер╕га╓ власника й команду',
    WmTakeAppCmd(Wm, QueueApp, QueueCmd) and
    (QueueApp = AppPackages) and (QueueCmd = PackagesCmdRefresh));
  Check('Крона дозволя╓ заре╓стровану д╕ю оновлення',
    AppCommandDispatch(QueueApp, QueueCmd));
  Check('перев╕рена д╕я надходить до власника Bazar',
    PackagesCommand(Wm, QueueApp, QueueCmd, Damage));
  PackagesTake(Wm, Damage);
  Check('меню й кнопки використовують той самий host callback',
    (ListCalls = 2) and (LastRoot = '/bazar'));

  { Reopening Bazar must raise the same dialog even when another dialog
    covers it, and restore it if the user minimized it. }
  DlgInit(OtherDialog);
  Check('перекривний д╕алог в╕дкрива╓ться',
    WmAddDialog(Wm, 20, 20, 100, 60, @OtherDialog, '╤нше в╕кно', 0));
  Check('╕нше в╕кно справд╕ поверх Bazar',
    (Wm.Count = 2) and (Wm.Win[Wm.Count - 1].Dlg = @OtherDialog));
  PackagesOpen(Wm, Damage);
  Check('повторне в╕дкриття п╕дн╕ма╓ наявний Bazar над ╕ншими д╕алогами',
    (Wm.Count = 2) and (Wm.Win[Wm.Count - 1].Dlg = D));
  WmMinimizeTop(Wm, Damage);
  Check('Bazar можна згорнути перед повторним в╕дкриттям',
    (Wm.Count = 2) and (Wm.Win[0].Dlg = D) and Wm.Win[0].Minimized);
  PackagesOpen(Wm, Damage);
  Check('повторне в╕дкриття в╕дновлю╓ згорнуте в╕кно Bazar',
    (Wm.Count = 2) and (Wm.Win[Wm.Count - 1].Dlg = D) and
    not Wm.Win[Wm.Count - 1].Minimized);

  { Install: поле шляху та справжн╕й кл╕к у кнопку. }
  D^.Ctl[3].Text := '/tmp/hello-1.0.nar';
  Check('кл╕к по "Встановити" прийнято', Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check('встановлення йде через наявний manager callback',
    (InstallCalls = 1) and
    (LastRoot = '/bazar') and
    (LastPath = '/tmp/hello-1.0.nar'));
  Check('п╕сля install показано п╕дтвердженого п╕дписанта',
    StatusContains(Wm, 'test-signer'));

  { Verify: зв╕рка ID/залежностей/receipt, з опц╕йним повним archive compare. }
  D := Dialog(Wm);
  D^.Ctl[5].Text := '/tmp/hello-1.0.nar';
  Check('кл╕к по "Перев╕рити" прийнято', Click(Wm, 142, 151));
  PackagesTake(Wm, Damage);
  Check('перев╕рка отримала точний пакет ╕ арх╕в',
    (VerifyCalls = 1) and
    (LastPackage = 'hello-1.0-abcdef0') and
    (LastPath = '/tmp/hello-1.0.nar'));
  Check('показано результат перев╕рки', StatusContains(Wm, 'Перев╕рку пройдено'));

  { An unsigned local archive may be installed, but must never be shown as trusted. }
  FakeInstallTrusted := False;
  D := Dialog(Wm);
  D^.Ctl[3].Text := '/tmp/unsigned-hello.nar';
  Check('кл╕к по встановленню неп╕дписаного NAR прийнято', Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check('неп╕дписаний NAR не познача╓ться як дов╕рений',
    (InstallCalls = 2) and (LastPath = '/tmp/unsigned-hello.nar') and
    StatusContains(Wm, 'Дов╕ру не п╕дтверджено'));
  FakeInstallTrusted := True;

  { NarInfo verification failures must reach the visible window status. }
  FakeInstallError := 'narinfo не п╕дтверджу╓ арх╕в: NarHash не зб╕га╓ться';
  D := Dialog(Wm);
  D^.Ctl[3].Text := '/tmp/hash-mismatch.nar';
  Check('кл╕к по встановленню з хибним NarHash прийнято',
    Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check('помилку NarHash показано у в╕кн╕ Bazar',
    (InstallCalls = 3) and (LastPath = '/tmp/hash-mismatch.nar') and
    StatusContains(Wm, 'Не вдалося встановити пакет') and
    StatusContains(Wm, 'NarHash'));

  FakeInstallError := 'narinfo не п╕дтверджу╓ арх╕в: NarSize не зб╕га╓ться';
  D := Dialog(Wm);
  D^.Ctl[3].Text := '/tmp/size-mismatch.nar';
  Check('кл╕к по встановленню з хибним NarSize прийнято',
    Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check('помилку NarSize показано у в╕кн╕ Bazar',
    (InstallCalls = 4) and (LastPath = '/tmp/size-mismatch.nar') and
    StatusContains(Wm, 'Не вдалося встановити пакет') and
    StatusContains(Wm, 'NarSize'));
  FakeInstallError := '';

  { Remove is guarded by a user-controlled checkbox. }
  D := Dialog(Wm);
  D^.Ctl[1].Sel := 0;
  Check('без прапорця вилучення в╕дхиля╓ться', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  Check('прапорець п╕дтвердження потр╕бен', RemoveCalls = 0);
  D := Dialog(Wm);
  Check('кл╕к по прапорцю прийнято', Click(Wm, 10, 136));
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check('прапорець прив''язано до першого пакета', DlgChecked(D^, 6));
  D^.Ctl[1].Sel := 1;
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check('зм╕на вибраного пакета скида╓ старе п╕дтвердження',
    not DlgChecked(D^, 6));
  Check('зм╕на вибору не запуска╓ вилучення', RemoveCalls = 0);
  D^.Ctl[1].Sel := 0;
  Check('повторне п╕дтвердження прийнято', Click(Wm, 10, 136));
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check('п╕дтвердження знову прив''язано до вибраного пакета',
    DlgChecked(D^, 6));
  FailRemove := True;
  Check('кл╕к по "Вилучити" з п╕дтвердженням прийнято', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check('п╕сля невдало╖ спроби п╕дтвердження скинуто',
    (RemoveCalls = 1) and (D <> nil) and not DlgChecked(D^, 6));
  FailRemove := False;
  Check('повторне вилучення без нового прапорця обробля╓ться', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  Check('невикористане п╕дтвердження не дозволя╓ другу операц╕ю',
    (RemoveCalls = 1) and StatusContains(Wm, 'Потр╕бне п╕дтвердження'));
  D := Dialog(Wm);
  Check('нове п╕дтвердження можна надати явно', Click(Wm, 10, 136));
  Check('новий прапорець справд╕ встановлено', DlgChecked(D^, 6));
  Check('п╕сля нового п╕дтвердження вилучення прийнято', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  Check('вилучено лише вибраний точний package ID',
    (RemoveCalls = 2) and (LastPackage = 'hello-1.0-abcdef0'));
  D := Dialog(Wm);
  Check('усп╕шне вилучення теж спожива╓ п╕дтвердження',
    (D <> nil) and not DlgChecked(D^, 6));
  Check('усп╕шне вилучення показано в статус╕',
    StatusContains(Wm, 'Вилучено'));

  { GC: preview must not call uninstall and must say no package was removed. }
  D := Dialog(Wm);
  Check('кл╕к по "GC dry-run" прийнято', Click(Wm, 274, 151));
  PackagesTake(Wm, Damage);
  Check('GC dry-run не виклика╓ Remove',
    (GcCalls = 1) and (RemoveCalls = 2));
  Check('GC dry-run явно пов╕домля╓ про в╕дсутн╕сть видалень',
    StatusContains(Wm, 'Жодного пакета не видалено'));

  { Refresh re-reads the host list; Close releases the dialog. }
  D := Dialog(Wm);
  Check('кл╕к по "Оновити" прийнято', Click(Wm, 208, 151));
  PackagesTake(Wm, Damage);
  Check('оновлення перезавантажу╓ список', ListCalls >= 3);
  Check('кл╕к по "Закрити" прийнято', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check('в╕кно Bazar закрито', (Dialog(Wm) = nil) and (Wm.Count = 1));
  WmCloseTop(Wm, Damage);
  Check('перекривний д╕алог також закрито', Wm.Count = 0);

  { Reopening without a host backend must not retain stale package rows. }
  PackagesSetHandlers(nil, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('повторне в╕дкриття без host backend показу╓ його недоступн╕сть',
    (D <> nil) and StatusContains(Wm, 'Bazar host backend не п╕дключено'));
  Check('без host backend список не м╕стить застар╕лих пакет╕в',
    (D <> nil) and (D^.Ctl[1].ItemCount = 0));
  Check('меню Крони показу╓ вимкнен╕ install та GC',
    AppMenuHasDisabledCaption(Wm, 'Встановити') and
    AppMenuHasDisabledCaption(Wm, 'GC: попередн╕й перегляд'));
  Check('Крона збер╕га╓ пояснення вимкненого install',
    AppActionAt(AppPackages, AppActionFind(AppPackages, 'packages.install'), Action) and
    (Action.Availability = aaDisabled) and (Action.DisabledReason <> ''));
  BeforeDisabledInstallCalls := InstallCalls;
  Check('Крона в╕дхиля╓ вимкнене встановлення',
    not AppCommandDispatch(AppPackages, PackagesCmdInstall));
  Check('в╕дхилене встановлення не виклика╓ host callback',
    InstallCalls = BeforeDisabledInstallCalls);
  BeforeDisabledListCalls := ListCalls;
  Check('Крона в╕дхиля╓ вимкнене оновлення',
    not AppCommandDispatch(AppPackages, PackagesCmdRefresh));
  Check('в╕дхилене оновлення не виклика╓ host callback',
    ListCalls = BeforeDisabledListCalls);
  BeforeDisabledInstallCalls := InstallCalls;
  Check('кнопку вимкненого встановлення не в╕дкида╓ д╕алоговий шар',
    Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check('натискання кнопки перев╕ря╓ться Кроною до host callback',
    InstallCalls = BeforeDisabledInstallCalls);
  Check('кнопка показу╓ централ╕зоване пояснення в╕дмови',
    StatusContains(Wm, 'Д╕я недоступна.'));
  Check('д╕алог без host backend можна закрити', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check('д╕алог без host backend закрито',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  { An empty successful host response is distinct from a missing backend. }
  ListCalls := 0;
  PackagesSetHandlers(@FakeEmptyList, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('порожн╕й host list виклика╓ться р╕вно один раз',
    (D <> nil) and (ListCalls = 1) and (LastRoot = '/bazar'));
  Check('порожн╓ сховище показу╓ окремий empty state',
    (D <> nil) and (D^.Ctl[1].ItemCount = 0) and
    StatusContains(Wm, 'У сховищ╕ ще нема╓ пакет╕в'));
  Check('д╕алог порожнього сховища можна закрити', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check('д╕алог порожнього сховища закрито',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  { The window list has a hard 16-row control limit; overflow stays explicit. }
  ListCalls := 0;
  PackagesSetHandlers(@FakeManyList, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('великий перел╕к завантажу╓ться через host callback',
    (D <> nil) and (ListCalls = 1) and (LastRoot = '/bazar'));
  Check('список обмежено р╕вно 16 рядками',
    (D <> nil) and (D^.Ctl[1].ItemCount = 16));
  Check('остання видима позиц╕я в╕дпов╕да╓ ш╕стнадцятому запису',
    (D <> nil) and (Pos('pkg-15-', D^.Ctl[1].Items[15]) > 0));
  Check('обр╕зання списку явно поясню╓ться користувачу',
    StatusContains(Wm, 'Показано перш╕ 16 запис╕в'));
  Check('д╕алог обр╕заного списку можна закрити', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check('д╕алог обр╕заного списку закрито',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  { Long configured roots must fit the visible dialog rather than overrun it. }
  PackagesSetRoot('/' + StringOfChar('x', 100));
  PackagesSetHandlers(@FakeEmptyList, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('довгий кор╕нь не розтягу╓ п╕дпис за меж╕ д╕алогу',
    (D <> nil) and (D^.Ctl[0].W <= 336));
  Check('довгий кор╕нь обр╕за╓ться з явною позначкою',
    (D <> nil) and (Pos('...', D^.Ctl[0].Text) > 0));
  Check('host отриму╓ повний кор╕нь, а не в╕зуальне скорочення',
    LastRoot = '/' + StringOfChar('x', 100));
  Check('д╕алог довгого кореня можна закрити', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check('д╕алог довгого кореня закрито',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  PackagesSetHandlers(nil, nil, nil, nil, nil);
  WriteLn;
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Failures);
  if Failures > 0 then
    Halt(1);
end.
