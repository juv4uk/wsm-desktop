{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Пряме подання інсталятора в системі «Вишня».
  Модуль лише використовує наявні vy_wm і vy_ctrl як бібліотеки. Цикл подій,
  перемикання активного app і доставка черги залишаються власністю оболонки. }
{$mode objfpc}{$H+}
unit vy_install_shell;

interface

uses
  vy_ctrl,
  vy_install,
  vy_install_dlg,
  vy_install_hw,
  vy_install_view,
  vy_region,
  vy_wm;

const
  InstallerShellDialogWidth = 380;
  InstallerShellDialogHeight = 260;

type
  { Адреса Session має лишатися стабільною, доки вікно Wm містить @Dialog. }
  TInstallerShellSession = record
    Dialog: TDialog;
    State: TInstallerState;
    Hw: THwSnapshot;
    HasHwSnapshot: Boolean;
    DiskPage: LongInt;
    AppId: LongInt;
    WindowId: LongInt;
    Attached: Boolean;
  end;

procedure InstallerShellInit(var Session: TInstallerShellSession;
  const Evidence: TInstallerEvidence);
procedure InstallerShellSetHardware(var Session: TInstallerShellSession;
  const Hw: THwSnapshot);
procedure InstallerShellSetHardwareFromProvider(var Session: TInstallerShellSession;
  Provider: THwProvider);
function InstallerShellUpdateHardware(var Wm: TWm;
  var Session: TInstallerShellSession; const Hw: THwSnapshot;
  var Damage: TRegion): Boolean;
function InstallerShellSelectedDiskIndex(const Session: TInstallerShellSession): LongInt;

function InstallerShellAttach(var Wm: TWm; var Session: TInstallerShellSession;
  AppId: LongInt; var Damage: TRegion): Boolean;
function InstallerShellRefresh(var Wm: TWm; var Session: TInstallerShellSession;
  var Damage: TRegion): Boolean;
function InstallerShellSetEvidence(var Wm: TWm;
  var Session: TInstallerShellSession; const Evidence: TInstallerEvidence;
  var Damage: TRegion): Boolean;

{ Системний host передає App/Cmd, отримані зі спільної черги WmTakeAppCmd.
  Модуль не читає і не споживає чергу інших програм. }
function InstallerShellDispatchAppCommand(var Wm: TWm;
  var Session: TInstallerShellSession; App, Cmd: LongInt;
  var Damage: TRegion): Boolean;
function InstallerShellConsumeDialogResult(var Wm: TWm;
  var Session: TInstallerShellSession; var Damage: TRegion): Boolean;

procedure InstallerShellDetach(var Wm: TWm;
  var Session: TInstallerShellSession; var Damage: TRegion);

{ Одноразово передати read-only запити власнику backend-а. }
function InstallerShellTakePreviewRequest(var Session: TInstallerShellSession): Boolean;
function InstallerShellTakeJournalRequest(var Session: TInstallerShellSession): Boolean;

function InstallerShellSelfTest(out Failures: string): Boolean;

implementation

uses
  SysUtils,
  vy_events;

function CommandCode(Command: TInstallerCommand): LongInt;
begin
  Result := InstallerViewCommandCode(Command);
end;

function MenuReasonText(const Value: string): string;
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


procedure BuildGlobalMenu(var Wm: TWm; const Session: TInstallerShellSession;
  var Damage: TRegion);
var
  Menu: TAppMenu;
  Command: TInstallerCommand;
  Index: LongInt;
