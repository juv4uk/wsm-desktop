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
    service-count=K                    (необов'язково)
    service.1=... service.K=...        (необов'язково, по порядку)
    setting.<ключ>=<значення>          (необов'язково, порядок вільний)
    boot.loader=<файл>
    boot.kernel=<файл>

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
    { Рецепт збірки з джерел: source.N (тека), project.N (файл проєкту) і
      compiler.N (fpc або kistochka). Усі три або порожні (декларація лише
      описує набір, нічого не збирає), або мають по запису на кожен пакет. }
    SourceDirs: TSystemStringArray;
    ProjectFiles: TSystemStringArray;
    Compilers: TSystemStringArray;
    Services: TSystemStringArray;
    SettingKeys: TSystemStringArray;
    SettingValues: TSystemStringArray;
    BootLoader: string;
    BootKernel: string;
  end;

{ Розібрати текст декларації. Усі правила формату перевіряються тут:
  перший ключ declaration=1, лише відомі ключі, без повторів, канонічний
  порядок, package-count = кількості package.N, допустимі й унікальні
  package ID, system.cpu-level v1..v4, непорожні system.name, boot.loader,
  boot.kernel і значення setting.*, без керівних символів, до 1 MiB. }
function BazarSystemDeclParse(const Text: string; var Decl: TSystemDecl;
  var ErrorText: string): Boolean;

{ Записати декларацію канонічним текстом (UTF-8, LF, без коментарів).
  Ті самі правила, що й у читанні; результат читається назад без втрат. }
function BazarSystemDeclSerialize(const Decl: TSystemDecl;
  var Text, ErrorText: string): Boolean;

implementation

uses
  SysUtils, vy_card, vy_package_id;

const
  DeclFormatVersion = '1';
  DeclMaxBytes = 1024 * 1024;
  DeclMaxPackages = 4096;
  DeclMaxServices = 4096;
  DeclMaxSettings = 4096;

  { Ранги канонічного порядку: менший ранг мусить іти раніше. }
  KindDeclaration = 0;
  KindSystemName = 1;
  KindCpuLevel = 2;
  KindPackageCount = 3;
  KindPackage = 4;
  KindSource = 5;
  KindProject = 6;
  KindCompiler = 7;
  KindServiceCount = 8;
  KindService = 9;
  KindSetting = 10;
  KindBootLoader = 11;
  KindBootKernel = 12;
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
  else if Copy(Key, 1, 8) = 'service.' then
  begin
    KeyKind := KindService;
    Suffix := Copy(Key, 9, MaxInt);
    if not ParseSmallPositive(Suffix, DeclMaxServices, Ordinal) then
      Ordinal := 0;
  end
  else if Copy(Key, 1, 8) = 'setting.' then
    KeyKind := KindSetting;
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
     (Length(Decl.Compilers) <> 0) then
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
  PackageCount, ServiceCount: LongInt;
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
  SetLength(Decl.Services, 0);
  SetLength(Decl.SettingKeys, 0);
  SetLength(Decl.SettingValues, 0);
  Decl.BootLoader := '';
  Decl.BootKernel := '';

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
    if Length(Keys) > DeclMaxPackages + DeclMaxServices + DeclMaxSettings + 8 then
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
  if not HasCpuLevel then
  begin
    ErrorText := 'декларація не містить system.cpu-level';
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
    'system.name=' + Decl.Name + #10 +
    'system.cpu-level=v' + IntToStr(LongInt(Decl.CpuLevel)) + #10 +
    'package-count=' + IntToStr(Length(Decl.PackageIds)) + #10;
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
  Text := Text + 'boot.loader=' + Decl.BootLoader + #10 +
    'boot.kernel=' + Decl.BootKernel + #10;

  if Length(Text) > DeclMaxBytes then
  begin
    Text := '';
    ErrorText := 'декларація виходить більшою за 1 MiB';
    Exit;
  end;
  BazarSystemDeclSerialize := True;
end;

end.
