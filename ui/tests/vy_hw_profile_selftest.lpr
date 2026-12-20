{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_hw_profile: видобування PCI-╕дентиф╕катора й в╕дмови на хибному вход╕.
  Перев╕ряються лише чист╕ функц╕╖ - файлово╖ системи не торка╓мось.

  Запуск: vy_hw_profile_selftest --selftest }

program vy_hw_profile_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_install_hw, vy_hw_profile;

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

procedure TestPciIdValid;
begin
  Check('звичайний модалиас',
    HwPciIdOf('pci:v00008086d000015B8sv00001028sd00000780bc02sc00i00') = '8086:15b8',
    HwPciIdOf('pci:v00008086d000015B8sv00001028sd00000780bc02sc00i00'));
  Check('верхн╕й рег╕стр ста╓ нижн╕м',
    HwPciIdOf('pci:v000010DEd00001C03sv00000000sd00000000bc03sc00i00') = '10de:1c03',
    HwPciIdOf('pci:v000010DEd00001C03sv00000000sd00000000bc03sc00i00'));
  Check('м╕н╕мальна довжина прийма╓ться',
    HwPciIdOf('pci:v00001000d00002000') = '1000:2000',
    HwPciIdOf('pci:v00001000d00002000'));
end;

procedure TestPciIdRejected;
begin
  Check('порожн╕й рядок', HwPciIdOf('') = '');
  Check('не PCI', HwPciIdOf('usb:v1D6Bp0002') = '');
  Check('╕нша шина', HwPciIdOf('acpi:PNP0C0A') = '');
  Check('короткий рядок', HwPciIdOf('pci:v00001000') = '');
  Check('без v на 5-й позиц╕╖', HwPciIdOf('pci:x00001000d00002000') = '');
  Check('без d на 14-й позиц╕╖', HwPciIdOf('pci:v00001000x00002000') = '');
  Check('не hex у вендор╕', HwPciIdOf('pci:vZZZZZZZZd00002000') = '');
  Check('не hex у пристро╖', HwPciIdOf('pci:v00001000dZZZZZZZZ') = '');
  { Ядро пише 8 цифр, але старш╕ чотири мусять бути нулями. }
  Check('ненульов╕ старш╕ цифри вендора', HwPciIdOf('pci:v12341000d00002000') = '');
  Check('ненульов╕ старш╕ цифри пристрою', HwPciIdOf('pci:v00001000d12342000') = '');
end;

procedure TestProfileRejected;
var
  Info: THwProfileInfo;
  Err: string;
begin
  Err := HwProfileCheck('', Info);
  Check('порожн╕й проф╕ль в╕дхиля╓ться', Err <> '', 'прийнято');

  Err := HwProfileCheck('не json', Info);
  Check('см╕ття в╕дхиля╓ться', Err <> '', 'прийнято');

  Err := HwProfileCheck('[]', Info);
  Check('масив не ╓ проф╕лем', Err <> '', 'прийнято');

  Err := HwProfileCheck('{}', Info);
  Check('порожн╕й об''╓кт в╕дхиля╓ться', Err <> '', 'прийнято');
end;


procedure TestProfileMatches;
var
  Info: THwProfileInfo;
  Mods: THwTextArray;
  Ids: THwTextArray;
