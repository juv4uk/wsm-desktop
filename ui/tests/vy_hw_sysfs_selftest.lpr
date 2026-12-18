{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_hw_sysfs: як╕ записи /sys/block вважаються справжн╕ми дисками.

  Це запоб╕жник ╕нсталятора: якщо loop чи ram потрапить у список ц╕лей,
  користувач побачить як "диск" те, на що писати не можна.

  Запуск: vy_hw_sysfs_selftest --selftest }

program vy_hw_sysfs_selftest;

{$mode objfpc}{$H+}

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
  Check('sda '#$C3#$C5' '#$C4#$C9#$D3#$CB'', HostIsRealDisk('sda'));
  Check('sdb '#$C3#$C5' '#$C4#$C9#$D3#$CB'', HostIsRealDisk('sdb'));
  Check('nvme0n1 '#$C3#$C5' '#$C4#$C9#$D3#$CB'', HostIsRealDisk('nvme0n1'));
  Check('vda '#$C3#$C5' '#$C4#$C9#$D3#$CB'', HostIsRealDisk('vda'));
  Check('mmcblk0 '#$C3#$C5' '#$C4#$C9#$D3#$CB'', HostIsRealDisk('mmcblk0'));
end;

procedure TestVirtualDisks;
begin
  { Ц╕ н╕коли не мають стати ц╕ллю запису. }
  Check('loop0 '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not HostIsRealDisk('loop0'));
  Check('loop15 '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not HostIsRealDisk('loop15'));
  Check('ram0 '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not HostIsRealDisk('ram0'));
  Check('zram0 '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not HostIsRealDisk('zram0'));
  Check('dm-0 '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not HostIsRealDisk('dm-0'));
  Check('md0 '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not HostIsRealDisk('md0'));
  Check('sr0 '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not HostIsRealDisk('sr0'));
  Check('fd0 '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not HostIsRealDisk('fd0'));
end;

procedure TestBrokenInput;
begin
  { Порожн╓ ╕ приховане не мають проходити: це не ╕мена блокових пристро╖в. }
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not HostIsRealDisk(''));
  Check(#$CB#$D2#$C1#$D0#$CB#$C1' '#$CE#$C1' '#$D0#$CF#$DE#$C1#$D4#$CB#$D5' '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not HostIsRealDisk('.hidden'));
  Check(#$CB#$D2#$C1#$D0#$CB#$C1' '#$CE#$C5' '#$C4#$C9#$D3#$CB'', not HostIsRealDisk('.'));
  { Преф╕кс перев╕ря╓ться саме з початку рядка, а не будь-де: 'loop'
    усередин╕ ╕мен╕ не робить диск в╕ртуальним. }
  Check('loop '#$D5#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$A6#$CD#$C5#$CE#$A6' '#$CE#$C5' '#$C6#$A6#$CC#$D8#$D4#$D2#$D5#$A4'', HostIsRealDisk('sdaloo'));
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
    WriteLn('usage: vy_hw_sysfs_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_hw_sysfs: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4'');
  TestRealDisks;
  TestVirtualDisks;
  TestBrokenInput;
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
