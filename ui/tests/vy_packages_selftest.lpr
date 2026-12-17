{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Поведінковий самотест вікна Bazar: усі дії викликаються реальними DlgClick. }
program vy_packages_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_actions, vy_actions_search, vy_region, vy_frame, vy_scene,
  vy_wm, vy_ctrl, vy_app, vy_install_app, vy_packages;

var
  Checks, Failures: LongInt;
  ListCalls, InstallCalls, RemoveCalls, VerifyCalls, GcCalls: LongInt;
  LastRoot, LastPath, LastPackage: string;
  FailRemove: Boolean;
  FakeInstallTrusted: Boolean;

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
  Items[0].Title := 'Привіт';
  Items[0].Summary := 'Картка дійсна';
  Items[1].Id := 'other-1.0-1234567';
  Items[1].Title := 'Інший пакет';
  Items[1].Summary := 'Другий запис для перевірки вибору';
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
    ErrorText := 'імітаційна відмова вилучення'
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
  Summary := 'NAR SHA-256 і граф залежностей збігаються';
  SignerName := 'test-signer';
  SignerFingerprint := StringOfChar('a', 64);
  ErrorText := '';
  Result := True;
end;

function FakeGc(const Root: string; out Report, ErrorText: string): Boolean;
begin
  Inc(GcCalls);
  LastRoot := Root;
  Report := 'GC вимкнено: кореневі пакети не визначені.';
  ErrorText := '';
  Result := False;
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

function AppSearchHasAction(const Query, Identifier: string): Boolean;
var
  Registry: PActionRegistry;
  Search: TActionSearchResult;
  I: LongInt;
begin
  Result := False;
  Registry := AppActionRegistry(AppPackages);
  if Registry = nil then
    Exit;
  Search := ActionSearch(Registry^, Query);
  for I := 0 to Search.Count - 1 do
    if Registry^.Items[Search.Hits[I].Index].Identifier = Identifier then
      Exit(True);
end;

function AppMenuHasDisabledCaption(const Wm: TWm; const Caption: string): Boolean;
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

function Dialog(var Wm: TWm): PDialog;
var
  I: LongInt;
begin
  Result := nil;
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

var
  Wm: TWm;
  Frame: TFrame;
  Damage: TRegion;
  D: PDialog;
  OtherDialog: TDialog;
  MenuFound: Boolean;
  BeforeDisabledInstallCalls, BeforeDisabledListCalls: LongInt;
  I: LongInt;

