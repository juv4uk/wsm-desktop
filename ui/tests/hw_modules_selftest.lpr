{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самотест зіставлення modalias з modules.alias.
  Перевіряє порожні й обірвані рядки, некоректні та кінцеві шаблони,
  повтори modalias, нормалізацію назв модулів і modules.builtin.
  Усі вхідні дані синтетичні й залишаються в пам'яті.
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
  Base: string;
  AliasText: string;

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

begin
  SetLength(One, 1);
  One[0] := DiskModalias;

  SetLength(Duplicated, 2);
  Duplicated[0] := DiskModalias;
  Duplicated[1] := DiskModalias;

  WriteLn('== Межі modules.alias ==');

  Found := HwModulesFor(One, '', '');
  Check('порожній modules.alias дає порожній список', Length(Found) = 0);

  { Перший рядок обірваний: модуля після шаблону немає.
    Наступний повний рядок має бути прочитаний незалежно. }
  AliasText :=
    'alias pci:v0000' + #10 +
    'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check('обірваний рядок пропускається, наступний читається',
    IsSingleModule(Found, 'nvme_core'));

  WriteLn('== Шаблони modalias ==');

  Check('незакритий шаблон [ не збігається',
    not HwFnMatch('pci:[', DiskModalias));
  Check('клас символів [0-9] зіставляє цифру',
    HwFnMatch('pci:v0000[0-9]*', DiskModalias));
  Check('заперечений клас [!0-7] зіставляє 8',
    HwFnMatch('pci:v0000[!0-7]*', DiskModalias));
  Check('кінцева * зіставляє решту modalias',
    HwFnMatch('pci:v0000*', DiskModalias));

  WriteLn('== HwInitrdWanted ==');

  { Порожній модалиас не має вимагати initrd. }
  Check('порожній модалиас не потребує initrd', not HwInitrdWanted(''));
  { Рішення мусить бути детермінованим: той самий вхід — той самий результат. }
  Check('рішення про initrd детерміноване',
    HwInitrdWanted(DiskModalias) = HwInitrdWanted(DiskModalias));

  AliasText := 'alias pci:[ nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check('незакритий [ у modules.alias не породжує модуль',
    Length(Found) = 0);

  AliasText := 'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check('кінцева * у modules.alias знаходить модуль',
    IsSingleModule(Found, 'nvme_core'));

  WriteLn('== Повтори й назви модулів ==');

  Found := HwModulesFor(Duplicated, AliasText, '');
  Check('повторений modalias не дублює модуль',
    IsSingleModule(Found, 'nvme_core'));

  AliasText :=
    'alias pci:v0000* nvme-core' + #10 +
    'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, '');
  Check('повторені записи alias не дублюють модуль',
    IsSingleModule(Found, 'nvme_core'));

  AliasText := 'alias pci:v0000* nvme-core' + #10;
  Found := HwModulesFor(One, AliasText, 'kernel/drivers/nvme/nvme-core.ko' + #10);
  Check('вбудований модуль із дефісом виключається',
    Length(Found) = 0);

  WriteLn('== HwBootMode ==');

  { Три стани за трьома деревами. Корінь тимчасовий, щоб не залежати
    від машини, на якій іде тест. }
  Base := GetTempDir(False) + 'hwboot-' + IntToStr(Random(1000000));
  ForceDirectories(Base + '/sys/firmware/efi');
  Check('є efi — uefi', HwBootMode(Base) = 'uefi', HwBootMode(Base));

  RemoveDir(Base + '/sys/firmware/efi');
  Check('є firmware без efi — bios', HwBootMode(Base) = 'bios', HwBootMode(Base));

  RemoveDir(Base + '/sys/firmware');
  RemoveDir(Base + '/sys');
  Check('немає нічого — unknown', HwBootMode(Base) = 'unknown', HwBootMode(Base));
  Check('неіснуючий корінь — unknown',
    HwBootMode(Base + '/немає') = 'unknown', HwBootMode(Base + '/немає'));

  RemoveDir(Base);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('HW_MODULES_SELFTEST_OK');
end.
