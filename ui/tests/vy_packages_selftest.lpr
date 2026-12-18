{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Повед╕нковий самотест в╕кна Bazar: ус╕ д╕╖ викликаються реальними DlgClick. }
program vy_packages_selftest;

{$mode objfpc}{$H+}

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
  Items[0].Title := #$F0#$D2#$C9#$D7#$A6#$D4'';
  Items[0].Summary := #$EB#$C1#$D2#$D4#$CB#$C1' '#$C4#$A6#$CA#$D3#$CE#$C1'';
  Items[1].Id := 'other-1.0-1234567';
  Items[1].Title := #$B6#$CE#$DB#$C9#$CA' '#$D0#$C1#$CB#$C5#$D4'';
  Items[1].Summary := #$E4#$D2#$D5#$C7#$C9#$CA' '#$DA#$C1#$D0#$C9#$D3' '#$C4#$CC#$D1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D7#$C9#$C2#$CF#$D2#$D5'';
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
    Items[I].Title := #$F0#$C1#$CB#$C5#$D4' ' + IntToStr(I);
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
    ErrorText := #$A6#$CD#$A6#$D4#$C1#$C3#$A6#$CA#$CE#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$D7#$C9#$CC#$D5#$DE#$C5#$CE#$CE#$D1''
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
  Summary := 'NAR SHA-256 '#$A6' '#$C7#$D2#$C1#$C6' '#$DA#$C1#$CC#$C5#$D6#$CE#$CF#$D3#$D4#$C5#$CA' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1'';
  SignerName := 'test-signer';
  SignerFingerprint := StringOfChar('a', 64);
  ErrorText := '';
  Result := True;
end;

