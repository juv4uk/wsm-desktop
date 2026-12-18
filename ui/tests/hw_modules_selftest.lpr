{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самотест з╕ставлення modalias з modules.alias.
  Перев╕ря╓ порожн╕ й об╕рван╕ рядки, некоректн╕ та к╕нцев╕ шаблони,
  повтори modalias, нормал╕зац╕ю назв модул╕в ╕ modules.builtin.
  Ус╕ вх╕дн╕ дан╕ синтетичн╕ й залишаються в пам'ят╕.
}
program hw_modules_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_hw_modules;

const
  DiskModalias =
    'pci:v00008086d00001234sv00000000sd00000000bc01sc06i01';

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;
  One: THwModList;
  Duplicated: THwModList;
  Found: THwModList;
  Base, SchemeBase, SchemeText, SchemeErr: string;
  SchemeOk: Boolean;
  AliasText: string;
  FpA, FpB, FpC: THwModList;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

function IsSingleModule(const Modules: THwModList;
  const Expected: string): Boolean;
begin
  Result := Length(Modules) = 1;
  if Result then
    Result := Modules[0] = Expected;
end;

procedure WriteFileText(const Path, Text: string);
var
  F: Text;
begin
  Assign(F, Path);
  Rewrite(F);
  Write(F, Text);
  Close(F);
end;

