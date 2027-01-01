{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Декларативні налаштування системи Bazar (ADR 0049, крок 5, п.7).

  Декларація - текст ключ=значення, як system.manifest:
    language=uk            мова системи, рівно один рядок, обов'язково
    service.N=ім'я         служби, N від 1 без пропусків
    user.N=ім'я            користувачі, N від 1 без пропусків
    screen.НАЗВА=значення  типові значення екрана
  Порожні рядки й рядки з '#' - коментарі. Невідомий ключ, повтор, діра в
  номерах, керівний символ, завеликий текст - відмова з причиною.

  Канонічний блок маніфесту (детермінований порядок: language, service.N,
  user.N, screen.НАЗВА за абеткою):
    config.count=N
    config.N=ключ=значення
  Digest блоку - sha256 його канонічного тексту, рядок
  config-digest=sha256:<64 hex> у маніфесті.

  Це лише ТИПОВІ значення в маніфесті покоління. Стан служби лишається в
  /var/lib/vyshnia/settings.conf (ADR 0018, STATELESS-CONFIGURATION), і
  відкат покоління його не чіпає: модуль не читає й не пише той файл.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_system_config;

interface

const
  ConfigDeclarationMaxBytes = 64 * 1024;
  ConfigMaxEntries = 256;
  ConfigMaxNameLen = 64;
  ConfigDigestPrefix = 'sha256:';
  ConfigDigestHexLen = 64;

type
  TSystemConfigEntry = record
    Key: string;
    Value: string;
  end;
  TSystemConfigEntries = array of TSystemConfigEntry;

  TSystemConfig = record
    HasConfig: Boolean;
    Entries: TSystemConfigEntries;
    BlockText: string;    { канонічний блок config.count=N + config.N=... }
    Digest: string;       { 'sha256:' + 64 hex; '' коли HasConfig=False }
  end;

{ Розібрати декларацію налаштувань у канонічний блок і digest.
  Порожній, завеликий чи хибний текст - відмова з причиною. }
function BazarSystemConfigParseDeclaration(const DeclarationText: string;
  var Config: TSystemConfig; var ErrorText: string): Boolean;

{ Зібрати канонічний блок із записів: ключі мусять бути допустимі, без
  повторів і вже в канонічному порядку. }
function BazarSystemConfigBlockBuild(const Entries: TSystemConfigEntries;
  var BlockText: string; var ErrorText: string): Boolean;

{ Digest канонічного блоку: 'sha256:' + 64 малі hex. }
function BazarSystemConfigBlockDigest(const BlockText: string): string;

{ Розібрати канонічний блок (config.count=N і config.N=ключ=значення). }
function BazarSystemConfigBlockParse(const BlockText: string;
  var Entries: TSystemConfigEntries; var ErrorText: string): Boolean;

{ Вийняти блок налаштувань із тексту маніфесту й звірити config-digest.
  Маніфест без жодного ключа config.* дає HasConfig=False і True. }
function BazarSystemConfigFromManifest(const ManifestText: string;
  var Config: TSystemConfig; var ErrorText: string): Boolean;

{ Декларація (ключ=значення) для друку: типові значення покоління. }
function BazarSystemConfigRender(const Config: TSystemConfig;
  var Text, ErrorText: string): Boolean;

implementation

uses
  SysUtils, bazar_sha256;

const
  KindLanguage = 0;
  KindService = 1;
  KindUser = 2;
  KindScreen = 3;
  FirstServiceChars = 'abcdefghijklmnopqrstuvwxyz0123456789';
  FirstUserChars = 'abcdefghijklmnopqrstuvwxyz_';
  FirstScreenChars = 'abcdefghijklmnopqrstuvwxyz';

type
  TKeyInfo = record
    Kind: Byte;
    Index: LongInt;
    Name: string;
  end;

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

{ Номер 1..ConfigMaxEntries: лише десяткові цифри, без нуля попереду. }
function ParseIndex(const Text: string; var Number: LongInt): Boolean;
var
  I: SizeInt;
  Acc: LongInt;
begin
  ParseIndex := False;
  Number := 0;
  if (Text = '') or (Length(Text) > 3) then
    Exit;
  if Text[1] = '0' then
    Exit;
  Acc := 0;
  for I := 1 to Length(Text) do
  begin
    if not (Text[I] in ['0'..'9']) then
      Exit;
    Acc := Acc * 10 + (Ord(Text[I]) - Ord('0'));
  end;
  if (Acc < 1) or (Acc > ConfigMaxEntries) then
    Exit;
  Number := Acc;
  ParseIndex := True;
end;

function NameChar(C: Char): Boolean;
begin
  NameChar := C in ['a'..'z', '0'..'9', '_', '-', '.'];
end;

{ Ім'я служби, користувача чи ключа екрана: малі латинські, цифри, _ - . }
function NameValid(const Name, FirstChars: string): Boolean;
var
  I: SizeInt;
begin
  NameValid := False;
  if (Name = '') or (Length(Name) > ConfigMaxNameLen) then
    Exit;
  if Pos(Name[1], FirstChars) = 0 then
    Exit;
  for I := 2 to Length(Name) do
    if not NameChar(Name[I]) then
      Exit;
  NameValid := True;
end;

{ Значення: без керівних символів, без '=' і без пробілів по краях. }
function ValueValid(const Value: string): Boolean;
var
  I: SizeInt;
begin
  ValueValid := False;
  if (Value = '') or (Value <> Trim(Value)) then
    Exit;
  for I := 1 to Length(Value) do
    if (Ord(Value[I]) < 32) or (Ord(Value[I]) = 127) or (Value[I] = '=') then
      Exit;
  ValueValid := True;
end;

function LanguageValid(const Value: string): Boolean;
begin
  LanguageValid := (Length(Value) = 2) and (Value[1] in ['a'..'z']) and
    (Value[2] in ['a'..'z']);
end;

function ClassifyKey(const Key: string; var Info: TKeyInfo): Boolean;
var
  Suffix: string;
begin
  ClassifyKey := False;
  Info.Kind := KindLanguage;
  Info.Index := 0;
  Info.Name := '';
  if Key = 'language' then
    Exit(True);
  if Copy(Key, 1, 8) = 'service.' then
  begin
    Suffix := Copy(Key, 9, MaxInt);
    if not ParseIndex(Suffix, Info.Index) then
      Exit;
    Info.Kind := KindService;
    Exit(True);
  end;
  if Copy(Key, 1, 5) = 'user.' then
  begin
    Suffix := Copy(Key, 6, MaxInt);
    if not ParseIndex(Suffix, Info.Index) then
      Exit;
    Info.Kind := KindUser;
    Exit(True);
  end;
  if Copy(Key, 1, 7) = 'screen.' then
  begin
    Suffix := Copy(Key, 8, MaxInt);
    if not NameValid(Suffix, FirstScreenChars) then
      Exit;
    Info.Kind := KindScreen;
    Info.Name := Suffix;
    Exit(True);
  end;
end;

{ Значення запису за його ключем. }
function EntryValueValid(const Info: TKeyInfo; const Value: string): Boolean;
begin
  case Info.Kind of
    KindLanguage: EntryValueValid := LanguageValid(Value);
    KindService: EntryValueValid := NameValid(Value, FirstServiceChars);
    KindUser: EntryValueValid := NameValid(Value, FirstUserChars);
  else
    EntryValueValid := ValueValid(Value);
  end;
end;

{ Канонічний порядок: language, service.N, user.N, screen.НАЗВА за абеткою. }
function CompareKeys(const A, B: TSystemConfigEntry): LongInt;
var
  InfoA, InfoB: TKeyInfo;
begin
  ClassifyKey(A.Key, InfoA);
  ClassifyKey(B.Key, InfoB);
  if InfoA.Kind <> InfoB.Kind then
  begin
    if InfoA.Kind < InfoB.Kind then
      CompareKeys := -1
    else
      CompareKeys := 1;
    Exit;
  end;
  case InfoA.Kind of
    KindService, KindUser:
      if InfoA.Index < InfoB.Index then
        CompareKeys := -1
      else if InfoA.Index > InfoB.Index then
        CompareKeys := 1
      else
        CompareKeys := 0;
    KindScreen:
      CompareKeys := CompareStr(InfoA.Name, InfoB.Name);
  else
    CompareKeys := 0;
  end;
end;

function BazarSystemConfigBlockDigest(const BlockText: string): string;
begin
  BazarSystemConfigBlockDigest := ConfigDigestPrefix + Sha256String(BlockText);
end;

function BazarSystemConfigBlockBuild(const Entries: TSystemConfigEntries;
  var BlockText: string; var ErrorText: string): Boolean;
var
  I, J: LongInt;
  Info, InfoJ: TKeyInfo;
  Text: string;
begin
  BazarSystemConfigBlockBuild := False;
  BlockText := '';
  ErrorText := '';
  if (Length(Entries) = 0) or (Length(Entries) > ConfigMaxEntries) then
  begin
    ErrorText := 'налаштувань має бути від 1 до ' +
      IntToStr(ConfigMaxEntries);
    Exit;
  end;
  for I := 0 to Length(Entries) - 1 do
  begin
    if not ClassifyKey(Entries[I].Key, Info) then
    begin
      ErrorText := 'недопустимий ключ налаштувань: ' + Entries[I].Key;
      Exit;
    end;
    if not EntryValueValid(Info, Entries[I].Value) then
    begin
      ErrorText := 'недопустиме значення налаштування ' + Entries[I].Key +
        ': ' + Entries[I].Value;
      Exit;
    end;
    for J := 0 to I - 1 do
      if Entries[J].Key = Entries[I].Key then
      begin
        ErrorText := 'повторний ключ налаштувань: ' + Entries[I].Key;
        Exit;
      end;
    if I > 0 then
    begin
      if CompareKeys(Entries[I - 1], Entries[I]) >= 0 then
      begin
        ErrorText := 'блок config не в канонічному порядку: ' +
          Entries[I].Key;
        Exit;
      end;
    end;
    { Дві служби чи двоє користувачів з однаковим ім'ям - повтор. }
    for J := 0 to I - 1 do
    begin
      ClassifyKey(Entries[J].Key, InfoJ);
      if (InfoJ.Kind = Info.Kind) and (Entries[J].Value = Entries[I].Value) then
      begin
        ErrorText := 'повторне значення налаштування ' +
          Entries[I].Key + ': ' + Entries[I].Value;
        Exit;
      end;
    end;
  end;
  Text := 'config.count=' + IntToStr(Length(Entries)) + #10;
  for I := 0 to Length(Entries) - 1 do
    Text := Text + 'config.' + IntToStr(I + 1) + '=' + Entries[I].Key +
      '=' + Entries[I].Value + #10;
  BlockText := Text;
  BazarSystemConfigBlockBuild := True;
end;

function BazarSystemConfigBlockParse(const BlockText: string;
  var Entries: TSystemConfigEntries; var ErrorText: string): Boolean;
var
  Position: SizeInt;
  Line, Prefix, Rest, Rebuilt: string;
  Count, I, EqualAt: LongInt;
begin
  BazarSystemConfigBlockParse := False;
  SetLength(Entries, 0);
  ErrorText := '';
  if (BlockText = '') or (Length(BlockText) > ConfigDeclarationMaxBytes) then
  begin
    ErrorText := 'блок config має бути непорожнім і не більшим за 64 KiB';
    Exit;
  end;
  Position := 1;
  if not NextLine(BlockText, Position, Line) or
     (Copy(Line, 1, 13) <> 'config.count=') then
  begin
    ErrorText := 'блок config має починатися з config.count=N';
    Exit;
  end;
  if not ParseIndex(Copy(Line, 14, MaxInt), Count) then
  begin
    ErrorText := 'config.count має бути числом від 1 до ' +
      IntToStr(ConfigMaxEntries);
    Exit;
  end;
  SetLength(Entries, Count);
  for I := 1 to Count do
  begin
    if not NextLine(BlockText, Position, Line) then
    begin
      ErrorText := 'у блоці config менше рядків, ніж config.count';
      Exit;
    end;
    Prefix := 'config.' + IntToStr(I) + '=';
    if Copy(Line, 1, Length(Prefix)) <> Prefix then
    begin
      ErrorText := 'рядок блоку config має бути config.' + IntToStr(I) +
        '=ключ=значення';
      Exit;
    end;
    Rest := Copy(Line, Length(Prefix) + 1, MaxInt);
    EqualAt := Pos('=', Rest);
    if (EqualAt <= 1) or (EqualAt >= Length(Rest)) then
    begin
      ErrorText := 'рядок config.' + IntToStr(I) +
        ' має формат ключ=значення';
      Exit;
    end;
    Entries[I - 1].Key := Copy(Rest, 1, EqualAt - 1);
    Entries[I - 1].Value := Copy(Rest, EqualAt + 1, MaxInt);
  end;
  if NextLine(BlockText, Position, Line) then
  begin
    ErrorText := 'у блоці config зайвий рядок: ' + Line;
    Exit;
  end;
  if not BazarSystemConfigBlockBuild(Entries, Rebuilt, ErrorText) then
    Exit;
  if Rebuilt <> BlockText then
  begin
    ErrorText := 'блок config не канонічний';
    Exit;
  end;
  BazarSystemConfigBlockParse := True;
end;

{ Додати запис у декларації: ключ і значення перевіряються одразу. }
function AddDeclarationEntry(const Key, Value: string;
  var Entries: TSystemConfigEntries; var ErrorText: string): Boolean;
var
  Info: TKeyInfo;
  I: LongInt;
begin
  AddDeclarationEntry := False;
  if not ClassifyKey(Key, Info) then
  begin
    ErrorText := 'невідомий ключ налаштувань: ' + Key;
    Exit;
  end;
  if not EntryValueValid(Info, Value) then
  begin
    ErrorText := 'недопустиме значення налаштування ' + Key + ': ' + Value;
    Exit;
  end;
  for I := 0 to Length(Entries) - 1 do
  begin
    if Entries[I].Key = Key then
    begin
      ErrorText := 'повторний ключ налаштувань: ' + Key;
      Exit;
    end;
  end;
  SetLength(Entries, Length(Entries) + 1);
  Entries[High(Entries)].Key := Key;
  Entries[High(Entries)].Value := Value;
  AddDeclarationEntry := True;
end;

{ Номери service.N чи user.N мусять іти 1..N без пропусків. }
function IndicesContiguous(const Entries: TSystemConfigEntries;
  Kind: Byte; var ErrorText: string): Boolean;
var
  Seen: array[1..ConfigMaxEntries] of Boolean;
  Info: TKeyInfo;
  I, MaxIndex, Count: LongInt;
begin
  IndicesContiguous := False;
  for I := 1 to ConfigMaxEntries do
    Seen[I] := False;
  MaxIndex := 0;
  Count := 0;
  for I := 0 to Length(Entries) - 1 do
  begin
    ClassifyKey(Entries[I].Key, Info);
    if Info.Kind <> Kind then
      Continue;
    if Seen[Info.Index] then
    begin
      ErrorText := 'повторний номер налаштування: ' + Entries[I].Key;
      Exit;
    end;
    Seen[Info.Index] := True;
    Inc(Count);
    if Info.Index > MaxIndex then
      MaxIndex := Info.Index;
  end;
  if Count <> MaxIndex then
  begin
    if Kind = KindService then
      ErrorText := 'номери service.N мають іти 1..N без пропусків'
    else
      ErrorText := 'номери user.N мають іти 1..N без пропусків';
    Exit;
  end;
  IndicesContiguous := True;
end;

function BazarSystemConfigParseDeclaration(const DeclarationText: string;
  var Config: TSystemConfig; var ErrorText: string): Boolean;
var
  Position: SizeInt;
  Line, Key, Value: string;
  EqualAt: SizeInt;
  Entries: TSystemConfigEntries;
  I, J: LongInt;
  HasLanguage: Boolean;
  Swapped: TSystemConfigEntry;
begin
  BazarSystemConfigParseDeclaration := False;
  Config.HasConfig := False;
  SetLength(Config.Entries, 0);
  Config.BlockText := '';
  Config.Digest := '';
  ErrorText := '';
  if (DeclarationText = '') or
     (Length(DeclarationText) > ConfigDeclarationMaxBytes) then
  begin
    ErrorText := 'декларація налаштувань має бути непорожньою і не більшою за 64 KiB';
    Exit;
  end;
  SetLength(Entries, 0);
  HasLanguage := False;
  Position := 1;
  while NextLine(DeclarationText, Position, Line) do
  begin
    if (Line = '') or (Line[1] = '#') then
      Continue;
    if HasControl(Line) then
    begin
      ErrorText := 'декларація налаштувань містить керівний символ';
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
    if not AddDeclarationEntry(Key, Value, Entries, ErrorText) then
      Exit;
    if Key = 'language' then
      HasLanguage := True;
    if Length(Entries) > ConfigMaxEntries then
    begin
      ErrorText := 'декларація містить забагато налаштувань';
      Exit;
    end;
  end;
  if not HasLanguage then
  begin
    ErrorText := 'декларація налаштувань без рядка language=';
    Exit;
  end;
  if not IndicesContiguous(Entries, KindService, ErrorText) then
    Exit;
  if not IndicesContiguous(Entries, KindUser, ErrorText) then
    Exit;
  { Канонічний порядок: insertion sort, далі збірка блоку його перевірить. }
  for I := 1 to Length(Entries) - 1 do
  begin
    J := I;
    while (J > 0) and (CompareKeys(Entries[J - 1], Entries[J]) > 0) do
    begin
      Swapped := Entries[J - 1];
      Entries[J - 1] := Entries[J];
      Entries[J] := Swapped;
      Dec(J);
    end;
  end;
  if not BazarSystemConfigBlockBuild(Entries, Config.BlockText, ErrorText) then
    Exit;
  Config.HasConfig := True;
  Config.Entries := Entries;
  Config.Digest := BazarSystemConfigBlockDigest(Config.BlockText);
  BazarSystemConfigParseDeclaration := True;
end;

function BazarSystemConfigFromManifest(const ManifestText: string;
  var Config: TSystemConfig; var ErrorText: string): Boolean;
var
  Position: SizeInt;
  Line, Key, Value, BlockText, CountText, DigestText: string;
  EqualAt: SizeInt;
  Values: array[1..ConfigMaxEntries] of string;
  Seen: array[1..ConfigMaxEntries] of Boolean;
  Entries: TSystemConfigEntries;
  I, Ordinal, Count, MaxOrdinal: LongInt;
  HasCount, HasDigest, HasEntry: Boolean;
  Digest: string;
begin
  BazarSystemConfigFromManifest := False;
  Config.HasConfig := False;
  SetLength(Config.Entries, 0);
  Config.BlockText := '';
  Config.Digest := '';
  ErrorText := '';
  if Length(ManifestText) > ConfigDeclarationMaxBytes * 16 then
  begin
    ErrorText := 'текст маніфесту завеликий для розбору налаштувань';
    Exit;
  end;
  for I := 1 to ConfigMaxEntries do
  begin
    Values[I] := '';
    Seen[I] := False;
  end;
  CountText := '';
  DigestText := '';
  HasCount := False;
  HasDigest := False;
  HasEntry := False;
  MaxOrdinal := 0;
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
    if Key = 'config-digest' then
    begin
      if HasDigest then
      begin
        ErrorText := 'маніфест містить два рядки config-digest';
        Exit;
      end;
      HasDigest := True;
      DigestText := Value;
      Continue;
    end;
    if Copy(Key, 1, 7) <> 'config.' then
      Continue;
    if Key = 'config.count' then
    begin
      if HasCount then
      begin
        ErrorText := 'маніфест містить два рядки config.count';
        Exit;
      end;
      HasCount := True;
      CountText := Value;
      Continue;
    end;
    if not ParseIndex(Copy(Key, 8, MaxInt), Ordinal) then
    begin
      ErrorText := 'недопустимий номер config.N: ' + Key;
      Exit;
    end;
    if Seen[Ordinal] then
    begin
      ErrorText := 'маніфест містить повторний номер config.N: ' + Key;
      Exit;
    end;
    Seen[Ordinal] := True;
    Values[Ordinal] := Value;
    HasEntry := True;
    if Ordinal > MaxOrdinal then
      MaxOrdinal := Ordinal;
  end;

  if not HasCount and not HasDigest and not HasEntry then
  begin
    BazarSystemConfigFromManifest := True;
    Exit;
  end;
  if not HasCount or not HasDigest then
  begin
    ErrorText := 'маніфест має містити config.count і config-digest разом';
    Exit;
  end;
  if not ParseIndex(CountText, Count) then
  begin
    ErrorText := 'config.count має бути числом від 1 до ' +
      IntToStr(ConfigMaxEntries);
    Exit;
  end;
  if MaxOrdinal > Count then
  begin
    ErrorText := 'config.N виходить за config.count';
    Exit;
  end;
  BlockText := 'config.count=' + IntToStr(Count) + #10;
  for I := 1 to Count do
  begin
    if not Seen[I] then
    begin
      ErrorText := 'у config.N пропущено номер ' + IntToStr(I);
      Exit;
    end;
    BlockText := BlockText + 'config.' + IntToStr(I) + '=' + Values[I] + #10;
  end;
  if not BazarSystemConfigBlockParse(BlockText, Entries, ErrorText) then
    Exit;
  Digest := BazarSystemConfigBlockDigest(BlockText);
  if DigestText <> Digest then
  begin
    ErrorText := 'config-digest не відповідає блоку config';
    Exit;
  end;
  Config.HasConfig := True;
  Config.Entries := Entries;
  Config.BlockText := BlockText;
  Config.Digest := Digest;
  BazarSystemConfigFromManifest := True;
end;

function BazarSystemConfigRender(const Config: TSystemConfig;
  var Text, ErrorText: string): Boolean;
var
  I: LongInt;
begin
  BazarSystemConfigRender := False;
  Text := '';
  ErrorText := '';
  if not Config.HasConfig then
  begin
    ErrorText := 'налаштувань немає';
    Exit;
  end;
  for I := 0 to Length(Config.Entries) - 1 do
    Text := Text + Config.Entries[I].Key + '=' + Config.Entries[I].Value +
      #10;
  BazarSystemConfigRender := True;
end;

end.
