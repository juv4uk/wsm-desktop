{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест vy_hw_sysfs: які записи /sys/block вважаються справжніми дисками.

  Це запобіжник інсталятора: якщо loop чи ram потрапить у список цілей,
  користувач побачить як "диск" те, на що писати не можна.

  Запуск: vy_hw_sysfs_selftest --selftest }

program vy_hw_sysfs_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, Classes, vy_install_hw, vy_hw_sysfs;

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

procedure WriteTextFile(const Path, Value: string);
var
  Lines: TStringList;
begin
  Lines := TStringList.Create;
  try
    Lines.Text := Value;
    Lines.SaveToFile(Path);
  finally
    Lines.Free;
  end;
end;

procedure RemoveHwFixture(const Root: string);
begin
  DeleteFile(Root + '/proc/cpuinfo');
  DeleteFile(Root + '/proc/meminfo');
  RemoveDir(Root + '/proc');
  RemoveDir(Root + '/sys/block');
  RemoveDir(Root + '/sys');
  RemoveDir(Root + '/etc/wsm/profiles/hardware');
  RemoveDir(Root + '/etc/wsm/profiles');
  RemoveDir(Root + '/etc/wsm');
  RemoveDir(Root + '/etc');
  RemoveDir(Root);
end;

procedure TestCpuInfoFormats;
const
  CskyCpuInfo =
    'CPU: CK610MA(0x102816a2)' + LineEnding +
    'FPU: none' + LineEnding +
    'BogoMips: 593.10' + LineEnding +
    'Platform: gx6602' + LineEnding;
  X86CpuInfo =
    'processor : 0' + LineEnding +
    'model name : Intel(R) Core(TM) i5-6400 CPU @ 2.70GHz' + LineEnding +
    'CPU: fallback must not override model name' + LineEnding;
  UnrelatedCpuInfo =
    'CPU architecture: 8' + LineEnding +
    'FPU: none' + LineEnding;
  MemInfo =
    'MemTotal:       134612 kB' + LineEnding +
    'MemFree:         50000 kB' + LineEnding;
var
  Root: string;
  Provider: THostHwProvider;
  Snap: THwSnapshot;
begin
  Root := GetTempFileName(GetTempDir(False), 'hws');
  if Root = '' then
  begin
    Check('створено тимчасовий шлях для /proc fixture', False);
    Exit;
  end;
  DeleteFile(Root);
  Provider := nil;
  try
    Check('створено /proc fixture', ForceDirectories(Root + '/proc'));
    Check('створено /sys/block fixture', ForceDirectories(Root + '/sys/block'));
    Check('створено каталог профілів fixture',
      ForceDirectories(Root + '/etc/wsm/profiles/hardware'));
    if not DirectoryExists(Root + '/proc') or
       not DirectoryExists(Root + '/sys/block') or
       not DirectoryExists(Root + '/etc/wsm/profiles/hardware') then
      Exit;

    WriteTextFile(Root + '/proc/cpuinfo', CskyCpuInfo);
    WriteTextFile(Root + '/proc/meminfo', MemInfo);
    Provider := THostHwProvider.Create(Root);
    Snap := Provider.Snapshot;
    Check('C-SKY CPU: модель відокремлено від коду в дужках',
      Snap.CpuModel = 'CK610MA', Snap.CpuModel);
    Check('C-SKY CPU: hostname gx6602 не прийнято за модель',
      Pos('gx6602', LowerCase(Snap.CpuModel)) = 0, Snap.CpuModel);
    Check('C-SKY RAM: MemTotal 134612 kB перетворено на 131 MiB',
      Snap.MemoryMiB = 131, IntToStr(Snap.MemoryMiB));

    WriteTextFile(Root + '/proc/cpuinfo', X86CpuInfo);
    Snap := Provider.Snapshot;
    Check('x86: model name має пріоритет над fallback CPU',
      Snap.CpuModel = 'Intel(R) Core(TM) i5-6400 CPU @ 2.70GHz', Snap.CpuModel);

    WriteTextFile(Root + '/proc/cpuinfo', UnrelatedCpuInfo);
    Snap := Provider.Snapshot;
    Check('CPU architecture не помилково читається як модель',
      Snap.CpuModel = '', Snap.CpuModel);
  finally
    Provider.Free;
    RemoveHwFixture(Root);
  end;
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
    WriteLn('usage: vy_hw_sysfs_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_hw_sysfs: самотест');
  TestRealDisks;
  TestVirtualDisks;
  TestBrokenInput;
  TestCpuInfoFormats;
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