begin
  FillChar(Menu, SizeOf(Menu), 0);
  Menu.Name := 'VOLNOSTI — Інсталятор';
  Menu.MenuName[0] := 'Інсталятор';
  Menu.MenuCount[0] := InstallerCommandCount;
  for Command := Low(TInstallerCommand) to High(TInstallerCommand) do
  begin
    Index := Ord(Command);
    Menu.MenuItems[0, Index].Text := InstallerCommandLabel(Command);
    Menu.MenuItems[0, Index].Hint := '';
    Menu.MenuItems[0, Index].Checked := False;
    if InstallerCommandEnabled(Session.State, Command)
      and ((Command <> icNext) or InstallerStepAllowsNext(
        Session.State.Current, Session.Hw, Session.State.Evidence)) then
      Menu.MenuItems[0, Index].Cmd := CommandCode(Command)
    else
    begin
      Menu.MenuItems[0, Index].Cmd := MiDisabled;
      Menu.MenuItems[0, Index].Hint := MenuReasonText(
        InstallerCommandDisabledReason(Command, Session.State.Current,
          Session.Hw, Session.State.Evidence));
    end;
  end;
  WmAppReplaceMenu(Wm, Session.AppId, Menu, Damage);
end;

function FindSessionWindow(const Wm: TWm;
  const Session: TInstallerShellSession): LongInt;
begin
  Result := WmFindApp(Wm, Session.AppId);
  if (Result < 0) or (Wm.Win[Result].Id <> Session.WindowId) then
    Result := -1;
end;

procedure InstallerShellInit(var Session: TInstallerShellSession;
  const Evidence: TInstallerEvidence);
begin
  Initialize(Session);
  InstallerInit(Session.State, Evidence);
  DlgInit(Session.Dialog);
  Session.AppId := 0;
  Session.WindowId := 0;
  Session.DiskPage := 0;
  Session.HasHwSnapshot := False;
  Session.Attached := False;
end;

procedure InstallerShellSetHardware(var Session: TInstallerShellSession;
  const Hw: THwSnapshot);
begin
  Session.Hw := Hw;
  Session.HasHwSnapshot := True;
  Session.DiskPage := 0;
  if (Hw.SelectedDiskIndex >= 0) and
     (Hw.SelectedDiskIndex <= High(Hw.Disks)) then
    Session.DiskPage := Hw.SelectedDiskIndex div InstPageRows;
end;

procedure InstallerShellSetHardwareFromProvider(var Session: TInstallerShellSession;
  Provider: THwProvider);
var
  Snapshot: THwSnapshot;
begin
  { Provider належить host-у; модуль лише зчитує готовий знімок і не звільняє
    provider. Nil provider перетворюється на явний стан «звіт відсутній». }
  if Provider = nil then
  begin
    { Initialize чистить лише рядки: числа лишились би сміттям зі стека. }
    Snapshot := Default(THwSnapshot);
    Snapshot.Report := hrsMissing;
    Snapshot.SelectedDiskIndex := -1;
  end
  else
    Snapshot := Provider.Snapshot;
  InstallerShellSetHardware(Session, Snapshot);
end;

function InstallerShellUpdateHardware(var Wm: TWm;
  var Session: TInstallerShellSession; const Hw: THwSnapshot;
  var Damage: TRegion): Boolean;
begin
  InstallerShellSetHardware(Session, Hw);
  if Session.Attached then
    Result := InstallerShellRefresh(Wm, Session, Damage)
  else
    Result := True;
end;

function InstallerShellSelectedDiskIndex(
  const Session: TInstallerShellSession): LongInt;
begin
  Result := -1;
  if (not Session.Attached) or (Session.State.Current <> isTarget) then
    Exit;
  Result := InstallerDialogSelectedDiskIndex(Session.Dialog, Session.DiskPage);
  if Result > High(Session.Hw.Disks) then
    Result := -1;
end;

function InstallerShellAttach(var Wm: TWm; var Session: TInstallerShellSession;
  AppId: LongInt; var Damage: TRegion): Boolean;
var
  X, Y, WindowIndex: LongInt;
