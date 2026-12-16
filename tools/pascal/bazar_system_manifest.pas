{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Bazar system generation manifest.

  The manifest is a deterministic description of an exact package set. It does
  not activate a generation, write to a store, or perform rollback. Every
  package ID must be present in the supplied bazar-cache index.
}
{$mode objfpc}{$H+}
unit bazar_system_manifest;

interface

type
  TSystemPackageIds = array of string;

  TSystemManifest = record
    Generation: QWord;
    HasPrevious: Boolean;
    PreviousGeneration: QWord;
    PackageIds: TSystemPackageIds;
  end;

{ Parse the two-column index.txt published on the bazar-cache branch. }
function BazarCacheIndexParse(const Text: string;
  out PackageIds: TSystemPackageIds; out ErrorText: string): Boolean;

{ Build a manifest from the caller's exact installed-package selection.
  Every selected ID must exist in CacheIndexText; output order follows that
  index, not caller order. PreviousGeneration is ignored only when
  HasPrevious is False. }
function BazarSystemManifestBuild(const CacheIndexText: string;
  Generation, PreviousGeneration: QWord; HasPrevious: Boolean;
  const SelectedIds: TSystemPackageIds;
  out ManifestText, ErrorText: string): Boolean;

{ Parse a manifest and require every package ID to be admitted by CacheIndexText. }
function BazarSystemManifestParse(const ManifestText, CacheIndexText: string;
  out Manifest: TSystemManifest; out ErrorText: string): Boolean;

{ Serialize a manifest after checking generation links, package IDs and
  membership in the already parsed cache index. }
function BazarSystemManifestSerialize(const Manifest: TSystemManifest;
  const AllowedIds: TSystemPackageIds; out ManifestText,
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
  out Line: string): Boolean;
var
  Stop: SizeInt;
begin
  Result := False;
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
  Result := True;
end;

function HasControl(const Value: string): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  for I := 1 to Length(Value) do
    if (Ord(Value[I]) < 32) or (Ord(Value[I]) = 127) then
      Exit(True);
end;

function IsNix32NarInfoName(const Value: string): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  if Length(Value) <> 40 then
    Exit;
  if Copy(Value, 33, 8) <> '.narinfo' then
    Exit;
  for I := 1 to 32 do
    if Pos(Value[I], Nix32Alphabet) = 0 then
      Exit;
  Result := True;
end;

function IndexOfId(const Id: string; const Ids: TSystemPackageIds): LongInt;
var
  I: LongInt;
begin
  for I := 0 to Length(Ids) - 1 do
    if Ids[I] = Id then
      Exit(I);
  Result := -1;
end;

function ParseUnsigned(const Value: string; out Number: QWord): Boolean;
var
  I: SizeInt;
  Digit: QWord;
begin
  Result := False;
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
  Result := Number > 0;
end;

function ParseSmallPositive(const Value: string; Maximum: LongInt;
  out Number: LongInt): Boolean;
var
  Parsed: QWord;
begin
  Number := 0;
  Result := ParseUnsigned(Value, Parsed) and (Parsed <= QWord(Maximum));
  if Result then
    Number := LongInt(Parsed);
end;

function IsManifestKeyChar(C: Char): Boolean;
begin
  Result := (C in ['a'..'z', '0'..'9', '.']);
end;

function IsManifestValueChar(C: Char): Boolean;
begin
  Result := (Ord(C) >= 32) and (Ord(C) <> 127) and (C <> '=');
end;

function FindField(const Keys, Values: TManifestStringArray; const Key: string;
  out Value: string): Boolean;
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
  Result := False;
end;

function BazarCacheIndexParse(const Text: string;
  out PackageIds: TSystemPackageIds; out ErrorText: string): Boolean;
var
  Position, Separator: SizeInt;
  Line, PackageId, NarInfoName: string;
  I: LongInt;
begin
  Result := False;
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
  Result := True;
end;

function BazarSystemManifestSerialize(const Manifest: TSystemManifest;
  const AllowedIds: TSystemPackageIds; out ManifestText,
  ErrorText: string): Boolean;
