{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_install_plan: чи шлях ╓ ц╕лим диском, а не розд╕лом.

  Це запоб╕жник перед записом: якщо розд╕л прийняти за ц╕лий диск,
  ╕нсталятор з╕тре таблицю розд╕л╕в разом ╕з сус╕дн╕ми системами.

  Запуск: vy_install_plan_selftest --selftest }

program vy_install_plan_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Check('sda це ц╕лий диск', InstallerPlanWholeDevice('/dev/sda'));
  Check('sdz це ц╕лий диск', InstallerPlanWholeDevice('/dev/sdz'));
  Check('vda це ц╕лий диск', InstallerPlanWholeDevice('/dev/vda'));
  Check('hdb це ц╕лий диск', InstallerPlanWholeDevice('/dev/hdb'));
  Check('nvme0n1 це ц╕лий диск', InstallerPlanWholeDevice('/dev/nvme0n1'));
end;

procedure TestPartitions;
begin
  { Розд╕л - не ц╕ль. Саме тут ц╕на помилки найвища. }
  Check('sda1 це розд╕л', not InstallerPlanWholeDevice('/dev/sda1'));
  Check('sda12 це розд╕л', not InstallerPlanWholeDevice('/dev/sda12'));
  Check('nvme0n1p1 це розд╕л', not InstallerPlanWholeDevice('/dev/nvme0n1p1'));
  Check('nvme0n1p12 це розд╕л', not InstallerPlanWholeDevice('/dev/nvme0n1p12'));
  Check('vda3 це розд╕л', not InstallerPlanWholeDevice('/dev/vda3'));
end;

procedure TestNotBlockDevice;
begin
  Check('loop0 не диск', not InstallerPlanWholeDevice('/dev/loop0'));
  Check('mapper не диск', not InstallerPlanWholeDevice('/dev/mapper/vg-root'));
  Check('sr0 не диск', not InstallerPlanWholeDevice('/dev/sr0'));
end;

procedure TestBrokenPaths;
begin
  Check('порожн╕й шлях', not InstallerPlanWholeDevice(''));
  Check('без /dev/', not InstallerPlanWholeDevice('sda'));
  Check('лише /dev/', not InstallerPlanWholeDevice('/dev/'));
  Check('в╕дносний шлях', not InstallerPlanWholeDevice('./dev/sda'));
  Check('цифра зам╕сть л╕тери', not InstallerPlanWholeDevice('/dev/sd1'));
  Check('велика л╕тера', not InstallerPlanWholeDevice('/dev/sdA'));
  Check('зайвий суф╕кс', not InstallerPlanWholeDevice('/dev/sdaX'));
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

  { Кожен запоб╕жник окремо: жоден не ма╓ пропустити план дал╕. }
  Err := InstallerPlanPreview(Hw, -1, Summary, Digest);
  Check('без диска плану нема╓', Err = 'диск не обрано', Err);
  Check('╕ зведення порожн╓', Summary = '');
  Err := InstallerPlanPreview(Hw, 5, Summary, Digest);
  Check('╕ндекс за межею в╕дхилено', Err = 'диск не обрано', Err);

  Hw.Disks[0].Name := '/dev/nvme0n1p1';
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('розд╕л не ╓ ц╕лим пристро╓м', Pos('не ╓ ц╕лим', Err) > 0, Err);
  Hw.Disks[0].Name := '/dev/nvme0n1';

  Hw.Firmware := 'coreboot';
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('нев╕дома прошивка в╕дхилена', Pos('прошивка нев╕дома', Err) > 0, Err);
  Hw.Firmware := 'uefi';

  Hw.Disks[0].HoldsKnown := False;
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('нев╕домо, що на диску - плану нема╓', Pos('не в╕домо', Err) > 0, Err);
  Hw.Disks[0].HoldsKnown := True;

  Hw.Disks[0].HoldsRunning := True;
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('диск ╕з робочою системою в╕дхилено', Pos('трима╓ систему', Err) > 0, Err);
  Hw.Disks[0].HoldsRunning := False;

  Hw.Disks[0].SizeBytes := Int64(1) * 1024 * 1024 * 1024;
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('замалий диск в╕дхилено', Pos('замалий', Err) > 0, Err);
  Hw.Disks[0].SizeBytes := Int64(512) * 1024 * 1024 * 1024;

  { Придатний диск да╓ непорожн╕ зведення й в╕дбиток. }
  Err := InstallerPlanPreview(Hw, 0, OkSummary, OkDigest);
  Check('придатний диск да╓ план', Err = '', Err);
  Check('зведення непорожн╓', OkSummary <> '');
  Check('в╕дбиток непорожн╕й', OkDigest <> '');

  { Той самий диск - той самий в╕дбиток. }
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check('в╕дбиток стаб╕льний', Digest = OkDigest, Digest + ' / ' + OkDigest);
end;

