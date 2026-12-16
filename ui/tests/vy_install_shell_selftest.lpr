{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест InstallerShellSelectedDiskIndex: який диск інсталятор
  вважає обраним.

  Це та функція, після якої складається план запису. Якщо вона
  поверне індекс, якого немає в списку дисків, наступний крок упаде
  або — гірше — візьме чужий диск. Тому перевіряємо саме межі.

  Запуск: vy_install_shell_selftest --selftest }

program vy_install_shell_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_install, vy_install_hw, vy_install_shell, vy_ctrl;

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

{ Сесія з двома дисками й списком на два рядки. }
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
  S.State.Current := isTargetPreview;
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

  WriteLn('vy_install_shell: самотест вибору диска');
  TestSelected;
  TestGuards;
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
