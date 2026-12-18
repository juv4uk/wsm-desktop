{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест InstallerShellSelectedDiskIndex: який диск ╕нсталятор
  вважа╓ обраним.

  Це та функц╕я, п╕сля яко╖ склада╓ться план запису. Якщо вона
  поверне ╕ндекс, якого нема╓ в списку диск╕в, наступний крок упаде
  або - г╕рше - в╕зьме чужий диск. Тому перев╕ря╓мо саме меж╕.

  Запуск: vy_install_shell_selftest --selftest }

program vy_install_shell_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_wm, vy_install, vy_install_hw, vy_install_shell,
  vy_install_app, vy_install_dlg, vy_app, vy_ctrl;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

{ Сес╕я з двома дисками й списком на два рядки. }
procedure BuildSession(out S: TInstallerShellSession);
var
  L: LongInt;
begin
  FillChar(S, SizeOf(S), 0);
  DlgInit(S.Dialog);
  S.DiskPage := DlgList(S.Dialog, 0, 0, 20, 30);
  DlgListAdd(S.Dialog, S.DiskPage, #$D0#$C5#$D2#$DB#$C9#$CA'');
  DlgListAdd(S.Dialog, S.DiskPage, #$C4#$D2#$D5#$C7#$C9#$CA'');
  SetLength(S.Hw.Disks, 2);
  S.Attached := True;
  S.State.Current := isTarget;
end;

procedure TestSelected;
var
  S: TInstallerShellSession;
begin
  BuildSession(S);

  S.Dialog.Ctl[S.DiskPage].Sel := 0;
  Check(#$D7#$C9#$C2#$A6#$D2' '#$D0#$C5#$D2#$DB#$CF#$C7#$CF' '#$D2#$D1#$C4#$CB#$C1'', InstallerShellSelectedDiskIndex(S) = 0,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  S.Dialog.Ctl[S.DiskPage].Sel := 1;
  Check(#$D7#$C9#$C2#$A6#$D2' '#$C4#$D2#$D5#$C7#$CF#$C7#$CF' '#$D2#$D1#$C4#$CB#$C1'', InstallerShellSelectedDiskIndex(S) = 1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  { Виб╕р за межами списку диск╕в не ма╓ ставати ╕ндексом диска. }
  S.Dialog.Ctl[S.DiskPage].Sel := 5;
  Check(#$D7#$C9#$C2#$A6#$D2' '#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' '#$C4#$C9#$D3#$CB#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
    InstallerShellSelectedDiskIndex(S) = -1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));
end;

procedure TestGuards;
var
  S: TInstallerShellSession;
begin
  BuildSession(S);
  S.Attached := False;
  Check(#$CE#$C5#$D0#$D2#$C9#$A4#$C4#$CE#$C1#$CE#$C1' '#$D3#$C5#$D3#$A6#$D1' '#$CE#$C5' '#$CD#$C1#$A4' '#$C4#$C9#$D3#$CB#$C1'',
    InstallerShellSelectedDiskIndex(S) = -1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  BuildSession(S);
  S.State.Current := isPartition;
  Check(#$CE#$C5' '#$D4#$C1' '#$D3#$D4#$CF#$D2#$A6#$CE#$CB#$C1' '#$CE#$C5' '#$CD#$C1#$A4' '#$C4#$C9#$D3#$CB#$C1'',
    InstallerShellSelectedDiskIndex(S) = -1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  { Порожн╕й список диск╕в: ╕ндекс 0 не ма╓ пройти. }
  BuildSession(S);
  SetLength(S.Hw.Disks, 0);
  S.Dialog.Ctl[S.DiskPage].Sel := 0;
  Check(#$C2#$C5#$DA' '#$C4#$C9#$D3#$CB#$A6#$D7' '#$A6#$CE#$C4#$C5#$CB#$D3#$D5' '#$CE#$C5#$CD#$C1#$A4'',
    InstallerShellSelectedDiskIndex(S) = -1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));
end;

function InstallerMenuCommand(const Wm: TWm; const Caption: ShortString): LongInt;
var
  I: LongInt;
begin
  Result := -100;
  for I := 0 to Wm.Apps[AppInstaller].MenuCount[1] - 1 do
    if Wm.Apps[AppInstaller].MenuItems[1, I].Text = Caption then
      Exit(Wm.Apps[AppInstaller].MenuItems[1, I].Cmd);
end;

function InstallerMenuHint(const Wm: TWm; const Caption: ShortString): ShortString;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to Wm.Apps[AppInstaller].MenuCount[1] - 1 do
    if Wm.Apps[AppInstaller].MenuItems[1, I].Text = Caption then
      Exit(Wm.Apps[AppInstaller].MenuItems[1, I].Hint);
end;

procedure TestAppFramework;
var
  Wm: TWm;
  Damage: TRegion;
begin
  WmInit(Wm, 480, 270);
  SetLength(Damage, 0);
  InstallerAppSetHardwareProvider(nil);
  InstallerAppOpen(Wm, Damage);

  Check('AppAdopt '#$D2#$C5#$A4#$D3#$D4#$D2#$D5#$A4' '#$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2' '#$D1#$CB' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$D5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'',
    AppDeclared(AppInstaller) and (AppTitle(AppInstaller) = 'WSM - '#$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2''));
  Check(#$C7#$CC#$CF#$C2#$C1#$CC#$D8#$CE#$C9#$CA' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CD#$C5#$CE#$C0' '#$D0#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$A6' '#$D3#$D0#$A6#$CC#$D8#$CE#$CF#$A7' '#$CD#$CF#$C4#$C5#$CC#$A6'',
    Wm.Apps[AppInstaller].MenuName[1] = #$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2'');
  Check(#$D0''''#$D1#$D4#$D8' '#$C4#$A6#$CA' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CF' '#$DE#$C5#$D2#$C5#$DA' AppCommand',
    Wm.Apps[AppInstaller].MenuCount[1] = InstallerCommandCount);
  Check(#$EE#$C1#$DA#$C1#$C4' '#$A6' '#$E4#$C1#$CC#$A6' '#$D7#$C9#$C4#$C9#$CD#$A6', '#$C1#$CC#$C5' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$A6' '#$C2#$C5#$DA' '#$C1#$D0#$C1#$D2#$C1#$D4#$CE#$CF#$C7#$CF' '#$DA#$D7#$A6#$D4#$D5'',
    (InstallerMenuCommand(Wm, #$EE#$C1#$DA#$C1#$C4'') = MiDisabled) and
    (InstallerMenuCommand(Wm, #$E4#$C1#$CC#$A6'') = MiDisabled));
  Check(#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1' '#$DA#$A6' '#$D3#$D4#$C1#$CE#$D5' '#$CD#$CF#$C4#$C5#$CC#$A6'',
    InstallerMenuHint(Wm, #$EE#$C1#$DA#$C1#$C4'') <> '');
  Check(#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9' '#$CD#$C1#$A4' app-scoped command code',
    InstallerMenuCommand(Wm, #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'') = InstCmdCancel);

  Check(#$CD#$C5#$CE#$C0' '#$CD#$CF#$D6#$C5' '#$D0#$CF#$D3#$D4#$C1#$D7#$C9#$D4#$C9' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$D5' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$D7' '#$DE#$C5#$D2#$C7#$D5'',
    WmPostAppCmd(Wm, AppInstaller, InstCmdCancel));
  InstallerAppTake(Wm, Damage);
  Check(#$B6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2' '#$D3#$D0#$CF#$D6#$C9#$D7#$C1#$A4' '#$CC#$C9#$DB#$C5' '#$D3#$D7#$CF#$C0' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$DA' '#$DE#$C5#$D2#$C7#$C9'',
    Wm.AppCmdN = 0);
  Check(#$DA#$CD#$A6#$CE#$C1' '#$D3#$D4#$C1#$CE#$D5' '#$D7#$A6#$C4#$C2#$C9#$CC#$C1#$D3#$D8' '#$D5' '#$D3#$D0#$A6#$CC#$D8#$CE#$CF#$CD#$D5' '#$CD#$C5#$CE#$C0'',
    InstallerMenuCommand(Wm, #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'') = MiDisabled);

  WmCloseApp(Wm, AppInstaller, Damage);
  InstallerAppTake(Wm, Damage);
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_install_shell_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install_shell: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4' '#$D7#$C9#$C2#$CF#$D2#$D5' '#$C4#$C9#$D3#$CB#$C1'');
  TestSelected;
  TestGuards;
  TestAppFramework;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(0);
end.
