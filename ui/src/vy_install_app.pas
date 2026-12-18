{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ╤нсталятор як програма столу Вишн╕ (ADR 0017): ╕конка "╤нсталятор" в╕дкрива╓ в╕кно з кроками.

  Апаратний зн╕мок надходить в╕д host через абстрактний THwProvider. Цей модуль
  не чита╓ /sys ╕ не зна╓ про JSON-парсери: тому той самий UI-код можна з╕брати
  у host-програму й у freestanding-ядро. Якщо host не передав provider, ╕нсталятор
  показу╓ чесний стан "зв╕т в╕дсутн╕й". Плану й згоди цей модуль не створю╓.
  Сес╕я одна й статична: адреса ╖╖ д╕алогу ма╓ лишатися стаб╕льною, доки в╕кно ╕сну╓.
}
unit vy_install_app;

{$mode objfpc}{$H+}

interface

uses
  vy_region, vy_wm, vy_install, vy_install_hw, vy_install_pkgs;

const
  AppInstaller = 6;   { номер програми в TWm.Apps }

{ Докази крок╕в з╕ зн╕мка, який уже роз╕брав ╕ перев╕рив FPC-код. План ╕ згода не заповнюються:
  ╖х ще н╕хто не склав, тож в╕дпов╕дн╕ кроки лишаються закритими. }
procedure InstallerAppEvidenceFromHw(const Hw: THwSnapshot; var Ev: TInstallerEvidence);

{ Джерело пакет╕в покол╕ння (лише показ): host п╕дставля╓ читач перев╕реного кешу, ядро н╕чого. }
procedure InstallerAppSetPackageSource(Source: TPkgSource);
{ Зводить зв╕т джерела до пол╕в доказ╕в для показу; nil лиша╓ ╖х порожн╕ми. }
procedure InstallerAppEvidenceFromPackages(Source: TPkgSource; var Ev: TInstallerEvidence);

{ Докази, як╕ в╕кно справд╕ отриму╓: зн╕мок обладнання плюс пакети п╕дключеного провайдера. }
procedure InstallerAppEvidenceCurrent(const Hw: THwSnapshot; var Ev: TInstallerEvidence);

{ Host волод╕╓ provider-ом ╕ ма╓ тримати його живим; nil означа╓, що ╕нвентаризац╕╖ нема╓. }
procedure InstallerAppSetHardwareProvider(Provider: THwProvider);

{ В╕дкрива╓ в╕кно ╕нсталятора (або виносить наперед, якщо воно вже ╓). }
procedure InstallerAppOpen(var Wm: TWm; var Damage: TRegion);
{ Команда меню програми, узята з WmTakeAppCmd; False, якщо вона не для ╕нсталятора. }
function InstallerAppCommand(var Wm: TWm; App, Cmd: LongInt; var Damage: TRegion): Boolean;
{ Кнопки д╕алогу; виклика╓ться п╕сля кожно╖ под╕╖. }
procedure InstallerAppTake(var Wm: TWm; var Damage: TRegion);

implementation

uses
  SysUtils, vy_actions, vy_app, vy_install_dlg, vy_install_shell,
  vy_install_plan, vy_install_view;

var
  Sess: TInstallerShellSession;
  Ready: Boolean = False;
  EvKey: string = '';
  AppHwProvider: THwProvider = nil;
  AppPkgSource: TPkgSource = nil;

procedure InstallerAppSetHardwareProvider(Provider: THwProvider);
begin
  AppHwProvider := Provider;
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
  { План розм╕тки склада╓ться лише для диска з п╕дтвердженою ╕дентичн╕стю. Це перегляд: н╕чого не
    викону╓ться, а п╕дтвердження (згоду) FPC не створю╓. }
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
  Result := Hw.ReportId + '|' + IntToStr(Ord(Hw.Report)) + '|' + Hw.ProfileSlug + '|' +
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
    icBack:    Result := 'installer.back';
    icNext:    Result := 'installer.next';
    icCancel:  Result := 'installer.cancel';
    icPreview: Result := 'installer.preview';
    icJournal: Result := 'installer.journal';
  else
    Result := '';
  end;
