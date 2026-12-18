{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_hw_profile: видобування PCI-╕дентиф╕катора й в╕дмови на хибному вход╕.
  Перев╕ряються лише чист╕ функц╕╖ - файлово╖ системи не торка╓мось.

  Запуск: vy_hw_profile_selftest --selftest }

program vy_hw_profile_selftest;

{$mode objfpc}{$H+}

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
  Check(#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA' '#$CD#$CF#$C4#$C1#$CC#$C9#$C1#$D3'',
    HwPciIdOf('pci:v00008086d000015B8sv00001028sd00000780bc02sc00i00') = '8086:15b8',
    HwPciIdOf('pci:v00008086d000015B8sv00001028sd00000780bc02sc00i00'));
  Check(#$D7#$C5#$D2#$C8#$CE#$A6#$CA' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2' '#$D3#$D4#$C1#$A4' '#$CE#$C9#$D6#$CE#$A6#$CD'',
    HwPciIdOf('pci:v000010DEd00001C03sv00000000sd00000000bc03sc00i00') = '10de:1c03',
    HwPciIdOf('pci:v000010DEd00001C03sv00000000sd00000000bc03sc00i00'));
  Check(#$CD#$A6#$CE#$A6#$CD#$C1#$CC#$D8#$CE#$C1' '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'',
    HwPciIdOf('pci:v00001000d00002000') = '1000:2000',
    HwPciIdOf('pci:v00001000d00002000'));
end;

