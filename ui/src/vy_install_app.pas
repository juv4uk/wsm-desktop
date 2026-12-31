{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Інсталятор як програма столу Вишні (ADR 0017): іконка "Інсталятор" відкриває вікно з кроками.

  Апаратний знімок надходить від host через абстрактний THwProvider. Цей модуль
  не читає /sys і не знає про JSON-парсери: тому той самий UI-код можна зібрати
  у host-програму й у freestanding-ядро. Якщо host не передав provider, інсталятор
  показує чесний стан "звіт відсутній". Плану й згоди цей модуль не створює.
  Сесія одна й статична: адреса її діалогу має лишатися стабільною, доки вікно існує.
}
unit vy_install_app;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types,
  vy_region, vy_install, vy_install_hw, vy_install_pkgs, vy_wm_menu, vy_wm_windows;

const
  AppInstaller = 6;   { номер програми в TWm.Apps }

{ Докази кроків зі знімка, який уже розібрав і перевірив FPC-код. План і згода не заповнюються:
  їх ще ніхто не склав, тож відповідні кроки лишаються закритими. }
procedure InstallerAppEvidenceFromHw(const Hw: THwSnapshot; var Ev: TInstallerEvidence);

{ Джерело пакетів покоління (лише показ): host підставляє читач перевіреного кешу, ядро нічого. }
procedure InstallerAppSetPackageSource(Source: TPkgSource);
{ Зводить звіт джерела до полів доказів для показу; nil лишає їх порожніми. }
procedure InstallerAppEvidenceFromPackages(Source: TPkgSource; var Ev: TInstallerEvidence);

{ Докази, які вікно справді отримує: знімок обладнання плюс пакети підключеного провайдера. }
procedure InstallerAppEvidenceCurrent(const Hw: THwSnapshot; var Ev: TInstallerEvidence);

{ Host володіє provider-ом і має тримати його живим; nil означає, що інвентаризації немає. }
procedure InstallerAppSetHardwareProvider(const Provider: THwProvider);

