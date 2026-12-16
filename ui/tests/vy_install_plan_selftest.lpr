{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_install_plan: чи шлях є цілим диском, а не розділом.

  Це запобіжник перед записом: якщо розділ прийняти за цілий диск,
  інсталятор зітре таблицю розділів разом із сусідніми системами.

  Запуск: vy_install_plan_selftest --selftest }

program vy_install_plan_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_install_hw, vy_install_plan;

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

procedure TestPreview;
var
  Hw: THwSnapshot;
  Summary, Digest, Err: string;
  OkSummary, OkDigest: string;
begin
  FillChar(Hw, SizeOf(Hw), 0);
  SetLength(Hw.Disks, 1);
  Hw.Firmware := 'uefi';
  Hw.Disks[0].Name := '/dev/nvme0n1';
  Hw.Disks[0].SizeBytes := Int64(512) * 1024 * 1024 * 1024;
  Hw.Disks[0].HoldsKnown := True;
  Hw.Disks[0].HoldsRunning := False;

  { Кожен запобіжник окремо: жоден не має пропустити план далі. }
  Err := InstallerPlanPreview(Hw, -1, Summary, Digest);
  Check('без диска плану немає', Err = 'диск не обрано', Err);
  Check('і зведення порожнє', Summary = '');
  Err := InstallerPlanPreview(Hw, 5, Summary, Digest);
  Check('індекс за межею відхилено', Err = 'диск не обрано', Err);

  Hw.Disks[0].Name := '/dev/nvme0n1p1';
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('розділ не є цілим пристроєм', Pos('не є цілим', Err) > 0, Err);
  Hw.Disks[0].Name := '/dev/nvme0n1';

  Hw.Firmware := 'coreboot';
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('невідома прошивка відхилена', Pos('прошивка невідома', Err) > 0, Err);
  Hw.Firmware := 'uefi';

  Hw.Disks[0].HoldsKnown := False;
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('невідомо, що на диску — плану немає', Pos('не відомо', Err) > 0, Err);
  Hw.Disks[0].HoldsKnown := True;

  Hw.Disks[0].HoldsRunning := True;
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('диск із робочою системою відхилено', Pos('тримає систему', Err) > 0, Err);
  Hw.Disks[0].HoldsRunning := False;

  Hw.Disks[0].SizeBytes := Int64(1) * 1024 * 1024 * 1024;
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('замалий диск відхилено', Pos('замалий', Err) > 0, Err);
  Hw.Disks[0].SizeBytes := Int64(512) * 1024 * 1024 * 1024;

  { Придатний диск дає непорожні зведення й відбиток. }
  Err := InstallerPlanPreview(Hw, 0, OkSummary, OkDigest);
  Check('придатний диск дає план', Err = '', Err);
  Check('зведення непорожнє', OkSummary <> '');
  Check('відбиток непорожній', OkDigest <> '');

  { Той самий диск — той самий відбиток. }
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('відбиток стабільний', Digest = OkDigest, Digest + ' / ' + OkDigest);
end;

procedure TestWholeDevice;
begin
  { Цілі пристрої — планувати можна. }
  Check('/dev/sda — цілий', InstallerPlanWholeDevice('/dev/sda'));
  Check('/dev/vda — цілий', InstallerPlanWholeDevice('/dev/vda'));
  Check('/dev/hdb — цілий', InstallerPlanWholeDevice('/dev/hdb'));
  Check('/dev/nvme0n1 — цілий', InstallerPlanWholeDevice('/dev/nvme0n1'));
  Check('/dev/mmcblk0 — цілий', InstallerPlanWholeDevice('/dev/mmcblk0'));

  { Розділи й образи — ні. Саме це не дає відформатувати sda1 як диск. }
  Check('/dev/sda1 — розділ', not InstallerPlanWholeDevice('/dev/sda1'));
  Check('/dev/nvme0n1p1 — розділ',
    not InstallerPlanWholeDevice('/dev/nvme0n1p1'));
  Check('/dev/mmcblk0p1 — розділ',
    not InstallerPlanWholeDevice('/dev/mmcblk0p1'));
  Check('/dev/loop0 — образ', not InstallerPlanWholeDevice('/dev/loop0'));
  Check('/dev/nvme0 — без n', not InstallerPlanWholeDevice('/dev/nvme0'));

  { Сміття не має ставати диском. }
  Check('порожній шлях', not InstallerPlanWholeDevice(''));
  Check('без /dev/', not InstallerPlanWholeDevice('sda'));
  Check('лише /dev/', not InstallerPlanWholeDevice('/dev/'));
  Check('/dev/sd — закороткий', not InstallerPlanWholeDevice('/dev/sd'));
  Check('/dev/sd1 — цифра', not InstallerPlanWholeDevice('/dev/sd1'));
end;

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
  TestPreview;
  TestWholeDevice;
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
