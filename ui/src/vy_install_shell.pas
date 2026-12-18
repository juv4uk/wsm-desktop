{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Пряме подання ╕нсталятора в систем╕ "Вишня".
  Модуль лише використову╓ наявн╕ vy_wm ╕ vy_ctrl як б╕бл╕отеки. Цикл под╕й,
  перемикання активного app ╕ доставка черги залишаються власн╕стю оболонки. }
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
  { Адреса Session ма╓ лишатися стаб╕льною, доки в╕кно Wm м╕стить @Dialog. }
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

{ Системний host переда╓ App/Cmd, отриман╕ з╕ сп╕льно╖ черги WmTakeAppCmd.
  Модуль не чита╓ ╕ не спожива╓ чергу ╕нших програм. }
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
  { Provider належить host-у; модуль лише зчиту╓ готовий зн╕мок ╕ не зв╕льня╓
    provider. Nil provider перетворю╓ться на явний стан "зв╕т в╕дсутн╕й". }
  if Provider = nil then
  begin
    { Initialize чистить лише рядки: числа лишились би см╕ттям з╕ стека. }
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
  if not WmAppSetName(Wm, AppId, 'WSM - '#$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2'') then
    Exit;

  X := (Wm.ScreenW - (InstallerShellDialogWidth + 2)) div 2;
  Y := (Wm.ScreenH - (TitleH + InstallerShellDialogHeight + 1)) div 2;
  if X < 0 then X := 0;
  if Y < 0 then Y := 0;
  if not WmAddDialog(Wm, X, Y, InstallerShellDialogWidth,
    InstallerShellDialogHeight, @Session.Dialog, 'WSM - '#$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2'', AppId) then
    Exit;

  WindowIndex := WmFindApp(Wm, AppId);
  if WindowIndex < 0 then
  begin
    WmCloseApp(Wm, AppId, Damage);
    Exit;
  end;

  Session.WindowId := Wm.Win[WindowIndex].Id;
  Session.Attached := True;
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

  { Стор╕нки диск╕в - локальна нав╕гац╕я д╕алогу, не системне скорочення. }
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
  { Ц╕ provenance значення мають зб╕гатися з SyntheticVerified/NoProfile/IdentityMismatch. }
  Evidence.ReportId := 'synthetic-report-verified';
  Evidence.ReportSchemaVersion := '1';
  Evidence.ProfileSlug := '';
  Evidence.ProfileVendor := '';
  Evidence.ProfileModel := '';
  Evidence.ProfileSourceDigest := '';
  Evidence.ProfileMatchDetails := #$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'';
  Evidence.PlanDigest := '';
  Evidence.ConsentStepIndex := 0;
  Evidence.ConsentStepPurpose := '';
  Evidence.ConsentStepDigest := '';
  Evidence.ConfirmedCount := 1;
  Evidence.KnownLimitationsCount := 1;
  Evidence.NotAssessedCount := 1;
  Evidence.ConfirmedDetails := #$F3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$A6' '#$C4#$C1#$CE#$A6': '#$D0#$C5#$D2#$C5#$CC#$A6#$CB' PCI';
  Evidence.KnownLimitationsDetails := #$F3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$A6' '#$C4#$C1#$CE#$A6': '#$D0#$D2#$C9#$D3#$CB#$CF#$D2#$C5#$CE#$CE#$D1' '#$C7#$D2#$C1#$C6#$A6#$CB#$C9' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$CF'';
  Evidence.NotAssessedDetails := #$F3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$A6' '#$C4#$C1#$CE#$A6': '#$D0#$D2#$C9#$DA#$D5#$D0#$C9#$CE#$C5#$CE#$CE#$D1' '#$D4#$C1' '#$C1#$D5#$C4#$A6#$CF'';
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

  { Св╕жий зв╕т без ID не да╓ перейти дал╕; оболонка не буду╓ власне меню. }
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
      #$DA#$D7#$A6#$D4' '#$C2#$C5#$DA' ID '#$CD#$C1#$A4' '#$D0#$D2#$CF#$CA#$D4#$C9' '#$DE#$C5#$D2#$C5#$DA' '#$DB#$D4#$C1#$D4#$CE#$C5' '#$D0#$A6#$C4#$CB#$CC#$C0#$DE#$C5#$CE#$CE#$D1' '#$CD#$CF#$C4#$D5#$CC#$D1'');
    if Session.Attached then
    begin
      ShellExpect(Wm.Apps[1].MenuCount[0] = 0, Failures,
        #$CF#$C2#$CF#$CC#$CF#$CE#$CB#$C1' '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$A4' '#$C7#$CC#$CF#$C2#$C1#$CC#$D8#$CE#$D5' '#$CD#$CF#$C4#$C5#$CC#$D8' '#$CD#$C5#$CE#$C0'');
      ShellExpect(not InstallerShellDispatchAppCommand(Wm, Session,
        Session.AppId, CommandCode(icNext), Damage), Failures,
        #$DE#$C5#$D2#$C7#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4' '#$CE#$C5' '#$CF#$C2#$C8#$CF#$C4#$C9#$D4#$D8' gate '#$DA#$D7#$A6#$D4#$D5' '#$C2#$C5#$DA' ID');
      InstallerShellDetach(Wm, Session, Damage);
    end;
  finally
    Provider.Free;
  end;

  ResetEvidence(Evidence);

  { П╕сля backend-перев╕рки збережена ц╕ль лиша╓ться на сво╖й стор╕нц╕. }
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
    #$D0#$A6#$D3#$CC#$D1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$C3#$A6#$CC#$D8' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$C9#$C4#$C9#$CD#$CF#$C0' '#$CE#$C1' '#$D4#$D2#$C5#$D4#$A6#$CA' '#$D3#$D4#$CF#$D2#$A6#$CE#$C3#$A6'');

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
  ShellExpect(Wm.Apps[1].MenuCount[0] = 0,
    Failures, 'installer shell leaves the single global menu to its app adapter');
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
  ShellExpect(Wm.Apps[1].MenuCount[0] = 0, Failures,
    'shell refresh must not take ownership of the global menu');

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
