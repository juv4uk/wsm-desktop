{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Декларація системи Базара (bazar/system.wsm) — ADR 0049, етап 1.

  Декларація — це намір («що має стояти»), а не знімок інвентарю
  (system.manifest, ADR 0036, «що стоїть»). Формат той самий, що в
  маніфесті: UTF-8, LF, рядки ключ=значення, рядок із '#' — коментар.

  Канонічний порядок ключів (інакший відхиляється):
    declaration=1
    system.name=<назва>
    system.cpu-level=v1..v4
    package-count=N
    package.1=... package.N=...        (по порядку, без дір)
    source.N=<тека>                    (рецепт: на кожен пакет)
    project.N=<файл>                   (рецепт: на кожен пакет)
    compiler.N=fpc|kistochka           (необов'язково; усталено fpc)
    target.N=linux|uefi                (необов'язково; усталено linux,
                                        uefi — лише з kistochka)
    define.N=<символи через кому>      (необов'язково; по пакетах)
    service-count=K                    (необов'язково)
    service.1=... service.K=...        (необов'язково, по порядку)
    setting.<ключ>=<значення>          (необов'язково, порядок вільний)
    hardware.cpu-level=v1..v4          (необов'язково; одне з двох із system.cpu-level)
    hardware.screen=<ширина>x<висота>  (необов'язково)
    hardware.memory-mib=<МіБ>          (необов'язково)
    hardware.board=<ідентифікатор>     (необов'язково)
    device.N=pci:<ven>:<dev>           (необов'язково, по порядку, разом із driver.N)
    driver.N=<пакет>                   (необов'язково, по порядку, разом із device.N)
    boot.loader=<файл>
    boot.kernel=<файл>
    interface.desktop=<ім'я>           (необов'язково, ADR 0050, п.4)
    interface.app.N=<ім'я>             (необов'язково, по порядку)
    interface.action.N=<ім'я дії>      (необов'язково, по порядку)
    interface.theme=<ім'я>
    interface.language=<код>

  Модуль лише читає й пише текст: не звертається до Комори, не збирає
  пакетів, не перемикає поколінь. Перевірка package ID спирається на
  CardPackageIdValid із ui/src/vy_card.pas — ту саму, що в маніфесті.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_system_decl;

interface

uses
  bazar_system_manifest;

type
  TSystemStringArray = array of string;

  { Розібрана декларація системи.
    SettingKeys зберігає ключі БЕЗ префікса 'setting.' (наприклад,
    'theme.name'); серіалізатор префікс додає назад. }
  TSystemDecl = record
    Name: string;
    CpuLevel: Byte;
    PackageIds: TSystemPackageIds;
    { Рецепт збірки з джерел: source.N, project.N, compiler.N і target.N.
      target.N=linux|uefi; uefi наразі дозволено лише для Кісточки.
      Compiler/target можуть бути відсутні: усталені fpc/linux. }
    SourceDirs: TSystemStringArray;
    ProjectFiles: TSystemStringArray;
    Compilers: TSystemStringArray;
    CodeTargets: TSystemStringArray;
    { Необов'язкові Pascal compile defines для пакета N. Кожен елемент —
      канонічний CSV ідентифікаторів; порожній елемент означає без -d. }
    BuildDefines: TSystemStringArray;
    Services: TSystemStringArray;
    SettingKeys: TSystemStringArray;
    SettingValues: TSystemStringArray;
    { Залізо (ADR 0050): намір, а не факти машини. Порожнє поле = «як є».
      CpuLevelInHardware каже, яким із двох ключів оголошено рівень
      (system.cpu-level чи hardware.cpu-level) — щоб запис читався назад
      байт-у-байт. HwDevices і HwDrivers завжди однієї довжини: device.N
      без driver.N і навпаки — відмова. }
    CpuLevelInHardware: Boolean;
    HwScreen: string;
    HwMemoryMib: LongInt;
    HwBoard: string;
    HwDevices: TSystemStringArray;
    HwDrivers: TSystemStringArray;
    BootLoader: string;
    BootKernel: string;
    { Інтерфейс (ADR 0050, п.4): ядро — це інтерфейс, тож Базар курує й
      ним декларативно. Усі поля необов'язкові: порожньо - як було. }
    InterfaceDesktop: string;
    InterfaceApps: TSystemStringArray;
    InterfaceActions: TSystemStringArray;
    InterfaceTheme: string;
    InterfaceLanguage: string;
  end;

{ Розібрати текст декларації. Усі правила формату перевіряються тут:
  перший ключ declaration=1, лише відомі ключі, без повторів, канонічний
  порядок, package-count = кількості package.N, допустимі й унікальні
  package ID, system.cpu-level v1..v4, непорожні system.name, boot.loader,
  boot.kernel і значення setting.*, без керівних символів, до 1 MiB. }
function BazarSystemDeclParse(const Text: string; var Decl: TSystemDecl;
  var ErrorText: string): Boolean;

{ Залізо декларації як блок покоління (ADR 0050): TSystemDecl → TSystemHw.
  False, коли декларація не оголошує жодного поля заліза (тоді й у маніфесті
  блоку hw.* немає — старі маніфести лишаються байт-у-байт тими самими). }
function BazarSystemHwFromDecl(const Decl: TSystemDecl;
  var Hw: TSystemHw): Boolean;

{ Записати декларацію канонічним текстом (UTF-8, LF, без коментарів).
  Ті самі правила, що й у читанні; результат читається назад без втрат. }
function BazarSystemDeclSerialize(const Decl: TSystemDecl;
  var Text, ErrorText: string): Boolean;

implementation

uses
  SysUtils, vy_card, vy_package_id, bazar_system_hwfmt;

const
  DeclFormatVersion = '1';
  DeclMaxBytes = 1024 * 1024;
  DeclMaxPackages = 4096;
  DeclMaxServices = 4096;
  DeclMaxSettings = 4096;
  DeclMaxDevices = 256;
  DeclMaxInterface = 1024;

  { Ранги канонічного порядку: менший ранг мусить іти раніше. }
  KindDeclaration = 0;
  KindSystemName = 1;
  KindCpuLevel = 2;
  KindPackageCount = 3;
  KindPackage = 4;
  KindSource = 5;
  KindProject = 6;
  KindCompiler = 7;
  KindTarget = 8;
  KindDefine = 9;
  KindServiceCount = 10;
  KindService = 11;
  KindSetting = 12;
  KindHwCpuLevel = 13;
  KindHwScreen = 14;
  KindHwMemory = 15;
  KindHwBoard = 16;
  KindHwDevice = 17;
  KindHwDriver = 18;
  KindBootLoader = 19;
  KindBootKernel = 20;
  KindInterfaceDesktop = 21;
  KindInterfaceApp = 22;
  KindInterfaceAction = 23;
  KindInterfaceTheme = 24;
  KindInterfaceLanguage = 25;
  KindUnknown = -1;

function NextLine(const Text: string; var Position: SizeInt;
  var Line: string): Boolean;
var
  Stop: SizeInt;
begin
  NextLine := False;
  Line := '';
  if Position > Length(Text) then
    Exit;
  Stop := Position;
  while (Stop <= Length(Text)) and (Text[Stop] <> #10) do
    Inc(Stop);
  Line := Copy(Text, Position, Stop - Position);
  if (Line <> '') and (Line[Length(Line)] = #13) then
    Delete(Line, Length(Line), 1);
  Position := Stop + 1;
  NextLine := True;
end;

function HasControl(const Value: string): Boolean;
var
  I: SizeInt;
begin
  HasControl := False;
  for I := 1 to Length(Value) do
    if (Ord(Value[I]) < 32) or (Ord(Value[I]) = 127) then
      Exit(True);
end;

{ Ключі: малі латинські літери, цифри, '.', '-' (system.cpu-level). }
function IsDeclKeyChar(C: Char): Boolean;
begin
  IsDeclKeyChar := (C in ['a'..'z', '0'..'9', '.', '-']);
end;

function IsDeclValueChar(C: Char): Boolean;
begin
  IsDeclValueChar := (Ord(C) >= 32) and (Ord(C) <> 127) and (C <> '=');
end;

{ Ім'я служби: без пробілів і керівних символів, як у 'shepherd'. }
function IsServiceNameChar(C: Char): Boolean;
begin
  IsServiceNameChar := (C in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '-']);
end;

{ Ім'я в interface.*: те саме, плюс ':' і '/' - дія часто має вигляд
  'vy_settings:clock' або 'pkg/driver'. }
function IsInterfaceNameChar(C: Char): Boolean;
begin
  IsInterfaceNameChar := (C in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '-', ':',
    '/']);
end;

function IndexOfString(const Value: string;
  const Items: TSystemStringArray): LongInt;
var
  I: LongInt;
begin
  for I := 0 to Length(Items) - 1 do
    if Items[I] = Value then
      Exit(I);
  IndexOfString := -1;
end;

{ Канонічне додатне ціле без ведучого нуля. }
function ParseSmallPositive(const Value: string; Maximum: LongInt;
  var Number: LongInt): Boolean;
var
  I: SizeInt;
  Accum: QWord;
  Digit: QWord;
begin
  ParseSmallPositive := False;
  Number := 0;
  if (Value = '') or (Length(Value) > 9) then
    Exit;
  if (Length(Value) > 1) and (Value[1] = '0') then
    Exit;
  Accum := 0;
  for I := 1 to Length(Value) do
  begin
    if not (Value[I] in ['0'..'9']) then
      Exit;
    Digit := QWord(Ord(Value[I]) - Ord('0'));
    Accum := Accum * 10 + Digit;
  end;
  if (Accum = 0) or (Accum > QWord(Maximum)) then
    Exit;
  Number := LongInt(Accum);
  ParseSmallPositive := True;
end;

{ Лише Pascal-ідентифікатори, не shell flags чи довільні параметри.
  Формат define.N=NAME[,NAME...] обмежений 16 унікальними символами. }
function BuildDefineListValid(const Value: string): Boolean;
var
  StartAt, StopAt, I, J, Count: LongInt;
  Symbol: string;
  Seen: array[0..15] of string;
begin
  BuildDefineListValid := False;
  if (Value = '') or (Length(Value) > 1024) then
    Exit;
  StartAt := 1;
  Count := 0;
  while StartAt <= Length(Value) do
  begin
    StopAt := StartAt;
    while (StopAt <= Length(Value)) and (Value[StopAt] <> ',') do
      Inc(StopAt);
    Symbol := Copy(Value, StartAt, StopAt - StartAt);
    if (Symbol = '') or (Length(Symbol) > 63) or (Count >= 16) then
      Exit;
    { Цілісність CPU/ABI/OS evidence не можна підмінити -d. Дозволені лише
      власні application/policy symbols Вишні. }
    if (Length(Symbol) < 5) or
       (UpperCase(Copy(Symbol, 1, 4)) <> 'WSM_') then
      Exit;
    { Власний namespace не дає підробляти target evidence підпрефіксами. }
    if (UpperCase(Copy(Symbol, 1, 8)) = 'WSM_CPU_') or
       (UpperCase(Copy(Symbol, 1, 11)) = 'WSM_TARGET_') or
       (UpperCase(Copy(Symbol, 1, 8)) = 'WSM_ABI_') or
       (UpperCase(Copy(Symbol, 1, 11)) = 'WSM_ENDIAN_') or
       (UpperCase(Copy(Symbol, 1, 7)) = 'WSM_OS_') or
       (UpperCase(Copy(Symbol, 1, 9)) = 'WSM_ARCH_') then
      Exit;
    if not (Symbol[1] in ['A'..'Z', 'a'..'z', '_']) then
      Exit;
    for I := 2 to Length(Symbol) do
      if not (Symbol[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
        Exit;
    for J := 0 to Count - 1 do
      if SameText(Seen[J], Symbol) then
        Exit;
    Seen[Count] := Symbol;
    Inc(Count);
    if StopAt > Length(Value) then
      Break;
    if StopAt = Length(Value) then
      Exit;
    StartAt := StopAt + 1;
  end;
  BuildDefineListValid := Count > 0;
end;

{ Класифікувати ключ. Для package.N і service.N Ordinal дістає N (0, якщо
  номер недопустимий — тоді розбірник скаже про це окремо). }
function KeyKind(const Key: string; var Ordinal: LongInt): LongInt;
var
  Suffix: string;
begin
  Ordinal := 0;
  KeyKind := KindUnknown;
  if Key = 'declaration' then
    KeyKind := KindDeclaration
  else if Key = 'system.name' then
    KeyKind := KindSystemName
  else if Key = 'system.cpu-level' then
    KeyKind := KindCpuLevel
  else if Key = 'package-count' then
    KeyKind := KindPackageCount
  else if Key = 'service-count' then
    KeyKind := KindServiceCount
  else if Key = 'boot.loader' then
    KeyKind := KindBootLoader
  else if Key = 'boot.kernel' then
    KeyKind := KindBootKernel
  else if Key = 'interface.desktop' then
    KeyKind := KindInterfaceDesktop
  else if Key = 'interface.theme' then
    KeyKind := KindInterfaceTheme
  else if Key = 'interface.language' then
    KeyKind := KindInterfaceLanguage
  else if Copy(Key, 1, 14) = 'interface.app.' then
  begin
    KeyKind := KindInterfaceApp;
    Suffix := Copy(Key, 15, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxInterface, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 17) = 'interface.action.' then
  begin
    KeyKind := KindInterfaceAction;
    Suffix := Copy(Key, 18, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxInterface, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 8) = 'package.' then
  begin
    KeyKind := KindPackage;
    Suffix := Copy(Key, 9, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxPackages, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 7) = 'source.' then
  begin
    KeyKind := KindSource;
    Suffix := Copy(Key, 8, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxPackages, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 8) = 'project.' then
  begin
    KeyKind := KindProject;
    Suffix := Copy(Key, 9, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxPackages, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 9) = 'compiler.' then
  begin
    KeyKind := KindCompiler;
    Suffix := Copy(Key, 10, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxPackages, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 7) = 'target.' then
  begin
    KeyKind := KindTarget;
    Suffix := Copy(Key, 8, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxPackages, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 7) = 'define.' then
  begin
    KeyKind := KindDefine;
    Suffix := Copy(Key, 8, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxPackages, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 8) = 'service.' then
  begin
    KeyKind := KindService;
    Suffix := Copy(Key, 9, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxServices, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 8) = 'setting.' then
    KeyKind := KindSetting
  else if Key = 'hardware.cpu-level' then
    KeyKind := KindHwCpuLevel
  else if Key = 'hardware.screen' then
    KeyKind := KindHwScreen
  else if Key = 'hardware.memory-mib' then
    KeyKind := KindHwMemory
  else if Key = 'hardware.board' then
    KeyKind := KindHwBoard
  else if Copy(Key, 1, 7) = 'device.' then
  begin
    KeyKind := KindHwDevice;
    Suffix := Copy(Key, 8, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxDevices, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 7) = 'driver.' then
  begin
    KeyKind := KindHwDriver;
    Suffix := Copy(Key, 8, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxDevices, Ordinal) then
      Ordinal := 0;
  end;
end;

{ Ім'я-версія без 7hex: два сегменти через останній дефіс, кожен за
  граматикою сегмента ID (ім'я - малі, версія - великі теж дозволені). }
function DeclStemValid(const Value: string): Boolean;
var
  I: LongInt;
  NamePart, VersionPart: TPackageId;
begin
  DeclStemValid := False;
  if (Value = '') or (Length(Value) > 63 + 1 + 31) then
    Exit;
  for I := Length(Value) downto 1 do
    if Value[I] = '-' then
      Break;
  if (I <= 1) or (I >= Length(Value)) then
    Exit;
  NamePart := Copy(Value, 1, I - 1);
  VersionPart := Copy(Value, I + 1, MaxInt);
  DeclStemValid := PackageSegmentValid(NamePart, 63, False) and
    PackageSegmentValid(VersionPart, 31, True);
end;

{ Ім'я в interface.*: непорожнє, з дозволених символів, не довше 128. }
function InterfaceNameValid(const Value: string): Boolean;
var
  I: SizeInt;
begin
  InterfaceNameValid := False;
  if (Value = '') or (Length(Value) > 128) then
    Exit;
  for I := 1 to Length(Value) do
    if not IsInterfaceNameChar(Value[I]) then
      Exit;
  InterfaceNameValid := True;
end;

{ Спільна перевірка вже розібраної декларації: нею користуються і
  читання, і запис. }
function ValidateDecl(const Decl: TSystemDecl; var ErrorText: string): Boolean;
var
  I, J: LongInt;
  Key, Value: string;
begin
  ValidateDecl := False;

  if Decl.Name = '' then
  begin
    ErrorText := 'system.name не може бути порожнім';
    Exit;
  end;
  if HasControl(Decl.Name) then
  begin
    ErrorText := 'system.name містить керівний символ';
    Exit;
  end;
  if (Decl.CpuLevel < 1) or (Decl.CpuLevel > 4) then
  begin
    ErrorText := 'system.cpu-level має бути v1..v4';
    Exit;
  end;

  if (Length(Decl.PackageIds) < 1) or
     (Length(Decl.PackageIds) > DeclMaxPackages) then
  begin
    ErrorText := 'декларація має містити від 1 до 4096 пакетів';
    Exit;
  end;
  for I := 0 to Length(Decl.PackageIds) - 1 do
  begin
    { З рецептом збірки (source.N/project.N) пакет може бути і без 7hex:
      ім'я-версія - бо 7hex ще не знає збірка. Без рецепта - лише точний ID. }
    if not (CardPackageIdValid(Decl.PackageIds[I]) or
       ((Length(Decl.SourceDirs) > 0) and
        DeclStemValid(Decl.PackageIds[I]))) then
    begin
      ErrorText := 'недопустимий package ID: ' + Decl.PackageIds[I];
      Exit;
    end;
    for J := 0 to I - 1 do
      if Decl.PackageIds[J] = Decl.PackageIds[I] then
      begin
        ErrorText := 'декларація містить повторний package ID: ' +
          Decl.PackageIds[I];
        Exit;
      end;
  end;

  { Рецепт збірки: або порожній (декларація нічого не збирає), або source і
    project на кожен пакет. compiler.N - fpc (усталено) або kistochka. }
  if (Length(Decl.SourceDirs) <> 0) or (Length(Decl.ProjectFiles) <> 0) or
     (Length(Decl.Compilers) <> 0) or (Length(Decl.CodeTargets) <> 0) or
     (Length(Decl.BuildDefines) <> 0) then
  begin
    if (Length(Decl.SourceDirs) <> Length(Decl.PackageIds)) or
       (Length(Decl.ProjectFiles) <> Length(Decl.PackageIds)) then
    begin
      ErrorText := 'source.N і project.N мають бути на кожен пакет декларації';
      Exit;
    end;
    if (Length(Decl.Compilers) <> 0) and
       (Length(Decl.Compilers) <> Length(Decl.PackageIds)) then
    begin
      ErrorText := 'compiler.N має бути на кожен пакет декларації';
      Exit;
    end;
    if (Length(Decl.CodeTargets) <> 0) and
       (Length(Decl.CodeTargets) <> Length(Decl.PackageIds)) then
    begin
      ErrorText := 'target.N має адресувати пакети рецепта';
      Exit;
    end;
    if (Length(Decl.BuildDefines) <> 0) and
       (Length(Decl.BuildDefines) <> Length(Decl.PackageIds)) then
    begin
      ErrorText := 'define.N має адресувати пакети рецепта';
      Exit;
    end;
    for I := 0 to Length(Decl.PackageIds) - 1 do
    begin
      if (Decl.SourceDirs[I] = '') or (Decl.ProjectFiles[I] = '') then
      begin
        ErrorText := 'порожній source.' + IntToStr(I + 1) + ' або project.' +
          IntToStr(I + 1);
        Exit;
      end;
      if (Length(Decl.Compilers) <> 0) and (Decl.Compilers[I] <> '') and
         (Decl.Compilers[I] <> 'fpc') and (Decl.Compilers[I] <> 'kistochka') then
      begin
        ErrorText := 'compiler.' + IntToStr(I + 1) +
          ' має бути fpc або kistochka, а не ' + Decl.Compilers[I];
        Exit;
      end;
      if (Length(Decl.CodeTargets) <> 0) and
         (Decl.CodeTargets[I] <> '') and
         (Decl.CodeTargets[I] <> 'linux') and
         (Decl.CodeTargets[I] <> 'uefi') then
      begin
        ErrorText := 'target.' + IntToStr(I + 1) + ' має бути linux або uefi';
        Exit;
      end;
      if (Length(Decl.CodeTargets) <> 0) and
         (Decl.CodeTargets[I] = 'uefi') and
         ((Length(Decl.Compilers) = 0) or (Decl.Compilers[I] <> 'kistochka')) then
      begin
        ErrorText := 'target.' + IntToStr(I + 1) +
          '=uefi наразі підтримує лише compiler=kistochka';
        Exit;
      end;
      if (Length(Decl.BuildDefines) <> 0) and
         (Decl.BuildDefines[I] <> '') and
         not BuildDefineListValid(Decl.BuildDefines[I]) then
      begin
        ErrorText := 'недопустимий define.' + IntToStr(I + 1);
        Exit;
      end;
    end;
  end;

  if Length(Decl.Services) > DeclMaxServices then
  begin
    ErrorText := 'декларація містить забагато служб';
    Exit;
  end;
  for I := 0 to Length(Decl.Services) - 1 do
  begin
    if Decl.Services[I] = '' then
    begin
      ErrorText := 'порожнє ім''я служби у service.' + IntToStr(I + 1);
      Exit;
    end;
    for J := 1 to Length(Decl.Services[I]) do
      if not IsServiceNameChar(Decl.Services[I][J]) then
      begin
        ErrorText := 'недопустиме ім''я служби: ' + Decl.Services[I];
        Exit;
      end;
    for J := 0 to I - 1 do
      if Decl.Services[J] = Decl.Services[I] then
      begin
        ErrorText := 'декларація містить повторну службу: ' + Decl.Services[I];
        Exit;
      end;
  end;

  if Length(Decl.SettingKeys) <> Length(Decl.SettingValues) then
  begin
    ErrorText := 'кількість ключів і значень setting.* не збігається';
    Exit;
  end;
  if Length(Decl.SettingKeys) > DeclMaxSettings then
  begin
    ErrorText := 'декларація містить забагато setting.*';
    Exit;
  end;
  for I := 0 to Length(Decl.SettingKeys) - 1 do
  begin
    Key := Decl.SettingKeys[I];
    Value := Decl.SettingValues[I];
    if Key = '' then
    begin
      ErrorText := 'порожній ключ setting.*';
      Exit;
    end;
    for J := 1 to Length(Key) do
      if not IsDeclKeyChar(Key[J]) then
      begin
        ErrorText := 'недопустимий ключ setting.' + Key;
        Exit;
      end;
    if Value = '' then
    begin
      ErrorText := 'порожнє значення setting.' + Key;
      Exit;
    end;
    for J := 1 to Length(Value) do
      if not IsDeclValueChar(Value[J]) then
      begin
        ErrorText := 'недопустиме значення setting.' + Key;
        Exit;
      end;
    for J := 0 to I - 1 do
      if Decl.SettingKeys[J] = Key then
      begin
        ErrorText := 'декларація містить повторний ключ: setting.' + Key;
        Exit;
      end;
  end;

  if (Decl.HwScreen <> '') and not BazarHwScreenValid(Decl.HwScreen) then
  begin
    ErrorText := 'hardware.screen має бути <ширина>x<висота>, а не ' +
      Decl.HwScreen;
    Exit;
  end;
  if (Decl.HwMemoryMib <> 0) and
     ((Decl.HwMemoryMib < HwMinMemoryMib) or
      (Decl.HwMemoryMib > HwMaxMemoryMib)) then
  begin
    ErrorText := 'hardware.memory-mib має бути від ' +
      IntToStr(HwMinMemoryMib) + ' до ' + IntToStr(HwMaxMemoryMib) + ' МіБ';
    Exit;
  end;
  if (Decl.HwBoard <> '') and not BazarHwNameValid(Decl.HwBoard) then
  begin
    ErrorText := 'недопустимий hardware.board: ' + Decl.HwBoard;
    Exit;
  end;
  if Length(Decl.HwDevices) <> Length(Decl.HwDrivers) then
  begin
    ErrorText := 'кількість device.N і driver.N не збігається';
    Exit;
  end;
  if Length(Decl.HwDevices) > DeclMaxDevices then
  begin
    ErrorText := 'декларація містить забагато device.N';
    Exit;
  end;
  for I := 0 to Length(Decl.HwDevices) - 1 do
  begin
    if not BazarHwPciIdValid(Decl.HwDevices[I]) then
    begin
      ErrorText := 'device.N має бути pci:<ven>:<dev>, а не ' +
        Decl.HwDevices[I];
      Exit;
    end;
    for J := 0 to I - 1 do
      if Decl.HwDevices[J] = Decl.HwDevices[I] then
      begin
        ErrorText := 'декларація містить повторний пристрій: ' +
          Decl.HwDevices[I];
        Exit;
      end;
    if not BazarHwNameValid(Decl.HwDrivers[I]) then
    begin
      ErrorText := 'недопустимий driver.N: ' + Decl.HwDrivers[I];
      Exit;
    end;
  end;

  if Decl.BootLoader = '' then
  begin
    ErrorText := 'декларація не містить boot.loader';
    Exit;
  end;
  if HasControl(Decl.BootLoader) then
  begin
    ErrorText := 'boot.loader містить керівний символ';
    Exit;
  end;
  if Decl.BootKernel = '' then
  begin
    ErrorText := 'декларація не містить boot.kernel';
    Exit;
  end;
  if HasControl(Decl.BootKernel) then
  begin
    ErrorText := 'boot.kernel містить керівний символ';
    Exit;
  end;

  { Інтерфейс (ADR 0050, п.4): імена не порожні, з дозволених символів,
    без повторів; довжина обох списків у межах DeclMaxInterface. }
  if HasControl(Decl.InterfaceDesktop) or HasControl(Decl.InterfaceTheme) or
     HasControl(Decl.InterfaceLanguage) then
  begin
    ErrorText := 'interface.* містить керівний символ';
    Exit;
  end;
  if (Decl.InterfaceDesktop <> '') and not InterfaceNameValid(Decl.InterfaceDesktop) then
  begin
    ErrorText := 'недопустиме ім''я interface.desktop: ' + Decl.InterfaceDesktop;
    Exit;
  end;
  if (Decl.InterfaceTheme <> '') and not InterfaceNameValid(Decl.InterfaceTheme) then
  begin
    ErrorText := 'недопустиме ім''я interface.theme: ' + Decl.InterfaceTheme;
    Exit;
  end;
  if (Decl.InterfaceLanguage <> '') and
     not InterfaceNameValid(Decl.InterfaceLanguage) then
  begin
    ErrorText := 'недопустимий код interface.language: ' + Decl.InterfaceLanguage;
    Exit;
  end;
  if Length(Decl.InterfaceApps) > DeclMaxInterface then
  begin
    ErrorText := 'декларація містить забагато interface.app.N';
    Exit;
  end;
  if Length(Decl.InterfaceActions) > DeclMaxInterface then
  begin
    ErrorText := 'декларація містить забагато interface.action.N';
    Exit;
  end;
  for I := 0 to Length(Decl.InterfaceApps) - 1 do
  begin
    if not InterfaceNameValid(Decl.InterfaceApps[I]) then
    begin
      ErrorText := 'недопустиме ім''я interface.app.' + IntToStr(I + 1) +
        ': ' + Decl.InterfaceApps[I];
      Exit;
    end;
    for J := 0 to I - 1 do
      if Decl.InterfaceApps[J] = Decl.InterfaceApps[I] then
      begin
        ErrorText := 'повторна програма interface.app.N: ' +
          Decl.InterfaceApps[I];
        Exit;
      end;
  end;
  for I := 0 to Length(Decl.InterfaceActions) - 1 do
  begin
    if not InterfaceNameValid(Decl.InterfaceActions[I]) then
    begin
      ErrorText := 'недопустиме ім''я interface.action.' + IntToStr(I + 1) +
        ': ' + Decl.InterfaceActions[I];
      Exit;
    end;
    for J := 0 to I - 1 do
      if Decl.InterfaceActions[J] = Decl.InterfaceActions[I] then
      begin
        ErrorText := 'повторна дія interface.action.N: ' +
          Decl.InterfaceActions[I];
        Exit;
      end;
  end;

  ValidateDecl := True;
end;

function BazarSystemDeclParse(const Text: string; var Decl: TSystemDecl;
  var ErrorText: string): Boolean;
var
  Position, EqualAt: SizeInt;
  I: LongInt;
  Line, Key, Value, Suffix: string;
  First: Boolean;
  Kind, LastKind, Ordinal, LastOrdinal: LongInt;
  Keys: TSystemStringArray;
  HasName, HasCpuLevel, HasPackageCount, HasBootLoader, HasBootKernel: Boolean;
  HasHwCpuLevel: Boolean;
  PackageCount, ServiceCount, HwMem: LongInt;
  CpuValue: Byte;
begin
  BazarSystemDeclParse := False;
  ErrorText := '';
  Decl.Name := '';
  Decl.CpuLevel := 0;
  SetLength(Decl.PackageIds, 0);
  SetLength(Decl.SourceDirs, 0);
  SetLength(Decl.ProjectFiles, 0);
  SetLength(Decl.Compilers, 0);
  SetLength(Decl.CodeTargets, 0);
  SetLength(Decl.BuildDefines, 0);
  SetLength(Decl.Services, 0);
  SetLength(Decl.SettingKeys, 0);
  SetLength(Decl.SettingValues, 0);
  Decl.CpuLevelInHardware := False;
  Decl.HwScreen := '';
  Decl.HwMemoryMib := 0;
  Decl.HwBoard := '';
  SetLength(Decl.HwDevices, 0);
  SetLength(Decl.HwDrivers, 0);
  Decl.BootLoader := '';
  Decl.BootKernel := '';
  Decl.InterfaceDesktop := '';
  SetLength(Decl.InterfaceApps, 0);
  SetLength(Decl.InterfaceActions, 0);
  Decl.InterfaceTheme := '';
  Decl.InterfaceLanguage := '';

  if (Text = '') or (Length(Text) > DeclMaxBytes) then
  begin
    ErrorText := 'декларація має бути непорожньою і не більшою за 1 MiB';
    Exit;
  end;

  SetLength(Keys, 0);
  First := True;
  LastKind := KindUnknown;
  LastOrdinal := 0;
  HasName := False;
  HasCpuLevel := False;
  HasHwCpuLevel := False;
  HasPackageCount := False;
  HasBootLoader := False;
  HasBootKernel := False;
  PackageCount := 0;
  ServiceCount := 0;

  Position := 1;
  while NextLine(Text, Position, Line) do
  begin
    if Line = '' then
      Continue;
    if Line[1] = '#' then
      Continue;
    if HasControl(Line) then
    begin
      ErrorText := 'декларація містить керівний символ';
      Exit;
    end;
    EqualAt := Pos('=', Line);
    if (EqualAt <= 1) or (EqualAt >= Length(Line)) or
       (Pos('=', Copy(Line, EqualAt + 1, MaxInt)) > 0) then
    begin
      ErrorText := 'рядок декларації має формат ключ=значення';
      Exit;
    end;
    Key := Copy(Line, 1, EqualAt - 1);
    Value := Copy(Line, EqualAt + 1, MaxInt);
    for I := 1 to Length(Key) do
      if not IsDeclKeyChar(Key[I]) then
      begin
        ErrorText := 'декларація містить недопустимий ключ: ' + Key;
        Exit;
      end;
    for I := 1 to Length(Value) do
      if not IsDeclValueChar(Value[I]) then
      begin
        ErrorText := 'декларація містить недопустиме значення для ' + Key;
        Exit;
      end;

    Kind := KeyKind(Key, Ordinal);
    if Kind = KindUnknown then
    begin
      ErrorText := 'невідомий ключ декларації: ' + Key;
      Exit;
    end;

    if First then
    begin
      if Kind <> KindDeclaration then
      begin
        ErrorText := 'перший ключ декларації має бути declaration=1';
        Exit;
      end;
      if Value <> DeclFormatVersion then
      begin
        ErrorText := 'невідома версія декларації: ' + Value;
        Exit;
      end;
      First := False;
    end;

    if IndexOfString(Key, Keys) >= 0 then
    begin
      ErrorText := 'декларація містить повторний ключ: ' + Key;
      Exit;
    end;

    if Kind < LastKind then
    begin
      ErrorText := 'неканонічний порядок ключів декларації: ' + Key;
      Exit;
    end;

    case Kind of
      KindPackage:
        begin
          if Ordinal = 0 then
          begin
            ErrorText := 'недопустимий номер package.N: ' + Key;
            Exit;
          end;
          if Ordinal <> LastOrdinal + 1 then
          begin
            ErrorText := 'неканонічний порядок package.N: очікувався package.' +
              IntToStr(LastOrdinal + 1) + ', а не ' + Key;
            Exit;
          end;
          if (PackageCount = 0) or (Ordinal > PackageCount) then
          begin
            ErrorText := 'package.N виходить за межі package-count: ' + Key;
            Exit;
          end;
          LastOrdinal := Ordinal;
          SetLength(Decl.PackageIds, Length(Decl.PackageIds) + 1);
          Decl.PackageIds[High(Decl.PackageIds)] := Value;
        end;
      KindSource, KindProject, KindCompiler:
        begin
          { Нумерація кожного роду йде підряд від 1; LastOrdinal спільний,
            тож на зміні роду він скидається. }
          if Kind <> LastKind then
            LastOrdinal := 0;
          if Ordinal = 0 then
          begin
            ErrorText := 'недопустимий номер ' + Key;
            Exit;
          end;
          if Ordinal <> LastOrdinal + 1 then
          begin
            ErrorText := 'неканонічний порядок ' + Key + ': очікувався ' +
              IntToStr(LastOrdinal + 1);
            Exit;
          end;
          if (PackageCount = 0) or (Ordinal > PackageCount) then
          begin
            ErrorText := Key + ' виходить за межі package-count';
            Exit;
          end;
          LastOrdinal := Ordinal;
          if Kind = KindSource then
          begin
            SetLength(Decl.SourceDirs, Length(Decl.SourceDirs) + 1);
            Decl.SourceDirs[High(Decl.SourceDirs)] := Value;
          end
          else if Kind = KindProject then
          begin
            SetLength(Decl.ProjectFiles, Length(Decl.ProjectFiles) + 1);
            Decl.ProjectFiles[High(Decl.ProjectFiles)] := Value;
          end
          else
          begin
            SetLength(Decl.Compilers, Length(Decl.Compilers) + 1);
            Decl.Compilers[High(Decl.Compilers)] := Value;
          end;
        end;
      KindTarget:
        begin
          { target.N може бути розрідженим: відсутній індекс означає linux. }
          if Kind <> LastKind then
            LastOrdinal := 0;
          if (Ordinal = 0) or (PackageCount = 0) or
             (Ordinal > PackageCount) then
          begin
            ErrorText := 'target.N виходить за межі package-count: ' + Key;
            Exit;
          end;
          if Ordinal <= LastOrdinal then
          begin
            ErrorText := 'target.N мають бути впорядковані за номером пакета';
            Exit;
          end;
          if (Value <> 'linux') and (Value <> 'uefi') then
          begin
            ErrorText := 'target.N має бути linux або uefi, а не ' + Value;
            Exit;
          end;
          if Length(Decl.CodeTargets) = 0 then
          begin
            SetLength(Decl.CodeTargets, PackageCount);
            for I := 0 to PackageCount - 1 do
              Decl.CodeTargets[I] := '';
          end;
          Decl.CodeTargets[Ordinal - 1] := Value;
          LastOrdinal := Ordinal;
        end;
      KindDefine:
        begin
          { Номери define.N адресують пакети й можуть мати пропуски:
            не кожному пакету потрібні компіляційні символи. }
          if Kind <> LastKind then
            LastOrdinal := 0;
          if (Ordinal = 0) or (PackageCount = 0) or
             (Ordinal > PackageCount) then
          begin
            ErrorText := 'define.N виходить за межі package-count: ' + Key;
            Exit;
          end;
          if Ordinal <= LastOrdinal then
          begin
            ErrorText := 'define.N мають бути впорядковані за номером пакета';
            Exit;
          end;
          if not BuildDefineListValid(Value) then
          begin
            ErrorText := 'define.N має містити до 16 унікальних Pascal-ідентифікаторів через кому';
            Exit;
          end;
          if Length(Decl.BuildDefines) = 0 then
          begin
            SetLength(Decl.BuildDefines, PackageCount);
            for I := 0 to PackageCount - 1 do
              Decl.BuildDefines[I] := '';
          end;
          Decl.BuildDefines[Ordinal - 1] := Value;
          LastOrdinal := Ordinal;
        end;
      KindService:
        begin
          if Ordinal = 0 then
          begin
            ErrorText := 'недопустимий номер service.N: ' + Key;
            Exit;
          end;
          if Ordinal <> LastOrdinal + 1 then
          begin
            ErrorText := 'неканонічний порядок service.N: очікувався service.' +
              IntToStr(LastOrdinal + 1) + ', а не ' + Key;
            Exit;
          end;
          if (ServiceCount = 0) or (Ordinal > ServiceCount) then
          begin
            ErrorText := 'service.N виходить за межі service-count: ' + Key;
            Exit;
          end;
          LastOrdinal := Ordinal;
          SetLength(Decl.Services, Length(Decl.Services) + 1);
          Decl.Services[High(Decl.Services)] := Value;
        end;
      KindSetting:
        begin
          Suffix := Copy(Key, 9, MaxInt);
          if Suffix = '' then
          begin
            ErrorText := 'порожній ключ setting.*';
            Exit;
          end;
          SetLength(Decl.SettingKeys, Length(Decl.SettingKeys) + 1);
          SetLength(Decl.SettingValues, Length(Decl.SettingValues) + 1);
          Decl.SettingKeys[High(Decl.SettingKeys)] := Suffix;
          Decl.SettingValues[High(Decl.SettingValues)] := Value;
        end;
      KindHwCpuLevel:
        begin
          if not CardHardwareLevelParse(Value, CpuValue) then
          begin
            ErrorText := 'hardware.cpu-level має бути v1..v4, а не ' + Value;
            Exit;
          end;
          Decl.CpuLevel := CpuValue;
          Decl.CpuLevelInHardware := True;
          HasHwCpuLevel := True;
        end;
      KindHwScreen:
        begin
          if not BazarHwScreenValid(Value) then
          begin
            ErrorText := 'hardware.screen має бути <ширина>x<висота>, а не ' +
              Value;
            Exit;
          end;
          Decl.HwScreen := Value;
        end;
      KindHwMemory:
        begin
          if not ParseSmallPositive(Value, HwMaxMemoryMib, HwMem) or
             (HwMem < HwMinMemoryMib) then
          begin
            ErrorText := 'hardware.memory-mib має бути від ' +
              IntToStr(HwMinMemoryMib) + ' до ' + IntToStr(HwMaxMemoryMib) +
              ' МіБ, а не ' + Value;
            Exit;
          end;
          Decl.HwMemoryMib := HwMem;
        end;
      KindHwBoard:
        begin
          if not BazarHwNameValid(Value) then
          begin
            ErrorText := 'недопустимий hardware.board: ' + Value;
            Exit;
          end;
          Decl.HwBoard := Value;
        end;
      KindHwDevice, KindHwDriver:
        begin
          { Нумерація device.N і driver.N іде підряд від 1 кожна своя;
            LastOrdinal спільний, тож на зміні роду він скидається. }
          if Kind <> LastKind then
            LastOrdinal := 0;
          if Ordinal = 0 then
          begin
            ErrorText := 'недопустимий номер ' + Key;
            Exit;
          end;
          if Ordinal <> LastOrdinal + 1 then
          begin
            ErrorText := 'неканонічний порядок ' + Key + ': очікувався ' +
              Copy(Key, 1, Length(Key) - Length(IntToStr(Ordinal))) +
              IntToStr(LastOrdinal + 1);
            Exit;
          end;
          LastOrdinal := Ordinal;
          if Kind = KindHwDevice then
          begin
            if not BazarHwPciIdValid(Value) then
            begin
              ErrorText := 'device.N має бути pci:<ven>:<dev>, а не ' + Value;
              Exit;
            end;
            SetLength(Decl.HwDevices, Length(Decl.HwDevices) + 1);
            Decl.HwDevices[High(Decl.HwDevices)] := Value;
          end
          else
          begin
            if not BazarHwNameValid(Value) then
            begin
              ErrorText := 'недопустимий driver.N: ' + Value;
              Exit;
            end;
            SetLength(Decl.HwDrivers, Length(Decl.HwDrivers) + 1);
            Decl.HwDrivers[High(Decl.HwDrivers)] := Value;
          end;
        end;
      KindPackageCount:
        begin
          if not ParseSmallPositive(Value, DeclMaxPackages, PackageCount) then
          begin
            ErrorText := 'package-count має бути числом від 1 до 4096';
            Exit;
          end;
          HasPackageCount := True;
          LastOrdinal := 0;
        end;
      KindServiceCount:
        begin
          if not ParseSmallPositive(Value, DeclMaxServices, ServiceCount) then
          begin
            ErrorText := 'service-count має бути числом від 1 до 4096';
            Exit;
          end;
          LastOrdinal := 0;
        end;
      KindSystemName:
        begin
          Decl.Name := Value;
          HasName := True;
        end;
      KindCpuLevel:
        begin
          if not CardHardwareLevelParse(Value, CpuValue) then
          begin
            ErrorText := 'system.cpu-level має бути v1..v4, а не ' + Value;
            Exit;
          end;
          Decl.CpuLevel := CpuValue;
          HasCpuLevel := True;
        end;
      KindInterfaceApp, KindInterfaceAction:
        begin
          { Нумерація app.N і action.N іде підряд від 1, кожна своя. }
          if Kind <> LastKind then
            LastOrdinal := 0;
          if Ordinal = 0 then
          begin
            ErrorText := 'недопустимий номер ' + Key;
            Exit;
          end;
          if Ordinal <> LastOrdinal + 1 then
          begin
            ErrorText := 'неканонічний порядок ' + Key + ': очікувався номер ' +
              IntToStr(LastOrdinal + 1);
            Exit;
          end;
          if Ordinal > DeclMaxInterface then
          begin
            ErrorText := 'забагато interface.app.N або interface.action.N: ' +
              Key;
            Exit;
          end;
          LastOrdinal := Ordinal;
          if Kind = KindInterfaceApp then
          begin
            SetLength(Decl.InterfaceApps, Length(Decl.InterfaceApps) + 1);
            Decl.InterfaceApps[High(Decl.InterfaceApps)] := Value;
          end
          else
          begin
            SetLength(Decl.InterfaceActions, Length(Decl.InterfaceActions) + 1);
            Decl.InterfaceActions[High(Decl.InterfaceActions)] := Value;
          end;
        end;
      KindInterfaceDesktop:
        Decl.InterfaceDesktop := Value;
      KindInterfaceTheme:
        Decl.InterfaceTheme := Value;
      KindInterfaceLanguage:
        Decl.InterfaceLanguage := Value;
      KindBootLoader:
        begin
          Decl.BootLoader := Value;
          HasBootLoader := True;
        end;
      KindBootKernel:
        begin
          Decl.BootKernel := Value;
          HasBootKernel := True;
        end;
    end;

    { Ранг лише зростає; нумерація package.N/service.N іде підряд від 1,
      тож LastOrdinal скидається на package-count і service-count. }
    LastKind := Kind;

    SetLength(Keys, Length(Keys) + 1);
    Keys[High(Keys)] := Key;
    { Пакетні ключі: package.N, source.N, project.N, compiler.N,
      target.N та define.N. Кожна категорія має власну межу DeclMaxPackages. }
    if Length(Keys) > DeclMaxPackages * 6 + DeclMaxServices + DeclMaxSettings +
      DeclMaxDevices * 2 + 2 * DeclMaxInterface + 16 then
    begin
      ErrorText := 'декларація містить забагато полів';
      Exit;
    end;
  end;

  if First then
  begin
    ErrorText := 'декларація порожня: немає declaration=1';
    Exit;
  end;
  if not HasName then
  begin
    ErrorText := 'декларація не містить system.name';
    Exit;
  end;
  if HasCpuLevel and HasHwCpuLevel then
  begin
    ErrorText := 'system.cpu-level і hardware.cpu-level одночасно: оберіть одне';
    Exit;
  end;
  if not (HasCpuLevel or HasHwCpuLevel) then
  begin
    ErrorText := 'декларація не містить system.cpu-level';
    Exit;
  end;
  if Length(Decl.HwDevices) <> Length(Decl.HwDrivers) then
  begin
    ErrorText := 'device.N без driver.N (або навпаки): пари мають збігатися';
    Exit;
  end;
  if not HasPackageCount then
  begin
    ErrorText := 'декларація не містить package-count';
    Exit;
  end;
  if not HasBootLoader then
  begin
    ErrorText := 'декларація не містить boot.loader';
    Exit;
  end;
  if not HasBootKernel then
  begin
    ErrorText := 'декларація не містить boot.kernel';
    Exit;
  end;

  if Length(Decl.PackageIds) <> PackageCount then
  begin
    ErrorText := 'кількість рядків package.N не відповідає package-count';
    Exit;
  end;
  if (Length(Decl.SourceDirs) <> 0) and
     (Length(Decl.SourceDirs) <> PackageCount) then
  begin
    ErrorText := 'кількість рядків source.N не відповідає package-count';
    Exit;
  end;
  if (Length(Decl.ProjectFiles) <> 0) and
     (Length(Decl.ProjectFiles) <> PackageCount) then
  begin
    ErrorText := 'кількість рядків project.N не відповідає package-count';
    Exit;
  end;
  if (Length(Decl.Compilers) <> 0) and
     (Length(Decl.Compilers) <> PackageCount) then
  begin
    ErrorText := 'кількість рядків compiler.N не відповідає package-count';
    Exit;
  end;
  if (Length(Decl.CodeTargets) <> 0) and
     (Length(Decl.CodeTargets) <> PackageCount) then
  begin
    ErrorText := 'внутрішній масив target.N не відповідає package-count';
    Exit;
  end;
  if (Length(Decl.BuildDefines) <> 0) and
     (Length(Decl.BuildDefines) <> PackageCount) then
  begin
    ErrorText := 'define.N має бути прив''язаний до пакета декларації';
    Exit;
  end;
  if (ServiceCount = 0) and (Length(Decl.Services) > 0) then
  begin
    ErrorText := 'декларація не містить service-count';
    Exit;
  end;
  if (ServiceCount <> 0) and (Length(Decl.Services) <> ServiceCount) then
  begin
    ErrorText := 'кількість рядків service.N не відповідає service-count';
    Exit;
  end;

  if not ValidateDecl(Decl, ErrorText) then
    Exit;
  BazarSystemDeclParse := True;
end;

function BazarSystemHwFromDecl(const Decl: TSystemDecl;
  var Hw: TSystemHw): Boolean;
var
  I: LongInt;
begin
  BazarSystemHwFromDecl := False;
  Hw.CpuLevel := 0;
  Hw.Screen := '';
  Hw.MemoryMib := 0;
  Hw.Board := '';
  SetLength(Hw.Devices, 0);
  SetLength(Hw.Drivers, 0);
  Hw.BlockText := '';
  Hw.Digest := '';

  if not (Decl.CpuLevelInHardware or (Decl.HwScreen <> '') or
          (Decl.HwMemoryMib <> 0) or (Decl.HwBoard <> '') or
          (Length(Decl.HwDevices) > 0)) then
    Exit;
  if Decl.CpuLevelInHardware then
    Hw.CpuLevel := Decl.CpuLevel;
  Hw.Screen := Decl.HwScreen;
  Hw.MemoryMib := Decl.HwMemoryMib;
  Hw.Board := Decl.HwBoard;
  SetLength(Hw.Devices, Length(Decl.HwDevices));
  SetLength(Hw.Drivers, Length(Decl.HwDrivers));
  for I := 0 to Length(Decl.HwDevices) - 1 do
    Hw.Devices[I] := Decl.HwDevices[I];
  for I := 0 to Length(Decl.HwDrivers) - 1 do
    Hw.Drivers[I] := Decl.HwDrivers[I];
  BazarSystemHwFromDecl := True;
end;

function BazarSystemDeclSerialize(const Decl: TSystemDecl;
  var Text, ErrorText: string): Boolean;
var
  I: LongInt;
begin
  BazarSystemDeclSerialize := False;
  Text := '';
  ErrorText := '';

  if not ValidateDecl(Decl, ErrorText) then
    Exit;

  Text := 'declaration=' + DeclFormatVersion + #10 +
    'system.name=' + Decl.Name + #10;
  if not Decl.CpuLevelInHardware then
    Text := Text + 'system.cpu-level=v' +
      IntToStr(LongInt(Decl.CpuLevel)) + #10;
  Text := Text + 'package-count=' + IntToStr(Length(Decl.PackageIds)) + #10;
  for I := 0 to Length(Decl.PackageIds) - 1 do
    Text := Text + 'package.' + IntToStr(I + 1) + '=' + Decl.PackageIds[I] +
      #10;
  if Length(Decl.SourceDirs) > 0 then
  begin
    for I := 0 to Length(Decl.SourceDirs) - 1 do
      Text := Text + 'source.' + IntToStr(I + 1) + '=' + Decl.SourceDirs[I] +
        #10;
    for I := 0 to Length(Decl.ProjectFiles) - 1 do
      Text := Text + 'project.' + IntToStr(I + 1) + '=' +
        Decl.ProjectFiles[I] + #10;
    if Length(Decl.Compilers) > 0 then
      for I := 0 to Length(Decl.Compilers) - 1 do
        if Decl.Compilers[I] <> '' then
          Text := Text + 'compiler.' + IntToStr(I + 1) + '=' +
            Decl.Compilers[I] + #10;
    if Length(Decl.CodeTargets) > 0 then
      for I := 0 to Length(Decl.CodeTargets) - 1 do
        if Decl.CodeTargets[I] <> '' then
          Text := Text + 'target.' + IntToStr(I + 1) + '=' +
            Decl.CodeTargets[I] + #10;
    if Length(Decl.BuildDefines) > 0 then
      for I := 0 to Length(Decl.BuildDefines) - 1 do
        if Decl.BuildDefines[I] <> '' then
          Text := Text + 'define.' + IntToStr(I + 1) + '=' +
            Decl.BuildDefines[I] + #10;
  end;
  if Length(Decl.Services) > 0 then
  begin
    Text := Text + 'service-count=' + IntToStr(Length(Decl.Services)) + #10;
    for I := 0 to Length(Decl.Services) - 1 do
      Text := Text + 'service.' + IntToStr(I + 1) + '=' + Decl.Services[I] +
        #10;
  end;
  for I := 0 to Length(Decl.SettingKeys) - 1 do
    Text := Text + 'setting.' + Decl.SettingKeys[I] + '=' +
      Decl.SettingValues[I] + #10;
  if Decl.CpuLevelInHardware or (Decl.HwScreen <> '') or
     (Decl.HwMemoryMib <> 0) or (Decl.HwBoard <> '') or
     (Length(Decl.HwDevices) > 0) then
  begin
    if Decl.CpuLevelInHardware then
      Text := Text + 'hardware.cpu-level=v' +
        IntToStr(LongInt(Decl.CpuLevel)) + #10;
    if Decl.HwScreen <> '' then
      Text := Text + 'hardware.screen=' + Decl.HwScreen + #10;
    if Decl.HwMemoryMib <> 0 then
      Text := Text + 'hardware.memory-mib=' +
        IntToStr(Decl.HwMemoryMib) + #10;
    if Decl.HwBoard <> '' then
      Text := Text + 'hardware.board=' + Decl.HwBoard + #10;
    for I := 0 to Length(Decl.HwDevices) - 1 do
      Text := Text + 'device.' + IntToStr(I + 1) + '=' +
        Decl.HwDevices[I] + #10;
    for I := 0 to Length(Decl.HwDrivers) - 1 do
      Text := Text + 'driver.' + IntToStr(I + 1) + '=' +
        Decl.HwDrivers[I] + #10;
  end;
  Text := Text + 'boot.loader=' + Decl.BootLoader + #10 +
    'boot.kernel=' + Decl.BootKernel + #10;
  if Decl.InterfaceDesktop <> '' then
    Text := Text + 'interface.desktop=' + Decl.InterfaceDesktop + #10;
  for I := 0 to Length(Decl.InterfaceApps) - 1 do
    Text := Text + 'interface.app.' + IntToStr(I + 1) + '=' +
      Decl.InterfaceApps[I] + #10;
  for I := 0 to Length(Decl.InterfaceActions) - 1 do
    Text := Text + 'interface.action.' + IntToStr(I + 1) + '=' +
      Decl.InterfaceActions[I] + #10;
  if Decl.InterfaceTheme <> '' then
    Text := Text + 'interface.theme=' + Decl.InterfaceTheme + #10;
  if Decl.InterfaceLanguage <> '' then
    Text := Text + 'interface.language=' + Decl.InterfaceLanguage + #10;

  if Length(Text) > DeclMaxBytes then
  begin
    Text := '';
    ErrorText := 'декларація виходить більшою за 1 MiB';
    Exit;
  end;
  BazarSystemDeclSerialize := True;
end;

end.
