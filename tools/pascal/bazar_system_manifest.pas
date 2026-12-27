{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Bazar system generation manifest.

  The manifest is a deterministic description of an exact package set. It does
  not activate a generation, write to a store, or perform rollback. Every
  package ID must be present in the supplied bazar-cache index.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_system_manifest;

interface

uses
  bazar_system_config;

type
  TSystemPackageIds = array of string;

  TSystemManifest = record
    Generation: QWord;
    HasPrevious: Boolean;
    PreviousGeneration: QWord;
    PackageIds: TSystemPackageIds;
    { Типові налаштування (ADR 0049, п.7). HasConfig=False - у маніфесті
      немає жодного ключа config.*, і тоді він байт-ідентичний старому. }
    HasConfig: Boolean;
    ConfigEntries: TSystemConfigEntries;
    ConfigDigest: string;      { 'sha256:' + 64 hex від канонічного блоку }
  end;

{ Parse the two-column index.txt published on the bazar-cache branch. }
function BazarCacheIndexParse(const Text: string;
  var PackageIds: TSystemPackageIds; var ErrorText: string): Boolean;

{ Build a deterministic first-generation package manifest from every package
  in the supplied bazar-cache index. PreviousGeneration is ignored only when
  HasPrevious is False. }
function BazarSystemManifestBuild(const CacheIndexText: string;
  Generation, PreviousGeneration: QWord; HasPrevious: Boolean;
  var ManifestText, ErrorText: string): Boolean;

{ Те саме, що BazarSystemManifestBuild, але з блоком налаштувань із
  декларації. Config.HasConfig=False дає маніфест без ключів config.*. }
function BazarSystemManifestBuildConfig(const CacheIndexText: string;
  const Config: TSystemConfig; Generation, PreviousGeneration: QWord;
  HasPrevious: Boolean; var ManifestText, ErrorText: string): Boolean;

{ Parse a manifest and require every package ID to be admitted by CacheIndexText.
  Маніфест без ключів config.* лишається допустимим; блок config.N
  перевіряється на канонічність і на збіг config-digest. }
function BazarSystemManifestParse(const ManifestText, CacheIndexText: string;
  var Manifest: TSystemManifest; var ErrorText: string): Boolean;

{ Той самий розбір, що й BazarSystemManifestParse, але без індексу кешу:
  перевіряються синтаксис, номери, зв'язки поколінь і граматика ID, а
  належність до index.txt - ні. Потрібно там, де індексу поруч немає, а є
  лише маніфест покоління (активація покоління, bazar_system_profile). }
function BazarSystemManifestRead(const ManifestText: string;
  var Manifest: TSystemManifest; var ErrorText: string): Boolean;

{ Serialize a manifest after checking generation links, package IDs and
  membership in the already parsed cache index. }
function BazarSystemManifestSerialize(const Manifest: TSystemManifest;
  const AllowedIds: TSystemPackageIds; var ManifestText,
  ErrorText: string): Boolean;

implementation

uses
  SysUtils, vy_card;

const
  ManifestFormatVersion = '1';
  ManifestSource = 'bazar-cache';
  ManifestMaxBytes = 1024 * 1024;
  ManifestMaxPackages = 4096;
  Nix32Alphabet = '0123456789abcdfghijklmnpqrsvwxyz';

type
  TManifestStringArray = array of string;
  TBooleanArray = array of Boolean;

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

function IsNix32NarInfoName(const Value: string): Boolean;
var
  I: SizeInt;
begin
  IsNix32NarInfoName := False;
  if Length(Value) <> 40 then
    Exit;
  if Copy(Value, 33, 8) <> '.narinfo' then
    Exit;
  for I := 1 to 32 do
    if Pos(Value[I], Nix32Alphabet) = 0 then
      Exit;
  IsNix32NarInfoName := True;
end;

function IndexOfId(const Id: string; const Ids: TSystemPackageIds): LongInt;
var
  I: LongInt;
begin
  for I := 0 to Length(Ids) - 1 do
    if Ids[I] = Id then
      Exit(I);
  IndexOfId := -1;
end;

function ParseUnsigned(const Value: string; var Number: QWord): Boolean;
var
  I: SizeInt;
  Digit: QWord;
begin
  ParseUnsigned := False;
  Number := 0;
  if (Value = '') or (Length(Value) > 19) then
    Exit;
  if (Length(Value) > 1) and (Value[1] = '0') then
    Exit;
  for I := 1 to Length(Value) do
  begin
    if not (Value[I] in ['0'..'9']) then
      Exit;
    Digit := QWord(Ord(Value[I]) - Ord('0'));
    if Number > (QWord(High(Int64)) - Digit) div 10 then
      Exit;
    Number := Number * 10 + Digit;
  end;
  ParseUnsigned := Number > 0;
end;

function ParseSmallPositive(const Value: string; Maximum: LongInt;
  var Number: LongInt): Boolean;
var
  Parsed: QWord;
begin
  Number := 0;
  ParseSmallPositive := ParseUnsigned(Value, Parsed) and (Parsed <= QWord(Maximum));
  if ParseSmallPositive then
    Number := LongInt(Parsed);
end;

function IsManifestKeyChar(C: Char): Boolean;
begin
  IsManifestKeyChar := (C in ['a'..'z', '0'..'9', '.']);
end;

function IsManifestValueChar(C: Char): Boolean;
begin
  IsManifestValueChar := (Ord(C) >= 32) and (Ord(C) <> 127) and (C <> '=');
end;

function FindField(const Keys, Values: TManifestStringArray; const Key: string;
  var Value: string): Boolean;
var
  I: LongInt;
begin
  for I := 0 to Length(Keys) - 1 do
    if Keys[I] = Key then
    begin
      Value := Values[I];
      Exit(True);
    end;
  Value := '';
  FindField := False;
end;

function BazarCacheIndexParse(const Text: string;
  var PackageIds: TSystemPackageIds; var ErrorText: string): Boolean;
var
  Position, Separator: SizeInt;
  Line, PackageId, NarInfoName: string;
  I: LongInt;
begin
  BazarCacheIndexParse := False;
  SetLength(PackageIds, 0);
  ErrorText := '';
  if (Text = '') or (Length(Text) > ManifestMaxBytes) then
  begin
    ErrorText := 'index.txt має бути непорожнім і не більшим за 1 MiB';
    Exit;
  end;

  Position := 1;
  while NextLine(Text, Position, Line) do
  begin
    if (Line = '') or HasControl(Line) then
    begin
      ErrorText := 'index.txt містить порожній рядок або керівний символ';
      Exit;
    end;
    Separator := Pos(' ', Line);
    if (Separator <= 1) or (Separator >= Length(Line)) then
    begin
      ErrorText := 'рядок index.txt має містити ID і назву narinfo через один пробіл';
      Exit;
    end;
    PackageId := Copy(Line, 1, Separator - 1);
    NarInfoName := Copy(Line, Separator + 1, MaxInt);
    if Pos(' ', NarInfoName) > 0 then
    begin
      ErrorText := 'рядок index.txt містить зайві поля';
      Exit;
    end;
    if not CardPackageIdValid(PackageId) then
    begin
      ErrorText := 'index.txt містить недопустимий package ID: ' + PackageId;
      Exit;
    end;
    if not IsNix32NarInfoName(NarInfoName) then
    begin
      ErrorText := 'index.txt містить недопустиму назву narinfo для ' + PackageId;
      Exit;
    end;
    if IndexOfId(PackageId, PackageIds) >= 0 then
    begin
      ErrorText := 'index.txt містить повторний package ID: ' + PackageId;
      Exit;
    end;
    if Length(PackageIds) >= ManifestMaxPackages then
    begin
      ErrorText := 'index.txt містить забагато пакетів';
      Exit;
    end;
    SetLength(PackageIds, Length(PackageIds) + 1);
    PackageIds[High(PackageIds)] := PackageId;
  end;

  if Length(PackageIds) = 0 then
  begin
    ErrorText := 'index.txt не містить пакетів';
    Exit;
  end;
  BazarCacheIndexParse := True;
end;

function BazarSystemManifestSerialize(const Manifest: TSystemManifest;
  const AllowedIds: TSystemPackageIds; var ManifestText,
  ErrorText: string): Boolean;
var
  I, J: LongInt;
  ConfigBlock, ConfigDigest: string;
begin
  BazarSystemManifestSerialize := False;
  ManifestText := '';
  ErrorText := '';

  if (Manifest.Generation = 0) or
     (Manifest.Generation > QWord(High(Int64))) then
  begin
    ErrorText := 'generation має бути додатним цілим числом';
    Exit;
  end;
  if Manifest.HasPrevious then
  begin
    if (Manifest.PreviousGeneration = 0) or
       (Manifest.PreviousGeneration >= Manifest.Generation) or
       (Manifest.PreviousGeneration > QWord(High(Int64))) then
    begin
      ErrorText := 'previous має посилатися на додатне попереднє покоління';
      Exit;
    end;
  end
  else if Manifest.PreviousGeneration <> 0 then
  begin
    ErrorText := 'previous має бути відсутнім, коли HasPrevious=False';
    Exit;
  end;

  if (Length(Manifest.PackageIds) = 0) or
     (Length(Manifest.PackageIds) > ManifestMaxPackages) then
  begin
    ErrorText := 'маніфест має містити від 1 до 4096 пакетів';
    Exit;
  end;
  if Length(AllowedIds) = 0 then
  begin
    ErrorText := 'список дозволених пакетів порожній';
    Exit;
  end;

  for I := 0 to Length(Manifest.PackageIds) - 1 do
  begin
    if not CardPackageIdValid(Manifest.PackageIds[I]) then
    begin
      ErrorText := 'маніфест містить недопустимий package ID: ' +
        Manifest.PackageIds[I];
      Exit;
    end;
    if IndexOfId(Manifest.PackageIds[I], AllowedIds) < 0 then
    begin
      ErrorText := 'package ID відсутній у bazar-cache index.txt: ' +
        Manifest.PackageIds[I];
      Exit;
    end;
    for J := 0 to I - 1 do
      if Manifest.PackageIds[J] = Manifest.PackageIds[I] then
      begin
        ErrorText := 'маніфест містить повторний package ID: ' +
          Manifest.PackageIds[I];
        Exit;
      end;
  end;

  { Блок налаштувань або є весь, або його немає зовсім; digest мусить
    збігатися з канонічним текстом блоку. }
  ConfigBlock := '';
  ConfigDigest := '';
  if Manifest.HasConfig then
  begin
    if not BazarSystemConfigBlockBuild(Manifest.ConfigEntries, ConfigBlock,
      ErrorText) then
      Exit;
    ConfigDigest := BazarSystemConfigBlockDigest(ConfigBlock);
    if Manifest.ConfigDigest <> ConfigDigest then
    begin
      ErrorText := 'config-digest не відповідає блоку config';
      Exit;
    end;
  end
  else if (Length(Manifest.ConfigEntries) <> 0) or
          (Manifest.ConfigDigest <> '') then
  begin
    ErrorText := 'налаштування є, але HasConfig=False';
    Exit;
  end;

  ManifestText := 'manifest=' + ManifestFormatVersion + #10 +
    'source=' + ManifestSource + #10 +
    'generation=' + IntToStr(Int64(Manifest.Generation)) + #10;
  if Manifest.HasPrevious then
    ManifestText := ManifestText + 'previous=' +
      IntToStr(Int64(Manifest.PreviousGeneration)) + #10
  else
    ManifestText := ManifestText + 'previous=none' + #10;
  ManifestText := ManifestText + 'package.count=' +
    IntToStr(Length(Manifest.PackageIds)) + #10;
  for I := 0 to Length(Manifest.PackageIds) - 1 do
    ManifestText := ManifestText + 'package.' + IntToStr(I + 1) +
      '=' + Manifest.PackageIds[I] + #10;
  if Manifest.HasConfig then
    ManifestText := ManifestText + ConfigBlock +
      'config-digest=' + ConfigDigest + #10;
  BazarSystemManifestSerialize := True;
end;

function BazarSystemManifestBuild(const CacheIndexText: string;
  Generation, PreviousGeneration: QWord; HasPrevious: Boolean;
  var ManifestText, ErrorText: string): Boolean;
var
  AllowedIds: TSystemPackageIds;
  Manifest: TSystemManifest;
  I: LongInt;
begin
  BazarSystemManifestBuild := False;
  ManifestText := '';
  ErrorText := '';
  if not BazarCacheIndexParse(CacheIndexText, AllowedIds, ErrorText) then
    Exit;

  Manifest.Generation := Generation;
  Manifest.HasPrevious := HasPrevious;
  Manifest.PreviousGeneration := PreviousGeneration;
  SetLength(Manifest.PackageIds, Length(AllowedIds));
  for I := 0 to Length(AllowedIds) - 1 do
    Manifest.PackageIds[I] := AllowedIds[I];
  Manifest.HasConfig := False;
  SetLength(Manifest.ConfigEntries, 0);
  Manifest.ConfigDigest := '';
  BazarSystemManifestBuild := BazarSystemManifestSerialize(Manifest, AllowedIds,
    ManifestText, ErrorText);
end;

function BazarSystemManifestBuildConfig(const CacheIndexText: string;
  const Config: TSystemConfig; Generation, PreviousGeneration: QWord;
  HasPrevious: Boolean; var ManifestText, ErrorText: string): Boolean;
var
  AllowedIds: TSystemPackageIds;
  Manifest: TSystemManifest;
  I: LongInt;
begin
  BazarSystemManifestBuildConfig := False;
  ManifestText := '';
  ErrorText := '';
  if not BazarCacheIndexParse(CacheIndexText, AllowedIds, ErrorText) then
    Exit;

  Manifest.Generation := Generation;
  Manifest.HasPrevious := HasPrevious;
  Manifest.PreviousGeneration := PreviousGeneration;
  SetLength(Manifest.PackageIds, Length(AllowedIds));
  for I := 0 to Length(AllowedIds) - 1 do
    Manifest.PackageIds[I] := AllowedIds[I];
  Manifest.HasConfig := Config.HasConfig;
  SetLength(Manifest.ConfigEntries, Length(Config.Entries));
  for I := 0 to Length(Config.Entries) - 1 do
    Manifest.ConfigEntries[I] := Config.Entries[I];
  Manifest.ConfigDigest := Config.Digest;
  BazarSystemManifestBuildConfig := BazarSystemManifestSerialize(Manifest,
    AllowedIds, ManifestText, ErrorText);
end;

{ Ключ config.N: сім префікса config. і номер 1..ConfigMaxEntries. }
function IsConfigNumberKey(const Key: string): Boolean;
var
  Suffix: string;
  Ordinal: LongInt;
begin
  IsConfigNumberKey := False;
  if Copy(Key, 1, 7) <> 'config.' then
    Exit;
  Suffix := Copy(Key, 8, MaxInt);
  if (Suffix = '') or ((Length(Suffix) > 1) and (Suffix[1] = '0')) then
    Exit;
  if not ParseSmallPositive(Suffix, ConfigMaxEntries, Ordinal) then
    Exit;
  IsConfigNumberKey := True;
end;

{ Ключ маніфесту: малі латинські, цифри, крапка; дефіс лише в config-digest. }
function IsManifestKeyValid(const Key: string): Boolean;
var
  I: LongInt;
begin
  IsManifestKeyValid := False;
  if Key = '' then
    Exit;
  for I := 1 to Length(Key) do
    if not IsManifestKeyChar(Key[I]) and
       not ((Key = 'config-digest') and (Key[I] = '-')) then
      Exit;
  IsManifestKeyValid := True;
end;

function BazarSystemManifestParse(const ManifestText, CacheIndexText: string;
  var Manifest: TSystemManifest; var ErrorText: string): Boolean;
var
  AllowedIds: TSystemPackageIds;
  Keys, Values, ConfigValues: TManifestStringArray;
  PackageSeen, ConfigSeen: TBooleanArray;
  Position, EqualAt: SizeInt;
  I, J, PackageCount, Ordinal, ConfigCount, ConfigOrdinal: LongInt;
  ExpectedKeys: LongInt;
  Line, Key, Value, Suffix: string;
  FieldCount: LongInt;
  Parsed: QWord;
  GenerationText, PreviousText: string;
  ConfigCountText, ConfigDigestText: string;
  ConfigBlock, ConfigDigest: string;
  ConfigEntries: TSystemConfigEntries;
  HasConfigCount, HasConfigDigest: Boolean;
begin
  BazarSystemManifestParse := False;
  ErrorText := '';
  Manifest.Generation := 0;
  Manifest.HasPrevious := False;
  Manifest.PreviousGeneration := 0;
  SetLength(Manifest.PackageIds, 0);
  Manifest.HasConfig := False;
  SetLength(Manifest.ConfigEntries, 0);
  Manifest.ConfigDigest := '';

  if not BazarCacheIndexParse(CacheIndexText, AllowedIds, ErrorText) then
    Exit;
  if (ManifestText = '') or (Length(ManifestText) > ManifestMaxBytes) then
  begin
    ErrorText := 'маніфест має бути непорожнім і не більшим за 1 MiB';
    Exit;
  end;

  SetLength(Keys, 0);
  SetLength(Values, 0);
  Position := 1;
  while NextLine(ManifestText, Position, Line) do
  begin
    if Line = '' then
      Continue;
    if Line[1] = '#' then
      Continue;
    if HasControl(Line) then
    begin
      ErrorText := 'маніфест містить керівний символ';
      Exit;
    end;
    EqualAt := Pos('=', Line);
    if (EqualAt <= 1) or (EqualAt >= Length(Line)) then
    begin
      ErrorText := 'рядок маніфесту має формат ключ=значення';
      Exit;
    end;
    Key := Copy(Line, 1, EqualAt - 1);
    Value := Copy(Line, EqualAt + 1, MaxInt);
    { config.N=ключ=значення має другу '='; решта ключів - ні. }
    if (Pos('=', Value) > 0) and not IsConfigNumberKey(Key) then
    begin
      ErrorText := 'рядок маніфесту має формат ключ=значення';
      Exit;
    end;
    if not IsManifestKeyValid(Key) then
    begin
      ErrorText := 'маніфест містить недопустимий ключ: ' + Key;
      Exit;
    end;
    if not IsConfigNumberKey(Key) then
      for I := 1 to Length(Value) do
        if not IsManifestValueChar(Value[I]) then
        begin
          ErrorText := 'маніфест містить недопустиме значення для ' + Key;
          Exit;
        end;
    if FindField(Keys, Values, Key, Value) then
    begin
      ErrorText := 'маніфест містить повторний ключ: ' + Key;
      Exit;
    end;
    SetLength(Keys, Length(Keys) + 1);
    SetLength(Values, Length(Values) + 1);
    Keys[High(Keys)] := Key;
    Values[High(Values)] := Copy(Line, EqualAt + 1, MaxInt);
    if Length(Keys) > ManifestMaxPackages + ConfigMaxEntries + 7 then
    begin
      ErrorText := 'маніфест містить забагато полів';
      Exit;
    end;
  end;

  if not FindField(Keys, Values, 'manifest', Value) or
     (Value <> ManifestFormatVersion) then
  begin
    ErrorText := 'невідома або відсутня версія маніфесту';
    Exit;
  end;
  if not FindField(Keys, Values, 'source', Value) or
     (Value <> ManifestSource) then
  begin
    ErrorText := 'source має бути bazar-cache';
    Exit;
  end;
  if not FindField(Keys, Values, 'generation', GenerationText) or
     not ParseUnsigned(GenerationText, Parsed) then
  begin
    ErrorText := 'generation має бути додатним канонічним цілим числом';
    Exit;
  end;
  Manifest.Generation := Parsed;

  if not FindField(Keys, Values, 'previous', PreviousText) then
  begin
    ErrorText := 'маніфест не містить previous';
    Exit;
  end;
  if PreviousText = 'none' then
  begin
    Manifest.HasPrevious := False;
    Manifest.PreviousGeneration := 0;
  end
  else
  begin
    if not ParseUnsigned(PreviousText, Parsed) or
       (Parsed >= Manifest.Generation) then
    begin
      ErrorText := 'previous має посилатися на додатне попереднє покоління';
      Exit;
    end;
    Manifest.HasPrevious := True;
    Manifest.PreviousGeneration := Parsed;
  end;

  if not FindField(Keys, Values, 'package.count', Value) or
     not ParseSmallPositive(Value, ManifestMaxPackages, PackageCount) then
  begin
    ErrorText := 'package.count має бути числом від 1 до 4096';
    Exit;
  end;

  { Блок налаштувань необов'язковий: або обидва ключі, або жодного. }
  HasConfigCount := FindField(Keys, Values, 'config.count', ConfigCountText);
  HasConfigDigest := FindField(Keys, Values, 'config-digest', ConfigDigestText);
  if HasConfigCount <> HasConfigDigest then
  begin
    ErrorText := 'маніфест має містити config.count і config-digest разом';
    Exit;
  end;
  ConfigCount := 0;
  ExpectedKeys := PackageCount + 5;
  if HasConfigCount then
  begin
    if not ParseSmallPositive(ConfigCountText, ConfigMaxEntries, ConfigCount)
    then
    begin
      ErrorText := 'config.count має бути числом від 1 до ' +
        IntToStr(ConfigMaxEntries);
      Exit;
    end;
    ExpectedKeys := ExpectedKeys + ConfigCount + 2;
  end;
  if Length(Keys) <> ExpectedKeys then
  begin
    if HasConfigCount then
      ErrorText := 'кількість полів package.N і config.N не відповідає лічильникам'
    else
      ErrorText := 'кількість полів package.N не відповідає package.count';
    Exit;
  end;

  SetLength(PackageSeen, PackageCount + 1);
  SetLength(Manifest.PackageIds, PackageCount);
  for I := 0 to PackageCount do
    PackageSeen[I] := False;
  SetLength(ConfigValues, ConfigCount + 1);
  SetLength(ConfigSeen, ConfigCount + 1);
  for I := 0 to ConfigCount do
  begin
    ConfigValues[I] := '';
    ConfigSeen[I] := False;
  end;

  FieldCount := 0;
  ConfigOrdinal := 0;
  for I := 0 to Length(Keys) - 1 do
  begin
    if (Keys[I] = 'manifest') or (Keys[I] = 'source') or
       (Keys[I] = 'generation') or (Keys[I] = 'previous') or
       (Keys[I] = 'package.count') or (Keys[I] = 'config.count') or
       (Keys[I] = 'config-digest') then
      Continue;
    if Copy(Keys[I], 1, 7) = 'config.' then
    begin
      Suffix := Copy(Keys[I], 8, MaxInt);
      if (Suffix = '') or
         ((Length(Suffix) > 1) and (Suffix[1] = '0')) or
         not ParseSmallPositive(Suffix, ConfigCount, Ordinal) then
      begin
        ErrorText := 'недопустимий номер config.N: ' + Keys[I];
        Exit;
      end;
      if ConfigSeen[Ordinal] then
      begin
        ErrorText := 'маніфест містить повторний номер config.N: ' + Keys[I];
        Exit;
      end;
      ConfigSeen[Ordinal] := True;
      ConfigValues[Ordinal] := Values[I];
      Inc(ConfigOrdinal);
      Continue;
    end;
    if Copy(Keys[I], 1, 8) <> 'package.' then
    begin
      ErrorText := 'невідомий ключ маніфесту: ' + Keys[I];
      Exit;
    end;
    Suffix := Copy(Keys[I], 9, MaxInt);
    if (Suffix = '') or
       ((Length(Suffix) > 1) and (Suffix[1] = '0')) or
       not ParseSmallPositive(Suffix, PackageCount, Ordinal) then
    begin
      ErrorText := 'недопустимий номер package.N: ' + Keys[I];
      Exit;
    end;
    if PackageSeen[Ordinal] then
    begin
      ErrorText := 'маніфест містить повторний номер package.N: ' + Keys[I];
      Exit;
    end;
    PackageSeen[Ordinal] := True;
    Inc(FieldCount);
    Manifest.PackageIds[Ordinal - 1] := Values[I];
  end;

  if FieldCount <> PackageCount then
  begin
    ErrorText := 'у package.N є діра або зайвий запис';
    Exit;
  end;
  for I := 1 to PackageCount do
    if not PackageSeen[I] then
    begin
      ErrorText := 'у package.N пропущено номер ' + IntToStr(I);
      Exit;
    end;

  { Блок налаштувань: канонічний текст, його sha256 і звірка digest. }
  if HasConfigCount then
  begin
    if ConfigOrdinal <> ConfigCount then
    begin
      ErrorText := 'у config.N є діра або зайвий запис';
      Exit;
    end;
    ConfigBlock := 'config.count=' + IntToStr(ConfigCount) + #10;
    for I := 1 to ConfigCount do
    begin
      if not ConfigSeen[I] then
      begin
        ErrorText := 'у config.N пропущено номер ' + IntToStr(I);
        Exit;
      end;
      ConfigBlock := ConfigBlock + 'config.' + IntToStr(I) + '=' +
        ConfigValues[I] + #10;
    end;
    if not BazarSystemConfigBlockParse(ConfigBlock, ConfigEntries, ErrorText)
    then
      Exit;
    ConfigDigest := BazarSystemConfigBlockDigest(ConfigBlock);
    if ConfigDigestText <> ConfigDigest then
    begin
      ErrorText := 'config-digest не відповідає блоку config';
      Exit;
    end;
    Manifest.HasConfig := True;
    SetLength(Manifest.ConfigEntries, Length(ConfigEntries));
    for I := 0 to Length(ConfigEntries) - 1 do
      Manifest.ConfigEntries[I] := ConfigEntries[I];
    Manifest.ConfigDigest := ConfigDigest;
  end;

  for I := 0 to PackageCount - 1 do
  begin
    if not CardPackageIdValid(Manifest.PackageIds[I]) then
    begin
      ErrorText := 'недопустимий package ID: ' + Manifest.PackageIds[I];
      Exit;
    end;
    if IndexOfId(Manifest.PackageIds[I], AllowedIds) < 0 then
    begin
      ErrorText := 'package ID відсутній у bazar-cache index.txt: ' +
        Manifest.PackageIds[I];
      Exit;
    end;
    for J := 0 to I - 1 do
      if Manifest.PackageIds[J] = Manifest.PackageIds[I] then
      begin
        ErrorText := 'маніфест містить повторний package ID: ' +
          Manifest.PackageIds[I];
        Exit;
      end;
  end;

  BazarSystemManifestParse := True;
end;

{ Індекс-заглушка з самих ID маніфесту: BazarSystemManifestParse звіряє
  належність до index.txt, а тут індексу немає - тож будуємо його з
  package.N, щоб не дублювати розбір. }
function BazarSystemManifestRead(const ManifestText: string;
  var Manifest: TSystemManifest; var ErrorText: string): Boolean;
var
  Position, EqualAt: SizeInt;
  Line, Key, Value, IndexText: string;
begin
  BazarSystemManifestRead := False;
  ErrorText := '';
  IndexText := '';
  Position := 1;
  while NextLine(ManifestText, Position, Line) do
  begin
    if (Line = '') or (Line[1] = '#') then
      Continue;
    EqualAt := Pos('=', Line);
    if EqualAt <= 1 then
      Continue;
    Key := Copy(Line, 1, EqualAt - 1);
    Value := Copy(Line, EqualAt + 1, MaxInt);
    if (Copy(Key, 1, 8) = 'package.') and (Length(Key) > 8) and
       (Key <> 'package.count') then
      IndexText := IndexText + Value + ' 00000000000000000000000000000000.narinfo' + #10;
  end;
  if IndexText = '' then
  begin
    ErrorText := 'маніфест не містить package.N';
    Exit;
  end;
  BazarSystemManifestRead := BazarSystemManifestParse(ManifestText, IndexText,
    Manifest, ErrorText);
end;

end.