end;

function InstallerRegisterActions: Boolean;
var
  Registry: PActionRegistry;
  Command: TInstallerCommand;
  Id: ShortString;
begin
  Result := False;
  if not AppDeclared(AppInstaller) then
  begin
    if AppAdopt('WSM '#$2D' '#$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2, AppInstaller, 7) < 0 then
      Exit;
  end
  else if AppTitle(AppInstaller) <> 'WSM '#$2D' '#$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2 then
    Exit;

  Registry := AppActionRegistry(AppInstaller);
  if Registry = nil then
    Exit;

  for Command := Low(TInstallerCommand) to High(TInstallerCommand) do
  begin
    Id := InstallerCommandId(Command);
    if ActionRegistryFindId(Registry^, Id) >= 0 then
      Continue;
    if not AppCommand(AppInstaller, Id, #$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2,
      InstallerCommandLabel(Command), '', InstallerViewCommandCode(Command)) then
      Exit;
  end;
  Result := True;
end;

function InstallerCommandAvailable(Command: TInstallerCommand): Boolean;
begin
  Result := InstallerCommandEnabled(Sess.State, Command);
  if Command = icNext then
    Result := Result and InstallerStepAllowsNext(
      Sess.State.Current, Sess.Hw, Sess.State.Evidence);
end;

function InstallerCommandReason(Command: TInstallerCommand): ShortString;
var
  N: LongInt;
begin
  Result := InstallerCommandDisabledReason(Command, Sess.State.Current,
    Sess.Hw, Sess.State.Evidence);
  if Result = '' then
    Result := #$EB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$D7' '#$D0#$CF#$D4#$CF#$DE#$CE#$CF#$CD#$D5' '#$D3#$D4#$C1#$CE#$A6'.';
  N := Length(Result);
  if N > ActionReasonMax then
    N := ActionReasonMax;
  while (N > 0) and (N < Length(Result)) and
        ((Ord(Result[N + 1]) and $C0) = $80) do
    Dec(N);
  Result := Copy(Result, 1, N);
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
  Result := Copy(Value, 1, N);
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
  Result := False;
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
  Result := True;
end;

procedure InstallerAppOpen(var Wm: TWm; var Damage: TRegion);
var
  Evidence: TInstallerEvidence;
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
  Result := Ready and (App = AppInstaller) and
    InstallerShellDispatchAppCommand(Wm, Sess, App, Cmd, Damage);
  if Result then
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

  { AppDispatch бере лише AppDefine (слоти в╕д 8). Системний слот 6
    обслугову╓ власну голову черги й не забира╓ команди ╕нших програм. }
  while (Wm.AppCmdN > 0) and (Wm.AppCmdApp[0] = AppInstaller) do
  begin
    App := -1;
    Cmd := -1;
    if not WmTakeAppCmd(Wm, App, Cmd) then
      Break;
    InstallerAppCommand(Wm, App, Cmd, Damage);
  end;

  InstallerShellConsumeDialogResult(Wm, Sess, Damage);
  { Диск, який людина вид╕лила в списку, ста╓ вибраною ц╕ллю; докази оновлюються нижче. }
  Idx := InstallerShellSelectedDiskIndex(Sess);
  if (Idx >= 0) and (Idx <> Sess.Hw.SelectedDiskIndex) then
  begin
    Hw := Sess.Hw;
    Hw.SelectedDiskIndex := Idx;
    PushEvidenceFor(Wm, Damage, Hw);
    InstallerShellUpdateHardware(Wm, Sess, Hw, Damage);
  end;
  PushEvidence(Wm, Damage, False);
  InstallerSyncActions(Wm, Damage);
end;

end.
