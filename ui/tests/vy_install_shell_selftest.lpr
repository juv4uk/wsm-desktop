{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест InstallerShellSelectedDiskIndex: який диск ╕нсталятор
  вважа╓ обраним.

  Це та функц╕я, п╕сля яко╖ склада╓ться план запису. Якщо вона
  поверне ╕ндекс, якого нема╓ в списку диск╕в, наступний крок упаде
  або - г╕рше - в╕зьме чужий диск. Тому перев╕ря╓мо саме меж╕.

  Запуск: vy_install_shell_selftest --selftest }

program vy_install_shell_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  DlgListAdd(S.Dialog, S.DiskPage, 'перший');
  DlgListAdd(S.Dialog, S.DiskPage, 'другий');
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
  Check('виб╕р першого рядка', InstallerShellSelectedDiskIndex(S) = 0,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  S.Dialog.Ctl[S.DiskPage].Sel := 1;
  Check('виб╕р другого рядка', InstallerShellSelectedDiskIndex(S) = 1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  { Виб╕р за межами списку диск╕в не ма╓ ставати ╕ндексом диска. }
  S.Dialog.Ctl[S.DiskPage].Sel := 5;
  Check('виб╕р за межами диск╕в в╕дхилено',
    InstallerShellSelectedDiskIndex(S) = -1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));
end;

procedure TestGuards;
var
  S: TInstallerShellSession;
begin
  BuildSession(S);
  S.Attached := False;
  Check('непри╓днана сес╕я не ма╓ диска',
    InstallerShellSelectedDiskIndex(S) = -1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  BuildSession(S);
  S.State.Current := isPartition;
  Check('не та стор╕нка не ма╓ диска',
    InstallerShellSelectedDiskIndex(S) = -1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  { Порожн╕й список диск╕в: ╕ндекс 0 не ма╓ пройти. }
  BuildSession(S);
  SetLength(S.Hw.Disks, 0);
  S.Dialog.Ctl[S.DiskPage].Sel := 0;
  Check('без диск╕в ╕ндексу нема╓',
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

  Check('AppAdopt ре╓стру╓ ╤нсталятор як системну програму',
    AppDeclared(AppInstaller) and (AppTitle(AppInstaller) = 'WSM - ╤нсталятор'));
  Check('глобальний заголовок меню походить з╕ сп╕льно╖ модел╕',
    Wm.Apps[AppInstaller].MenuName[1] = '╤нсталятор');
  Check('п''ять д╕й оголошено через AppCommand',
    Wm.Apps[AppInstaller].MenuCount[1] = InstallerCommandCount);
  Check('Назад ╕ Дал╕ видим╕, але вимкнен╕ без апаратного зв╕ту',
    (InstallerMenuCommand(Wm, 'Назад') = MiDisabled) and
    (InstallerMenuCommand(Wm, 'Дал╕') = MiDisabled));
  Check('вимкнена д╕я показу╓ пояснення з╕ стану модел╕',
    InstallerMenuHint(Wm, 'Назад') <> '');
  Check('Скасувати ма╓ app-scoped command code',
    InstallerMenuCommand(Wm, 'Скасувати') = InstCmdCancel);

  Check('меню може поставити системну команду в чергу',
    WmPostAppCmd(Wm, AppInstaller, InstCmdCancel));
  InstallerAppTake(Wm, Damage);
  Check('╤нсталятор спожива╓ лише свою команду з черги',
    Wm.AppCmdN = 0);
  Check('зм╕на стану в╕дбилась у сп╕льному меню',
    InstallerMenuCommand(Wm, 'Скасувати') = MiDisabled);

  WmCloseApp(Wm, AppInstaller, Damage);
  InstallerAppTake(Wm, Damage);
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_install_shell_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install_shell: самотест вибору диска');
  TestSelected;
  TestGuards;
  TestAppFramework;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('ус╕ перев╕рки пройдено');
  Halt(0);
end.
