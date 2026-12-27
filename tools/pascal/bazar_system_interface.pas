{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Інтерфейс покоління (ADR 0050, п.4).

  Ядро — це інтерфейс, тож оголошений у декларації набір (desktop, app.N,
  action.N, theme, language) переноситься в покоління тим самим способом,
  що й типові налаштування (ADR 0049, п.7): канонічний блок і його digest.

    interface.count=N
    interface.1=desktop=vyshnia
    interface.2=app.1=hodynnyk
    interface.3=action.1=vy_settings:clock
    interface.4=theme=vyshneva
    interface.5=language=uk
    interface-digest=sha256:<64 hex>

  Канонічний порядок записів: desktop, app.N (за N), action.N (за N), theme,
  language. Невідомий ключ, повтор, діра в номерах, неканонічний порядок,
  керівний символ чи завеликий текст — відмова з причиною.

  Модуль лише читає й пише текст: не реєструє дій у Кроні й не чіпає
  settings.conf (стан служби, ADR 0018).
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_system_interface;

interface

const
  InterfaceMaxEntries = 1024;
  InterfaceDigestPrefix = 'sha256:';
  InterfaceDigestHexLen = 64;
  InterfaceBlockMaxBytes = 64 * 1024;

type
  TSystemInterfaceEntry = record
    Key: string;
    Value: string;
  end;
  TSystemInterfaceEntries = array of TSystemInterfaceEntry;
  TSystemInterfaceNames = array of string;

{ Оголошений набір у канонічному порядку: desktop, app.N, action.N, theme,
  language. Порожні поля дають порожній набір і True (блоку немає). }
function BazarSystemInterfaceMake(const Desktop: string;
  const Apps, Actions: TSystemInterfaceNames; const Theme, Language: string;
  var Entries: TSystemInterfaceEntries; var ErrorText: string): Boolean;

{ Канонічний блок interface.count=N + interface.N=ключ=значення. Записи
  мусять бути допустимі, без повторів і вже в канонічному порядку. }
function BazarSystemInterfaceBlockBuild(const Entries: TSystemInterfaceEntries;
  var BlockText, ErrorText: string): Boolean;

{ Digest канонічного блоку: 'sha256:' + 64 малі hex. }
function BazarSystemInterfaceBlockDigest(const BlockText: string): string;

{ Розібрати канонічний блок (interface.count=N і interface.N=ключ=значення). }
function BazarSystemInterfaceBlockParse(const BlockText: string;
  var Entries: TSystemInterfaceEntries; var ErrorText: string): Boolean;

{ Вийняти блок інтерфейсу з тексту маніфесту й звірити interface-digest.
  Маніфест без жодного ключа interface.* дає порожній набір і True. }
function BazarSystemInterfaceFromManifest(const ManifestText: string;
  var Entries: TSystemInterfaceEntries; var ErrorText: string): Boolean;

implementation

uses
  SysUtils, bazar_sha256;

const
  KindDesktop = 0;
  KindApp = 1;
  KindAction = 2;
  KindTheme = 3;
  KindLanguage = 4;
  KindBad = -1;

{ Ім'я в interface.*: те саме, що в декларації. }
function NameValid(const Value: string): Boolean;
var
  I: LongInt;
begin
  NameValid := False;
  if (Value = '') or (Length(Value) > 128) then
    Exit;
  for I := 1 to Length(Value) do
    if not (Value[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '-', ':',
      '/']) then
      Exit;
  NameValid := True;
end;

{ Канонічне додатне ціле без ведучого нуля. }
function ParsePositive(const Value: string; Maximum: LongInt;
  var Number: LongInt): Boolean;
var
  I: SizeInt;
  Accum, Digit: QWord;
begin
  ParsePositive := False;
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
  ParsePositive := True;
end;

{ Рід ключа запису і його номер (для app.N / action.N). }
function ClassifyKey(const Key: string; var Ordinal: LongInt): LongInt;
var
  Suffix: string;
begin
  Ordinal := 0;
  ClassifyKey := KindBad;
  if Key = 'desktop' then
    ClassifyKey := KindDesktop
  else if Key = 'theme' then
    ClassifyKey := KindTheme
  else if Key = 'language' then
    ClassifyKey := KindLanguage
  else if Copy(Key, 1, 4) = 'app.' then
  begin
    Suffix := Copy(Key, 5, MaxInt);
    if ParsePositive(Suffix, InterfaceMaxEntries, Ordinal) then
      ClassifyKey := KindApp;
  end
  else if Copy(Key, 1, 7) = 'action.' then
  begin
    Suffix := Copy(Key, 8, MaxInt);
    if ParsePositive(Suffix, InterfaceMaxEntries, Ordinal) then
      ClassifyKey := KindAction;
  end;
end;

{ Записи мусять іти в канонічному порядку: рід не спадає, номер у роді
  зростає, ключі не повторюються. }
function EntriesCanonical(const Entries: TSystemInterfaceEntries;
  var ErrorText: string): Boolean;
var
  I, Kind, Ordinal, LastKind, LastOrdinal: LongInt;
begin
  EntriesCanonical := False;
  ErrorText := '';
  if Length(Entries) > InterfaceMaxEntries * 2 + 3 then
  begin
    ErrorText := 'інтерфейс має забагато записів';
    Exit;
  end;
  LastKind := KindBad;
  LastOrdinal := 0;
  for I := 0 to Length(Entries) - 1 do
  begin
    Kind := ClassifyKey(Entries[I].Key, Ordinal);
    if Kind = KindBad then
    begin
      ErrorText := 'недопустимий ключ інтерфейсу: ' + Entries[I].Key;
      Exit;
    end;
    if not NameValid(Entries[I].Value) then
    begin
      ErrorText := 'недопустиме значення інтерфейсу для ' + Entries[I].Key;
      Exit;
    end;
    if Kind < LastKind then
    begin
      ErrorText := 'неканонічний порядок інтерфейсу: ' + Entries[I].Key;
      Exit;
    end;
    if Kind = LastKind then
    begin
      if (Kind = KindApp) or (Kind = KindAction) then
      begin
        if Ordinal <> LastOrdinal + 1 then
        begin
          ErrorText := 'неканонічний порядок інтерфейсу: очікувався номер ' +
            IntToStr(LastOrdinal + 1) + ', а не ' + Entries[I].Key;
          Exit;
        end;
      end
      else
      begin
        ErrorText := 'повторний ключ інтерфейсу: ' + Entries[I].Key;
        Exit;
      end;
    end
    else if (Kind = KindApp) or (Kind = KindAction) then
    begin
      if Ordinal <> 1 then
      begin
        ErrorText := 'нумерація інтерфейсу має починатися з 1: ' +
          Entries[I].Key;
        Exit;
      end;
    end;
    LastKind := Kind;
    LastOrdinal := Ordinal;
  end;
  EntriesCanonical := True;
end;

function BazarSystemInterfaceMake(const Desktop: string;
  const Apps, Actions: TSystemInterfaceNames; const Theme, Language: string;
  var Entries: TSystemInterfaceEntries; var ErrorText: string): Boolean;
var
  I: LongInt;

  procedure Add(const Key, Value: string);
  begin
    SetLength(Entries, Length(Entries) + 1);
    Entries[High(Entries)].Key := Key;
    Entries[High(Entries)].Value := Value;
  end;

begin
  BazarSystemInterfaceMake := False;
  ErrorText := '';
  SetLength(Entries, 0);
  if Desktop <> '' then
    Add('desktop', Desktop);
  for I := 0 to Length(Apps) - 1 do
    Add('app.' + IntToStr(I + 1), Apps[I]);
  for I := 0 to Length(Actions) - 1 do
    Add('action.' + IntToStr(I + 1), Actions[I]);
  if Theme <> '' then
    Add('theme', Theme);
  if Language <> '' then
    Add('language', Language);
  if not EntriesCanonical(Entries, ErrorText) then
  begin
    SetLength(Entries, 0);
    Exit;
  end;
  BazarSystemInterfaceMake := True;
end;

function BazarSystemInterfaceBlockBuild(const Entries: TSystemInterfaceEntries;
  var BlockText, ErrorText: string): Boolean;
var
  I: LongInt;
  Text: string;
begin
  BazarSystemInterfaceBlockBuild := False;
  BlockText := '';
  ErrorText := '';
  if (Length(Entries) = 0) or (Length(Entries) > InterfaceMaxEntries * 2 + 3)
  then
  begin
    ErrorText := 'інтерфейс має містити від 1 до ' +
      IntToStr(InterfaceMaxEntries * 2 + 3) + ' записів';
    Exit;
  end;
  if not EntriesCanonical(Entries, ErrorText) then
    Exit;
  Text := 'interface.count=' + IntToStr(Length(Entries)) + #10;
  for I := 0 to Length(Entries) - 1 do
    Text := Text + 'interface.' + IntToStr(I + 1) + '=' +
      Entries[I].Key + '=' + Entries[I].Value + #10;
  if Length(Text) > InterfaceBlockMaxBytes then
  begin
    ErrorText := 'блок інтерфейсу виходить більшим за 64 KiB';
    Exit;
  end;
  BlockText := Text;
  BazarSystemInterfaceBlockBuild := True;
end;

function BazarSystemInterfaceBlockDigest(const BlockText: string): string;
begin
  BazarSystemInterfaceBlockDigest := InterfaceDigestPrefix +
    Sha256String(BlockText);
end;

function BazarSystemInterfaceBlockParse(const BlockText: string;
  var Entries: TSystemInterfaceEntries; var ErrorText: string): Boolean;
var
  Position, Stop, EqualAt: SizeInt;
  I, Count, Ordinal: LongInt;
  Line, Key, Value, Rebuilt: string;
  Seen: array of Boolean;
begin
  BazarSystemInterfaceBlockParse := False;
  ErrorText := '';
  SetLength(Entries, 0);
  if (BlockText = '') or (Length(BlockText) > InterfaceBlockMaxBytes) then
  begin
    ErrorText := 'блок інтерфейсу має бути непорожнім і до 64 KiB';
    Exit;
  end;
  Count := 0;
  Position := 1;
  while Position <= Length(BlockText) do
  begin
    Stop := Position;
    while (Stop <= Length(BlockText)) and (BlockText[Stop] <> #10) do
      Inc(Stop);
    Line := Copy(BlockText, Position, Stop - Position);
    Position := Stop + 1;
    if Line = '' then
      Continue;
    EqualAt := Pos('=', Line);
    if (EqualAt <= 1) or (EqualAt >= Length(Line)) then
    begin
      ErrorText := 'рядок блоку інтерфейсу має формат ключ=значення';
      Exit;
    end;
    Key := Copy(Line, 1, EqualAt - 1);
    Value := Copy(Line, EqualAt + 1, MaxInt);
    if Key = 'interface.count' then
    begin
      if not ParsePositive(Value, InterfaceMaxEntries * 2 + 3, Count) then
      begin
        ErrorText := 'interface.count має бути числом від 1 до ' +
          IntToStr(InterfaceMaxEntries * 2 + 3);
        Exit;
      end;
      SetLength(Entries, Count);
      SetLength(Seen, Count + 1);
      for I := 0 to Count do
        Seen[I] := False;
      Continue;
    end;
    if Copy(Key, 1, 10) <> 'interface.' then
    begin
      ErrorText := 'невідомий ключ блоку інтерфейсу: ' + Key;
      Exit;
    end;
    if (Count = 0) or not ParsePositive(Copy(Key, 11, MaxInt),
      InterfaceMaxEntries * 2 + 3, Ordinal) or (Ordinal > Count) then
    begin
      ErrorText := 'недопустимий номер запису інтерфейсу: ' + Key;
      Exit;
    end;
    if Seen[Ordinal] then
    begin
      ErrorText := 'повторний номер запису інтерфейсу: ' + Key;
      Exit;
    end;
    Seen[Ordinal] := True;
    EqualAt := Pos('=', Value);
    if (EqualAt <= 1) or (EqualAt >= Length(Value)) then
    begin
      ErrorText := 'запис інтерфейсу має формат ключ=значення: ' + Key;
      Exit;
    end;
    Entries[Ordinal - 1].Key := Copy(Value, 1, EqualAt - 1);
    Entries[Ordinal - 1].Value := Copy(Value, EqualAt + 1, MaxInt);
  end;
  if Count = 0 then
  begin
    ErrorText := 'блок інтерфейсу не містить interface.count';
    Exit;
  end;
  for I := 1 to Count do
    if not Seen[I] then
    begin
      ErrorText := 'у блоці інтерфейсу пропущено номер ' + IntToStr(I);
      Exit;
    end;
  { Канонічність: запис блоку мусить дорівнювати побудованому з записів. }
  if not BazarSystemInterfaceBlockBuild(Entries, Rebuilt, ErrorText) then
    Exit;
  if Rebuilt <> BlockText then
  begin
    ErrorText := 'блок інтерфейсу не канонічний';
    Exit;
  end;
  BazarSystemInterfaceBlockParse := True;
end;

function BazarSystemInterfaceFromManifest(const ManifestText: string;
  var Entries: TSystemInterfaceEntries; var ErrorText: string): Boolean;
var
  Position, Stop, EqualAt: SizeInt;
  I, Count, Ordinal: LongInt;
  Line, Key, Value, BlockText, Digest, Expected: string;
  Seen: array of Boolean;
  Values: array of string;
  HasCount, HasDigest: Boolean;
begin
  BazarSystemInterfaceFromManifest := False;
  ErrorText := '';
  SetLength(Entries, 0);
  HasCount := False;
  HasDigest := False;
  Count := 0;
  Digest := '';
  SetLength(Values, 0);
  SetLength(Seen, 0);
  Position := 1;
  while Position <= Length(ManifestText) do
  begin
    Stop := Position;
    while (Stop <= Length(ManifestText)) and (ManifestText[Stop] <> #10) do
      Inc(Stop);
    Line := Copy(ManifestText, Position, Stop - Position);
    Position := Stop + 1;
    if (Line = '') or (Line[1] = '#') then
      Continue;
    EqualAt := Pos('=', Line);
    if EqualAt <= 1 then
      Continue;
    Key := Copy(Line, 1, EqualAt - 1);
    Value := Copy(Line, EqualAt + 1, MaxInt);
    if Key = 'interface-digest' then
    begin
      HasDigest := True;
      Digest := Value;
    end
    else if Key = 'interface.count' then
    begin
      HasCount := True;
      if not ParsePositive(Value, InterfaceMaxEntries * 2 + 3, Count) then
      begin
        ErrorText := 'interface.count має бути числом від 1 до ' +
          IntToStr(InterfaceMaxEntries * 2 + 3);
        Exit;
      end;
      SetLength(Values, Count + 1);
      SetLength(Seen, Count + 1);
      for I := 0 to Count do
      begin
        Values[I] := '';
        Seen[I] := False;
      end;
    end
    else if Copy(Key, 1, 10) = 'interface.' then
    begin
      if not HasCount then
      begin
        ErrorText := 'interface.N без interface.count';
        Exit;
      end;
      if not ParsePositive(Copy(Key, 11, MaxInt),
        InterfaceMaxEntries * 2 + 3, Ordinal) or (Ordinal > Count) then
      begin
        ErrorText := 'недопустимий номер запису інтерфейсу: ' + Key;
        Exit;
      end;
      if Seen[Ordinal] then
      begin
        ErrorText := 'повторний номер запису інтерфейсу: ' + Key;
        Exit;
      end;
      Seen[Ordinal] := True;
      Values[Ordinal] := Value;
    end;
  end;

  if not HasCount and not HasDigest then
  begin
    BazarSystemInterfaceFromManifest := True;
    Exit;
  end;
  if HasCount <> HasDigest then
  begin
    ErrorText := 'маніфест має містити interface.count і interface-digest разом';
    Exit;
  end;
  if Count = 0 then
  begin
    ErrorText := 'блок інтерфейсу порожній';
    Exit;
  end;
  BlockText := 'interface.count=' + IntToStr(Count) + #10;
  for I := 1 to Count do
  begin
    if not Seen[I] then
    begin
      ErrorText := 'у блоці інтерфейсу пропущено номер ' + IntToStr(I);
      Exit;
    end;
    BlockText := BlockText + 'interface.' + IntToStr(I) + '=' +
      Values[I] + #10;
  end;
  Expected := BazarSystemInterfaceBlockDigest(BlockText);
  if Digest <> Expected then
  begin
    ErrorText := 'interface-digest не відповідає блоку interface';
    Exit;
  end;
  if not BazarSystemInterfaceBlockParse(BlockText, Entries, ErrorText) then
    Exit;
  BazarSystemInterfaceFromManifest := True;
end;

end.