procedure TestWholeDevice;
begin
  { Ц╕л╕ пристро╖ - планувати можна. }
  Check('/dev/sda - ц╕лий', InstallerPlanWholeDevice('/dev/sda'));
  Check('/dev/vda - ц╕лий', InstallerPlanWholeDevice('/dev/vda'));
  Check('/dev/hdb - ц╕лий', InstallerPlanWholeDevice('/dev/hdb'));
  Check('/dev/nvme0n1 - ц╕лий', InstallerPlanWholeDevice('/dev/nvme0n1'));
  Check('/dev/mmcblk0 - ц╕лий', InstallerPlanWholeDevice('/dev/mmcblk0'));

  { Розд╕ли й образи - н╕. Саме це не да╓ в╕дформатувати sda1 як диск. }
  Check('/dev/sda1 - розд╕л', not InstallerPlanWholeDevice('/dev/sda1'));
  Check('/dev/nvme0n1p1 - розд╕л',
    not InstallerPlanWholeDevice('/dev/nvme0n1p1'));
  Check('/dev/mmcblk0p1 - розд╕л',
    not InstallerPlanWholeDevice('/dev/mmcblk0p1'));
  Check('/dev/loop0 - образ', not InstallerPlanWholeDevice('/dev/loop0'));
  Check('/dev/nvme0 - без n', not InstallerPlanWholeDevice('/dev/nvme0'));

  { См╕ття не ма╓ ставати диском. }
  Check('порожн╕й шлях', not InstallerPlanWholeDevice(''));
  Check('без /dev/', not InstallerPlanWholeDevice('sda'));
  Check('лише /dev/', not InstallerPlanWholeDevice('/dev/'));
  Check('/dev/sd - закороткий', not InstallerPlanWholeDevice('/dev/sd'));
  Check('/dev/sd1 - цифра', not InstallerPlanWholeDevice('/dev/sd1'));
end;

procedure TestFnv1a64;
begin
  { Опубл╕кован╕ вектори FNV-1a 64: порожн╕й рядок, 'a', 'abc'. }
  Check('порожн╕й рядок', Fnv1a64Text('') = 'fnv1a64:cbf29ce484222325',
    Fnv1a64Text(''));
  Check('рядок a', Fnv1a64Text('a') = 'fnv1a64:af63dc4c8601ec8c',
    Fnv1a64Text('a'));
  Check('рядок abc', Fnv1a64Text('abc') = 'fnv1a64:e71fa2190541574b',
    Fnv1a64Text('abc'));
  { Кирилиця хешу╓ться побайтово: 'В╕кно' у KOI8-U це 5 байт╕в
    (f7 a6 cb ce cf), а не 10, як було в UTF-8. }
  Check('кирилиця', Fnv1a64Text('В╕кно') = 'fnv1a64:43bb9a3eeb46d916',
    Fnv1a64Text('В╕кно'));

  { Формат сталий: преф╕кс ╕ р╕вно 16 hex-символ╕в. }
  Check('преф╕кс', Pos('fnv1a64:', Fnv1a64Text('x')) = 1, Fnv1a64Text('x'));
  Check('довжина 24', Length(Fnv1a64Text('x')) = 24,
    IntToStr(Length(Fnv1a64Text('x'))));

  { Р╕зн╕ входи дають р╕зн╕ в╕дбитки. }
  Check('р╕зн╕ входи р╕зняться', Fnv1a64Text('a') <> Fnv1a64Text('b'));
  Check('порядок важливий', Fnv1a64Text('ab') <> Fnv1a64Text('ba'));
end;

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
    WriteLn('usage: vy_install_plan_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_install_plan: самотест');
  TestWholeDisks;
  TestPreview;
  TestWholeDevice;
  TestFnv1a64;
  TestPartitions;
  TestNotBlockDevice;
  TestBrokenPaths;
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
