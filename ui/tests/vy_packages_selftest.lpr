{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Поведінковий самотест вікна Bazar: усі дії викликаються реальними DlgClick. }
program vy_packages_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_actions, vy_app, vy_region, vy_frame, vy_scene, vy_ctrl,
  vy_packages, vy_wm_menu, vy_wm_core, vy_wm_windows;

var
  Checks, Failures: LongInt;
  ListCalls, InstallCalls, RemoveCalls, VerifyCalls, GcCalls, SystemCalls: LongInt;
  LastRoot, LastPath, LastPackage, LastSystemDir: string;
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

function FakeList(const Root: string; var Items: TPackagesItems;
  var Truncated: Boolean; var ErrorText: string): Boolean;
begin
  Inc(ListCalls);
  LastRoot := Root;
  SetLength(Items, 2);
  Items[0].Id := 'hello-1.0-abcdef0';
  Items[0].Title := 'Привіт';
  Items[0].Summary := 'Картка дійсна';
  Items[1].Id := 'other-1.0-1234567';
  Items[1].Title := 'Інший пакет';
  Items[1].Summary := 'Другий запис для перевірки вибору';
  Truncated := False;
  ErrorText := '';
  FakeList := True;
end;

function FakeEmptyList(const Root: string; var Items: TPackagesItems;
  var Truncated: Boolean; var ErrorText: string): Boolean;
begin
  Inc(ListCalls);
  LastRoot := Root;
  SetLength(Items, 0);
  Truncated := False;
  ErrorText := '';
  FakeEmptyList := True;
end;

function FakeManyList(const Root: string; var Items: TPackagesItems;
  var Truncated: Boolean; var ErrorText: string): Boolean;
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
  FakeManyList := True;
end;

function FakeInstall(const Root, NarPath: string;
  var PackageId, SignerName, ErrorText: string): TPackagesResult;
begin
  Inc(InstallCalls);
  LastRoot := Root;
  LastPath := NarPath;
  PackageId := 'hello-1.0-abcdef0';
  if FakeInstallError <> '' then
  begin
    SignerName := '';
    ErrorText := FakeInstallError;
    FakeInstall := prsFailed;
    Exit;
  end;
  if FakeInstallTrusted then
    SignerName := 'test-signer'
  else
    SignerName := '';
  ErrorText := '';
  FakeInstall := prsChanged;
end;

function FakeRemove(const Root, PackageId: string;
  var ErrorText: string): Boolean;
begin
  Inc(RemoveCalls);
  LastRoot := Root;
  LastPackage := PackageId;
  if FailRemove then
    ErrorText := 'імітаційна відмова вилучення'
  else
    ErrorText := '';
  FakeRemove := not FailRemove;
end;

function FakeVerify(const Root, PackageId, ArchivePath: string;
  var Summary, SignerName, SignerFingerprint, ErrorText: string): Boolean;
begin
  Inc(VerifyCalls);
  LastRoot := Root;
  LastPackage := PackageId;
  LastPath := ArchivePath;
  Summary := 'NAR SHA-256 і граф залежностей збігаються';
  SignerName := 'test-signer';
  SignerFingerprint := StringOfChar('a', 64);
  ErrorText := '';
  FakeVerify := True;
end;

function FakeGc(const Root: string; var Report, ErrorText: string): Boolean;
begin
  Inc(GcCalls);
  LastRoot := Root;
  Report := 'GC вимкнено: кореневі пакети не визначені.';
  ErrorText := '';
  FakeGc := False;
end;

function FakeSystemCurrent(const SystemDir: string;
  var Summary, ErrorText: string): Boolean;
begin
  Inc(SystemCalls);
  LastSystemDir := SystemDir;
  Summary := 'Покоління: 7; пакетів: 2; CPU: v1; інтерфейсних дій: 3';
  ErrorText := '';
  FakeSystemCurrent := True;
end;

function Dialog(var Wm: TWm): PDialog;
var
  I: LongInt;
