{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_hw_sysfs: як╕ записи /sys/block вважаються справжн╕ми дисками.

  Це запоб╕жник ╕нсталятора: якщо loop чи ram потрапить у список ц╕лей,
  користувач побачить як "диск" те, на що писати не можна.

  Запуск: vy_hw_sysfs_selftest --selftest }

program vy_hw_sysfs_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_hw_sysfs;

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

procedure TestRealDisks;
begin
  Check('sda це диск', HostIsRealDisk('sda'));
  Check('sdb це диск', HostIsRealDisk('sdb'));
  Check('nvme0n1 це диск', HostIsRealDisk('nvme0n1'));
  Check('vda це диск', HostIsRealDisk('vda'));
  Check('mmcblk0 це диск', HostIsRealDisk('mmcblk0'));
end;

procedure TestVirtualDisks;
begin
  { Ц╕ н╕коли не мають стати ц╕ллю запису. }
  Check('loop0 не диск', not HostIsRealDisk('loop0'));
  Check('loop15 не диск', not HostIsRealDisk('loop15'));
  Check('ram0 не диск', not HostIsRealDisk('ram0'));
  Check('zram0 не диск', not HostIsRealDisk('zram0'));
  Check('dm-0 не диск', not HostIsRealDisk('dm-0'));
  Check('md0 не диск', not HostIsRealDisk('md0'));
  Check('sr0 не диск', not HostIsRealDisk('sr0'));
  Check('fd0 не диск', not HostIsRealDisk('fd0'));
end;

procedure TestBrokenInput;
begin
  { Порожн╓ ╕ приховане не мають проходити: це не ╕мена блокових пристро╖в. }
  Check('порожн╕й рядок не диск', not HostIsRealDisk(''));
  Check('крапка на початку не диск', not HostIsRealDisk('.hidden'));
  Check('крапка не диск', not HostIsRealDisk('.'));
  { Преф╕кс перев╕ря╓ться саме з початку рядка, а не будь-де: 'loop'
    усередин╕ ╕мен╕ не робить диск в╕ртуальним. }
  Check('loop усередин╕ ╕мен╕ не ф╕льтру╓', HostIsRealDisk('sdaloo'));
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
    WriteLn('usage: vy_hw_sysfs_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_hw_sysfs: самотест');
  TestRealDisks;
  TestVirtualDisks;
  TestBrokenInput;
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