begin
  Result := False;
  if Session.Attached or (Session.WindowId <> 0) or
     (not Session.HasHwSnapshot) then
    Exit;
  if (AppId <= 0) or (AppId >= AppMax) then
    Exit;
  if WmFindApp(Wm, AppId) >= 0 then
    Exit;

  Session.AppId := AppId;
  InstallerRefresh(Session.State);
  InstallerBuildStep(Session.Dialog, Session.State.Current, Session.Hw,
    Session.State.Evidence, Session.DiskPage);
  if not WmAppSetName(Wm, AppId, 'VOLNOSTI — Інсталятор') then
    Exit;

  X := (Wm.ScreenW - (InstallerShellDialogWidth + 2)) div 2;
  Y := (Wm.ScreenH - (TitleH + InstallerShellDialogHeight + 1)) div 2;
  if X < 0 then X := 0;
  if Y < 0 then Y := 0;
  if not WmAddDialog(Wm, X, Y, InstallerShellDialogWidth,
    InstallerShellDialogHeight, @Session.Dialog, 'VOLNOSTI — Інсталятор', AppId) then
    Exit;

  WindowIndex := WmFindApp(Wm, AppId);
  if WindowIndex < 0 then
  begin
    WmCloseApp(Wm, AppId, Damage);
    Exit;
  end;

  Session.WindowId := Wm.Win[WindowIndex].Id;
  Session.Attached := True;
  BuildGlobalMenu(Wm, Session, Damage);
  RgnAddRect(Damage, WinExtent(Wm.Win[WindowIndex]));
  Result := True;
end;

function InstallerShellRefresh(var Wm: TWm; var Session: TInstallerShellSession;
  var Damage: TRegion): Boolean;
var
  WindowIndex: LongInt;
begin
  Result := False;
  if (not Session.Attached) or (not Session.HasHwSnapshot) then
    Exit;
  WindowIndex := FindSessionWindow(Wm, Session);
  if WindowIndex < 0 then
  begin
    Session.Attached := False;
    Session.WindowId := 0;
    Exit;
  end;

  InstallerRefresh(Session.State);
  InstallerBuildStep(Session.Dialog, Session.State.Current, Session.Hw,
    Session.State.Evidence, Session.DiskPage);
  BuildGlobalMenu(Wm, Session, Damage);
  RgnAddRect(Damage, WinExtent(Wm.Win[WindowIndex]));
  Result := True;
end;

function InstallerShellSetEvidence(var Wm: TWm;
  var Session: TInstallerShellSession; const Evidence: TInstallerEvidence;
  var Damage: TRegion): Boolean;
begin
  Result := False;
  if not Session.Attached then
    Exit;
  Session.State.Evidence := Evidence;
  Result := InstallerShellRefresh(Wm, Session, Damage);
end;

function InstallerShellDispatchAppCommand(var Wm: TWm;
  var Session: TInstallerShellSession; App, Cmd: LongInt;
  var Damage: TRegion): Boolean;
var
  Command: TInstallerCommand;
begin
  Result := False;
  if (not Session.Attached) or (App <> Session.AppId) then
    Exit;

  { Сторінки дисків — локальна навігація діалогу, не системне скорочення. }
  if Cmd = InstCmdDiskPrev then
  begin
    if Session.DiskPage <= 0 then
      Exit;
    Dec(Session.DiskPage);
    Result := InstallerShellRefresh(Wm, Session, Damage);
    Exit;
  end;
  if Cmd = InstCmdDiskNext then
  begin
    if Session.DiskPage + 1 >= InstallerDiskPageCount(Session.Hw) then
      Exit;
    Inc(Session.DiskPage);
    Result := InstallerShellRefresh(Wm, Session, Damage);
    Exit;
  end;

  for Command := Low(TInstallerCommand) to High(TInstallerCommand) do
    if Cmd = CommandCode(Command) then
    begin
      if (Command = icNext) and not InstallerStepAllowsNext(
        Session.State.Current, Session.Hw, Session.State.Evidence) then
        Exit;
      if not InstallerHandleCommand(Session.State, Command) then
        Exit;
      Result := InstallerShellRefresh(Wm, Session, Damage);
      Exit;
    end;
end;

function InstallerShellConsumeDialogResult(var Wm: TWm;
  var Session: TInstallerShellSession; var Damage: TRegion): Boolean;
var
  Cmd: LongInt;
begin
  Result := False;
  if not Session.Attached then
    Exit;
  Cmd := DlgTakeResult(Session.Dialog);
  if Cmd < 0 then
    Exit;
  Result := InstallerShellDispatchAppCommand(Wm, Session, Session.AppId, Cmd, Damage);
