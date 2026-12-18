{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_install_plan: чи шлях ╓ ц╕лим диском, а не розд╕лом.

  Це запоб╕жник перед записом: якщо розд╕л прийняти за ц╕лий диск,
  ╕нсталятор з╕тре таблицю розд╕л╕в разом ╕з сус╕дн╕ми системами.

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
  Check('sda '#$C3#$C5' '#$C3#$A6#$CC#$C9#$CA' '#$C4#$C9#$D3#$CB'', InstallerPlanWholeDevice('/dev/sda'));
  Check('sdz '#$C3#$C5' '#$C3#$A6#$CC#$C9#$CA' '#$C4#$C9#$D3#$CB'', InstallerPlanWholeDevice('/dev/sdz'));
  Check('vda '#$C3#$C5' '#$C3#$A6#$CC#$C9#$CA' '#$C4#$C9#$D3#$CB'', InstallerPlanWholeDevice('/dev/vda'));
  Check('hdb '#$C3#$C5' '#$C3#$A6#$CC#$C9#$CA' '#$C4#$C9#$D3#$CB'', InstallerPlanWholeDevice('/dev/hdb'));
  Check('nvme0n1 '#$C3#$C5' '#$C3#$A6#$CC#$C9#$CA' '#$C4#$C9#$D3#$CB'', InstallerPlanWholeDevice('/dev/nvme0n1'));
end;

procedure TestPartitions;
begin
  { Розд╕л - не ц╕ль. Саме тут ц╕на помилки найвища. }
  Check('sda1 '#$C3#$C5' '#$D2#$CF#$DA#$C4#$A6#$CC'', not InstallerPlanWholeDevice('/dev/sda1'));
  Check('sda12 '#$C3#$C5' '#$D2#$CF#$DA#$C4#$A6#$CC'', not InstallerPlanWholeDevice('/dev/sda12'));
  Check('nvme0n1p1 '#$C3#$C5' '#$D2#$CF#$DA#$C4#$A6#$CC'', not InstallerPlanWholeDevice('/dev/nvme0n1p1'));
  Check('nvme0n1p12 '#$C3#$C5' '#$D2#$CF#$DA#$C4#$A6#$CC'', not InstallerPlanWholeDevice('/dev/nvme0n1p12'));
  Check('vda3 '#$C3#$C5' '#$D2#$CF#$DA#$C4#$A6#$CC'', not InstallerPlanWholeDevice('/dev/vda3'));
end;

procedure TestNotBlockDevice;
begin
  Check('loop0 '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not InstallerPlanWholeDevice('/dev/loop0'));
  Check('mapper '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not InstallerPlanWholeDevice('/dev/mapper/vg-root'));
  Check('sr0 '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not InstallerPlanWholeDevice('/dev/sr0'));
end;

procedure TestBrokenPaths;
begin
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8'', not InstallerPlanWholeDevice(''));
  Check(#$C2#$C5#$DA' /dev/', not InstallerPlanWholeDevice('sda'));
  Check(#$CC#$C9#$DB#$C5' /dev/', not InstallerPlanWholeDevice('/dev/'));
  Check(#$D7#$A6#$C4#$CE#$CF#$D3#$CE#$C9#$CA' '#$DB#$CC#$D1#$C8'', not InstallerPlanWholeDevice('./dev/sda'));
  Check(#$C3#$C9#$C6#$D2#$C1' '#$DA#$C1#$CD#$A6#$D3#$D4#$D8' '#$CC#$A6#$D4#$C5#$D2#$C9'', not InstallerPlanWholeDevice('/dev/sd1'));
  Check(#$D7#$C5#$CC#$C9#$CB#$C1' '#$CC#$A6#$D4#$C5#$D2#$C1'', not InstallerPlanWholeDevice('/dev/sdA'));
  Check(#$DA#$C1#$CA#$D7#$C9#$CA' '#$D3#$D5#$C6#$A6#$CB#$D3'', not InstallerPlanWholeDevice('/dev/sdaX'));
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
  Check(#$C2#$C5#$DA' '#$C4#$C9#$D3#$CB#$C1' '#$D0#$CC#$C1#$CE#$D5' '#$CE#$C5#$CD#$C1#$A4'', Err = #$C4#$C9#$D3#$CB' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'', Err);
  Check(#$A6' '#$DA#$D7#$C5#$C4#$C5#$CE#$CE#$D1' '#$D0#$CF#$D2#$CF#$D6#$CE#$A4'', Summary = '');
  Err := InstallerPlanPreview(Hw, 5, Summary, Digest);
  Check(#$A6#$CE#$C4#$C5#$CB#$D3' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Err = #$C4#$C9#$D3#$CB' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'', Err);

  Hw.Disks[0].Name := '/dev/nvme0n1p1';
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check(#$D2#$CF#$DA#$C4#$A6#$CC' '#$CE#$C5' '#$A4' '#$C3#$A6#$CC#$C9#$CD' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$A4#$CD'', Pos(#$CE#$C5' '#$A4' '#$C3#$A6#$CC#$C9#$CD'', Err) > 0, Err);
  Hw.Disks[0].Name := '/dev/nvme0n1';

  Hw.Firmware := 'coreboot';
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$C1'', Pos(#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C1' '#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C1'', Err) > 0, Err);
  Hw.Firmware := 'uefi';

  Hw.Disks[0].HoldsKnown := False;
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF', '#$DD#$CF' '#$CE#$C1' '#$C4#$C9#$D3#$CB#$D5' - '#$D0#$CC#$C1#$CE#$D5' '#$CE#$C5#$CD#$C1#$A4'', Pos(#$CE#$C5' '#$D7#$A6#$C4#$CF#$CD#$CF'', Err) > 0, Err);
  Hw.Disks[0].HoldsKnown := True;

  Hw.Disks[0].HoldsRunning := True;
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check(#$C4#$C9#$D3#$CB' '#$A6#$DA' '#$D2#$CF#$C2#$CF#$DE#$CF#$C0' '#$D3#$C9#$D3#$D4#$C5#$CD#$CF#$C0' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Pos(#$D4#$D2#$C9#$CD#$C1#$A4' '#$D3#$C9#$D3#$D4#$C5#$CD#$D5'', Err) > 0, Err);
  Hw.Disks[0].HoldsRunning := False;

  Hw.Disks[0].SizeBytes := Int64(1) * 1024 * 1024 * 1024;
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check(#$DA#$C1#$CD#$C1#$CC#$C9#$CA' '#$C4#$C9#$D3#$CB' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Pos(#$DA#$C1#$CD#$C1#$CC#$C9#$CA'', Err) > 0, Err);
  Hw.Disks[0].SizeBytes := Int64(512) * 1024 * 1024 * 1024;

  { Придатний диск да╓ непорожн╕ зведення й в╕дбиток. }
  Err := InstallerPlanPreview(Hw, 0, OkSummary, OkDigest);
  Check(#$D0#$D2#$C9#$C4#$C1#$D4#$CE#$C9#$CA' '#$C4#$C9#$D3#$CB' '#$C4#$C1#$A4' '#$D0#$CC#$C1#$CE'', Err = '', Err);
  Check(#$DA#$D7#$C5#$C4#$C5#$CE#$CE#$D1' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A4'', OkSummary <> '');
  Check(#$D7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', OkDigest <> '');

  { Той самий диск - той самий в╕дбиток. }
  Err := InstallerPlanPreview(Hw, 0, Summary, Digest);
  Check(#$D7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$D3#$D4#$C1#$C2#$A6#$CC#$D8#$CE#$C9#$CA'', Digest = OkDigest, Digest + ' / ' + OkDigest);
end;

procedure TestWholeDevice;
begin
  { Ц╕л╕ пристро╖ - планувати можна. }
  Check('/dev/sda - '#$C3#$A6#$CC#$C9#$CA'', InstallerPlanWholeDevice('/dev/sda'));
  Check('/dev/vda - '#$C3#$A6#$CC#$C9#$CA'', InstallerPlanWholeDevice('/dev/vda'));
  Check('/dev/hdb - '#$C3#$A6#$CC#$C9#$CA'', InstallerPlanWholeDevice('/dev/hdb'));
  Check('/dev/nvme0n1 - '#$C3#$A6#$CC#$C9#$CA'', InstallerPlanWholeDevice('/dev/nvme0n1'));
  Check('/dev/mmcblk0 - '#$C3#$A6#$CC#$C9#$CA'', InstallerPlanWholeDevice('/dev/mmcblk0'));

  { Розд╕ли й образи - н╕. Саме це не да╓ в╕дформатувати sda1 як диск. }
  Check('/dev/sda1 - '#$D2#$CF#$DA#$C4#$A6#$CC'', not InstallerPlanWholeDevice('/dev/sda1'));
  Check('/dev/nvme0n1p1 - '#$D2#$CF#$DA#$C4#$A6#$CC'',
    not InstallerPlanWholeDevice('/dev/nvme0n1p1'));
  Check('/dev/mmcblk0p1 - '#$D2#$CF#$DA#$C4#$A6#$CC'',
    not InstallerPlanWholeDevice('/dev/mmcblk0p1'));
  Check('/dev/loop0 - '#$CF#$C2#$D2#$C1#$DA'', not InstallerPlanWholeDevice('/dev/loop0'));
  Check('/dev/nvme0 - '#$C2#$C5#$DA' n', not InstallerPlanWholeDevice('/dev/nvme0'));

  { См╕ття не ма╓ ставати диском. }
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8'', not InstallerPlanWholeDevice(''));
  Check(#$C2#$C5#$DA' /dev/', not InstallerPlanWholeDevice('sda'));
  Check(#$CC#$C9#$DB#$C5' /dev/', not InstallerPlanWholeDevice('/dev/'));
  Check('/dev/sd - '#$DA#$C1#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA'', not InstallerPlanWholeDevice('/dev/sd'));
  Check('/dev/sd1 - '#$C3#$C9#$C6#$D2#$C1'', not InstallerPlanWholeDevice('/dev/sd1'));
end;

procedure TestFnv1a64;
begin
  { Опубл╕кован╕ вектори FNV-1a 64: порожн╕й рядок, 'a', 'abc'. }
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', Fnv1a64Text('') = 'fnv1a64:cbf29ce484222325',
    Fnv1a64Text(''));
  Check(#$D2#$D1#$C4#$CF#$CB' a', Fnv1a64Text('a') = 'fnv1a64:af63dc4c8601ec8c',
    Fnv1a64Text('a'));
  Check(#$D2#$D1#$C4#$CF#$CB' abc', Fnv1a64Text('abc') = 'fnv1a64:e71fa2190541574b',
    Fnv1a64Text('abc'));
  { Кирилиця хешу╓ться побайтово: 'В╕кно' у UTF-8 це 10 байт╕в. }
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1'', Fnv1a64Text(#$F7#$A6#$CB#$CE#$CF'') = 'fnv1a64:74b6204e2075922f',
    Fnv1a64Text(#$F7#$A6#$CB#$CE#$CF''));

  { Формат сталий: преф╕кс ╕ р╕вно 16 hex-символ╕в. }
  Check(#$D0#$D2#$C5#$C6#$A6#$CB#$D3'', Pos('fnv1a64:', Fnv1a64Text('x')) = 1, Fnv1a64Text('x'));
  Check(#$C4#$CF#$D7#$D6#$C9#$CE#$C1' 24', Length(Fnv1a64Text('x')) = 24,
    IntToStr(Length(Fnv1a64Text('x'))));

  { Р╕зн╕ входи дають р╕зн╕ в╕дбитки. }
  Check(#$D2#$A6#$DA#$CE#$A6' '#$D7#$C8#$CF#$C4#$C9' '#$D2#$A6#$DA#$CE#$D1#$D4#$D8#$D3#$D1'', Fnv1a64Text('a') <> Fnv1a64Text('b'));
  Check(#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$D7#$C1#$D6#$CC#$C9#$D7#$C9#$CA'', Fnv1a64Text('ab') <> Fnv1a64Text('ba'));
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

  WriteLn('vy_install_plan: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4'');
  TestWholeDisks;
  TestPreview;
  TestWholeDevice;
  TestFnv1a64;
  TestPartitions;
  TestNotBlockDevice;
  TestBrokenPaths;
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
