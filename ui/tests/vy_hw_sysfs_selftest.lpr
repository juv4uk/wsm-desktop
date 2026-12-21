{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_hw_sysfs: які записи /sys/block вважаються справжніми дисками.

  Це запобіжник інсталятора: якщо loop чи ram потрапить у список цілей,
  користувач побачить як "диск" те, на що писати не можна.

  Запуск: vy_hw_sysfs_selftest --selftest }

program vy_hw_sysfs_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
  { Ці ніколи не мають стати ціллю запису. }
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
  { Порожнє і приховане не мають проходити: це не імена блокових пристроїв. }
  Check('порожній рядок не диск', not HostIsRealDisk(''));
  Check('крапка на початку не диск', not HostIsRealDisk('.hidden'));
  Check('крапка не диск', not HostIsRealDisk('.'));
  { Префікс перевіряється саме з початку рядка, а не будь-де: 'loop'
    усередині імені не робить диск віртуальним. }
  Check('loop усередині імені не фільтрує', HostIsRealDisk('sdaloo'));
end;

var
  WantSelftest: Boolean;
  I: Integer;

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
    WriteLn('usage: vy_hw_sysfs_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_hw_sysfs: самотест');
  TestRealDisks;
  TestVirtualDisks;
  TestBrokenInput;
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