begin
  { Без жодного PCI-╕дентиф╕катора проф╕ль не може зб╕гтися н╕ з чим. }
  FillChar(Info, SizeOf(Info), 0);
  SetLength(Mods, 1);
  Mods[0] := 'pci:v00008086d000015B8sv00000000sd00000000bc02sc00i00';
  Check('проф╕ль без PCI-╕дентиф╕катор╕в не зб╕га╓ться',
    not HwProfileMatches(Info, Mods));

  { MatchAny: досить одного зб╕гу. }
  SetLength(Ids, 2);
  Ids[0] := '8086:15b8';
  Ids[1] := '10de:1c03';
  Info.PciIds := Ids;
  Info.MatchAny := True;
  Check('any: перший ╕з двох зб╕га╓ться', HwProfileMatches(Info, Mods));

  SetLength(Ids, 1);
  Ids[0] := '10de:1c03';
  Info.PciIds := Ids;
  Info.MatchAny := True;
  Check('any: жоден не зб╕га╓ться', not HwProfileMatches(Info, Mods));

  { MatchAll: мусять зб╕гтися вс╕. }
  SetLength(Ids, 2);
  Ids[0] := '8086:15b8';
  Ids[1] := '10de:1c03';
  Info.PciIds := Ids;
  Info.MatchAny := False;
  Check('all: не вс╕ зб╕глися', not HwProfileMatches(Info, Mods));

  SetLength(Ids, 1);
  Ids[0] := '8086:15b8';
  Info.PciIds := Ids;
  Info.MatchAny := False;
  Check('all: ╓диний зб╕га╓ться', HwProfileMatches(Info, Mods));

  { Порожн╕й список пристро╖в не ма╓ давати зб╕г нав╕ть для all. }
  Mods := nil;
  Check('без пристро╖в зб╕гу нема╓', not HwProfileMatches(Info, Mods));
end;


procedure TestEvaluateDisks;
var
  Info: THwProfileInfo;
  Snap: THwSnapshot;
begin
  { Без target_disk проф╕ль не каже, який диск оч╕ку╓ться - диски
    лишаються неоц╕неними, а не "не зб╕гаються". }
  FillChar(Info, SizeOf(Info), 0);
  FillChar(Snap, SizeOf(Snap), 0);
  SetLength(Snap.Disks, 1);
  Snap.Disks[0].Model := 'Samsung SSD 860';
  Snap.Disks[0].SizeBytes := 500107862016;
  HwProfileEvaluateDisks(Info, Snap);
  Check('без target_disk диск не оц╕нено', not Snap.Disks[0].IdentityEvaluated);
  Check('без target_disk зб╕гу нема╓', not Snap.Disks[0].IdentityMatched);

  { З target_disk ╕ точним зб╕гом. }
  Info.HasTargetDisk := True;
  Info.DiskModel := 'samsung ssd 860';
  Info.DiskSize := 500107862016;
  HwProfileEvaluateDisks(Info, Snap);
  Check('з target_disk диск оц╕нено', Snap.Disks[0].IdentityEvaluated);
  Check('модель без урахування рег╕стру зб╕га╓ться',
    Snap.Disks[0].IdentityMatched);

  { Крайн╕ проб╕ли не мають ламати зб╕г. }
  Snap.Disks[0].Model := '  Samsung SSD 860  ';
  HwProfileEvaluateDisks(Info, Snap);
  Check('крайн╕ проб╕ли не заважають', Snap.Disks[0].IdentityMatched);

  { ╤нший розм╕р - не той диск. }
  Snap.Disks[0].SizeBytes := 1000204886016;
  HwProfileEvaluateDisks(Info, Snap);
  Check('╕нший розм╕р не зб╕га╓ться', not Snap.Disks[0].IdentityMatched);
  Check('але оц╕нка все одно була', Snap.Disks[0].IdentityEvaluated);

  { Зн╕мний диск не зб╕га╓ться н╕коли, нав╕ть якщо модель ╕ розм╕р т╕ сам╕. }
  Snap.Disks[0].SizeBytes := 500107862016;
  Snap.Disks[0].Removable := True;
  HwProfileEvaluateDisks(Info, Snap);
  Check('зн╕мний диск не зб╕га╓ться', not Snap.Disks[0].IdentityMatched);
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
    WriteLn('usage: vy_hw_profile_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_hw_profile: самотест');
  TestPciIdValid;
  TestPciIdRejected;
  TestProfileRejected;
  TestProfileMatches;
  TestEvaluateDisks;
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
