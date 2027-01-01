{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест bazar_hardware: профіль заліза машини (ADR 0050, крок 1; #3531).

  Фікстури /proc/cpuinfo для v1..v4 — ті самі ознаки, що в bazar_cpu_isa_selftest.
  Усе інше — справжні файли в тимчасовій теці: /sys/firmware, /sys/bus/pci/devices,
  /etc/wsm/profiles/hardware, збережений звіт ядра.

  Перевіряється головне правило: чого машина не сказала, того в профілі НЕМА,
  а невідомий, повторний чи неканонічний рядок — відмова з причиною.
}
program bazar_hardware_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, bazar_hardware, cwstring, wsm_utf8_locale;

const
  V1 = 'sse2 lm';
  V2 = V1 + ' cx16 lahf_lm popcnt pni ssse3 sse4_1 sse4_2';
  V3 = V2 + ' avx avx2 bmi1 bmi2 f16c fma abm movbe xsave';
  V4 = V3 + ' avx512f avx512bw avx512cd avx512dq avx512vl';

var
  Failures, Total: LongInt;
  Work: string;

procedure Check(Cond: Boolean; const What: string);
begin
  Inc(Total);
  if not Cond then
  begin
    Inc(Failures);
    WriteLn(StdErr, 'FAIL ', What);
  end;
end;

{ Один блок /proc/cpuinfo — як у bazar_cpu_isa_selftest. }
function Block(Num: LongInt; const Flags: string): string;
begin
  Block := 'processor'#9': ' + IntToStr(Num) + #10 +
    'vendor_id'#9': GenuineIntel'#10 +
    'flags'#9#9': ' + Flags + #10#10;
end;

function WriteText(const Path, Text: string): Boolean;
var
  F: TextFile;
begin
  WriteText := False;
  Assign(F, Path);
  {$I-} Rewrite(F); {$I+}
  if IOResult <> 0 then
    Exit;
  Write(F, Text);
  Close(F);
  WriteText := True;
end;

function MakeDir(const Path: string): Boolean;
begin
  MakeDir := DirectoryExists(Path) or ForceDirectories(Path);
end;

{ Файл фікстури в теці праці; повертає шлях. }
function Fixture(const Name, Text: string): string;
var
  Path: string;
begin
  Path := Work + PathDelim + Name;
  if not MakeDir(ExtractFileDir(Path)) then
    Check(False, 'не вдалося створити теку для ' + Name);
  if not WriteText(Path, Text) then
    Check(False, 'не вдалося записати ' + Name);
  Fixture := Path;
end;

function Probe(const CpuInfo, KernelReport, SysRoot: string;
  var Profile: THardwareProfile; var Err: string): Boolean;
var
  Sources: THardwareSources;
begin
  Sources.CpuInfoPath := CpuInfo;
  Sources.KernelReportPath := KernelReport;
  Sources.SysRoot := SysRoot;
  Probe := HardwareProfileProbe(Sources, Profile, Err);
end;

{ Проба лише з фікстурою cpuinfo: решта джерел — порожня тека, тож жодних
  зайвих рядків у профілі бути не може. }
function ProbeCpu(const CpuInfo: string; var Profile: THardwareProfile;
  var Err: string): Boolean;
begin
  ProbeCpu := Probe(CpuInfo, '', Work + PathDelim + 'empty-root', Profile, Err);
end;

procedure ExpectText(const Name, Want: string; const Profile: THardwareProfile);
var
  Text, Err: string;
begin
  if not HardwareProfileSerialize(Profile, Text, Err) then
  begin
    Check(False, Name + ': запис не вдався: ' + Err);
    Exit;
  end;
  Check(Text = Want, Name + ': текст профілю [' + Text + '], очікувався [' +
    Want + ']');
end;

procedure ExpectParseRefusal(const Name, Text, Code: string);
var
  Profile: THardwareProfile;
  Err: string;
begin
  Check(not HardwareProfileParse(Text, Profile, Err),
    Name + ': має бути відмова');
  Check(Pos(Code, Err) > 0, Name + ': причина має містити «' + Code +
    '», отримано: ' + Err);
end;

{ --- рівень ISA з /proc/cpuinfo ------------------------------------------ }

procedure TestCpuLevels;
var
  Profile: THardwareProfile;
  Err, CpuInfo: string;
  Levels: array[1..4] of string;
  Level: LongInt;
begin
  Levels[1] := V1;
  Levels[2] := V2;
  Levels[3] := V3;
  Levels[4] := V4;
  for Level := 1 to 4 do
  begin
    CpuInfo := Fixture('cpuinfo-v' + IntToStr(Level), Block(0, Levels[Level]));
    if not ProbeCpu(CpuInfo, Profile, Err) then
    begin
      Check(False, 'v' + IntToStr(Level) + ': проба має пройти: ' + Err);
      Continue;
    end;
    Check(Profile.CpuLevel = Level, 'v' + IntToStr(Level) + ': рівень ' +
      IntToStr(Profile.CpuLevel));
    Check(not Profile.HasFirmware,
      'v' + IntToStr(Level) + ': без /sys/firmware рядка firmware.uefi немає');
    Check(Length(Profile.PciIds) = 0,
      'v' + IntToStr(Level) + ': без /sys/bus/pci рядків pci.N немає');
    Check(Length(Profile.DiskIds) = 0,
      'v' + IntToStr(Level) + ': рядків disk.N немає — джерела немає');
    Check(Profile.Evidence = '',
      'v' + IntToStr(Level) + ': без доказів рядка evidence немає');
    ExpectText('v' + IntToStr(Level),
      'hardware=1' + #10 + 'cpu.level=v' + IntToStr(Level) + #10, Profile);
  end;

  { Кілька блоків: рівень — спільний перетин, як у bazar_cpu_isa. }
  CpuInfo := Fixture('cpuinfo-mixed', Block(0, V3) + Block(1, V2));
  Check(ProbeCpu(CpuInfo, Profile, Err) and (Profile.CpuLevel = 2),
    'перетин двох CPU дає v2: ' + Err + ' L=' + IntToStr(Profile.CpuLevel));

  { Немає фактів — немає рівня: відмова, а не v1. }
  Check(not ProbeCpu(Work + PathDelim + 'nema-cpuinfo', Profile, Err),
    'відсутній cpuinfo має відмовляти');
  Check(Pos('cpu.level не підтверджено', Err) > 0,
    'відмова називає cpu.level: ' + Err);
  Check(Profile.CpuLevel = 0, 'при відмові рівень 0, а не ' +
    IntToStr(Profile.CpuLevel));

  CpuInfo := Fixture('cpuinfo-no-baseline', Block(0, 'sse sse2'));
  Check(not ProbeCpu(CpuInfo, Profile, Err),
    'cpuinfo без lm має відмовляти');
  Check(Pos('cpu.level не підтверджено', Err) > 0,
    'відмова без baseline називає cpu.level: ' + Err);

  CpuInfo := Fixture('cpuinfo-empty', '');
  Check(not ProbeCpu(CpuInfo, Profile, Err),
    'порожній cpuinfo має відмовляти');
end;

{ --- прошивка з /sys/firmware ------------------------------------------- }

procedure TestFirmware;
var
  Profile: THardwareProfile;
  Err, CpuInfo, Root: string;
begin
  CpuInfo := Fixture('cpuinfo-fw', Block(0, V3));

  Root := Work + PathDelim + 'root-bios';
  MakeDir(Root + '/sys/firmware');
  if not Probe(CpuInfo, '', Root, Profile, Err) then
    Check(False, 'проба з /sys/firmware: ' + Err)
  else
  begin
    Check(Profile.HasFirmware and not Profile.FirmwareUefi,
      'немає /sys/firmware/efi — firmware.uefi=0');
    ExpectText('bios', 'hardware=1' + #10 + 'cpu.level=v3' + #10 +
      'firmware.uefi=0' + #10, Profile);
  end;

  Root := Work + PathDelim + 'root-uefi';
  MakeDir(Root + '/sys/firmware/efi');
  if not Probe(CpuInfo, '', Root, Profile, Err) then
    Check(False, 'проба з /sys/firmware/efi: ' + Err)
  else
  begin
    Check(Profile.HasFirmware and Profile.FirmwareUefi,
      'є /sys/firmware/efi — firmware.uefi=1');
    ExpectText('uefi', 'hardware=1' + #10 + 'cpu.level=v3' + #10 +
      'firmware.uefi=1' + #10, Profile);
  end;

  { Тека /sys/firmware є, але порожня (як у пісочниці): це не «немає efi»,
    а «ядро не сказало» — рядка немає. }
  Root := Work + PathDelim + 'root-bare';
  MakeDir(Root + '/sys');
  if not Probe(CpuInfo, '', Root, Profile, Err) then
    Check(False, 'проба без /sys/firmware: ' + Err)
  else
    Check(not Profile.HasFirmware,
      'немає /sys/firmware — рядка firmware.uefi немає');
end;

{ --- PCI із /sys/bus/pci/devices ---------------------------------------- }

procedure TestSysfsPci;
var
  Profile: THardwareProfile;
  Err, CpuInfo, Root, Dev: string;
begin
  CpuInfo := Fixture('cpuinfo-pci', Block(0, V4));
  Root := Work + PathDelim + 'root-pci';
  Dev := Root + '/sys/bus/pci/devices/0000:00:1f.0';
  MakeDir(Dev);
  WriteText(Dev + '/vendor', '0x8086'#10);
  WriteText(Dev + '/device', '0x1234'#10);
  Dev := Root + '/sys/bus/pci/devices/0000:00:02.0';
  MakeDir(Dev);
  WriteText(Dev + '/vendor', '0x1002'#10);
  WriteText(Dev + '/device', '0x1638'#10);
  { Пристрій без device: жодного рядка з нього, а не «0000:0000». }
  Dev := Root + '/sys/bus/pci/devices/0000:00:1a.0';
  MakeDir(Dev);
  WriteText(Dev + '/vendor', '0x1af4'#10);

  if not Probe(CpuInfo, '', Root, Profile, Err) then
    Check(False, 'проба з /sys/bus/pci: ' + Err)
  else
  begin
    Check(Length(Profile.PciIds) = 2, 'два пристрої з vendor і device, отримано ' +
      IntToStr(Length(Profile.PciIds)));
    ExpectText('pci-sysfs', 'hardware=1' + #10 + 'cpu.level=v4' + #10 +
      'pci.1=1002:1638' + #10 + 'pci.2=8086:1234' + #10, Profile);
  end;
end;

{ --- PCI зі збереженого звіту ядра -------------------------------------- }

procedure TestKernelReport;
var
  Profile: THardwareProfile;
  Err, CpuInfo, Report: string;
begin
  CpuInfo := Fixture('cpuinfo-report', Block(0, V3));
  Report := Fixture('hwreport.log',
    'WSM-HW cpu vendor=GenuineIntel family=6 model=94 level=3' + #10 +
    'WSM-HW mem regions=5 usable_kib=8000000 loader_kib=1024 other_kib=0' + #10 +
    'WSM-HW pci 00:02.0 1002:1638 class=030000' + #10 +
    'WSM-HW pci 00:1f.3 8086:a170 class=040300' + #10 +
    'WSM-HW pci count=2' + #10 +
    'WSM-HW line=Процесор: Intel(R) Core(TM) i5-6400' + #10);
  if not Probe(CpuInfo, Report, Work + PathDelim + 'empty-root', Profile, Err)
  then
    Check(False, 'проба зі звітом ядра: ' + Err)
  else
  begin
    Check(Length(Profile.PciIds) = 2, 'зі звіту два pci.N, отримано ' +
      IntToStr(Length(Profile.PciIds)));
    ExpectText('pci-report', 'hardware=1' + #10 + 'cpu.level=v3' + #10 +
      'pci.1=1002:1638' + #10 + 'pci.2=8086:a170' + #10, Profile);
  end;

  { Звіт без жодного рядка pci: рядків pci.N немає, а не порожні значення. }
  Report := Fixture('hwreport-nopci.log',
    'WSM-HW cpu vendor=GenuineIntel family=6 model=94 level=3' + #10 +
    'WSM-HW pci count=0' + #10);
  if not Probe(CpuInfo, Report, Work + PathDelim + 'empty-root', Profile, Err)
  then
    Check(False, 'проба зі звітом без pci: ' + Err)
  else
    Check(Length(Profile.PciIds) = 0, 'зі звіту без pci рядків pci.N немає');

  { Явно заданий, але відсутній звіт — відмова, а не тихе «фактів немає». }
  Check(not Probe(CpuInfo, Work + PathDelim + 'nema-zvitu.log',
    Work + PathDelim + 'empty-root', Profile, Err),
    'відсутній звіт ядра має відмовляти');
  Check(Pos('немає звіту ядра', Err) > 0, 'відмова називає звіт: ' + Err);
end;

{ --- докази профілю заліза ---------------------------------------------- }

procedure TestEvidence;
var
  Profile: THardwareProfile;
  Err, CpuInfo, Root: string;
begin
  CpuInfo := Fixture('cpuinfo-ev', Block(0, V2));

  Root := Work + PathDelim + 'root-evidence';
  MakeDir(Root + '/etc/wsm/profiles/hardware/acme/laptop-1');
  WriteText(Root + '/etc/wsm/profiles/hardware/acme/laptop-1/evidence.json',
    '{' + #10 +
    '  "schema": "wsm-profile-evidence/2",' + #10 +
    '  "profile": {"vendor": "Acme", "model": "Laptop 1"}' + #10 +
    '}' + #10);
  if not Probe(CpuInfo, '', Root, Profile, Err) then
    Check(False, 'проба з доказами: ' + Err)
  else
  begin
    Check(Profile.Evidence = 'wsm-profile-evidence/2',
      'докази зі схемою 2 дають рядок evidence');
    ExpectText('evidence', 'hardware=1' + #10 + 'cpu.level=v2' + #10 +
      'evidence=wsm-profile-evidence/2' + #10, Profile);
  end;

  { Інша схема — не доказ, який ми розуміємо: рядка немає. }
  Root := Work + PathDelim + 'root-evidence-old';
  MakeDir(Root + '/etc/wsm/profiles/hardware/acme/laptop-1');
  WriteText(Root + '/etc/wsm/profiles/hardware/acme/laptop-1/evidence.json',
    '{"schema": "wsm-profile-evidence/1"}' + #10);
  if not Probe(CpuInfo, '', Root, Profile, Err) then
    Check(False, 'проба зі старою схемою: ' + Err)
  else
    Check(Profile.Evidence = '',
      'схема 1 не дає рядка evidence');

  { Сміття замість JSON — не доказ. }
  Root := Work + PathDelim + 'root-evidence-junk';
  MakeDir(Root + '/etc/wsm/profiles/hardware/acme/laptop-1');
  WriteText(Root + '/etc/wsm/profiles/hardware/acme/laptop-1/evidence.json',
    'schema: wsm-profile-evidence/2' + #10);
  if not Probe(CpuInfo, '', Root, Profile, Err) then
    Check(False, 'проба зі сміттям у доказах: ' + Err)
  else
    Check(Profile.Evidence = '', 'не JSON не дає рядка evidence');
end;

{ --- розбір і запис ------------------------------------------------------ }

procedure TestRoundTrip;
const
  Full = 'hardware=1' + #10 + 'cpu.level=v2' + #10 + 'firmware.uefi=1' + #10 +
    'pci.1=1002:1638' + #10 + 'pci.2=8086:a170' + #10 + 'disk.1=nvme:0' + #10 +
    'disk.2=vda:0' + #10 + 'evidence=wsm-profile-evidence/2' + #10;
var
  Profile: THardwareProfile;
  Text, Err: string;
begin
  Check(HardwareProfileParse(Full, Profile, Err),
    'канонічний профіль розбирається: ' + Err);
  Check((Profile.CpuLevel = 2) and Profile.HasFirmware and Profile.FirmwareUefi,
    'розібрано рівень і прошивку');
  Check((Length(Profile.PciIds) = 2) and (Length(Profile.DiskIds) = 2),
    'розібрано pci.N і disk.N');
  Check(Profile.Evidence = 'wsm-profile-evidence/2', 'розібрано evidence');
  Check(HardwareProfileSerialize(Profile, Text, Err) and (Text = Full),
    'запис назад байт-у-байт: [' + Text + ']');

  { Коментар і порожні рядки — як у маніфесті (ADR 0036). }
  Check(HardwareProfileParse('# профіль машини' + #10 + #10 + Full, Profile, Err),
    'коментар і порожній рядок пропускаються: ' + Err);

  { Мінімальний профіль: лише версія й рівень. }
  Check(HardwareProfileParse('hardware=1' + #10 + 'cpu.level=v1' + #10,
    Profile, Err), 'мінімальний профіль: ' + Err);
  Check(HardwareProfileSerialize(Profile, Text, Err) and
    (Text = 'hardware=1' + #10 + 'cpu.level=v1' + #10),
    'мінімальний профіль записується тим самим текстом');

  { Запис у файл і читання назад. }
  if HardwareProfileWrite(Work + PathDelim + HardwareManifestName, Profile,
    Err) then
  begin
    Check(FileExists(Work + PathDelim + HardwareManifestName),
      'hardware.manifest з''явився');
    Check(HardwareProfileParse(
      StringReplace(Text, #10, #10, [rfReplaceAll]), Profile, Err),
      'записаний текст розбирається');
  end
  else
    Check(False, 'запис профілю у файл: ' + Err);

  Check(not HardwareProfileWrite(Work + PathDelim + 'nema-teky' + PathDelim +
    HardwareManifestName, Profile, Err),
    'запис у неіснуючу теку має відмовляти');
  Check(Pos('немає теки', Err) > 0, 'відмова називає теку: ' + Err);
end;

procedure TestRefusals;
var
  Profile: THardwareProfile;
  Err, Text, Base: string;
begin
  Base := 'hardware=1' + #10 + 'cpu.level=v2' + #10;

  ExpectParseRefusal('порожній текст', '', 'непорожнім');
  ExpectParseRefusal('без hardware=1', 'cpu.level=v2' + #10,
    'перший ключ профілю заліза має бути hardware=1');
  ExpectParseRefusal('інша версія', 'hardware=2' + #10 + 'cpu.level=v2' + #10,
    'невідома версія профілю заліза');
  ExpectParseRefusal('без cpu.level', 'hardware=1' + #10,
    'не містить cpu.level');
  ExpectParseRefusal('cpu.level=v5', 'hardware=1' + #10 + 'cpu.level=v5' + #10,
    'cpu.level має бути v1..v4');
  ExpectParseRefusal('cpu.level=2', 'hardware=1' + #10 + 'cpu.level=2' + #10,
    'cpu.level має бути v1..v4');
  ExpectParseRefusal('cpu.level=x2', 'hardware=1' + #10 + 'cpu.level=x2' + #10,
    'cpu.level має бути v1..v4');
  ExpectParseRefusal('невідомий ключ', Base + 'screen=1920x1080' + #10,
    'невідомий ключ профілю заліза');
  ExpectParseRefusal('повторний ключ', Base + 'cpu.level=v3' + #10,
    'повторний ключ');
  ExpectParseRefusal('повторний hardware=1',
    'hardware=1' + #10 + 'hardware=1' + #10 + 'cpu.level=v2' + #10,
    'повторний ключ');
  ExpectParseRefusal('порядок: evidence перед cpu.level',
    'hardware=1' + #10 + 'evidence=wsm-profile-evidence/2' + #10 +
    'cpu.level=v2' + #10,
    'неканонічний порядок ключів профілю заліза');
  ExpectParseRefusal('порядок: pci перед firmware',
    'hardware=1' + #10 + 'cpu.level=v2' + #10 + 'pci.1=1002:1638' + #10 +
    'firmware.uefi=1' + #10,
    'неканонічний порядок ключів профілю заліза');
  ExpectParseRefusal('порядок: disk перед pci',
    'hardware=1' + #10 + 'cpu.level=v2' + #10 + 'disk.1=nvme:0' + #10 +
    'pci.1=1002:1638' + #10,
    'неканонічний порядок ключів профілю заліза');
  ExpectParseRefusal('firmware.uefi=2', Base + 'firmware.uefi=2' + #10,
    'firmware.uefi має бути 0 або 1');
  ExpectParseRefusal('firmware.uefi=yes', Base + 'firmware.uefi=yes' + #10,
    'firmware.uefi має бути 0 або 1');
  ExpectParseRefusal('pci.N з дірою', Base + 'pci.2=1002:1638' + #10,
    'неканонічний порядок pci.N');
  ExpectParseRefusal('pci.0', Base + 'pci.0=1002:1638' + #10,
    'недопустимий номер pci.0');
  ExpectParseRefusal('pci.N з ведучим нулем', Base + 'pci.01=1002:1638' + #10,
    'недопустимий номер pci.01');
  ExpectParseRefusal('pci з великими літерами', Base + 'pci.1=1002:163X' + #10,
    'недопустиме значення pci.1');
  ExpectParseRefusal('pci=1002:16', Base + 'pci.1=1002:16' + #10,
    'недопустиме значення pci.1');
  ExpectParseRefusal('pci=1002-1638', Base + 'pci.1=1002-1638' + #10,
    'недопустиме значення pci.1');
  ExpectParseRefusal('pci=1002:163G', Base + 'pci.1=1002:163g' + #10,
    'недопустиме значення pci.1');
  ExpectParseRefusal('disk.N з дірою', Base + 'disk.2=nvme:0' + #10,
    'неканонічний порядок disk.N');
  ExpectParseRefusal('disk без номера', Base + 'disk.1=nvme' + #10,
    'недопустиме значення disk.1');
  ExpectParseRefusal('disk з ведучим нулем', Base + 'disk.1=nvme:00' + #10,
    'недопустиме значення disk.1');
  ExpectParseRefusal('disk великими літерами', Base + 'disk.1=NVME:0' + #10,
    'недопустиме значення disk.1');
  ExpectParseRefusal('інша схема доказів', Base + 'evidence=wsm-profile-evidence/1' + #10,
    'evidence має бути wsm-profile-evidence/2');
  ExpectParseRefusal('рядок без =', Base + 'firmware.uefi' + #10,
    'рядок профілю заліза має формат ключ=значення');
  ExpectParseRefusal('друге =', Base + 'firmware.uefi=1=1' + #10,
    'рядок профілю заліза має формат ключ=значення');
  ExpectParseRefusal('порожнє значення', Base + 'firmware.uefi=' + #10,
    'рядок профілю заліза має формат ключ=значення');
  ExpectParseRefusal('керівний символ', Base + 'firmware.uefi=1'#7#10,
    'керівний символ');
  ExpectParseRefusal('великі літери в ключі', 'Hardware=1' + #10 + 'cpu.level=v2' + #10,
    'недопустимий ключ');

  { Запис відхиляє те саме, що й розбір. }
  Profile.CpuLevel := 5;
  Profile.HasFirmware := False;
  SetLength(Profile.PciIds, 0);
  SetLength(Profile.DiskIds, 0);
  Profile.Evidence := '';
  Check(not HardwareProfileSerialize(Profile, Text, Err),
    'запис рівня v5 відхиляється');
  Profile.CpuLevel := 2;
  SetLength(Profile.PciIds, 1);
  Profile.PciIds[0] := '1002:1638X';
  Check(not HardwareProfileSerialize(Profile, Text, Err),
    'запис недопустимого pci.N відхиляється');
  SetLength(Profile.PciIds, 0);
  Profile.Evidence := 'wsm-profile-evidence/3';
  Check(not HardwareProfileSerialize(Profile, Text, Err),
    'запис іншої схеми доказів відхиляється');
end;

procedure Cleanup(const Dir: string);
var
  SR: TSearchRec;
begin
  if FindFirst(Dir + '/*', faAnyFile, SR) = 0 then
  begin
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then
        Continue;
      if SR.Attr and faDirectory <> 0 then
        Cleanup(Dir + '/' + SR.Name)
      else
        DeleteFile(Dir + '/' + SR.Name);
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
  RemoveDir(Dir);
end;

begin
  Failures := 0;
  Total := 0;
  Work := IncludeTrailingPathDelimiter(GetTempDir) + 'bazar_hardware_' +
    IntToStr(GetProcessID);
  if DirectoryExists(Work) then
  begin
    WriteLn(StdErr, 'тимчасова тека вже існує, не чіпаю: ', Work);
    Halt(1);
  end;
  if not ForceDirectories(Work + PathDelim + 'empty-root') then
  begin
    WriteLn(StdErr, 'не вдалося створити теку праці: ', Work);
    Halt(1);
  end;

  TestCpuLevels;
  TestFirmware;
  TestSysfsPci;
  TestKernelReport;
  TestEvidence;
  TestRoundTrip;
  TestRefusals;

  Cleanup(Work);

  WriteLn('перевірок: ', Total, ', невдач: ', Failures);
  if Failures = 0 then
    WriteLn('BAZAR_HARDWARE_SELFTEST_OK')
  else
  begin
    WriteLn('BAZAR_HARDWARE_SELFTEST_FAIL');
    Halt(1);
  end;
end.