begin
  Dialog := nil;
  for I := 0 to Wm.Count - 1 do
    if Wm.Win[I].Dlg <> nil then
      if Wm.Win[I].Title = 'Менеджер пакетів Bazar' then
        Exit(Wm.Win[I].Dlg);
end;

function Click(var Wm: TWm; X, Y: LongInt): Boolean;
var
  D: PDialog;
begin
  D := Dialog(Wm);
  Click := (D <> nil) and DlgClick(D^, X, Y);
end;

function StatusContains(var Wm: TWm; const Needle: string): Boolean;
var
  D: PDialog;
begin
  D := Dialog(Wm);
  StatusContains := (D <> nil) and
    ((Pos(Needle, D^.Ctl[13].Text) > 0) or
     (Pos(Needle, D^.Ctl[14].Text) > 0));
end;

function AppMenuHasCommand(const Wm: TWm; Cmd: LongInt): Boolean;
var
  MenuIndex, ItemIndex: LongInt;
begin
  AppMenuHasCommand := False;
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
  AppMenuHasDisabledCaption := False;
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
  AppSearchHasAction := False;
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Checks := 0;
  Failures := 0;
  ListCalls := 0;
  InstallCalls := 0;
  RemoveCalls := 0;
  VerifyCalls := 0;
  GcCalls := 0;
  SystemCalls := 0;
  LastSystemDir := '';
  LastRoot := '';
  LastPath := '';
  LastPackage := '';
  FailRemove := False;
  FakeInstallTrusted := True;
  FakeInstallError := '';

  BuildStartDesktop(Wm, Frame);
  SetLength(Damage, 0);
  PackagesSetRoot('/bazar');
  PackagesSetSystemDir('/var/lib/bazar/system');
  PackagesSetSystemCurrentHandler(@FakeSystemCurrent);
  PackagesSetHandlers(@FakeList, @FakeInstall, @FakeRemove,
    @FakeVerify, @FakeGc);
  Check('команди запуску й керування Базаром лежать у черзі програм',
    (PackagesCmdOpen >= CmdAppBase) and
    (PackagesCmdInstall > PackagesCmdOpen) and
    (PackagesCmdGcPreview > PackagesCmdOpen) and
    (PackagesCmdSystemCurrent > PackagesCmdOpen));

  Check('Базар і команда запуску реєструються в Кроні',
    PackagesRegisterMenu(Wm, Damage));
  Check('стіл є джерелом Крони з назвою "Робочий стіл"',
    AppDeclared(AppDesktop) and (AppTitle(AppDesktop) = 'Робочий стіл'));
  Check('запуск Базара оголошений окремою дією Крони',
    AppActionSnapshot(AppDesktop, DesktopRegistry) and
    (DesktopRegistry.Count = 1) and
    (AppSearchHasAction('desktop.packages', 'desktop.packages')));
  Check('пункт запуску стоїть у меню "Програми"',
    (Wm.Apps[AppDesktop].MenuName[1] = 'Програми') and
    (Wm.Apps[AppDesktop].MenuCount[1] = 1) and
    (Wm.Apps[AppDesktop].MenuItems[1, 0].Cmd = PackagesCmdOpen) and
    (Wm.Apps[AppDesktop].MenuItems[1, 0].Text = 'Менеджер пакетів...'));

  { Запуск зі столу також проходить загальну чергу і дозвіл Крони. }
  Check('пункт запуску надходить у чергу стола',
    WmPostAppCmd(Wm, AppDesktop, PackagesCmdOpen));
  QueueApp := -1;
  QueueCmd := -1;
  Check('черга позначає власником запуску саме стіл',
    WmTakeAppCmd(Wm, QueueApp, QueueCmd) and
    (QueueApp = AppDesktop) and (QueueCmd = PackagesCmdOpen));
  Check('Крона дозволяє зареєстрований запуск Базара',
    AppCommandDispatch(QueueApp, QueueCmd));
  Check('власник стола передає запуск менеджеру пакетів',
    PackagesCommand(Wm, QueueApp, QueueCmd, Damage));
  D := Dialog(Wm);
  Check('Bazar зареєстровано як системну програму Крони',
    AppDeclared(AppPackages) and (AppTitle(AppPackages) = 'Bazar'));
  Check('шість команд читаються без mutable pointer',
    AppActionSnapshot(AppPackages, Registry) and (Registry.Count = 6));
  Check('вікно Bazar має власний AppId і власне меню',
    (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].AppId = AppPackages) and
    (ActiveApp(Wm) = AppPackages));
  Check('меню Крони містить пакети, безпечний GC preview і стан покоління',
    AppMenuHasCommand(Wm, PackagesCmdInstall) and
    AppMenuHasCommand(Wm, PackagesCmdGcPreview) and
    AppMenuHasCommand(Wm, PackagesCmdSystemCurrent));
  Check('глобальний пошук знаходить дію за ID та українським підписом',
    AppSearchHasAction('packages.install', 'packages.install') and
    AppSearchHasAction('Встановити', 'packages.install') and
    AppSearchHasAction('packages.system.current', 'packages.system.current'));
  Check('встановлення в Кроні активне лише з host callback',
    AppActionAt(AppPackages, AppActionFind(AppPackages, 'packages.install'), Action) and
    (Action.Availability = aaEnabled));
  Check('перегляд активного покоління має окремий host callback',
    AppActionAt(AppPackages, AppActionFind(AppPackages, 'packages.system.current'), Action) and
    (Action.Availability = aaEnabled));
  Check('відкривається саме діалог менеджера', D <> nil);
  Check('заголовок показує фактичний корінь сховища', (D <> nil) and
    (Pos('/bazar', D^.Ctl[0].Text) > 0));
  Check('список завантажено через host callback',
    (ListCalls = 1) and (LastRoot = '/bazar'));
  Check('пакет показано в списку', (D <> nil) and
    (D^.Ctl[1].ItemCount = 2) and
    (Pos('hello-1.0', D^.Ctl[1].Items[0]) > 0));

  { Емуляція черги vy_run: Krona спершу перевіряє дію, потім власник
    переводить її до того самого PackagesTake, що й кнопка діалогу. }
  Check('оновлення потрапляє в чергу окремого AppId Базара',
    WmPostAppCmd(Wm, AppPackages, PackagesCmdRefresh));
  QueueApp := -1;
  QueueCmd := -1;
  Check('черга зберігає власника й команду',
    WmTakeAppCmd(Wm, QueueApp, QueueCmd) and
    (QueueApp = AppPackages) and (QueueCmd = PackagesCmdRefresh));
  Check('Крона дозволяє зареєстровану дію оновлення',
    AppCommandDispatch(QueueApp, QueueCmd));
  Check('перевірена дія надходить до власника Bazar',
    PackagesCommand(Wm, QueueApp, QueueCmd, Damage));
  PackagesTake(Wm, Damage);
  Check('меню й кнопки використовують той самий host callback',
    (ListCalls = 2) and (LastRoot = '/bazar'));

  Check('перегляд покоління надходить у чергу AppId Базара',
    WmPostAppCmd(Wm, AppPackages, PackagesCmdSystemCurrent));
  QueueApp := -1;
  QueueCmd := -1;
  Check('черга зберігає команду перегляду покоління',
    WmTakeAppCmd(Wm, QueueApp, QueueCmd) and
    (QueueApp = AppPackages) and (QueueCmd = PackagesCmdSystemCurrent));
  Check('Крона дозволяє зареєстрований перегляд покоління',
    AppCommandDispatch(QueueApp, QueueCmd));
  Check('команда покоління доходить до власника Bazar',
    PackagesCommand(Wm, QueueApp, QueueCmd, Damage));
  PackagesTake(Wm, Damage);
  Check('host callback читає налаштований каталог системи',
    (SystemCalls = 1) and (LastSystemDir = '/var/lib/bazar/system'));
  Check('вікно показує номер активного покоління',
    StatusContains(Wm, 'Покоління: 7'));

  { Reopening Bazar must raise the same dialog even when another dialog
    covers it, and restore it if the user minimized it. }
  DlgInit(OtherDialog);
  Check('перекривний діалог відкривається',
    WmAddDialog(Wm, 20, 20, 100, 60, @OtherDialog, 'Інше вікно', 0));
  Check('інше вікно справді поверх Bazar',
    (Wm.Count = 2) and (Wm.Win[Wm.Count - 1].Dlg = @OtherDialog));
  PackagesOpen(Wm, Damage);
  Check('повторне відкриття піднімає наявний Bazar над іншими діалогами',
    (Wm.Count = 2) and (Wm.Win[Wm.Count - 1].Dlg = D));
  WmMinimizeTop(Wm, Damage);
  Check('Bazar можна згорнути перед повторним відкриттям',
    (Wm.Count = 2) and (Wm.Win[0].Dlg = D) and Wm.Win[0].Minimized);
  PackagesOpen(Wm, Damage);
  Check('повторне відкриття відновлює згорнуте вікно Bazar',
    (Wm.Count = 2) and (Wm.Win[Wm.Count - 1].Dlg = D) and
    not Wm.Win[Wm.Count - 1].Minimized);

  { Install: поле шляху та справжній клік у кнопку. }
  D^.Ctl[3].Text := '/tmp/hello-1.0.nar';
  Check('клік по "Встановити" прийнято', Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check('встановлення йде через наявний manager callback',
    (InstallCalls = 1) and
    (LastRoot = '/bazar') and
    (LastPath = '/tmp/hello-1.0.nar'));
  Check('після install показано підтвердженого підписанта',
    StatusContains(Wm, 'test-signer'));

  { Verify: звірка ID/залежностей/receipt, з опційним повним archive compare. }
  D := Dialog(Wm);
  D^.Ctl[5].Text := '/tmp/hello-1.0.nar';
  Check('клік по "Перевірити" прийнято', Click(Wm, 142, 151));
  PackagesTake(Wm, Damage);
  Check('перевірка отримала точний пакет і архів',
    (VerifyCalls = 1) and
    (LastPackage = 'hello-1.0-abcdef0') and
    (LastPath = '/tmp/hello-1.0.nar'));
  Check('показано результат перевірки', StatusContains(Wm, 'Перевірку пройдено'));

  { An unsigned local archive may be installed, but must never be shown as trusted. }
  FakeInstallTrusted := False;
  D := Dialog(Wm);
  D^.Ctl[3].Text := '/tmp/unsigned-hello.nar';
  Check('клік по встановленню непідписаного NAR прийнято', Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check('непідписаний NAR не позначається як довірений',
    (InstallCalls = 2) and (LastPath = '/tmp/unsigned-hello.nar') and
    StatusContains(Wm, 'Довіру не підтверджено'));
  FakeInstallTrusted := True;

  { NarInfo verification failures must reach the visible window status. }
  FakeInstallError := 'narinfo не підтверджує архів: NarHash не збігається';
  D := Dialog(Wm);
  D^.Ctl[3].Text := '/tmp/hash-mismatch.nar';
  Check('клік по встановленню з хибним NarHash прийнято',
    Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check('помилку NarHash показано у вікні Bazar',
    (InstallCalls = 3) and (LastPath = '/tmp/hash-mismatch.nar') and
    StatusContains(Wm, 'Не вдалося встановити пакет') and
    StatusContains(Wm, 'NarHash'));

  FakeInstallError := 'narinfo не підтверджує архів: NarSize не збігається';
  D := Dialog(Wm);
  D^.Ctl[3].Text := '/tmp/size-mismatch.nar';
  Check('клік по встановленню з хибним NarSize прийнято',
    Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check('помилку NarSize показано у вікні Bazar',
    (InstallCalls = 4) and (LastPath = '/tmp/size-mismatch.nar') and
    StatusContains(Wm, 'Не вдалося встановити пакет') and
    StatusContains(Wm, 'NarSize'));
  FakeInstallError := '';

  { Remove is guarded by a user-controlled checkbox. }
  D := Dialog(Wm);
  D^.Ctl[1].Sel := 0;
  Check('без прапорця вилучення відхиляється', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  Check('прапорець підтвердження потрібен', RemoveCalls = 0);
  D := Dialog(Wm);
  Check('клік по прапорцю прийнято', Click(Wm, 10, 136));
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check('прапорець прив''язано до першого пакета', DlgChecked(D^, 6));
  D^.Ctl[1].Sel := 1;
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check('зміна вибраного пакета скидає старе підтвердження',
    not DlgChecked(D^, 6));
  Check('зміна вибору не запускає вилучення', RemoveCalls = 0);
  D^.Ctl[1].Sel := 0;
  Check('повторне підтвердження прийнято', Click(Wm, 10, 136));
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check('підтвердження знову прив''язано до вибраного пакета',
    DlgChecked(D^, 6));
  FailRemove := True;
  Check('клік по "Вилучити" з підтвердженням прийнято', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check('після невдалої спроби підтвердження скинуто',
    (RemoveCalls = 1) and (D <> nil) and not DlgChecked(D^, 6));
  FailRemove := False;
  Check('повторне вилучення без нового прапорця обробляється', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  Check('невикористане підтвердження не дозволяє другу операцію',
    (RemoveCalls = 1) and StatusContains(Wm, 'Потрібне підтвердження'));
  D := Dialog(Wm);
  Check('нове підтвердження можна надати явно', Click(Wm, 10, 136));
  Check('новий прапорець справді встановлено', DlgChecked(D^, 6));
  Check('після нового підтвердження вилучення прийнято', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  Check('вилучено лише вибраний точний package ID',
    (RemoveCalls = 2) and (LastPackage = 'hello-1.0-abcdef0'));
  D := Dialog(Wm);
  Check('успішне вилучення теж споживає підтвердження',
    (D <> nil) and not DlgChecked(D^, 6));
  Check('успішне вилучення показано в статусі',
    StatusContains(Wm, 'Вилучено'));

  { GC: preview must not call uninstall and must say no package was removed. }
  D := Dialog(Wm);
  Check('клік по "GC dry-run" прийнято', Click(Wm, 274, 151));
  PackagesTake(Wm, Damage);
  Check('GC dry-run не викликає Remove',
    (GcCalls = 1) and (RemoveCalls = 2));
  Check('GC dry-run явно повідомляє про відсутність видалень',
    StatusContains(Wm, 'Жодного пакета не видалено'));

  { Refresh re-reads the host list; Close releases the dialog. }
  D := Dialog(Wm);
  Check('клік по "Оновити" прийнято', Click(Wm, 208, 151));
  PackagesTake(Wm, Damage);
  Check('оновлення перезавантажує список', ListCalls >= 3);
  Check('клік по "Закрити" прийнято', Click(Wm, 280, 168));
  PackagesTake(Wm, Damage);
  Check('вікно Bazar закрито', (Dialog(Wm) = nil) and (Wm.Count = 1));
  WmCloseTop(Wm, Damage);
  Check('перекривний діалог також закрито', Wm.Count = 0);

  { Reopening without a host backend must not retain stale package rows. }
  PackagesSetHandlers(nil, nil, nil, nil, nil);
  PackagesSetSystemCurrentHandler(nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('повторне відкриття без host backend показує його недоступність',
    (D <> nil) and StatusContains(Wm, 'Bazar host backend не підключено'));
  Check('без host backend список не містить застарілих пакетів',
    (D <> nil) and (D^.Ctl[1].ItemCount = 0));
  Check('меню Крони показує вимкнені install, GC та покоління',
    AppMenuHasDisabledCaption(Wm, 'Встановити') and
    AppMenuHasDisabledCaption(Wm, 'GC: попередній перегляд') and
    AppMenuHasDisabledCaption(Wm, 'Поточне покоління'));
  Check('Крона зберігає пояснення вимкненого install',
    AppActionAt(AppPackages, AppActionFind(AppPackages, 'packages.install'), Action) and
    (Action.Availability = aaDisabled) and (Action.DisabledReason <> ''));
  Check('Крона відхиляє вимкнений перегляд покоління',
    not AppCommandDispatch(AppPackages, PackagesCmdSystemCurrent));
  Check('кнопка покоління без host callback показує відмову',
    Click(Wm, 280, 168));
  PackagesTake(Wm, Damage);
  Check('вимкнений перегляд не викликає callback', SystemCalls = 1);
  Check('відмова перегляду пояснюється в самому вікні',
    StatusContains(Wm, 'Перегляд покоління недоступний'));
  BeforeDisabledInstallCalls := InstallCalls;
  Check('Крона відхиляє вимкнене встановлення',
    not AppCommandDispatch(AppPackages, PackagesCmdInstall));
  Check('відхилене встановлення не викликає host callback',
    InstallCalls = BeforeDisabledInstallCalls);
  BeforeDisabledListCalls := ListCalls;
  Check('Крона відхиляє вимкнене оновлення',
    not AppCommandDispatch(AppPackages, PackagesCmdRefresh));
  Check('відхилене оновлення не викликає host callback',
    ListCalls = BeforeDisabledListCalls);
  BeforeDisabledInstallCalls := InstallCalls;
  Check('кнопку вимкненого встановлення не відкидає діалоговий шар',
    Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check('натискання кнопки перевіряється Кроною до host callback',
    InstallCalls = BeforeDisabledInstallCalls);
  Check('кнопка показує централізоване пояснення відмови',
    StatusContains(Wm, 'Дія недоступна.'));
  Check('діалог без host backend можна закрити', Click(Wm, 280, 168));
  PackagesTake(Wm, Damage);
  Check('діалог без host backend закрито',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  { An empty successful host response is distinct from a missing backend. }
  ListCalls := 0;
  PackagesSetHandlers(@FakeEmptyList, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('порожній host list викликається рівно один раз',
    (D <> nil) and (ListCalls = 1) and (LastRoot = '/bazar'));
  Check('порожнє сховище показує окремий empty state',
    (D <> nil) and (D^.Ctl[1].ItemCount = 0) and
    StatusContains(Wm, 'У сховищі ще немає пакетів'));
  Check('діалог порожнього сховища можна закрити', Click(Wm, 280, 168));
  PackagesTake(Wm, Damage);
  Check('діалог порожнього сховища закрито',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  { The window list has a hard 16-row control limit; overflow stays explicit. }
  ListCalls := 0;
  PackagesSetHandlers(@FakeManyList, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('великий перелік завантажується через host callback',
    (D <> nil) and (ListCalls = 1) and (LastRoot = '/bazar'));
  Check('список обмежено рівно 16 рядками',
    (D <> nil) and (D^.Ctl[1].ItemCount = 16));
  Check('остання видима позиція відповідає шістнадцятому запису',
    (D <> nil) and (Pos('pkg-15-', D^.Ctl[1].Items[15]) > 0));
  Check('обрізання списку явно пояснюється користувачу',
    StatusContains(Wm, 'Показано перші 16 записів'));
  Check('діалог обрізаного списку можна закрити', Click(Wm, 280, 168));
  PackagesTake(Wm, Damage);
  Check('діалог обрізаного списку закрито',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  { Long configured roots must fit the visible dialog rather than overrun it. }
  PackagesSetRoot('/' + StringOfChar('x', 100));
  PackagesSetHandlers(@FakeEmptyList, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('довгий корінь не розтягує підпис за межі діалогу',
    (D <> nil) and (D^.Ctl[0].W <= 336));
  Check('довгий корінь обрізається з явною позначкою',
    (D <> nil) and (Pos('...', D^.Ctl[0].Text) > 0));
  Check('host отримує повний корінь, а не візуальне скорочення',
    LastRoot = '/' + StringOfChar('x', 100));
  Check('діалог довгого кореня можна закрити', Click(Wm, 280, 168));
  PackagesTake(Wm, Damage);
  Check('діалог довгого кореня закрито',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  PackagesSetHandlers(nil, nil, nil, nil, nil);
  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failures);
  if Failures > 0 then
    Halt(1);
end.