procedure TestPciIdRejected;
begin
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', HwPciIdOf('') = '');
  Check(#$CE#$C5' PCI', HwPciIdOf('usb:v1D6Bp0002') = '');
  Check(#$A6#$CE#$DB#$C1' '#$DB#$C9#$CE#$C1'', HwPciIdOf('acpi:PNP0C0A') = '');
  Check(#$CB#$CF#$D2#$CF#$D4#$CB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB'', HwPciIdOf('pci:v00001000') = '');
  Check(#$C2#$C5#$DA' v '#$CE#$C1' 5-'#$CA' '#$D0#$CF#$DA#$C9#$C3#$A6#$A7'', HwPciIdOf('pci:x00001000d00002000') = '');
  Check(#$C2#$C5#$DA' d '#$CE#$C1' 14-'#$CA' '#$D0#$CF#$DA#$C9#$C3#$A6#$A7'', HwPciIdOf('pci:v00001000x00002000') = '');
  Check(#$CE#$C5' hex '#$D5' '#$D7#$C5#$CE#$C4#$CF#$D2#$A6'', HwPciIdOf('pci:vZZZZZZZZd00002000') = '');
  Check(#$CE#$C5' hex '#$D5' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$A7'', HwPciIdOf('pci:v00001000dZZZZZZZZ') = '');
  { Ядро пише 8 цифр, але старш╕ чотири мусять бути нулями. }
  Check(#$CE#$C5#$CE#$D5#$CC#$D8#$CF#$D7#$A6' '#$D3#$D4#$C1#$D2#$DB#$A6' '#$C3#$C9#$C6#$D2#$C9' '#$D7#$C5#$CE#$C4#$CF#$D2#$C1'', HwPciIdOf('pci:v12341000d00002000') = '');
  Check(#$CE#$C5#$CE#$D5#$CC#$D8#$CF#$D7#$A6' '#$D3#$D4#$C1#$D2#$DB#$A6' '#$C3#$C9#$C6#$D2#$C9' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0'', HwPciIdOf('pci:v00001000d12342000') = '');
end;

procedure TestProfileRejected;
var
  Info: THwProfileInfo;
  Err: string;
begin
  Err := HwProfileCheck('', Info);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Err <> '', #$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'');

  Err := HwProfileCheck(#$CE#$C5' json', Info);
  Check(#$D3#$CD#$A6#$D4#$D4#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Err <> '', #$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'');

  Err := HwProfileCheck('[]', Info);
  Check(#$CD#$C1#$D3#$C9#$D7' '#$CE#$C5' '#$A4' '#$D0#$D2#$CF#$C6#$A6#$CC#$C5#$CD'', Err <> '', #$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'');

  Err := HwProfileCheck('{}', Info);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CF#$C2''''#$A4#$CB#$D4' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Err <> '', #$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'');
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
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$C2#$C5#$DA' PCI-'#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$A6#$D7' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'',
    not HwProfileMatches(Info, Mods));

  { MatchAny: досить одного зб╕гу. }
  SetLength(Ids, 2);
  Ids[0] := '8086:15b8';
  Ids[1] := '10de:1c03';
  Info.PciIds := Ids;
  Info.MatchAny := True;
  Check('any: '#$D0#$C5#$D2#$DB#$C9#$CA' '#$A6#$DA' '#$C4#$D7#$CF#$C8' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'', HwProfileMatches(Info, Mods));

  SetLength(Ids, 1);
  Ids[0] := '10de:1c03';
  Info.PciIds := Ids;
  Info.MatchAny := True;
  Check('any: '#$D6#$CF#$C4#$C5#$CE' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'', not HwProfileMatches(Info, Mods));

  { MatchAll: мусять зб╕гтися вс╕. }
  SetLength(Ids, 2);
  Ids[0] := '8086:15b8';
  Ids[1] := '10de:1c03';
  Info.PciIds := Ids;
  Info.MatchAny := False;
  Check('all: '#$CE#$C5' '#$D7#$D3#$A6' '#$DA#$C2#$A6#$C7#$CC#$C9#$D3#$D1'', not HwProfileMatches(Info, Mods));

  SetLength(Ids, 1);
  Ids[0] := '8086:15b8';
  Info.PciIds := Ids;
  Info.MatchAny := False;
  Check('all: '#$A4#$C4#$C9#$CE#$C9#$CA' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'', HwProfileMatches(Info, Mods));

  { Порожн╕й список пристро╖в не ма╓ давати зб╕г нав╕ть для all. }
  Mods := nil;
  Check(#$C2#$C5#$DA' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$A7#$D7' '#$DA#$C2#$A6#$C7#$D5' '#$CE#$C5#$CD#$C1#$A4'', not HwProfileMatches(Info, Mods));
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
  Check(#$C2#$C5#$DA' target_disk '#$C4#$C9#$D3#$CB' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'', not Snap.Disks[0].IdentityEvaluated);
  Check(#$C2#$C5#$DA' target_disk '#$DA#$C2#$A6#$C7#$D5' '#$CE#$C5#$CD#$C1#$A4'', not Snap.Disks[0].IdentityMatched);

  { З target_disk ╕ точним зб╕гом. }
  Info.HasTargetDisk := True;
  Info.DiskModel := 'samsung ssd 860';
  Info.DiskSize := 500107862016;
  HwProfileEvaluateDisks(Info, Snap);
  Check(#$DA' target_disk '#$C4#$C9#$D3#$CB' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'', Snap.Disks[0].IdentityEvaluated);
  Check(#$CD#$CF#$C4#$C5#$CC#$D8' '#$C2#$C5#$DA' '#$D5#$D2#$C1#$C8#$D5#$D7#$C1#$CE#$CE#$D1' '#$D2#$C5#$C7#$A6#$D3#$D4#$D2#$D5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'',
    Snap.Disks[0].IdentityMatched);

  { Крайн╕ проб╕ли не мають ламати зб╕г. }
  Snap.Disks[0].Model := '  Samsung SSD 860  ';
  HwProfileEvaluateDisks(Info, Snap);
  Check(#$CB#$D2#$C1#$CA#$CE#$A6' '#$D0#$D2#$CF#$C2#$A6#$CC#$C9' '#$CE#$C5' '#$DA#$C1#$D7#$C1#$D6#$C1#$C0#$D4#$D8'', Snap.Disks[0].IdentityMatched);

  { ╤нший розм╕р - не той диск. }
  Snap.Disks[0].SizeBytes := 1000204886016;
  HwProfileEvaluateDisks(Info, Snap);
  Check(#$A6#$CE#$DB#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'', not Snap.Disks[0].IdentityMatched);
  Check(#$C1#$CC#$C5' '#$CF#$C3#$A6#$CE#$CB#$C1' '#$D7#$D3#$C5' '#$CF#$C4#$CE#$CF' '#$C2#$D5#$CC#$C1'', Snap.Disks[0].IdentityEvaluated);

  { Зн╕мний диск не зб╕га╓ться н╕коли, нав╕ть якщо модель ╕ розм╕р т╕ сам╕. }
  Snap.Disks[0].SizeBytes := 500107862016;
  Snap.Disks[0].Removable := True;
  HwProfileEvaluateDisks(Info, Snap);
  Check(#$DA#$CE#$A6#$CD#$CE#$C9#$CA' '#$C4#$C9#$D3#$CB' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'', not Snap.Disks[0].IdentityMatched);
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
    WriteLn('usage: vy_hw_profile_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_hw_profile: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4'');
  TestPciIdValid;
  TestPciIdRejected;
  TestProfileRejected;
  TestProfileMatches;
  TestEvaluateDisks;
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
