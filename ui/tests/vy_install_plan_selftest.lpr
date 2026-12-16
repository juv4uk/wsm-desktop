{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_install_plan: чи шлях є цілим диском, а не розділом.

  Це запобіжник перед записом: якщо розділ прийняти за цілий диск,
  інсталятор зітре таблицю розділів разом із сусідніми системами.

  Запуск: vy_install_plan_selftest --selftest }

program vy_install_plan_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_install_plan;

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

procedure TestWholeDisks;
begin
  Check('sda це цілий диск', InstallerPlanWholeDevice('/dev/sda'));
  Check('sdz це цілий диск', InstallerPlanWholeDevice('/dev/sdz'));
  Check('vda це цілий диск', InstallerPlanWholeDevice('/dev/vda'));
  Check('hdb це цілий диск', InstallerPlanWholeDevice('/dev/hdb'));
  Check('nvme0n1 це цілий диск', InstallerPlanWholeDevice('/dev/nvme0n1'));
end;

procedure TestPartitions;
begin
  { Розділ — не ціль. Саме тут ціна помилки найвища. }
  Check('sda1 це розділ', not InstallerPlanWholeDevice('/dev/sda1'));
  Check('sda12 це розділ', not InstallerPlanWholeDevice('/dev/sda12'));
  Check('nvme0n1p1 це розділ', not InstallerPlanWholeDevice('/dev/nvme0n1p1'));
  Check('nvme0n1p12 це розділ', not InstallerPlanWholeDevice('/dev/nvme0n1p12'));
  Check('vda3 це розділ', not InstallerPlanWholeDevice('/dev/vda3'));
end;

procedure TestNotBlockDevice;
begin
  Check('loop0 не диск', not InstallerPlanWholeDevice('/dev/loop0'));
  Check('mapper не диск', not InstallerPlanWholeDevice('/dev/mapper/vg-root'));
  Check('sr0 не диск', not InstallerPlanWholeDevice('/dev/sr0'));
end;

procedure TestBrokenPaths;
begin
  Check('порожній шлях', not InstallerPlanWholeDevice(''));
  Check('без /dev/', not InstallerPlanWholeDevice('sda'));
  Check('лише /dev/', not InstallerPlanWholeDevice('/dev/'));
  Check('відносний шлях', not InstallerPlanWholeDevice('./dev/sda'));
  Check('цифра замість літери', not InstallerPlanWholeDevice('/dev/sd1'));
  Check('велика літера', not InstallerPlanWholeDevice('/dev/sdA'));
  Check('зайвий суфікс', not InstallerPlanWholeDevice('/dev/sdaX'));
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
    WriteLn('usage: vy_install_plan_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install_plan: самотест');
  TestWholeDisks;
  TestPartitions;
  TestNotBlockDevice;
  TestBrokenPaths;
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