end;

procedure InstallerShellDetach(var Wm: TWm;
  var Session: TInstallerShellSession; var Damage: TRegion);
begin
  if Session.Attached then
    WmCloseApp(Wm, Session.AppId, Damage);
  Session.Attached := False;
  Session.WindowId := 0;
end;

function InstallerShellTakePreviewRequest(var Session: TInstallerShellSession): Boolean;
begin
  Result := Session.State.PreviewRequested;
  Session.State.PreviewRequested := False;
end;

function InstallerShellTakeJournalRequest(var Session: TInstallerShellSession): Boolean;
begin
  Result := Session.State.JournalRequested;
  Session.State.JournalRequested := False;
end;

procedure ResetEvidence(var Evidence: TInstallerEvidence);
begin
  InstallerEvidenceClear(Evidence);
  Evidence.ReportPresent := True;
  Evidence.ReportFresh := True;
  Evidence.ProfileSelected := False;
  Evidence.ProfileState := ipsNoProfile;
  Evidence.ProfileMatchesReport := False;
  Evidence.TargetIdentityCaptured := False;
  Evidence.PlanPreviewAvailable := False;
  Evidence.JournalAvailable := True;
  { Ці provenance значення мають збігатися з SyntheticVerified/NoProfile/IdentityMismatch. }
  Evidence.ReportId := 'synthetic-report-verified';
  Evidence.ReportSchemaVersion := '1';
  Evidence.ProfileSlug := '';
  Evidence.ProfileVendor := '';
  Evidence.ProfileModel := '';
  Evidence.ProfileSourceDigest := '';
  Evidence.ProfileMatchDetails := 'профіль не обрано';
  Evidence.PlanDigest := '';
  Evidence.ConsentStepIndex := 0;
  Evidence.ConsentStepPurpose := '';
  Evidence.ConsentStepDigest := '';
  Evidence.ConfirmedCount := 1;
  Evidence.KnownLimitationsCount := 1;
  Evidence.NotAssessedCount := 1;
  Evidence.ConfirmedDetails := 'Синтетичні дані: перелік PCI';
  Evidence.KnownLimitationsDetails := 'Синтетичні дані: прискорення графіки не перевірено';
  Evidence.NotAssessedDetails := 'Синтетичні дані: призупинення та аудіо';
end;

procedure ShellFailure(var Failures: string; const Message: string);
begin
  if Failures <> '' then
    Failures := Failures + LineEnding;
  Failures := Failures + Message;
end;

procedure ShellExpect(Condition: Boolean; var Failures: string;
  const Message: string);
begin
  if not Condition then
    ShellFailure(Failures, Message);
end;

function InstallerShellSelfTest(out Failures: string): Boolean;
var
  Wm: TWm;
  Session: TInstallerShellSession;
  Evidence: TInstallerEvidence;
  Damage: TRegion;
  Provider: TStaticHwProvider;
  Snapshot: THwSnapshot;
  I: LongInt;
  App, Cmd: LongInt;