type
  { Те саме без об'єкта (для ядра): знімок питають у мить відкриття. }
  TInstallerHwSource = procedure(var Hw: THwSnapshot);
  { Host пише образ системи в новий файл і повертає підсумок для людини. }
  TInstallerImageWriter = function: string;

{ nil: запис образу недоступний, кнопки у вікні нема. }
procedure InstallerAppSetImageWriter(Writer: TInstallerImageWriter);

procedure InstallerAppSetHardwareSource(Source: TInstallerHwSource);

{ Відкриває вікно інсталятора (або виносить наперед, якщо воно вже є). }
procedure InstallerAppOpen(var Wm: TWm; var Damage: TRegion);
{ Команда меню програми, узята з WmTakeAppCmd; False, якщо вона не для інсталятора. }
function InstallerAppCommand(var Wm: TWm; App, Cmd: LongInt; var Damage: TRegion): Boolean;
{ Кнопки діалогу; викликається після кожної події. }
procedure InstallerAppTake(var Wm: TWm; var Damage: TRegion);

implementation

uses
  SysUtils, vy_actions, vy_app, vy_install_dlg, vy_install_rules, vy_install_shell,
  vy_install_plan, vy_install_view;

var
  Sess: TInstallerShellSession;
  Ready: Boolean = False;
  EvKey: string = '';
  AppHwProvider: THwProvider;
  AppHwSource: TInstallerHwSource = nil;
  AppPkgSource: TPkgSource = nil;
  AppImageWriter: TInstallerImageWriter = nil;
  ImageStatus: string = '';

procedure InstallerAppSetImageWriter(Writer: TInstallerImageWriter);
begin
  AppImageWriter := Writer;
  ImageStatus := '';
end;

procedure InstallerAppSetHardwareProvider(const Provider: THwProvider);
begin
  AppHwProvider := Provider;
end;

procedure InstallerAppSetHardwareSource(Source: TInstallerHwSource);
begin
  AppHwSource := Source;
end;

procedure InstallerAppSetPackageSource(Source: TPkgSource);
begin
  AppPkgSource := Source;
end;

procedure InstallerAppEvidenceFromHw(const Hw: THwSnapshot; var Ev: TInstallerEvidence);
begin
  InstallerEvidenceClear(Ev);
  Ev.ReportPresent := Hw.Report <> hrsMissing;
  Ev.ReportFresh := Hw.Report = hrsFresh;
  Ev.ReportId := Hw.ReportId;
  Ev.ReportSchemaVersion := Hw.SchemaVersion;
  Ev.ProfileSelected := Hw.ProfileSlug <> '';
  Ev.ProfileSlug := Hw.ProfileSlug;
  Ev.ProfileState := ipsNoProfile;
  if Ev.ProfileSelected then
  begin
    if not Hw.ProfileHasEvidence then
      Ev.ProfileState := ipsEvidenceMissing
    else if not Hw.ProfileMatchesReport then
      Ev.ProfileState := ipsUnmatched
    else
      Ev.ProfileState := ipsValidated;
  end;
  Ev.ProfileMatchesReport := Hw.ProfileMatchesReport;
  Ev.SelectedDiskIndex := Hw.SelectedDiskIndex;
  Ev.TargetIdentityCaptured := HwSelectedDiskAvailable(Hw);
  Ev.PlanPreviewAvailable := False;
  Ev.PlanSummary := '';
  Ev.PlanRefusal := '';
  { План розмітки складається лише для диска з підтвердженою ідентичністю. Це перегляд: нічого не
    виконується, а підтвердження (згоду) FPC не створює. }
  if Ev.TargetIdentityCaptured then
  begin
    Ev.PlanRefusal := InstallerPlanPreview(Hw, Hw.SelectedDiskIndex, Ev.PlanSummary, Ev.PlanDigest);
    Ev.PlanPreviewAvailable := Ev.PlanRefusal = '';
  end;
  Ev.KnownLimitationsCount := Length(Hw.KnownLimitations);
  Ev.NotAssessedCount := Length(Hw.NotAssessed);
end;

procedure InstallerAppEvidenceCurrent(const Hw: THwSnapshot; var Ev: TInstallerEvidence);
begin
  InstallerAppEvidenceFromHw(Hw, Ev);
  InstallerAppEvidenceFromPackages(AppPkgSource, Ev);
  Ev.ImageAvailable := Assigned(AppImageWriter);
  Ev.ImageStatus := ImageStatus;
end;

procedure InstallerAppEvidenceFromPackages(Source: TPkgSource; var Ev: TInstallerEvidence);
var
  R: TPkgReport;
begin
  Ev.PackagesAvailable := False;
  Ev.PackagesSummary := '';
  Ev.PackagesRefusal := '';
  if Source = nil then
    Exit;
  Source(R);
  PkgSettle(R);
  Ev.PackagesAvailable := R.Available;
  Ev.PackagesRefusal := R.Refusal;
  if R.Available then
    Ev.PackagesSummary := PkgSummaryText(R, 7);
end;

function EvidenceKey(const Hw: THwSnapshot): string;
begin
  EvidenceKey := Hw.ReportId + '|' + IntToStr(Ord(Hw.Report)) + '|' + Hw.ProfileSlug + '|' +
    IntToStr(Ord(Hw.ProfileHasEvidence)) + IntToStr(Ord(Hw.ProfileMatchesReport)) + '|' +
    IntToStr(Hw.SelectedDiskIndex);
end;

procedure PushEvidenceFor(var Wm: TWm; var Damage: TRegion; const Hw: THwSnapshot);
var
  Ev: TInstallerEvidence;
begin
  EvKey := EvidenceKey(Hw);
  InstallerAppEvidenceCurrent(Hw, Ev);
  InstallerShellSetEvidence(Wm, Sess, Ev, Damage);
end;

procedure PushEvidence(var Wm: TWm; var Damage: TRegion; Force: Boolean);
begin
  if (not Force) and (EvidenceKey(Sess.Hw) = EvKey) then
    Exit;
  PushEvidenceFor(Wm, Damage, Sess.Hw);
end;

function InstallerCommandId(Command: TInstallerCommand): ShortString;
begin
  case Command of
    icBack:    InstallerCommandId := 'installer.back';
    icNext:    InstallerCommandId := 'installer.next';
    icCancel:  InstallerCommandId := 'installer.cancel';
    icPreview: InstallerCommandId := 'installer.preview';
    icJournal: InstallerCommandId := 'installer.journal';
  else
    InstallerCommandId := '';
  end;
end;

function InstallerRegisterActions: Boolean;
var
  Registry: PActionRegistry;
  Command: TInstallerCommand;
  Id: ShortString;
begin
  InstallerRegisterActions := False;
  if not AppDeclared(AppInstaller) then
  begin
    if AppAdopt('WSM - Інсталятор', AppInstaller, 7) < 0 then
      Exit;
  end
  else if AppTitle(AppInstaller) <> 'WSM - Інсталятор' then
    Exit;

  Registry := AppActionRegistry(AppInstaller);
  if Registry = nil then
    Exit;

  for Command := Low(TInstallerCommand) to High(TInstallerCommand) do
  begin
    Id := InstallerCommandId(Command);
    if ActionRegistryFindId(Registry^, Id) >= 0 then
      Continue;
    if not AppCommand(AppInstaller, Id, 'Інсталятор',
      InstallerCommandLabel(Command), '', InstallerViewCommandCode(Command)) then
      Exit;
  end;
  InstallerRegisterActions := True;
end;

function InstallerCommandAvailable(Command: TInstallerCommand): Boolean;
begin
  InstallerCommandAvailable := InstallerCommandEnabled(Sess.State, Command);
  if Command = icNext then
    InstallerCommandAvailable := InstallerCommandAvailable and InstallerStepAllowsNext(
      Sess.State.Current, Sess.Hw, Sess.State.Evidence);
end;

function InstallerCommandReason(Command: TInstallerCommand): ShortString;
var
  N: LongInt;
begin
  InstallerCommandReason := InstallerCommandDisabledReason(Command, Sess.State.Current,
    Sess.Hw, Sess.State.Evidence);
  if InstallerCommandReason = '' then
    InstallerCommandReason := 'Команда недоступна в поточному стані.';
  N := Length(InstallerCommandReason);
  if N > ActionReasonMax then
    N := ActionReasonMax;
  while (N > 0) and (N < Length(InstallerCommandReason)) and
        ((Ord(InstallerCommandReason[N + 1]) and $C0) = $80) do
    Dec(N);
  InstallerCommandReason := Copy(InstallerCommandReason, 1, N);
end;

function InstallerMenuReasonText(const Value: ShortString): ShortString;
var
  N: LongInt;
begin
  N := Length(Value);
  if N > 31 then
    N := 31;
  while (N > 0) and (N < Length(Value)) and
        ((Ord(Value[N + 1]) and $C0) = $80) do
    Dec(N);
  InstallerMenuReasonText := Copy(Value, 1, N);
end;

function InstallerSyncActions(var Wm: TWm; var Damage: TRegion): Boolean;
var
  Command: TInstallerCommand;
  Enabled: Boolean;
  Availability: TActionAvailability;
  Registry: PActionRegistry;
  ActionIndex: LongInt;
  Error: TActionError;
  Reason, Id: ShortString;
begin
  InstallerSyncActions := False;
  if not AppDeclared(AppInstaller) then
    Exit;
  Registry := AppActionRegistry(AppInstaller);
  if Registry = nil then
    Exit;
  for Command := Low(TInstallerCommand) to High(TInstallerCommand) do
  begin
    Id := InstallerCommandId(Command);
    Enabled := InstallerCommandAvailable(Command);
    if Enabled then
    begin
      Availability := aaEnabled;
      Reason := '';
    end
    else
    begin
      Availability := aaDisabled;
      Reason := InstallerCommandReason(Command);
    end;

    if not AppEnable(AppInstaller, Id, Enabled, Reason) then
      Exit;
    { AppEnable skips a reason-only change while Availability is unchanged.
      Reconcile through the shared action registry so search/menu projections
      never retain an obsolete explanation. }
    ActionIndex := ActionRegistryFindId(Registry^, Id);
    if ActionIndex < 0 then
      Exit;
    if (Registry^.Items[ActionIndex].Availability <> Availability) or
       (Registry^.Items[ActionIndex].DisabledReason <> Reason) then
      if not ActionRegistrySetState(Registry^, Id, Availability, Reason,
        False, Error) then
        Exit;
  end;

  AppBuildMenu(Wm, AppInstaller);
  { TMenuItem.Hint is 31 bytes. Keep the prior readable disabled reason while
    the action's full UTF-8 explanation remains in the shared model. }
  for Command := Low(TInstallerCommand) to High(TInstallerCommand) do
  begin
    ActionIndex := ActionRegistryFindId(Registry^, InstallerCommandId(Command));
    if (ActionIndex >= 0) and
       (Registry^.Items[ActionIndex].Availability = aaDisabled) then
      Wm.Apps[AppInstaller].MenuItems[1, Ord(Command)].Hint :=
        InstallerMenuReasonText(Registry^.Items[ActionIndex].DisabledReason);
  end;
  if ActiveApp(Wm) = AppInstaller then
  begin
    WmMenuReload(Wm);
    WmMenuSync(Wm, Damage);
  end;
  InstallerSyncActions := True;
end;

procedure InstallerAppOpen(var Wm: TWm; var Damage: TRegion);
var
  Evidence: TInstallerEvidence;
  Hw: THwSnapshot;
begin
  if not InstallerRegisterActions then
    Exit;
  if Ready and Sess.Attached and (WmFindApp(Wm, AppInstaller) >= 0) then
  begin
    WmRaiseApp(Wm, AppInstaller, Damage);
    InstallerSyncActions(Wm, Damage);
    Exit;
  end;
  InstallerEvidenceClear(Evidence);
  InstallerShellInit(Sess, Evidence);
  if Assigned(AppHwSource) then
  begin
    AppHwSource(Hw);
    InstallerShellSetHardware(Sess, Hw);
  end
  else
    InstallerShellSetHardwareFromProvider(Sess, AppHwProvider);
  Ready := InstallerShellAttach(Wm, Sess, AppInstaller, Damage);
  if Ready then
  begin
    PushEvidence(Wm, Damage, True);
    InstallerSyncActions(Wm, Damage);
  end;
end;

function InstallerAppCommand(var Wm: TWm; App, Cmd: LongInt; var Damage: TRegion): Boolean;
begin
  InstallerAppCommand := Ready and (App = AppInstaller) and
    InstallerShellDispatchAppCommand(Wm, Sess, App, Cmd, Damage);
  if InstallerAppCommand then
    InstallerSyncActions(Wm, Damage);
end;

procedure InstallerAppTake(var Wm: TWm; var Damage: TRegion);
var
  Idx, App, Cmd: LongInt;
  Hw: THwSnapshot;
begin
  if not Ready then
    Exit;
  if WmFindApp(Wm, AppInstaller) < 0 then
  begin
    Sess.Attached := False;
    Ready := False;
    Exit;
  end;

  { AppDispatch бере лише AppDefine (слоти від 8). Системний слот 6
    обслуговує власну голову черги й не забирає команди інших програм. }
  while (Wm.AppCmdN > 0) and (Wm.AppCmdApp[0] = AppInstaller) do
  begin
    App := -1;
    Cmd := -1;
    if not WmTakeAppCmd(Wm, App, Cmd) then
      Break;
    InstallerAppCommand(Wm, App, Cmd, Damage);
  end;

  InstallerShellConsumeDialogResult(Wm, Sess, Damage);
  { Диск, який людина виділила в списку, стає вибраною ціллю; докази оновлюються нижче. }
  Idx := InstallerShellSelectedDiskIndex(Sess);
  if (Idx >= 0) and (Idx <> Sess.Hw.SelectedDiskIndex) then
  begin
    Hw := Sess.Hw;
    Hw.SelectedDiskIndex := Idx;
    PushEvidenceFor(Wm, Damage, Hw);
    InstallerShellUpdateHardware(Wm, Sess, Hw, Damage);
  end;
  if InstallerShellTakeDraftRequest(Sess) then
  begin
    Hw := Sess.Hw;
    HwDraftProfile(Hw);
    PushEvidenceFor(Wm, Damage, Hw);
    InstallerShellUpdateHardware(Wm, Sess, Hw, Damage);
  end;
  if InstallerShellTakeImageRequest(Sess) and Assigned(AppImageWriter) then
  begin
    ImageStatus := AppImageWriter();
    PushEvidence(Wm, Damage, True);
  end;
  PushEvidence(Wm, Damage, False);
  InstallerSyncActions(Wm, Damage);
end;

end.