function FakeGc(const Root: string; out Report, ErrorText: string): Boolean;
begin
  Inc(GcCalls);
  LastRoot := Root;
  Report := 'GC '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF': '#$CB#$CF#$D2#$C5#$CE#$C5#$D7#$A6' '#$D0#$C1#$CB#$C5#$D4#$C9' '#$CE#$C5' '#$D7#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$A6'.';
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
      if Wm.Win[I].Title = #$ED#$C5#$CE#$C5#$C4#$D6#$C5#$D2' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7' Bazar' then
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
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C9' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5' '#$CA' '#$CB#$C5#$D2#$D5#$D7#$C1#$CE#$CE#$D1' '#$E2#$C1#$DA#$C1#$D2#$CF#$CD' '#$CC#$C5#$D6#$C1#$D4#$D8' '#$D5' '#$DE#$C5#$D2#$DA#$A6' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD'',
    (PackagesCmdOpen >= CmdAppBase) and
    (PackagesCmdInstall > PackagesCmdOpen) and
    (PackagesCmdGcPreview > PackagesCmdOpen));

  Check(#$E2#$C1#$DA#$C1#$D2' '#$A6' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5' '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$C0#$D4#$D8#$D3#$D1' '#$D7' '#$EB#$D2#$CF#$CE#$A6'',
    PackagesRegisterMenu(Wm, Damage));
  Check(#$D3#$D4#$A6#$CC' '#$A4' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF#$CD' '#$EB#$D2#$CF#$CE#$C9' '#$DA' '#$CE#$C1#$DA#$D7#$CF#$C0' "'#$F2#$CF#$C2#$CF#$DE#$C9#$CA' '#$D3#$D4#$A6#$CC'"',
    AppDeclared(AppDesktop) and (AppTitle(AppDesktop) = #$F2#$CF#$C2#$CF#$DE#$C9#$CA' '#$D3#$D4#$A6#$CC''));
  Check(#$DA#$C1#$D0#$D5#$D3#$CB' '#$E2#$C1#$DA#$C1#$D2#$C1' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$C9#$CA' '#$CF#$CB#$D2#$C5#$CD#$CF#$C0' '#$C4#$A6#$A4#$C0' '#$EB#$D2#$CF#$CE#$C9'',
    AppActionSnapshot(AppDesktop, DesktopRegistry) and
    (DesktopRegistry.Count = 1) and
    (AppSearchHasAction('desktop.packages', 'desktop.packages')));
  Check(#$D0#$D5#$CE#$CB#$D4' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5' '#$D3#$D4#$CF#$A7#$D4#$D8' '#$D5' '#$CD#$C5#$CE#$C0' "'#$F0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'"',
    (Wm.Apps[AppDesktop].MenuName[1] = #$F0#$D2#$CF#$C7#$D2#$C1#$CD#$C9'') and
    (Wm.Apps[AppDesktop].MenuCount[1] = 1) and
    (Wm.Apps[AppDesktop].MenuItems[1, 0].Cmd = PackagesCmdOpen) and
    (Wm.Apps[AppDesktop].MenuItems[1, 0].Text = #$ED#$C5#$CE#$C5#$C4#$D6#$C5#$D2' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7'...'));

  { Запуск з╕ столу також проходить загальну чергу ╕ дозв╕л Крони. }
  Check(#$D0#$D5#$CE#$CB#$D4' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5' '#$CE#$C1#$C4#$C8#$CF#$C4#$C9#$D4#$D8' '#$D5' '#$DE#$C5#$D2#$C7#$D5' '#$D3#$D4#$CF#$CC#$C1'',
    WmPostAppCmd(Wm, AppDesktop, PackagesCmdOpen));
  QueueApp := -1;
  QueueCmd := -1;
  Check(#$DE#$C5#$D2#$C7#$C1' '#$D0#$CF#$DA#$CE#$C1#$DE#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$CF#$CD' '#$DA#$C1#$D0#$D5#$D3#$CB#$D5' '#$D3#$C1#$CD#$C5' '#$D3#$D4#$A6#$CC'',
    WmTakeAppCmd(Wm, QueueApp, QueueCmd) and
    (QueueApp = AppDesktop) and (QueueCmd = PackagesCmdOpen));
  Check(#$EB#$D2#$CF#$CE#$C1' '#$C4#$CF#$DA#$D7#$CF#$CC#$D1#$A4' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$C9#$CA' '#$DA#$C1#$D0#$D5#$D3#$CB' '#$E2#$C1#$DA#$C1#$D2#$C1'',
    AppCommandDispatch(QueueApp, QueueCmd));
  Check(#$D7#$CC#$C1#$D3#$CE#$C9#$CB' '#$D3#$D4#$CF#$CC#$C1' '#$D0#$C5#$D2#$C5#$C4#$C1#$A4' '#$DA#$C1#$D0#$D5#$D3#$CB' '#$CD#$C5#$CE#$C5#$C4#$D6#$C5#$D2#$D5' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7'',
    PackagesCommand(Wm, QueueApp, QueueCmd, Damage));
  D := Dialog(Wm);
  Check('Bazar '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF' '#$D1#$CB' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$D5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$EB#$D2#$CF#$CE#$C9'',
    AppDeclared(AppPackages) and (AppTitle(AppPackages) = 'Bazar'));
  Check(#$D0''''#$D1#$D4#$D8' '#$CB#$CF#$CD#$C1#$CE#$C4' '#$DE#$C9#$D4#$C1#$C0#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' mutable pointer',
    AppActionSnapshot(AppPackages, Registry) and (Registry.Count = 5));
  Check(#$D7#$A6#$CB#$CE#$CF' Bazar '#$CD#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$C9#$CA' AppId '#$A6' '#$D7#$CC#$C1#$D3#$CE#$C5' '#$CD#$C5#$CE#$C0'',
    (Wm.Count > 0) and (Wm.Win[Wm.Count - 1].AppId = AppPackages) and
    (ActiveApp(Wm) = AppPackages));
  Check(#$CD#$C5#$CE#$C0' '#$EB#$D2#$CF#$CE#$C9' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$D5#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$CA' '#$C2#$C5#$DA#$D0#$C5#$DE#$CE#$C9#$CA' GC preview',
    AppMenuHasCommand(Wm, PackagesCmdInstall) and
    AppMenuHasCommand(Wm, PackagesCmdGcPreview));
  Check(#$C7#$CC#$CF#$C2#$C1#$CC#$D8#$CE#$C9#$CA' '#$D0#$CF#$DB#$D5#$CB' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$A6#$C0' '#$DA#$C1' ID '#$D4#$C1' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C9#$CD' '#$D0#$A6#$C4#$D0#$C9#$D3#$CF#$CD'',
    AppSearchHasAction('packages.install', 'packages.install') and
    AppSearchHasAction(#$F7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9'', 'packages.install'));
  Check(#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$D7' '#$EB#$D2#$CF#$CE#$A6' '#$C1#$CB#$D4#$C9#$D7#$CE#$C5' '#$CC#$C9#$DB#$C5' '#$DA' host callback',
    AppActionAt(AppPackages, AppActionFind(AppPackages, 'packages.install'), Action) and
    (Action.Availability = aaEnabled));
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1' '#$D3#$C1#$CD#$C5' '#$C4#$A6#$C1#$CC#$CF#$C7' '#$CD#$C5#$CE#$C5#$C4#$D6#$C5#$D2#$C1'', D <> nil);
  Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$C6#$C1#$CB#$D4#$C9#$DE#$CE#$C9#$CA' '#$CB#$CF#$D2#$A6#$CE#$D8' '#$D3#$C8#$CF#$D7#$C9#$DD#$C1'', (D <> nil) and
    (Pos('/bazar', D^.Ctl[0].Text) > 0));
  Check(#$D3#$D0#$C9#$D3#$CF#$CB' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C5#$CE#$CF' '#$DE#$C5#$D2#$C5#$DA' host callback',
    (ListCalls = 1) and (LastRoot = '/bazar'));
  Check(#$D0#$C1#$CB#$C5#$D4' '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF' '#$D7' '#$D3#$D0#$C9#$D3#$CB#$D5'', (D <> nil) and
    (D^.Ctl[1].ItemCount = 2) and
    (Pos('hello-1.0', D^.Ctl[1].Items[0]) > 0));

  { Емуляц╕я черги vy_run: Krona спершу перев╕ря╓ д╕ю, пот╕м власник
    переводить ╖╖ до того самого PackagesTake, що й кнопка д╕алогу. }
  Check(#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$D0#$CF#$D4#$D2#$C1#$D0#$CC#$D1#$A4' '#$D7' '#$DE#$C5#$D2#$C7#$D5' '#$CF#$CB#$D2#$C5#$CD#$CF#$C7#$CF' AppId '#$E2#$C1#$DA#$C1#$D2#$C1'',
    WmPostAppCmd(Wm, AppPackages, PackagesCmdRefresh));
  QueueApp := -1;
  QueueCmd := -1;
  Check(#$DE#$C5#$D2#$C7#$C1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$C1' '#$CA' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5'',
    WmTakeAppCmd(Wm, QueueApp, QueueCmd) and
    (QueueApp = AppPackages) and (QueueCmd = PackagesCmdRefresh));
  Check(#$EB#$D2#$CF#$CE#$C1' '#$C4#$CF#$DA#$D7#$CF#$CC#$D1#$A4' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$D5' '#$C4#$A6#$C0' '#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1'',
    AppCommandDispatch(QueueApp, QueueCmd));
  Check(#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$CE#$C1#$C4#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$CF' '#$D7#$CC#$C1#$D3#$CE#$C9#$CB#$C1' Bazar',
    PackagesCommand(Wm, QueueApp, QueueCmd, Damage));
  PackagesTake(Wm, Damage);
  Check(#$CD#$C5#$CE#$C0' '#$CA' '#$CB#$CE#$CF#$D0#$CB#$C9' '#$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$CF#$D7#$D5#$C0#$D4#$D8' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' host callback',
    (ListCalls = 2) and (LastRoot = '/bazar'));

  { Reopening Bazar must raise the same dialog even when another dialog
    covers it, and restore it if the user minimized it. }
  DlgInit(OtherDialog);
  Check(#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D7#$CE#$C9#$CA' '#$C4#$A6#$C1#$CC#$CF#$C7' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1'',
    WmAddDialog(Wm, 20, 20, 100, 60, @OtherDialog, #$B6#$CE#$DB#$C5' '#$D7#$A6#$CB#$CE#$CF'', 0));
  Check(#$A6#$CE#$DB#$C5' '#$D7#$A6#$CB#$CE#$CF' '#$D3#$D0#$D2#$C1#$D7#$C4#$A6' '#$D0#$CF#$D7#$C5#$D2#$C8' Bazar',
    (Wm.Count = 2) and (Wm.Win[Wm.Count - 1].Dlg = @OtherDialog));
  PackagesOpen(Wm, Damage);
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$D0#$A6#$C4#$CE#$A6#$CD#$C1#$A4' '#$CE#$C1#$D1#$D7#$CE#$C9#$CA' Bazar '#$CE#$C1#$C4' '#$A6#$CE#$DB#$C9#$CD#$C9' '#$C4#$A6#$C1#$CC#$CF#$C7#$C1#$CD#$C9'',
    (Wm.Count = 2) and (Wm.Win[Wm.Count - 1].Dlg = D));
  WmMinimizeTop(Wm, Damage);
  Check('Bazar '#$CD#$CF#$D6#$CE#$C1' '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C9' '#$D0#$C5#$D2#$C5#$C4' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CD' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1#$CD'',
    (Wm.Count = 2) and (Wm.Win[0].Dlg = D) and Wm.Win[0].Minimized);
  PackagesOpen(Wm, Damage);
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$D7#$A6#$C4#$CE#$CF#$D7#$CC#$C0#$A4' '#$DA#$C7#$CF#$D2#$CE#$D5#$D4#$C5' '#$D7#$A6#$CB#$CE#$CF' Bazar',
    (Wm.Count = 2) and (Wm.Win[Wm.Count - 1].Dlg = D) and
    not Wm.Win[Wm.Count - 1].Minimized);

  { Install: поле шляху та справжн╕й кл╕к у кнопку. }
  D^.Ctl[3].Text := '/tmp/hello-1.0.nar';
  Check(#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$F7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9'" '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check(#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$CA#$C4#$C5' '#$DE#$C5#$D2#$C5#$DA' '#$CE#$C1#$D1#$D7#$CE#$C9#$CA' manager callback',
    (InstallCalls = 1) and
    (LastRoot = '/bazar') and
    (LastPath = '/tmp/hello-1.0.nar'));
  Check(#$D0#$A6#$D3#$CC#$D1' install '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF#$C7#$CF' '#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$D4#$C1'',
    StatusContains(Wm, 'test-signer'));

  { Verify: зв╕рка ID/залежностей/receipt, з опц╕йним повним archive compare. }
  D := Dialog(Wm);
  D^.Ctl[5].Text := '/tmp/hello-1.0.nar';
  Check(#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$C9#$D4#$C9'" '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', Click(Wm, 142, 151));
  PackagesTake(Wm, Damage);
  Check(#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1' '#$CF#$D4#$D2#$C9#$CD#$C1#$CC#$C1' '#$D4#$CF#$DE#$CE#$C9#$CA' '#$D0#$C1#$CB#$C5#$D4' '#$A6' '#$C1#$D2#$C8#$A6#$D7'',
    (VerifyCalls = 1) and
    (LastPackage = 'hello-1.0-abcdef0') and
    (LastPath = '/tmp/hello-1.0.nar'));
  Check(#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9'', StatusContains(Wm, #$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$D5' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF''));

  { An unsigned local archive may be installed, but must never be shown as trusted. }
  FakeInstallTrusted := False;
  D := Dialog(Wm);
  D^.Ctl[3].Text := '/tmp/unsigned-hello.nar';
  Check(#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$C0' '#$CE#$C5#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$CF#$C7#$CF' NAR '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check(#$CE#$C5#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$C9#$CA' NAR '#$CE#$C5' '#$D0#$CF#$DA#$CE#$C1#$DE#$C1#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$C4#$CF#$D7#$A6#$D2#$C5#$CE#$C9#$CA'',
    (InstallCalls = 2) and (LastPath = '/tmp/unsigned-hello.nar') and
    StatusContains(Wm, #$E4#$CF#$D7#$A6#$D2#$D5' '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF''));
  FakeInstallTrusted := True;

  { NarInfo verification failures must reach the visible window status. }
  FakeInstallError := 'narinfo '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$D5#$A4' '#$C1#$D2#$C8#$A6#$D7': NarHash '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'';
  D := Dialog(Wm);
  D^.Ctl[3].Text := '/tmp/hash-mismatch.nar';
  Check(#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$C0' '#$DA' '#$C8#$C9#$C2#$CE#$C9#$CD' NarHash '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'',
    Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check(#$D0#$CF#$CD#$C9#$CC#$CB#$D5' NarHash '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF' '#$D5' '#$D7#$A6#$CB#$CE#$A6' Bazar',
    (InstallCalls = 3) and (LastPath = '/tmp/hash-mismatch.nar') and
    StatusContains(Wm, #$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9' '#$D0#$C1#$CB#$C5#$D4'') and
    StatusContains(Wm, 'NarHash'));

  FakeInstallError := 'narinfo '#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$D5#$A4' '#$C1#$D2#$C8#$A6#$D7': NarSize '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'';
  D := Dialog(Wm);
  D^.Ctl[3].Text := '/tmp/size-mismatch.nar';
  Check(#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$C0' '#$DA' '#$C8#$C9#$C2#$CE#$C9#$CD' NarSize '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'',
    Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check(#$D0#$CF#$CD#$C9#$CC#$CB#$D5' NarSize '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF' '#$D5' '#$D7#$A6#$CB#$CE#$A6' Bazar',
    (InstallCalls = 4) and (LastPath = '/tmp/size-mismatch.nar') and
    StatusContains(Wm, #$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9' '#$D0#$C1#$CB#$C5#$D4'') and
    StatusContains(Wm, 'NarSize'));
  FakeInstallError := '';

  { Remove is guarded by a user-controlled checkbox. }
  D := Dialog(Wm);
  D^.Ctl[1].Sel := 0;
  Check(#$C2#$C5#$DA' '#$D0#$D2#$C1#$D0#$CF#$D2#$C3#$D1' '#$D7#$C9#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  Check(#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$D0#$CF#$D4#$D2#$A6#$C2#$C5#$CE'', RemoveCalls = 0);
  D := Dialog(Wm);
  Check(#$CB#$CC#$A6#$CB' '#$D0#$CF' '#$D0#$D2#$C1#$D0#$CF#$D2#$C3#$C0' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', Click(Wm, 10, 136));
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check(#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8' '#$D0#$D2#$C9#$D7''''#$D1#$DA#$C1#$CE#$CF' '#$C4#$CF' '#$D0#$C5#$D2#$DB#$CF#$C7#$CF' '#$D0#$C1#$CB#$C5#$D4#$C1'', DlgChecked(D^, 6));
  D^.Ctl[1].Sel := 1;
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check(#$DA#$CD#$A6#$CE#$C1' '#$D7#$C9#$C2#$D2#$C1#$CE#$CF#$C7#$CF' '#$D0#$C1#$CB#$C5#$D4#$C1' '#$D3#$CB#$C9#$C4#$C1#$A4' '#$D3#$D4#$C1#$D2#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1'',
    not DlgChecked(D^, 6));
  Check(#$DA#$CD#$A6#$CE#$C1' '#$D7#$C9#$C2#$CF#$D2#$D5' '#$CE#$C5' '#$DA#$C1#$D0#$D5#$D3#$CB#$C1#$A4' '#$D7#$C9#$CC#$D5#$DE#$C5#$CE#$CE#$D1'', RemoveCalls = 0);
  D^.Ctl[1].Sel := 0;
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', Click(Wm, 10, 136));
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check(#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$DA#$CE#$CF#$D7#$D5' '#$D0#$D2#$C9#$D7''''#$D1#$DA#$C1#$CE#$CF' '#$C4#$CF' '#$D7#$C9#$C2#$D2#$C1#$CE#$CF#$C7#$CF' '#$D0#$C1#$CB#$C5#$D4#$C1'',
    DlgChecked(D^, 6));
  FailRemove := True;
  Check(#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$F7#$C9#$CC#$D5#$DE#$C9#$D4#$C9'" '#$DA' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1#$CD' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  D := Dialog(Wm);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$CE#$C5#$D7#$C4#$C1#$CC#$CF#$A7' '#$D3#$D0#$D2#$CF#$C2#$C9' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$D3#$CB#$C9#$CE#$D5#$D4#$CF'',
    (RemoveCalls = 1) and (D <> nil) and not DlgChecked(D^, 6));
  FailRemove := False;
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$C9#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$C2#$C5#$DA' '#$CE#$CF#$D7#$CF#$C7#$CF' '#$D0#$D2#$C1#$D0#$CF#$D2#$C3#$D1' '#$CF#$C2#$D2#$CF#$C2#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  Check(#$CE#$C5#$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$C4#$CF#$DA#$D7#$CF#$CC#$D1#$A4' '#$C4#$D2#$D5#$C7#$D5' '#$CF#$D0#$C5#$D2#$C1#$C3#$A6#$C0'',
    (RemoveCalls = 1) and StatusContains(Wm, #$F0#$CF#$D4#$D2#$A6#$C2#$CE#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1''));
  D := Dialog(Wm);
  Check(#$CE#$CF#$D7#$C5' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$CD#$CF#$D6#$CE#$C1' '#$CE#$C1#$C4#$C1#$D4#$C9' '#$D1#$D7#$CE#$CF'', Click(Wm, 10, 136));
  Check(#$CE#$CF#$D7#$C9#$CA' '#$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8' '#$D3#$D0#$D2#$C1#$D7#$C4#$A6' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CF'', DlgChecked(D^, 6));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$CE#$CF#$D7#$CF#$C7#$CF' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$D7#$C9#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', Click(Wm, 76, 151));
  PackagesTake(Wm, Damage);
  Check(#$D7#$C9#$CC#$D5#$DE#$C5#$CE#$CF' '#$CC#$C9#$DB#$C5' '#$D7#$C9#$C2#$D2#$C1#$CE#$C9#$CA' '#$D4#$CF#$DE#$CE#$C9#$CA' package ID',
    (RemoveCalls = 2) and (LastPackage = 'hello-1.0-abcdef0'));
  D := Dialog(Wm);
  Check(#$D5#$D3#$D0#$A6#$DB#$CE#$C5' '#$D7#$C9#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$D4#$C5#$D6' '#$D3#$D0#$CF#$D6#$C9#$D7#$C1#$A4' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1'',
    (D <> nil) and not DlgChecked(D^, 6));
  Check(#$D5#$D3#$D0#$A6#$DB#$CE#$C5' '#$D7#$C9#$CC#$D5#$DE#$C5#$CE#$CE#$D1' '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF' '#$D7' '#$D3#$D4#$C1#$D4#$D5#$D3#$A6'',
    StatusContains(Wm, #$F7#$C9#$CC#$D5#$DE#$C5#$CE#$CF''));

  { GC: preview must not call uninstall and must say no package was removed. }
  D := Dialog(Wm);
  Check(#$CB#$CC#$A6#$CB' '#$D0#$CF' "GC dry-run" '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', Click(Wm, 274, 151));
  PackagesTake(Wm, Damage);
  Check('GC dry-run '#$CE#$C5' '#$D7#$C9#$CB#$CC#$C9#$CB#$C1#$A4' Remove',
    (GcCalls = 1) and (RemoveCalls = 2));
  Check('GC dry-run '#$D1#$D7#$CE#$CF' '#$D0#$CF#$D7#$A6#$C4#$CF#$CD#$CC#$D1#$A4' '#$D0#$D2#$CF' '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$D3#$D4#$D8' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$D8'',
    StatusContains(Wm, #$F6#$CF#$C4#$CE#$CF#$C7#$CF' '#$D0#$C1#$CB#$C5#$D4#$C1' '#$CE#$C5' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CF''));

  { Refresh re-reads the host list; Close releases the dialog. }
  D := Dialog(Wm);
  Check(#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$EF#$CE#$CF#$D7#$C9#$D4#$C9'" '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', Click(Wm, 208, 151));
  PackagesTake(Wm, Damage);
  Check(#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$D0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$D5#$A4' '#$D3#$D0#$C9#$D3#$CF#$CB'', ListCalls >= 3);
  Check(#$CB#$CC#$A6#$CB' '#$D0#$CF' "'#$FA#$C1#$CB#$D2#$C9#$D4#$C9'" '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check(#$D7#$A6#$CB#$CE#$CF' Bazar '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'', (Dialog(Wm) = nil) and (Wm.Count = 1));
  WmCloseTop(Wm, Damage);
  Check(#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D7#$CE#$C9#$CA' '#$C4#$A6#$C1#$CC#$CF#$C7' '#$D4#$C1#$CB#$CF#$D6' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'', Wm.Count = 0);

  { Reopening without a host backend must not retain stale package rows. }
  PackagesSetHandlers(nil, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$C2#$C5#$DA' host backend '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$CA#$CF#$C7#$CF' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$A6#$D3#$D4#$D8'',
    (D <> nil) and StatusContains(Wm, 'Bazar host backend '#$CE#$C5' '#$D0#$A6#$C4#$CB#$CC#$C0#$DE#$C5#$CE#$CF''));
  Check(#$C2#$C5#$DA' host backend '#$D3#$D0#$C9#$D3#$CF#$CB' '#$CE#$C5' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$C8' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7'',
    (D <> nil) and (D^.Ctl[1].ItemCount = 0));
  Check(#$CD#$C5#$CE#$C0' '#$EB#$D2#$CF#$CE#$C9' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$A6' install '#$D4#$C1' GC',
    AppMenuHasDisabledCaption(Wm, #$F7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9'') and
    AppMenuHasDisabledCaption(Wm, 'GC: '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4''));
  Check(#$EB#$D2#$CF#$CE#$C1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF#$C7#$CF' install',
    AppActionAt(AppPackages, AppActionFind(AppPackages, 'packages.install'), Action) and
    (Action.Availability = aaDisabled) and (Action.DisabledReason <> ''));
  BeforeDisabledInstallCalls := InstallCalls;
  Check(#$EB#$D2#$CF#$CE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C5' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1'',
    not AppCommandDispatch(AppPackages, PackagesCmdInstall));
  Check(#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C5' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$D7#$C9#$CB#$CC#$C9#$CB#$C1#$A4' host callback',
    InstallCalls = BeforeDisabledInstallCalls);
  BeforeDisabledListCalls := ListCalls;
  Check(#$EB#$D2#$CF#$CE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C5' '#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1'',
    not AppCommandDispatch(AppPackages, PackagesCmdRefresh));
  Check(#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C5' '#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$D7#$C9#$CB#$CC#$C9#$CB#$C1#$A4' host callback',
    ListCalls = BeforeDisabledListCalls);
  BeforeDisabledInstallCalls := InstallCalls;
  Check(#$CB#$CE#$CF#$D0#$CB#$D5' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF#$C7#$CF' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$D7#$A6#$C4#$CB#$C9#$C4#$C1#$A4' '#$C4#$A6#$C1#$CC#$CF#$C7#$CF#$D7#$C9#$CA' '#$DB#$C1#$D2'',
    Click(Wm, 10, 151));
  PackagesTake(Wm, Damage);
  Check(#$CE#$C1#$D4#$C9#$D3#$CB#$C1#$CE#$CE#$D1' '#$CB#$CE#$CF#$D0#$CB#$C9' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$D1#$A4#$D4#$D8#$D3#$D1' '#$EB#$D2#$CF#$CE#$CF#$C0' '#$C4#$CF' host callback',
    InstallCalls = BeforeDisabledInstallCalls);
  Check(#$CB#$CE#$CF#$D0#$CB#$C1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$C3#$C5#$CE#$D4#$D2#$C1#$CC#$A6#$DA#$CF#$D7#$C1#$CE#$C5' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9'',
    StatusContains(Wm, #$E4#$A6#$D1' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1'.'));
  Check(#$C4#$A6#$C1#$CC#$CF#$C7' '#$C2#$C5#$DA' host backend '#$CD#$CF#$D6#$CE#$C1' '#$DA#$C1#$CB#$D2#$C9#$D4#$C9'', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7' '#$C2#$C5#$DA' host backend '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  { An empty successful host response is distinct from a missing backend. }
  ListCalls := 0;
  PackagesSetHandlers(@FakeEmptyList, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' host list '#$D7#$C9#$CB#$CC#$C9#$CB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$C9#$CE' '#$D2#$C1#$DA'',
    (D <> nil) and (ListCalls = 1) and (LastRoot = '/bazar'));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$D3#$C8#$CF#$D7#$C9#$DD#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$CF#$CB#$D2#$C5#$CD#$C9#$CA' empty state',
    (D <> nil) and (D^.Ctl[1].ItemCount = 0) and
    StatusContains(Wm, #$F5' '#$D3#$C8#$CF#$D7#$C9#$DD#$A6' '#$DD#$C5' '#$CE#$C5#$CD#$C1#$A4' '#$D0#$C1#$CB#$C5#$D4#$A6#$D7''));
  Check(#$C4#$A6#$C1#$CC#$CF#$C7' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' '#$D3#$C8#$CF#$D7#$C9#$DD#$C1' '#$CD#$CF#$D6#$CE#$C1' '#$DA#$C1#$CB#$D2#$C9#$D4#$C9'', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' '#$D3#$C8#$CF#$D7#$C9#$DD#$C1' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  { The window list has a hard 16-row control limit; overflow stays explicit. }
  ListCalls := 0;
  PackagesSetHandlers(@FakeManyList, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check(#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$D5#$A4#$D4#$D8#$D3#$D1' '#$DE#$C5#$D2#$C5#$DA' host callback',
    (D <> nil) and (ListCalls = 1) and (LastRoot = '/bazar'));
  Check(#$D3#$D0#$C9#$D3#$CF#$CB' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CF' '#$D2#$A6#$D7#$CE#$CF' 16 '#$D2#$D1#$C4#$CB#$C1#$CD#$C9'',
    (D <> nil) and (D^.Ctl[1].ItemCount = 16));
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$D1' '#$D7#$C9#$C4#$C9#$CD#$C1' '#$D0#$CF#$DA#$C9#$C3#$A6#$D1' '#$D7#$A6#$C4#$D0#$CF#$D7#$A6#$C4#$C1#$A4' '#$DB#$A6#$D3#$D4#$CE#$C1#$C4#$C3#$D1#$D4#$CF#$CD#$D5' '#$DA#$C1#$D0#$C9#$D3#$D5'',
    (D <> nil) and (Pos('pkg-15-', D^.Ctl[1].Items[15]) > 0));
  Check(#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CE#$D1' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$D1#$D7#$CE#$CF' '#$D0#$CF#$D1#$D3#$CE#$C0#$A4#$D4#$D8#$D3#$D1' '#$CB#$CF#$D2#$C9#$D3#$D4#$D5#$D7#$C1#$DE#$D5'',
    StatusContains(Wm, #$F0#$CF#$CB#$C1#$DA#$C1#$CE#$CF' '#$D0#$C5#$D2#$DB#$A6' 16 '#$DA#$C1#$D0#$C9#$D3#$A6#$D7''));
  Check(#$C4#$A6#$C1#$CC#$CF#$C7' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF#$C7#$CF' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$CD#$CF#$D6#$CE#$C1' '#$DA#$C1#$CB#$D2#$C9#$D4#$C9'', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7' '#$CF#$C2#$D2#$A6#$DA#$C1#$CE#$CF#$C7#$CF' '#$D3#$D0#$C9#$D3#$CB#$D5' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  { Long configured roots must fit the visible dialog rather than overrun it. }
  PackagesSetRoot('/' + StringOfChar('x', 100));
  PackagesSetHandlers(@FakeEmptyList, nil, nil, nil, nil);
  PackagesOpen(Wm, Damage);
  D := Dialog(Wm);
  Check(#$C4#$CF#$D7#$C7#$C9#$CA' '#$CB#$CF#$D2#$A6#$CE#$D8' '#$CE#$C5' '#$D2#$CF#$DA#$D4#$D1#$C7#$D5#$A4' '#$D0#$A6#$C4#$D0#$C9#$D3' '#$DA#$C1' '#$CD#$C5#$D6#$A6' '#$C4#$A6#$C1#$CC#$CF#$C7#$D5'',
    (D <> nil) and (D^.Ctl[0].W <= 336));
  Check(#$C4#$CF#$D7#$C7#$C9#$CA' '#$CB#$CF#$D2#$A6#$CE#$D8' '#$CF#$C2#$D2#$A6#$DA#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D1#$D7#$CE#$CF#$C0' '#$D0#$CF#$DA#$CE#$C1#$DE#$CB#$CF#$C0'',
    (D <> nil) and (Pos('...', D^.Ctl[0].Text) > 0));
  Check('host '#$CF#$D4#$D2#$C9#$CD#$D5#$A4' '#$D0#$CF#$D7#$CE#$C9#$CA' '#$CB#$CF#$D2#$A6#$CE#$D8', '#$C1' '#$CE#$C5' '#$D7#$A6#$DA#$D5#$C1#$CC#$D8#$CE#$C5' '#$D3#$CB#$CF#$D2#$CF#$DE#$C5#$CE#$CE#$D1'',
    LastRoot = '/' + StringOfChar('x', 100));
  Check(#$C4#$A6#$C1#$CC#$CF#$C7' '#$C4#$CF#$D7#$C7#$CF#$C7#$CF' '#$CB#$CF#$D2#$C5#$CE#$D1' '#$CD#$CF#$D6#$CE#$C1' '#$DA#$C1#$CB#$D2#$C9#$D4#$C9'', Click(Wm, 10, 168));
  PackagesTake(Wm, Damage);
  Check(#$C4#$A6#$C1#$CC#$CF#$C7' '#$C4#$CF#$D7#$C7#$CF#$C7#$CF' '#$CB#$CF#$D2#$C5#$CE#$D1' '#$DA#$C1#$CB#$D2#$C9#$D4#$CF'',
    (Dialog(Wm) = nil) and (Wm.Count = 0));

  PackagesSetHandlers(nil, nil, nil, nil, nil);
  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Failures);
  if Failures > 0 then
    Halt(1);
end.