var
  I, J: LongInt;
begin
  Result := False;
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
  Result := True;
end;

function BazarSystemManifestBuild(const CacheIndexText: string;
  Generation, PreviousGeneration: QWord; HasPrevious: Boolean;
  const SelectedIds: TSystemPackageIds;
  out ManifestText, ErrorText: string): Boolean;
var
  AllowedIds: TSystemPackageIds;
  Manifest: TSystemManifest;
  I, J, OutputIndex: LongInt;
begin
  Result := False;
  ManifestText := '';
  ErrorText := '';
  if not BazarCacheIndexParse(CacheIndexText, AllowedIds, ErrorText) then
    Exit;

  for I := 0 to Length(SelectedIds) - 1 do
  begin
    if not CardPackageIdValid(SelectedIds[I]) or
       (IndexOfId(SelectedIds[I], AllowedIds) < 0) then
    begin
      ErrorText := 'вибраний package ID відсутній у bazar-cache index.txt: ' +
        SelectedIds[I];
      Exit;
    end;
    for J := 0 to I - 1 do
      if SelectedIds[J] = SelectedIds[I] then
      begin
        ErrorText := 'список вибраних пакетів містить повторний ID: ' +
          SelectedIds[I];
        Exit;
      end;
  end;

  Manifest.Generation := Generation;
  Manifest.HasPrevious := HasPrevious;
  Manifest.PreviousGeneration := PreviousGeneration;
  SetLength(Manifest.PackageIds, Length(SelectedIds));
  OutputIndex := 0;
  for I := 0 to Length(AllowedIds) - 1 do
    for J := 0 to Length(SelectedIds) - 1 do
      if AllowedIds[I] = SelectedIds[J] then
      begin
        Manifest.PackageIds[OutputIndex] := AllowedIds[I];
        Inc(OutputIndex);
      end;
  Result := BazarSystemManifestSerialize(Manifest, AllowedIds,
    ManifestText, ErrorText);
end;

function BazarSystemManifestParse(const ManifestText, CacheIndexText: string;
  out Manifest: TSystemManifest; out ErrorText: string): Boolean;
var
  AllowedIds: TSystemPackageIds;
  Keys, Values: TManifestStringArray;
  PackageSeen: TBooleanArray;
  Position, EqualAt: SizeInt;
  I, J, PackageCount, Ordinal: LongInt;
  Line, Key, Value, Suffix: string;
  FieldCount: LongInt;
  Parsed: QWord;
  GenerationText, PreviousText: string;
begin
  Result := False;
  ErrorText := '';
  Manifest.Generation := 0;
  Manifest.HasPrevious := False;
  Manifest.PreviousGeneration := 0;
  SetLength(Manifest.PackageIds, 0);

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
    if (EqualAt <= 1) or (EqualAt >= Length(Line)) or
       (Pos('=', Copy(Line, EqualAt + 1, MaxInt)) > 0) then
    begin
      ErrorText := 'рядок маніфесту має формат ключ=значення';
      Exit;
    end;
    Key := Copy(Line, 1, EqualAt - 1);
    Value := Copy(Line, EqualAt + 1, MaxInt);
    for I := 1 to Length(Key) do
      if not IsManifestKeyChar(Key[I]) then
      begin
        ErrorText := 'маніфест містить недопустимий ключ: ' + Key;
        Exit;
      end;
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
    if Length(Keys) > ManifestMaxPackages + 5 then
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
  if Length(Keys) <> PackageCount + 5 then
  begin
    ErrorText := 'кількість полів package.N не відповідає package.count';
    Exit;
  end;

  SetLength(PackageSeen, PackageCount + 1);
  SetLength(Manifest.PackageIds, PackageCount);
  for I := 0 to PackageCount do
    PackageSeen[I] := False;

  FieldCount := 0;
  for I := 0 to Length(Keys) - 1 do
  begin
    if (Keys[I] = 'manifest') or (Keys[I] = 'source') or
       (Keys[I] = 'generation') or (Keys[I] = 'previous') or
       (Keys[I] = 'package.count') then
      Continue;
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

  Result := True;
end;

end.