begin
  SetLength(One, 1);
  One[0] := DiskModalias;

  SetLength(Duplicated, 2);
  Duplicated[0] := DiskModalias;
  Duplicated[1] := DiskModalias;

  WriteLn('== '#$ED#$C5#$D6#$A6' modules.alias ==');

  Found := HwModulesFor(One, '', '');
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' modules.alias '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D3#$D0#$C9#$D3#$CF#$CB'', Length(Found) = 0);

  { Перший рядок об╕рваний: модуля п╕сля шаблону нема╓.
    Наступний повний рядок ма╓ бути прочитаний незалежно. }
  AliasText :=
    'alias pci:v0000' + #10 +
    'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check(#$CF#$C2#$A6#$D2#$D7#$C1#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$D2#$CF#$D0#$D5#$D3#$CB#$C1#$A4#$D4#$D8#$D3#$D1', '#$CE#$C1#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'',
    IsSingleModule(Found, 'nvme_core'));

  WriteLn('== '#$FB#$C1#$C2#$CC#$CF#$CE#$C9' modalias ==');

  Check(#$CE#$C5#$DA#$C1#$CB#$D2#$C9#$D4#$C9#$CA' '#$DB#$C1#$C2#$CC#$CF#$CE' [ '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'',
    not HwFnMatch('pci:[', DiskModalias));
  Check(#$CB#$CC#$C1#$D3' '#$D3#$C9#$CD#$D7#$CF#$CC#$A6#$D7' [0-9] '#$DA#$A6#$D3#$D4#$C1#$D7#$CC#$D1#$A4' '#$C3#$C9#$C6#$D2#$D5'',
    HwFnMatch('pci:v0000[0-9]*', DiskModalias));
  Check(#$DA#$C1#$D0#$C5#$D2#$C5#$DE#$C5#$CE#$C9#$CA' '#$CB#$CC#$C1#$D3' [!0-7] '#$DA#$A6#$D3#$D4#$C1#$D7#$CC#$D1#$A4' 8',
    HwFnMatch('pci:v0000[!0-7]*', DiskModalias));
  Check(#$CB#$A6#$CE#$C3#$C5#$D7#$C1' * '#$DA#$A6#$D3#$D4#$C1#$D7#$CC#$D1#$A4' '#$D2#$C5#$DB#$D4#$D5' modalias',
    HwFnMatch('pci:v0000*', DiskModalias));

  WriteLn('== HwInitrdWanted ==');

  { Порожн╕й модалиас не ма╓ вимагати initrd. }
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CD#$CF#$C4#$C1#$CC#$C9#$C1#$D3' '#$CE#$C5' '#$D0#$CF#$D4#$D2#$C5#$C2#$D5#$A4' initrd', not HwInitrdWanted(''));
  { Р╕шення мусить бути детерм╕нованим: той самий вх╕д - той самий результат. }
  Check(#$D2#$A6#$DB#$C5#$CE#$CE#$D1' '#$D0#$D2#$CF' initrd '#$C4#$C5#$D4#$C5#$D2#$CD#$A6#$CE#$CF#$D7#$C1#$CE#$C5'',
    HwInitrdWanted(DiskModalias) = HwInitrdWanted(DiskModalias));

  AliasText := 'alias pci:[ nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check(#$CE#$C5#$DA#$C1#$CB#$D2#$C9#$D4#$C9#$CA' [ '#$D5' modules.alias '#$CE#$C5' '#$D0#$CF#$D2#$CF#$C4#$D6#$D5#$A4' '#$CD#$CF#$C4#$D5#$CC#$D8'',
    Length(Found) = 0);

  AliasText := 'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check(#$CB#$A6#$CE#$C3#$C5#$D7#$C1' * '#$D5' modules.alias '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$CD#$CF#$C4#$D5#$CC#$D8'',
    IsSingleModule(Found, 'nvme_core'));

  WriteLn('== '#$F0#$CF#$D7#$D4#$CF#$D2#$C9' '#$CA' '#$CE#$C1#$DA#$D7#$C9' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7' ==');

  Found := HwModulesFor(Duplicated, AliasText, '');
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$C5#$CE#$C9#$CA' modalias '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$A4' '#$CD#$CF#$C4#$D5#$CC#$D8'',
    IsSingleModule(Found, 'nvme_core'));

  AliasText :=
    'alias pci:v0000* nvme-core' + #10 +
    'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$C5#$CE#$A6' '#$DA#$C1#$D0#$C9#$D3#$C9' alias '#$CE#$C5' '#$C4#$D5#$C2#$CC#$C0#$C0#$D4#$D8' '#$CD#$CF#$C4#$D5#$CC#$D8'',
    IsSingleModule(Found, 'nvme_core'));

  AliasText := 'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, 'kernel/drivers/nvme/nvme-core.ko' + #10);
  Check(#$D7#$C2#$D5#$C4#$CF#$D7#$C1#$CE#$C9#$CA' '#$CD#$CF#$C4#$D5#$CC#$D8' '#$A6#$DA' '#$C4#$C5#$C6#$A6#$D3#$CF#$CD' '#$D7#$C9#$CB#$CC#$C0#$DE#$C1#$A4#$D4#$D8#$D3#$D1'',
    Length(Found) = 0);

  WriteLn('== HwBootMode ==');

  { Три стани за трьома деревами. Кор╕нь тимчасовий, щоб не залежати
    в╕д машини, на як╕й ╕де тест. }
  Base := GetTempDir(False) + 'hwboot-' + IntToStr(Random(1000000));
  ForceDirectories(Base + '/sys/firmware/efi');
  Check(#$A4' efi - uefi', HwBootMode(Base) = 'uefi');

  RemoveDir(Base + '/sys/firmware/efi');
  Check(#$A4' firmware '#$C2#$C5#$DA' efi - bios', HwBootMode(Base) = 'bios');

  RemoveDir(Base + '/sys/firmware');
  RemoveDir(Base + '/sys');
  Check(#$CE#$C5#$CD#$C1#$A4' '#$CE#$A6#$DE#$CF#$C7#$CF' - unknown', HwBootMode(Base) = 'unknown');
  Check(#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$C9#$CA' '#$CB#$CF#$D2#$A6#$CE#$D8' - unknown',
    HwBootMode(Base + '/'#$CE#$C5#$CD#$C1#$A4'') = 'unknown');

  RemoveDir(Base);

  WriteLn('== HwBuildScheme ==');

  { Ц╕ле дерево: база модул╕в, один пристр╕й PCI ╕ ознака EFI.
    Без бази модул╕в функц╕я мусить в╕дмовити з причиною, а не
    повернути порожн╕й текст. }
  SchemeBase := GetTempDir(False) + 'hwscheme-' + IntToStr(Random(1000000));
  SchemeOk := HwBuildScheme(SchemeBase, SchemeText, SchemeErr);
  Check(#$C2#$C5#$DA' '#$C2#$C1#$DA#$C9' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', not SchemeOk);
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CD#$C1#$A4' '#$D0#$D2#$C9#$DE#$C9#$CE#$D5'', SchemeErr <> '');

  ForceDirectories(SchemeBase + '/lib/modules/6.18');
  { Клас bc01 це накопичувач: саме так╕ пристро╖ HwInitrdWanted вважа╓
    потр╕бними в initrd. Мережева карта (bc02) туди не потрапля╓ за
    задумом, тож брати ╖╖ для перев╕рки було б неправильно. }
  WriteFileText(SchemeBase + '/lib/modules/6.18/modules.alias',
    'alias pci:v00008086d0000A102* ahci' + #10);
  WriteFileText(SchemeBase + '/lib/modules/6.18/modules.builtin', '');
  ForceDirectories(SchemeBase + '/sys/bus/pci/devices/0000:00:1f.2');
  WriteFileText(SchemeBase + '/sys/bus/pci/devices/0000:00:1f.2/modalias',
    'pci:v00008086d0000A102sv00001028sd00000780bc01sc06i01');
  ForceDirectories(SchemeBase + '/sys/firmware/efi');

  SchemeOk := HwBuildScheme(SchemeBase, SchemeText, SchemeErr);
  Check(#$DA' '#$C2#$C1#$DA#$CF#$C0' '#$CD#$CF#$C4#$D5#$CC#$A6#$D7' '#$C2#$D5#$C4#$D5#$A4#$D4#$D8#$D3#$D1'', SchemeOk);
  Check(#$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CE#$C5#$CD#$C1#$A4'', SchemeErr = '');
  Check(#$CD#$CF#$C4#$D5#$CC#$D8' '#$CE#$C1#$CB#$CF#$D0#$C9#$DE#$D5#$D7#$C1#$DE#$C1' '#$D0#$CF#$D4#$D2#$C1#$D0#$C9#$D7' '#$D5' '#$D4#$C5#$CB#$D3#$D4'', Pos('ahci', SchemeText) > 0);
  Check(#$D2#$C5#$D6#$C9#$CD' '#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C5#$CE#$CE#$D1' uefi '#$D5' '#$D4#$C5#$CB#$D3#$D4#$A6'', Pos('uefi', SchemeText) > 0);
  Check(#$D4#$C5#$CB#$D3#$D4' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', Length(SchemeText) > 0);

  { В╕дбиток зал╕за: FNV-1a 64 в╕д ВПОРЯДКОВАНИХ ун╕кальних модалиас╕в.
    Не перев╕рявся н╕де, хоч в╕д нього залежить, чи вважатиме система
    зал╕зо тим самим п╕сля перезавантаження. }
  WriteLn('== '#$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$DA#$C1#$CC#$A6#$DA#$C1' ==');
  SetLength(FpA, 0);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D3#$D0#$C9#$D3#$CF#$CB' '#$C4#$C1#$A4' '#$DA#$D3#$D5#$D7' FNV-1a',
        HwFingerprint(FpA) = 'cbf29ce484222325');
  SetLength(FpA, 3); FpA[0] := 'a'; FpA[1] := 'b'; FpA[2] := 'c';
  SetLength(FpB, 3); FpB[0] := 'c'; FpB[1] := 'b'; FpB[2] := 'a';
  Check(#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$D7#$C1#$D6#$CC#$C9#$D7#$C9#$CA'', HwFingerprint(FpA) = HwFingerprint(FpB));
  SetLength(FpB, 3); FpB[0] := 'a'; FpB[1] := 'a'; FpB[2] := 'b';
  SetLength(FpC, 2); FpC[0] := 'a'; FpC[1] := 'b';
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$C9' '#$CE#$C5' '#$D7#$C1#$D6#$CC#$C9#$D7#$A6'', HwFingerprint(FpB) = HwFingerprint(FpC));
  SetLength(FpC, 3); FpC[0] := 'a'; FpC[1] := 'b'; FpC[2] := 'd';
  Check(#$D2#$A6#$DA#$CE#$A6' '#$CE#$C1#$C2#$CF#$D2#$C9' '#$C4#$C1#$C0#$D4#$D8' '#$D2#$A6#$DA#$CE#$A6' '#$D7#$A6#$C4#$C2#$C9#$D4#$CB#$C9'',
        HwFingerprint(FpA) <> HwFingerprint(FpC));
  Check(#$D7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' - 16 '#$DB#$A6#$D3#$D4#$CE#$C1#$C4#$C3#$D1#$D4#$CB#$CF#$D7#$C9#$C8' '#$DA#$CE#$C1#$CB#$A6#$D7'',
        Length(HwFingerprint(FpA)) = 16);

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn('HW_MODULES_SELFTEST_OK');
end.
