{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест InstallerShellSelectedDiskIndex: який диск інсталятор
  вважає обраним.

  Це та функція, після якої складається план запису. Якщо вона
  поверне індекс, якого немає в списку дисків, наступний крок упаде
  або - гірше - візьме чужий диск. Тому перевіряємо саме межі.

  Запуск: vy_install_shell_selftest --selftest }

program vy_install_shell_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_region, vy_wm, vy_install, vy_install_hw, vy_install_shell,
  vy_install_app, vy_install_dlg, vy_app, vy_ctrl, vy_wm_menu, vy_wm_windows, vy_wm_core;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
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

procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
end;

{ Сесія з двома дисками й списком на два рядки. }
procedure BuildSession(var S: TInstallerShellSession);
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
  Check('вибір першого рядка', InstallerShellSelectedDiskIndex(S) = 0,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  S.Dialog.Ctl[S.DiskPage].Sel := 1;
  Check('вибір другого рядка', InstallerShellSelectedDiskIndex(S) = 1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  { Вибір за межами списку дисків не має ставати індексом диска. }
  S.Dialog.Ctl[S.DiskPage].Sel := 5;
  Check('вибір за межами дисків відхилено',
    InstallerShellSelectedDiskIndex(S) = -1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));
end;

procedure TestGuards;
var
  S: TInstallerShellSession;
begin
  BuildSession(S);
  S.Attached := False;
  Check('неприєднана сесія не має диска',
    InstallerShellSelectedDiskIndex(S) = -1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  BuildSession(S);
  S.State.Current := isPartition;
  Check('не та сторінка не має диска',
    InstallerShellSelectedDiskIndex(S) = -1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));

  { Порожній список дисків: індекс 0 не має пройти. }
  BuildSession(S);
  SetLength(S.Hw.Disks, 0);
  S.Dialog.Ctl[S.DiskPage].Sel := 0;
  Check('без дисків індексу немає',
    InstallerShellSelectedDiskIndex(S) = -1,
    IntToStr(InstallerShellSelectedDiskIndex(S)));
end;

function InstallerMenuCommand(const Wm: TWm; const Caption: ShortString): LongInt;
var
  I: LongInt;
begin
  InstallerMenuCommand := -100;
  for I := 0 to Wm.Apps[AppInstaller].MenuCount[1] - 1 do
    if Wm.Apps[AppInstaller].MenuItems[1, I].Text = Caption then
      Exit(Wm.Apps[AppInstaller].MenuItems[1, I].Cmd);
end;

function InstallerMenuHint(const Wm: TWm; const Caption: ShortString): ShortString;
var
  I: LongInt;
begin
  InstallerMenuHint := '';
  for I := 0 to Wm.Apps[AppInstaller].MenuCount[1] - 1 do
    if Wm.Apps[AppInstaller].MenuItems[1, I].Text = Caption then
      Exit(Wm.Apps[AppInstaller].MenuItems[1, I].Hint);
end;

procedure TestAppFramework;
var
  Wm: TWm;
  Damage: TRegion;
  NoHw: THwProvider;
begin
  WmInit(Wm, 480, 270);
  SetLength(Damage, 0);
  { Провайдер тепер запис, а не клас: «джерела немає» — порожній ReadSnapshot. }
  NoHw.ReadSnapshot := nil;
  InstallerAppSetHardwareProvider(NoHw);
  InstallerAppOpen(Wm, Damage);

  Check('AppAdopt реєструє Інсталятор як системну програму',
    AppDeclared(AppInstaller) and (AppTitle(AppInstaller) = 'WSM - Інсталятор'));
  Check('глобальний заголовок меню походить зі спільної моделі',
    Wm.Apps[AppInstaller].MenuName[1] = 'Інсталятор');
  Check('п''ять дій оголошено через AppCommand',
    Wm.Apps[AppInstaller].MenuCount[1] = InstallerCommandCount);
  Check('Назад і Далі видимі, але вимкнені без апаратного звіту',
    (InstallerMenuCommand(Wm, 'Назад') = MiDisabled) and
    (InstallerMenuCommand(Wm, 'Далі') = MiDisabled));
  Check('вимкнена дія показує пояснення зі стану моделі',
    InstallerMenuHint(Wm, 'Назад') <> '');
  Check('Скасувати має app-scoped command code',
    InstallerMenuCommand(Wm, 'Скасувати') = InstCmdCancel);

  Check('меню може поставити системну команду в чергу',
    WmPostAppCmd(Wm, AppInstaller, InstCmdCancel));
  InstallerAppTake(Wm, Damage);
  Check('Інсталятор споживає лише свою команду з черги',
    Wm.AppCmdN = 0);
  Check('зміна стану відбилась у спільному меню',
    InstallerMenuCommand(Wm, 'Скасувати') = MiDisabled);

  WmCloseApp(Wm, AppInstaller, Damage);
  InstallerAppTake(Wm, Damage);
end;

var
  WantSelftest: Boolean;
  I: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