begin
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

  Check('Bazar має окремий слот від зовнішньої Pascal-програми',
    AppPackages <> AppPascalRunner);
  Check('Bazar має окремий слот від Інсталятора',
    AppPackages <> AppInstaller);
  Check('Bazar має окремий слот від Командера',
    AppPackages <> AppCommander);
  Check('Bazar має окремий слот від картки пакета',
    AppPackages <> AppDeskPackage);

  BuildStartDesktop(Wm, Frame);
  SetLength(Damage, 0);
  PackagesSetRoot('/bazar');
  PackagesSetHandlers(@FakeList, @FakeInstall, @FakeRemove,
    @FakeVerify, @FakeGc);
  Check('Bazar має системний ID поза діапазоном команд програм',
    PackagesCmdOpen = cmFmLast + 1);

  Check('пункт Bazar реєструється у меню «Вікно»',
    PackagesRegisterMenu(Wm, Damage));
  MenuFound := False;
  for I := 0 to Wm.Apps[0].MenuCount[2] - 1 do
    if Wm.Apps[0].MenuItems[2, I].Cmd = PackagesCmdOpen then
      MenuFound := True;
  Check('команда відкриття є в desktop menu model', MenuFound);

  Check('команда desktop відкриває Bazar-вікно',
    PackagesCommand(Wm, 0, PackagesCmdOpen, Damage));
  D := Dialog(Wm);
  Check('Bazar зареєстровано в глобальному каркасі',
    AppDeclared(AppPackages) and (AppTitle(AppPackages) = 'Bazar'));
  Check('системний AppAdopt має доступний спільний реєстр дій',
    AppActionRegistry(AppPackages) <> nil);
  Check('глобальний пошук знаходить install за ідентифікатором',
    AppSearchHasAction('packages.install', 'packages.install'));
  Check('глобальний пошук знаходить український підпис Bazar',
    AppSearchHasAction('Встановити', 'packages.install'));
  Check('вікно Bazar перемикає глобальну стрічку на свій AppId',
    (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].AppId = AppPackages) and
    (ActiveApp(Wm) = AppPackages));
  Check('глобальне меню містить встановлення',
    AppMenuHasCommand(Wm, PackagesCmdInstall));
  Check('глобальне меню містить безпечний GC dry-run',
    AppMenuHasCommand(Wm, PackagesCmdGcPreview));
  Check('команда «Оновити» надходить через глобальне меню',
    PackagesCommand(Wm, AppPackages, PackagesCmdRefresh, Damage));
  PackagesTake(Wm, Damage);
  Check('глобальна дія оновлення використовує той самий callback',
    (ListCalls = 2) and (LastRoot = '/bazar'));
  Check('відкривається саме діалог менеджера', D <> nil);
  Check('заголовок показує фактичний корінь сховища', (D <> nil) and
    (Pos('/bazar', D^.Ctl[0].Text) > 0));
  Check('завантаження й оновлення списку йдуть через host callback',
    (ListCalls = 2) and (LastRoot = '/bazar'));
  Check('пакет показано в списку', (D <> nil) and
    (D^.Ctl[1].ItemCount = 2) and
    (Pos('hello-1.0', D^.Ctl[1].Items[0]) > 0));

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
  Check('клік по «Встановити» прийнято', Click(Wm, 10, 151));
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
  Check('клік по «Перевірити» прийнято', Click(Wm, 142, 151));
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
  Check('прапорець прив’язано до першого пакета', DlgChecked(D^, 6));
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
  Check('підтвердження знову прив’язано до вибраного пакета',
    DlgChecked(D^, 6));
  FailRemove := True;
  Check('клік по «Вилучити» з підтвердженням прийнято', Click(Wm, 76, 151));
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
  Check('клік по «GC dry-run» прийнято', Click(Wm, 274, 151));
  PackagesTake(Wm, Damage);
  Check('GC dry-run не викликає Remove',
    (GcCalls = 1) and (RemoveCalls = 2));
  Check('GC dry-run явно повідомляє про відсутність видалень',
    StatusContains(Wm, 'Жодного пакета не видалено'));

  { Refresh re-reads the host list; Close releases the dialog. }
  D := Dialog(Wm);
  Check('клік по «Оновити» прийнято', Click(Wm, 208, 151));
  PackagesTake(Wm, Damage);
  Check('оновлення перезавантажує список', ListCalls >= 3);
  Check('клік по «Закрити» прийнято', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check('вікно Bazar закрито', (Dialog(Wm) = nil) and (Wm.Count = 1));
  WmCloseTop(Wm, Damage);
  Check('перекривний діалог також закрито', Wm.Count = 0);

  { Reopening without a host backend must not retain stale package rows. }
  PackagesSetHandlers(nil, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check('повторне відкриття без host backend показує його недоступність',
    (D <> nil) and StatusContains(Wm, 'Bazar host backend не підключено'));
  Check('без host backend список не містить застарілих пакетів',
    (D <> nil) and (D^.Ctl[1].ItemCount = 0));
  Check('діалог без host backend можна закрити', Click(Wm, 10, 168));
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
  Check('діалог порожнього сховища можна закрити', Click(Wm, 10, 168));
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
  Check('діалог обрізаного списку можна закрити', Click(Wm, 10, 168));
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
  Check('діалог довгого кореня можна закрити', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check('діалог довгого кореня закрито',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  PackagesSetHandlers(nil, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  Check('без host backend «Встановити» вимкнено глобальною моделлю',
    AppMenuHasDisabledCaption(Wm, 'Встановити'));
  Check('глобальний пошук не приховує вимкнене встановлення',
    AppSearchHasAction('Встановити', 'packages.install'));
  Check('без host backend GC dry-run вимкнено глобальною моделлю',
    AppMenuHasDisabledCaption(Wm, 'GC: попередній перегляд'));
  Check('після оновлення дій Bazar лишається активним системним вікном',
    (Wm.Count = 1) and (ActiveApp(Wm) = AppPackages));
  BeforeDisabledInstallCalls := InstallCalls;
  Check('прямий виклик вимкненого install поглинається без виконання',
    PackagesCommand(Wm, AppPackages, PackagesCmdInstall, Damage));
  PackagesTake(Wm, Damage);
  Check('вимкнений install не викликає host callback',
    InstallCalls = BeforeDisabledInstallCalls);
  BeforeDisabledListCalls := ListCalls;
  Check('прямий виклик вимкненого refresh не запускає читання',
    PackagesCommand(Wm, AppPackages, PackagesCmdRefresh, Damage));
  PackagesTake(Wm, Damage);
  Check('вимкнений refresh не викликає host callback',
    ListCalls = BeforeDisabledListCalls);
  Check('вимкнене меню не заважає закрити Bazar', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);

  { Bazar і Інсталятор — дві різні програми у спільному TWm.Apps.
    По черзі піднімаємо вікна: їхні меню не мають перезаписувати одне одного. }
  PackagesOpen(Wm, Damage);
  InstallerAppOpen(Wm, Damage);
  WmMenuReload(Wm);
  Check('Bazar та Інсталятор можуть бути відкриті одночасно',
    (WmFindApp(Wm, AppPackages) >= 0) and
    (WmFindApp(Wm, AppInstaller) >= 0));
  Check('Інсталятор активний після відкриття',
    ActiveApp(Wm) = AppInstaller);
  Check('меню Інсталятора має власний заголовок',
    (Wm.Apps[AppInstaller].MenuName[0] <> '') and
    (Wm.Apps[AppPackages].MenuName[0] <> '') and
    (Wm.Apps[AppInstaller].MenuName[0] <>
     Wm.Apps[AppPackages].MenuName[0]));

  PackagesOpen(Wm, Damage);
  WmMenuReload(Wm);
  Check('Bazar повертає активне меню з чесно вимкненим install без backend',
    (ActiveApp(Wm) = AppPackages) and
    AppMenuHasDisabledCaption(Wm, 'Встановити'));

  InstallerAppOpen(Wm, Damage);
  WmMenuReload(Wm);
  Check('Інсталятор повертає своє меню після перемикання',
    (ActiveApp(Wm) = AppInstaller) and
    (Wm.Apps[AppInstaller].MenuName[0] <>
     Wm.Apps[AppPackages].MenuName[0]));

  WmCloseTop(Wm, Damage);
  PackagesOpen(Wm, Damage);
  WmCloseTop(Wm, Damage);

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failures);
  if Failures > 0 then
    Halt(1);
end.