begin
  Failures := '';

  { Свіжий звіт без ID має блокувати і діалог, і глобальне меню. }
  Snapshot := SyntheticVerified;
  Snapshot.ReportId := '';
  ResetEvidence(Evidence);
  Evidence.ReportId := '';
  Evidence.ReportSchemaVersion := Snapshot.SchemaVersion;
  WmInit(Wm, 640, 480);
  RgnClear(Damage);
  InstallerShellInit(Session, Evidence);
  Provider := TStaticHwProvider.Create(Snapshot);
  try
    InstallerShellSetHardwareFromProvider(Session, Provider);
    ShellExpect(InstallerShellAttach(Wm, Session, 1, Damage), Failures,
      'звіт без ID має пройти через штатне підключення модуля');
    if Session.Attached then
    begin
      ShellExpect(Wm.Apps[1].MenuItems[0, Ord(icNext)].Cmd = MiDisabled,
        Failures, 'глобальне «Далі» вимкнено для звіту без ID');
      ShellExpect(Wm.Apps[1].MenuItems[0, Ord(icNext)].Hint <> '',
        Failures, 'меню пояснює, чому звіт без ID заблоковано');
      ShellExpect(not InstallerShellDispatchAppCommand(Wm, Session,
        Session.AppId, CommandCode(icNext), Damage), Failures,
        'черга команд не обходить gate звіту без ID');
      InstallerShellDetach(Wm, Session, Damage);
    end;
  finally
    Provider.Free;
  end;

  ResetEvidence(Evidence);

  { Після backend-перевірки збережена ціль лишається на своїй сторінці. }
  Snapshot := SyntheticVerified;
  SetLength(Snapshot.Disks, 29);
  for I := 0 to High(Snapshot.Disks) do
  begin
    Snapshot.Disks[I].Name := '/dev/sd' + IntToStr(I);
    Snapshot.Disks[I].Model := 'Synthetic disk';
    Snapshot.Disks[I].IdentityEvaluated := True;
    Snapshot.Disks[I].IdentityMatched := True;
    Snapshot.Disks[I].Removable := False;
  end;
  Snapshot.SelectedDiskIndex := 28;
  InstallerShellInit(Session, Evidence);
  InstallerShellSetHardware(Session, Snapshot);
  ShellExpect(Session.DiskPage = 2, Failures,
    'після перевірки ціль лишається видимою на третій сторінці');

  WmInit(Wm, 640, 480);
  RgnClear(Damage);
  InstallerShellInit(Session, Evidence);
  Provider := TStaticHwProvider.Create(SyntheticNoProfile);
  try
    InstallerShellSetHardwareFromProvider(Session, Provider);
  finally
    Provider.Free;
  end;

  ShellExpect(InstallerShellAttach(Wm, Session, 1, Damage), Failures,
    'installer must attach via the system window manager');
  if not Session.Attached then
    Exit(False);

  ShellExpect((Wm.Count = 1) and (Wm.Win[0].Dlg = @Session.Dialog),
    Failures, 'the system window must hold the stable TDialog pointer');
  ShellExpect(Wm.Apps[1].MenuCount[0] = InstallerCommandCount,
    Failures, 'installer actions must populate the system global menu');
  ShellExpect(Wm.Apps[1].MenuItems[0, Ord(icBack)].Cmd = MiDisabled,
    Failures, 'Back must be disabled on the initial hardware step');
  ShellExpect(Wm.Apps[1].MenuItems[0, Ord(icBack)].Hint <> '',
    Failures, 'disabled Back must expose its reason in the system menu');
  ShellExpect(Wm.Apps[1].MenuItems[0, Ord(icNext)].Cmd = CommandCode(icNext),
    Failures, 'Next must use the system app-command queue');
  ShellExpect(Wm.Apps[1].MenuItems[0, Ord(icJournal)].Cmd = CommandCode(icJournal),
    Failures, 'read-only Journal must be enabled only when backend evidence says it exists');
  ShellExpect(Session.Dialog.Count <= CtlMax, Failures,
    'installer controls must fit the system TDialog capacity');

  ShellExpect(InstallerViewClick(Session.Dialog, 120, 240), Failures,
    'mouse click must activate the shared preview button');
  ShellExpect(InstallerShellConsumeDialogResult(Wm, Session, Damage), Failures,
    'mouse dialog result must use the same app-command handler');
  ShellExpect(InstallerShellTakePreviewRequest(Session), Failures,
    'Preview request must be surfaced once to the system/backend owner');
  ShellExpect(not InstallerShellTakePreviewRequest(Session), Failures,
    'Preview request must be consumed exactly once');

  ShellExpect(WmPostAppCmd(Wm, Session.AppId, CommandCode(icJournal)), Failures,
    'system global menu must be able to enqueue the Journal command');
  App := -1;
  Cmd := -1;
  ShellExpect(WmTakeAppCmd(Wm, App, Cmd), Failures,
    'system host must be able to dequeue the app command');
  ShellExpect(InstallerShellDispatchAppCommand(Wm, Session, App, Cmd, Damage),
    Failures, 'module must accept only its app-scoped queued command');
  ShellExpect(InstallerShellTakeJournalRequest(Session), Failures,
    'Journal request must be surfaced once to the backend owner');
  ShellExpect(not InstallerShellTakeJournalRequest(Session), Failures,
    'Journal request must be consumed exactly once');

  ShellExpect(InstallerViewKey(Session.Dialog, kEsc, 0), Failures,
    'Esc must use the system dialog cancel binding');
  ShellExpect(InstallerShellConsumeDialogResult(Wm, Session, Damage), Failures,
    'Esc cancellation must pass through the same command handler');
  ShellExpect(Session.State.Cancelled, Failures,
    'Esc must leave the state machine cancelled');
  ShellExpect(Wm.Apps[1].MenuItems[0, Ord(icNext)].Cmd = MiDisabled,
    Failures, 'navigation commands must be disabled after cancellation');
  ShellExpect(Wm.Apps[1].MenuItems[0, Ord(icJournal)].Cmd = CommandCode(icJournal),
    Failures, 'read-only Journal must remain available after cancellation');

  InstallerShellDetach(Wm, Session, Damage);
  ShellExpect((not Session.Attached) and (Wm.Count = 0), Failures,
    'detach must close only the installer-owned system window');

  { Regression: a queued Next must not bypass a disk-identity mismatch even
    when stale TInstallerEvidence still claims that a target was captured. }
  ResetEvidence(Evidence);
  Evidence.ProfileSelected := True;
  Evidence.ProfileState := ipsValidated;
  Evidence.ProfileMatchesReport := True;
  Evidence.ProfileSlug := 'synthetic/verified';
  Evidence.TargetIdentityCaptured := True;
  Evidence.SelectedDiskIndex := 0;
  Evidence.PlanPreviewAvailable := True;
  Evidence.PlanDigest := 'fixture:plan';
  Evidence.ConsentStepPurpose := 'fixture review';
  Evidence.ConsentStepDigest := 'fixture:step';
  Provider := TStaticHwProvider.Create(SyntheticIdentityMismatch);
  try
    WmInit(Wm, 640, 480);
    RgnClear(Damage);
    InstallerShellInit(Session, Evidence);
    InstallerShellSetHardwareFromProvider(Session, Provider);
    ShellExpect(InstallerShellAttach(Wm, Session, 2, Damage), Failures,
      'mismatch fixture must attach through the provider');
    if Session.Attached then
    begin
      ShellExpect(InstallerShellDispatchAppCommand(Wm, Session, Session.AppId,
        CommandCode(icNext), Damage), Failures,
        'hardware step can open the profile step with a fresh report');
      ShellExpect(InstallerShellDispatchAppCommand(Wm, Session, Session.AppId,
        CommandCode(icNext), Damage), Failures,
        'validated profile can open the target step');
      ShellExpect(Session.State.Current = isTarget, Failures,
        'flow must stop at target before disk identity is accepted');
      ShellExpect(Wm.Apps[2].MenuItems[0, Ord(icNext)].Cmd = MiDisabled,
        Failures, 'disk identity mismatch must disable global Next');
      ShellExpect(Wm.Apps[2].MenuItems[0, Ord(icNext)].Hint <> '',
        Failures, 'disk identity mismatch must explain disabled global Next');
      ShellExpect(InstallerViewClick(Session.Dialog, 10, 80), Failures,
        'target list must accept a mouse selection through vy_ctrl');
      ShellExpect(InstallerShellSelectedDiskIndex(Session) = 0, Failures,
        'system host can read the selected disk index for backend verification');
      ShellExpect(not InstallerShellDispatchAppCommand(Wm, Session,
        Session.AppId, CommandCode(icNext), Damage), Failures,
        'queued Next must be refused while the selected disk identity mismatches');
      ShellExpect(Session.State.Current = isTarget, Failures,
        'failed target identity gate must preserve the target step');
      InstallerShellDetach(Wm, Session, Damage);
    end;
  finally
    Provider.Free;
  end;

  Result := Failures = '';
end;

end.
