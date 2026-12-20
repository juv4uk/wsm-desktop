{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самотест з╕ставлення modalias з modules.alias.
  Перев╕ря╓ порожн╕ й об╕рван╕ рядки, некоректн╕ та к╕нцев╕ шаблони,
  повтори modalias, нормал╕зац╕ю назв модул╕в ╕ modules.builtin.
  Ус╕ вх╕дн╕ дан╕ синтетичн╕ й залишаються в пам'ят╕.
}
program hw_modules_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  SetLength(One, 1);
  One[0] := DiskModalias;

  SetLength(Duplicated, 2);
  Duplicated[0] := DiskModalias;
  Duplicated[1] := DiskModalias;

  WriteLn('== Меж╕ modules.alias ==');

  Found := HwModulesFor(One, '', '');
  Check('порожн╕й modules.alias да╓ порожн╕й список', Length(Found) = 0);

  { Перший рядок об╕рваний: модуля п╕сля шаблону нема╓.
    Наступний повний рядок ма╓ бути прочитаний незалежно. }
  AliasText :=
    'alias pci:v0000' + #10 +
    'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check('об╕рваний рядок пропуска╓ться, наступний чита╓ться',
    IsSingleModule(Found, 'nvme_core'));

  WriteLn('== Шаблони modalias ==');

  Check('незакритий шаблон [ не зб╕га╓ться',
    not HwFnMatch('pci:[', DiskModalias));
  Check('клас символ╕в [0-9] з╕ставля╓ цифру',
    HwFnMatch('pci:v0000[0-9]*', DiskModalias));
  Check('заперечений клас [!0-7] з╕ставля╓ 8',
    HwFnMatch('pci:v0000[!0-7]*', DiskModalias));
  Check('к╕нцева * з╕ставля╓ решту modalias',
    HwFnMatch('pci:v0000*', DiskModalias));

  WriteLn('== HwInitrdWanted ==');

  { Порожн╕й модалиас не ма╓ вимагати initrd. }
  Check('порожн╕й модалиас не потребу╓ initrd', not HwInitrdWanted(''));
  { Р╕шення мусить бути детерм╕нованим: той самий вх╕д - той самий результат. }
  Check('р╕шення про initrd детерм╕новане',
    HwInitrdWanted(DiskModalias) = HwInitrdWanted(DiskModalias));

  AliasText := 'alias pci:[ nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check('незакритий [ у modules.alias не породжу╓ модуль',
    Length(Found) = 0);

  AliasText := 'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check('к╕нцева * у modules.alias знаходить модуль',
    IsSingleModule(Found, 'nvme_core'));

  WriteLn('== Повтори й назви модул╕в ==');

  Found := HwModulesFor(Duplicated, AliasText, '');
  Check('повторений modalias не дублю╓ модуль',
    IsSingleModule(Found, 'nvme_core'));

  AliasText :=
    'alias pci:v0000* nvme-core' + #10 +
    'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check('повторен╕ записи alias не дублюють модуль',
    IsSingleModule(Found, 'nvme_core'));

  AliasText := 'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, 'kernel/drivers/nvme/nvme-core.ko' + #10);
  Check('вбудований модуль ╕з деф╕сом виключа╓ться',
    Length(Found) = 0);

  WriteLn('== HwBootMode ==');

  { Три стани за трьома деревами. Кор╕нь тимчасовий, щоб не залежати
    в╕д машини, на як╕й ╕де тест. }
  Base := GetTempDir(False) + 'hwboot-' + IntToStr(Random(1000000));
  ForceDirectories(Base + '/sys/firmware/efi');
  Check('╓ efi - uefi', HwBootMode(Base) = 'uefi');

  RemoveDir(Base + '/sys/firmware/efi');
  Check('╓ firmware без efi - bios', HwBootMode(Base) = 'bios');

  RemoveDir(Base + '/sys/firmware');
  RemoveDir(Base + '/sys');
  Check('нема╓ н╕чого - unknown', HwBootMode(Base) = 'unknown');
  Check('не╕снуючий кор╕нь - unknown',
    HwBootMode(Base + '/нема╓') = 'unknown');

  RemoveDir(Base);

  WriteLn('== HwBuildScheme ==');

  { Ц╕ле дерево: база модул╕в, один пристр╕й PCI ╕ ознака EFI.
    Без бази модул╕в функц╕я мусить в╕дмовити з причиною, а не
    повернути порожн╕й текст. }
  SchemeBase := GetTempDir(False) + 'hwscheme-' + IntToStr(Random(1000000));
  SchemeOk := HwBuildScheme(SchemeBase, SchemeText, SchemeErr);
  Check('без бази модул╕в в╕дмова', not SchemeOk);
  Check('в╕дмова ма╓ причину', SchemeErr <> '');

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
  Check('з базою модул╕в буду╓ться', SchemeOk);
  Check('помилки нема╓', SchemeErr = '');
  Check('модуль накопичувача потрапив у текст', Pos('ahci', SchemeText) > 0);
  Check('режим завантаження uefi у текст╕', Pos('uefi', SchemeText) > 0);
  Check('текст не порожн╕й', Length(SchemeText) > 0);

  { В╕дбиток зал╕за: FNV-1a 64 в╕д ВПОРЯДКОВАНИХ ун╕кальних модалиас╕в.
    Не перев╕рявся н╕де, хоч в╕д нього залежить, чи вважатиме система
    зал╕зо тим самим п╕сля перезавантаження. }
  WriteLn('== В╕дбиток зал╕за ==');
  SetLength(FpA, 0);
  Check('порожн╕й список да╓ зсув FNV-1a',
        HwFingerprint(FpA) = 'cbf29ce484222325');
  SetLength(FpA, 3); FpA[0] := 'a'; FpA[1] := 'b'; FpA[2] := 'c';
  SetLength(FpB, 3); FpB[0] := 'c'; FpB[1] := 'b'; FpB[2] := 'a';
  Check('порядок не важливий', HwFingerprint(FpA) = HwFingerprint(FpB));
  SetLength(FpB, 3); FpB[0] := 'a'; FpB[1] := 'a'; FpB[2] := 'b';
  SetLength(FpC, 2); FpC[0] := 'a'; FpC[1] := 'b';
  Check('повтори не важлив╕', HwFingerprint(FpB) = HwFingerprint(FpC));
  SetLength(FpC, 3); FpC[0] := 'a'; FpC[1] := 'b'; FpC[2] := 'd';
  Check('р╕зн╕ набори дають р╕зн╕ в╕дбитки',
        HwFingerprint(FpA) <> HwFingerprint(FpC));
  Check('в╕дбиток - 16 ш╕стнадцяткових знак╕в',
        Length(HwFingerprint(FpA)) = 16);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('HW_MODULES_SELFTEST_OK');
end.
