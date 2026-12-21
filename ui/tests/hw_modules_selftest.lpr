{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самотест зіставлення modalias з modules.alias.
  Перевіряє порожні й обірвані рядки, некоректні та кінцеві шаблони,
  повтори modalias, нормалізацію назв модулів і modules.builtin.
  Усі вхідні дані синтетичні й залишаються в пам'яті.
}
program hw_modules_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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

{ Видаляє теку з усім вмістом: залишок від попереднього прогону робив
  перевірку «без бази модулів» хибною. }
procedure RmTree(const Dir: string);
var
  SR: TSearchRec;
  Path: string;
begin
  if FindFirst(Dir + PathDelim + '*', faAnyFile, SR) = 0 then
  begin
    try
      repeat
        if (SR.Name <> '.') and (SR.Name <> '..') then
        begin
          Path := Dir + PathDelim + SR.Name;
          if (SR.Attr and faDirectory) <> 0 then
            RmTree(Path)
          else
            DeleteFile(Path);
        end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  end;
  RemoveDir(Dir);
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
  { Рішення мусить бути детермінованим: той самий вхід - той самий результат. }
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
  Check('є efi - uefi', HwBootMode(Base) = 'uefi');

  RemoveDir(Base + '/sys/firmware/efi');
  Check('є firmware без efi - bios', HwBootMode(Base) = 'bios');

  RemoveDir(Base + '/sys/firmware');
  RemoveDir(Base + '/sys');
  Check('немає нічого - unknown', HwBootMode(Base) = 'unknown');
  Check('неіснуючий корінь - unknown',
    HwBootMode(Base + '/немає') = 'unknown');

  RemoveDir(Base);

  WriteLn('== HwBuildScheme ==');

  { Ціле дерево: база модулів, один пристрій PCI і ознака EFI.
    Без бази модулів функція мусить відмовити з причиною, а не
    повернути порожній текст. }
  { Тека мусить бути чистою: Random без Randomize дає той самий номер
    щоразу, тож залишок від попереднього прогону робив «без бази модулів»
    хибним. }
  SchemeBase := GetTempDir(False) + 'hwscheme-' + IntToStr(Random(1000000));
  if DirectoryExists(SchemeBase) then
    RmTree(SchemeBase);
  SchemeOk := HwBuildScheme(SchemeBase, SchemeText, SchemeErr);
  Check('без бази модулів відмова', not SchemeOk);
  Check('відмова має причину', SchemeErr <> '');

  ForceDirectories(SchemeBase + '/lib/modules/6.18');
  { Клас bc01 це накопичувач: саме такі пристрої HwInitrdWanted вважає
    потрібними в initrd. Мережева карта (bc02) туди не потрапляє за
    задумом, тож брати її для перевірки було б неправильно. }
  WriteFileText(SchemeBase + '/lib/modules/6.18/modules.alias',
    'alias pci:v00008086d0000A102* ahci' + #10);
  WriteFileText(SchemeBase + '/lib/modules/6.18/modules.builtin', '');
  ForceDirectories(SchemeBase + '/sys/bus/pci/devices/0000:00:1f.2');
  WriteFileText(SchemeBase + '/sys/bus/pci/devices/0000:00:1f.2/modalias',
    'pci:v00008086d0000A102sv00001028sd00000780bc01sc06i01');
  ForceDirectories(SchemeBase + '/sys/firmware/efi');

  SchemeOk := HwBuildScheme(SchemeBase, SchemeText, SchemeErr);
  Check('з базою модулів будується', SchemeOk);
  Check('помилки немає', SchemeErr = '');
  Check('модуль накопичувача потрапив у текст', Pos('ahci', SchemeText) > 0);
  Check('режим завантаження uefi у тексті', Pos('uefi', SchemeText) > 0);
  Check('текст не порожній', Length(SchemeText) > 0);

  { Відбиток заліза: FNV-1a 64 від ВПОРЯДКОВАНИХ унікальних модалиасів.
    Не перевірявся ніде, хоч від нього залежить, чи вважатиме система
    залізо тим самим після перезавантаження. }
  WriteLn('== Відбиток заліза ==');
  SetLength(FpA, 0);
  Check('порожній список дає зсув FNV-1a',
        HwFingerprint(FpA) = 'cbf29ce484222325');
  SetLength(FpA, 3); FpA[0] := 'a'; FpA[1] := 'b'; FpA[2] := 'c';
  SetLength(FpB, 3); FpB[0] := 'c'; FpB[1] := 'b'; FpB[2] := 'a';
  Check('порядок не важливий', HwFingerprint(FpA) = HwFingerprint(FpB));
  SetLength(FpB, 3); FpB[0] := 'a'; FpB[1] := 'a'; FpB[2] := 'b';
  SetLength(FpC, 2); FpC[0] := 'a'; FpC[1] := 'b';
  Check('повтори не важливі', HwFingerprint(FpB) = HwFingerprint(FpC));
  SetLength(FpC, 3); FpC[0] := 'a'; FpC[1] := 'b'; FpC[2] := 'd';
  Check('різні набори дають різні відбитки',
        HwFingerprint(FpA) <> HwFingerprint(FpC));
  Check('відбиток - 16 шістнадцяткових знаків',
        Length(HwFingerprint(FpA)) = 16);

  DeleteFile(SchemeBase + '/lib/modules/6.18/modules.alias');
  DeleteFile(SchemeBase + '/lib/modules/6.18/modules.builtin');
  RemoveDir(SchemeBase + '/lib/modules/6.18');
  RemoveDir(SchemeBase + '/lib/modules');
  RemoveDir(SchemeBase + '/lib');
  DeleteFile(SchemeBase + '/sys/bus/pci/devices/0000:00:1f.2/modalias');
  RemoveDir(SchemeBase + '/sys/bus/pci/devices/0000:00:1f.2');
  RemoveDir(SchemeBase + '/sys/bus/pci/devices');
  RemoveDir(SchemeBase + '/sys/bus/pci');
  RemoveDir(SchemeBase + '/sys/bus');
  RemoveDir(SchemeBase + '/sys/firmware/efi');
  RemoveDir(SchemeBase + '/sys/firmware');
  RemoveDir(SchemeBase + '/sys');
  RemoveDir(SchemeBase);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('HW_MODULES_SELFTEST_OK');
end.
