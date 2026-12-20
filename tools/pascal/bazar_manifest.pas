{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  Чистий формат покол╕ння системи Bazar.

  ╤ндекс кешу ма╓ рядки:
    пакет-верс╕я-7hex <32 nix-base32>.narinfo

  Ман╕фест збер╕га╓ точн╕ ID пакет╕в ╕ в╕дпов╕дн╕ narinfo. В╕н не встановлю╓
  дов╕ру до п╕дписанта: походження й перев╕рка NAR лишаються обов'язком Bazar.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit bazar_manifest;

interface

const
  BazarManifestPackageMax = 256;

type
  TBazarManifestPackage = record
    Id: string;
    NarInfo: string;
  end;

  TBazarManifest = record
    Generation: Int64;
    Previous: string;
    PackageCount: LongInt;
    Packages: array[0..BazarManifestPackageMax - 1] of TBazarManifestPackage;
  end;

{ Форму╓ ман╕фест лише для явно вибраних пакет╕в; index.txt доводить доступн╕сть,
  але не встановлення. Виб╕р ма╓ м╕стити точн╕, ун╕кальн╕ ID. }
function BazarManifestFromIndex(const IndexText: string; Generation: Int64;
  const Previous: string; const SelectedPackages: array of string;
  out Manifest: TBazarManifest; out ErrorText: string): Boolean;

{ Сер╕ал╕зу╓ лише канон╕чний ман╕фест ╕з в╕дсортованими пакетами. }
function BazarManifestRender(const Manifest: TBazarManifest;
  out Text, ErrorText: string): Boolean;

{ Прийма╓ лише канон╕чний manifest=1 з безперервними ╕ндексами та точними ID. }
function BazarManifestParse(const Text: string; out Manifest: TBazarManifest;
  out ErrorText: string): Boolean;

implementation

{ Ман╕фесту потр╕бна лише граматика ID пакета, тому беремо vy_package_id:
  картка пакета (TCard) ╕ ╖╖ розб╕р у tools/pascal б╕льше не тягнуться. }
uses
  SysUtils, Classes, vy_package_id;

const
  ManifestMaxBytes = 1024 * 1024;
  Nix32Alphabet = '0123456789abcdfghijklmnpqrsvwxyz';

procedure ClearManifest(out Manifest: TBazarManifest);
var
  I: Integer;
begin
  Manifest.Generation := 0;
  Manifest.Previous := '';
  Manifest.PackageCount := 0;
  for I := 0 to BazarManifestPackageMax - 1 do
  begin
    Manifest.Packages[I].Id := '';
    Manifest.Packages[I].NarInfo := '';
  end;
end;

function ByteCompare(const A, B: string): Integer;
var
  I, N: Integer;
begin
  N := Length(A);
  if Length(B) < N then
    N := Length(B);
  for I := 1 to N do
    if Ord(A[I]) <> Ord(B[I]) then
    begin
      if Ord(A[I]) < Ord(B[I]) then
        Exit(-1)
      else
        Exit(1);
    end;
  if Length(A) < Length(B) then
    Result := -1
  else if Length(A) > Length(B) then
    Result := 1
  else
    Result := 0;
end;

function ParseDecimal(const S: string; MaxValue: Int64;
  out Value: Int64): Boolean;
var
  I, Digit: Integer;
begin
  Result := False;
  Value := 0;
  if (S = '') or (Length(S) > 19) or
     ((Length(S) > 1) and (S[1] = '0')) then
    Exit;
  for I := 1 to Length(S) do
  begin
    if not (S[I] in ['0'..'9']) then
      Exit;
    Digit := Ord(S[I]) - Ord('0');
    if (Digit > MaxValue) or
       (Value > (MaxValue - Digit) div 10) then
      Exit;
    Value := Value * 10 + Digit;
  end;
  Result := Value > 0;
end;

function IsSha256Hex(const S: string): Boolean;
var
  I: Integer;
begin
  Result := Length(S) = 64;
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9', 'a'..'f']) then
      Exit(False);
end;

function ValidGenerationLink(Generation: Int64; const Previous: string): Boolean;
begin
  if Generation < 1 then
    Exit(False);
  if Generation = 1 then
    Result := Previous = 'none'
  else
    Result := IsSha256Hex(Previous);
end;

function ValidNarInfoName(const Name: string): Boolean;
var
  I: Integer;
begin
  Result := (Length(Name) = 40) and (Copy(Name, 33, 8) = '.narinfo');
  if not Result then
    Exit;
  for I := 1 to 32 do
    if Pos(Name[I], Nix32Alphabet) = 0 then
      Exit(False);
end;

procedure SortPackages(var Manifest: TBazarManifest);
var
  I, J: Integer;
  Temp: TBazarManifestPackage;
begin
  for I := 1 to Manifest.PackageCount - 1 do
  begin
    Temp := Manifest.Packages[I];
    J := I - 1;
    while (J >= 0) and
      (ByteCompare(Manifest.Packages[J].Id, Temp.Id) > 0) do
    begin
      Manifest.Packages[J + 1] := Manifest.Packages[J];
      Dec(J);
    end;
    Manifest.Packages[J + 1] := Temp;
  end;
end;

function ValidatePackageOrder(const Manifest: TBazarManifest;
  out ErrorText: string): Boolean;
var
  I, J: Integer;
begin
  Result := False;
  ErrorText := '';
  if (Manifest.PackageCount < 1) or
     (Manifest.PackageCount > BazarManifestPackageMax) then
  begin
    ErrorText := 'package-count ма╓ бути в межах 1..' +
      IntToStr(BazarManifestPackageMax);
    Exit;
  end;
  for I := 0 to Manifest.PackageCount - 1 do
  begin
    if not PackageIdValid(Manifest.Packages[I].Id) then
    begin
      ErrorText := 'некоректний ID пакета: ' + Manifest.Packages[I].Id;
      Exit;
    end;
    if I > 0 then
      if ByteCompare(Manifest.Packages[I - 1].Id,
                     Manifest.Packages[I].Id) >= 0 then
      begin
        ErrorText := 'ID пакет╕в мають бути у строгому байтовому порядку без повтор╕в';
        Exit;
      end;
    if not ValidNarInfoName(Manifest.Packages[I].NarInfo) then
    begin
      ErrorText := 'в╕дсутн╓ або некоректне ╕м''я narinfo для ' +
        Manifest.Packages[I].Id;
      Exit;
    end;
    for J := 0 to I - 1 do
      if Manifest.Packages[J].NarInfo = Manifest.Packages[I].NarInfo then
      begin
        ErrorText := 'narinfo повторно використову╓ться: ' +
          Manifest.Packages[I].NarInfo;
        Exit;
      end;
  end;
  Result := True;
end;

function BazarManifestFromIndex(const IndexText: string; Generation: Int64;
  const Previous: string; const SelectedPackages: array of string;
  out Manifest: TBazarManifest; out ErrorText: string): Boolean;
var
  StartAt, LineEnd, Separator, LineNo, I, J, CacheCount: SizeInt;
  Line, Id, InfoName: string;
  Ch: Integer;
  SelectedFound: array[0..BazarManifestPackageMax - 1] of Boolean;
  SeenIds, SeenNarInfo: array of string;
begin
  ClearManifest(Manifest);
  ErrorText := '';
  Result := False;

  if Length(IndexText) > ManifestMaxBytes then
  begin
    ErrorText := 'index.txt завеликий (понад 1 MiB)';
    Exit;
  end;
  if not ValidGenerationLink(Generation, Previous) then
  begin
    ErrorText := 'generation/previous не утворюють коректного ланцюга';
    Exit;
  end;
  if (Length(SelectedPackages) < 1) or
     (Length(SelectedPackages) > BazarManifestPackageMax) then
  begin
    ErrorText := 'к╕льк╕сть вибраних пакет╕в ма╓ бути в межах 1..' +
      IntToStr(BazarManifestPackageMax);
    Exit;
  end;

  FillChar(SelectedFound, SizeOf(SelectedFound), 0);
  SetLength(SeenIds, BazarManifestPackageMax);
  SetLength(SeenNarInfo, BazarManifestPackageMax);
  for I := 0 to BazarManifestPackageMax - 1 do
  begin
    SeenIds[I] := '';
    SeenNarInfo[I] := '';
  end;
  for I := 0 to High(SelectedPackages) do
  begin
    if not PackageIdValid(SelectedPackages[I]) then
    begin
      ErrorText := 'некоректний ID у списку вибраних пакет╕в: ' +
        SelectedPackages[I];
      Exit;
    end;
    for J := 0 to I - 1 do
      if SelectedPackages[J] = SelectedPackages[I] then
      begin
        ErrorText := 'повторний ID у списку вибраних пакет╕в: ' +
          SelectedPackages[I];
        Exit;
      end;
  end;

  Manifest.Generation := Generation;
  Manifest.Previous := Previous;
  StartAt := 1;
  LineNo := 0;
  CacheCount := 0;
  while StartAt <= Length(IndexText) do
  begin
    LineEnd := StartAt;
    while (LineEnd <= Length(IndexText)) and (IndexText[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(IndexText, StartAt, LineEnd - StartAt);
    if (Line <> '') and (Line[Length(Line)] = #13) then
      Delete(Line, Length(Line), 1);
    Inc(LineNo);
    StartAt := LineEnd + 1;

    if Line = '' then
      Continue;
    if Line <> Trim(Line) then
    begin
      ErrorText := 'index.txt, рядок ' + IntToStr(LineNo) +
        ': проб╕ли на краях не дозволен╕';
      Exit;
    end;
    for I := 1 to Length(Line) do
    begin
      Ch := Ord(Line[I]);
      if (Ch < 32) or (Ch > 126) then
      begin
        ErrorText := 'index.txt, рядок ' + IntToStr(LineNo) +
          ': недозволений кер╕вний або не-ASCII символ';
        Exit;
      end;
    end;

    Separator := Pos(' ', Line);
    if (Separator <= 1) or
       (Pos(' ', Copy(Line, Separator + 1, MaxInt)) > 0) then
    begin
      ErrorText := 'index.txt, рядок ' + IntToStr(LineNo) +
        ': оч╕ку╓ться р╕вно два поля, розд╕лен╕ одним проб╕лом';
      Exit;
    end;
    Id := Copy(Line, 1, Separator - 1);
    InfoName := Copy(Line, Separator + 1, MaxInt);
    if not PackageIdValid(Id) then
    begin
      ErrorText := 'index.txt, рядок ' + IntToStr(LineNo) +
        ': чужий або некоректний ID пакета "' + Id + '"';
      Exit;
    end;
    if not ValidNarInfoName(InfoName) then
    begin
      ErrorText := 'index.txt, рядок ' + IntToStr(LineNo) +
        ': некоректне ╕м''я narinfo "' + InfoName + '"';
      Exit;
    end;
    if CacheCount >= BazarManifestPackageMax then
    begin
      ErrorText := 'index.txt м╕стить забагато пакет╕в';
      Exit;
    end;

    for J := 0 to CacheCount - 1 do
    begin
      if SeenIds[J] = Id then
      begin
        ErrorText := 'index.txt м╕стить повторний ID пакета: ' + Id;
        Exit;
      end;
      if SeenNarInfo[J] = InfoName then
      begin
        ErrorText := 'index.txt повторно використову╓ narinfo: ' + InfoName;
        Exit;
      end;
    end;
    SeenIds[CacheCount] := Id;
    SeenNarInfo[CacheCount] := InfoName;
    Inc(CacheCount);

    for J := 0 to High(SelectedPackages) do
      if SelectedPackages[J] = Id then
      begin
        Manifest.Packages[Manifest.PackageCount].Id := Id;
        Manifest.Packages[Manifest.PackageCount].NarInfo := InfoName;
        Inc(Manifest.PackageCount);
        SelectedFound[J] := True;
        Break;
      end;
  end;

  for I := 0 to High(SelectedPackages) do
    if not SelectedFound[I] then
    begin
      ErrorText := 'вибраний пакет в╕дсутн╕й у index.txt: ' +
        SelectedPackages[I];
      Exit;
    end;

  if Manifest.PackageCount = 0 then
  begin
    ErrorText := 'список вибраних пакет╕в не м╕стить жодного пакета';
    Exit;
  end;
  SortPackages(Manifest);

  { Rebind narinfo by exact package ID after sorting. This keeps the
    package/archive identity explicit and independent of array position. }
  for I := 0 to Manifest.PackageCount - 1 do
  begin
    for J := 0 to CacheCount - 1 do
      if SeenIds[J] = Manifest.Packages[I].Id then
      begin
        Manifest.Packages[I].NarInfo := SeenNarInfo[J];
        Break;
      end;
  end;
  Result := ValidatePackageOrder(Manifest, ErrorText);
end;

function BazarManifestRender(const Manifest: TBazarManifest;
  out Text, ErrorText: string): Boolean;
var
  I: Integer;
begin
  Text := '';
  ErrorText := '';
  Result := False;
  if not ValidGenerationLink(Manifest.Generation, Manifest.Previous) then
  begin
    ErrorText := 'generation/previous не утворюють коректного ланцюга';
    Exit;
  end;
  if not ValidatePackageOrder(Manifest, ErrorText) then
    Exit;

  Text := 'manifest=1' + #10 +
    'generation=' + IntToStr(Manifest.Generation) + #10 +
    'previous=' + Manifest.Previous + #10 +
    'package-count=' + IntToStr(Manifest.PackageCount) + #10;
  for I := 0 to Manifest.PackageCount - 1 do
  begin
    Text := Text + 'package.' + IntToStr(I + 1) + '=' +
      Manifest.Packages[I].Id + #10;
    Text := Text + 'narinfo.' + IntToStr(I + 1) + '=' +
      Manifest.Packages[I].NarInfo + #10;
  end;
  Result := True;
end;

function BazarManifestParse(const Text: string; out Manifest: TBazarManifest;
  out ErrorText: string): Boolean;
var
  SeenKeys: TStringList;
  SeenPackages: array[1..BazarManifestPackageMax] of Boolean;
  StartAt, LineEnd, EqPos, LineNo, I, N: SizeInt;
  Line, Key, Value, Rest, Canonical, RenderError: string;
  GenerationValue, CountValue, IndexValue: Int64;
  HaveGeneration, HavePrevious, HaveCount, First: Boolean;
begin
  ClearManifest(Manifest);
  ErrorText := '';
  Result := False;
  if (Text = '') or (Length(Text) > ManifestMaxBytes) then
  begin
    ErrorText := 'ман╕фест ма╓ бути непорожн╕м ╕ не б╕льшим за 1 MiB';
    Exit;
  end;

  FillChar(SeenPackages, SizeOf(SeenPackages), 0);
  SeenKeys := TStringList.Create;
  try
    SeenKeys.CaseSensitive := True;
    First := True;
    HaveGeneration := False;
    HavePrevious := False;
    HaveCount := False;
    GenerationValue := 0;
    CountValue := 0;
    StartAt := 1;
    LineNo := 0;

    while StartAt <= Length(Text) do
    begin
      LineEnd := StartAt;
      while (LineEnd <= Length(Text)) and (Text[LineEnd] <> #10) do
        Inc(LineEnd);
      Line := Copy(Text, StartAt, LineEnd - StartAt);
      if (Line <> '') and (Line[Length(Line)] = #13) then
        Delete(Line, Length(Line), 1);
      Inc(LineNo);
      StartAt := LineEnd + 1;

      if (Line = '') or (Line <> Trim(Line)) then
      begin
        ErrorText := 'ман╕фест, рядок ' + IntToStr(LineNo) +
          ': порожн╕ рядки та крайов╕ проб╕ли не дозволен╕';
        Exit;
      end;
      EqPos := Pos('=', Line);
      if (EqPos < 2) or
         (Pos('=', Copy(Line, EqPos + 1, MaxInt)) > 0) then
      begin
        ErrorText := 'ман╕фест, рядок ' + IntToStr(LineNo) +
          ': оч╕ку╓ться одне ключ=значення';
        Exit;
      end;
      Key := Copy(Line, 1, EqPos - 1);
      Value := Copy(Line, EqPos + 1, MaxInt);
      if Value = '' then
      begin
        ErrorText := 'ман╕фест, рядок ' + IntToStr(LineNo) +
          ': значення не може бути порожн╕м';
        Exit;
      end;

      if First then
      begin
        First := False;
        if (Key <> 'manifest') or (Value <> '1') then
        begin
          ErrorText := 'перший рядок ма╓ бути manifest=1';
          Exit;
        end;
        SeenKeys.Add(Key);
        Continue;
      end;

      if SeenKeys.IndexOf(Key) >= 0 then
      begin
        ErrorText := 'ман╕фест, рядок ' + IntToStr(LineNo) +
          ': ключ повторю╓ться: ' + Key;
        Exit;
      end;
      SeenKeys.Add(Key);

      if Key = 'generation' then
      begin
        HaveGeneration := ParseDecimal(Value, High(Int64), GenerationValue);
        if not HaveGeneration then
        begin
          ErrorText := 'generation ма╓ бути додатним канон╕чним ц╕лим числом';
          Exit;
        end;
      end
      else if Key = 'previous' then
      begin
        Manifest.Previous := Value;
        HavePrevious := True;
      end
      else if Key = 'package-count' then
      begin
        HaveCount := ParseDecimal(Value, BazarManifestPackageMax, CountValue);
        if not HaveCount then
        begin
          ErrorText := 'package-count ма╓ бути в межах 1..' +
            IntToStr(BazarManifestPackageMax);
          Exit;
        end;
      end
      else if Copy(Key, 1, 8) = 'package.' then
      begin
        Rest := Copy(Key, 9, MaxInt);
        if not ParseDecimal(Rest, BazarManifestPackageMax, IndexValue) then
        begin
          ErrorText := 'номер package.N ма╓ бути канон╕чним числом 1..' +
            IntToStr(BazarManifestPackageMax);
          Exit;
        end;
        N := IndexValue;
        if SeenPackages[N] then
        begin
          ErrorText := 'номер package.N повторю╓ться: ' + IntToStr(N);
          Exit;
        end;
        if not PackageIdValid(Value) then
        begin
          ErrorText := 'некоректний або чужий ID пакета: ' + Value;
          Exit;
        end;
        SeenPackages[N] := True;
        Manifest.Packages[N - 1].Id := Value;
      end
      else if Copy(Key, 1, 8) = 'narinfo.' then
      begin
        Rest := Copy(Key, 9, MaxInt);
        if not ParseDecimal(Rest, BazarManifestPackageMax, IndexValue) then
        begin
          ErrorText := 'номер narinfo.N ма╓ бути канон╕чним числом 1..' +
            IntToStr(BazarManifestPackageMax);
          Exit;
        end;
        N := IndexValue;
        if Manifest.Packages[N - 1].NarInfo <> '' then
        begin
          ErrorText := 'номер narinfo.N повторю╓ться: ' + IntToStr(N);
          Exit;
        end;
        if not ValidNarInfoName(Value) then
        begin
          ErrorText := 'некоректне ╕м''я narinfo: ' + Value;
          Exit;
        end;
        Manifest.Packages[N - 1].NarInfo := Value;
      end
      else
      begin
        ErrorText := 'нев╕домий ключ ман╕фесту: ' + Key;
        Exit;
      end;
    end;

    if First or (not HaveGeneration) or (not HavePrevious) or (not HaveCount) then
    begin
      ErrorText := 'ман╕фест не м╕стить ус╕х обов''язкових заголовк╕в';
      Exit;
    end;
    Manifest.Generation := GenerationValue;
    Manifest.PackageCount := CountValue;
    if not ValidGenerationLink(Manifest.Generation, Manifest.Previous) then
    begin
      ErrorText := 'generation/previous не утворюють коректного ланцюга';
      Exit;
    end;

    for I := 1 to Manifest.PackageCount do
    begin
      if not SeenPackages[I] then
      begin
        ErrorText := 'у нумерац╕╖ package.N ╓ д╕рка: в╕дсутн╕й package.' +
          IntToStr(I);
        Exit;
      end;
      if Manifest.Packages[I - 1].NarInfo = '' then
      begin
        ErrorText := 'у нумерац╕╖ narinfo.N ╓ д╕рка: в╕дсутн╕й narinfo.' +
          IntToStr(I);
        Exit;
      end;
    end;
    for I := Manifest.PackageCount + 1 to BazarManifestPackageMax do
      if SeenPackages[I] or (Manifest.Packages[I - 1].NarInfo <> '') then
      begin
        ErrorText := 'package.N або narinfo.N виходить за package-count';
        Exit;
      end;

    if not ValidatePackageOrder(Manifest, ErrorText) then
      Exit;
    for I := 0 to Manifest.PackageCount - 1 do
    begin
      for N := 0 to I - 1 do
        if Manifest.Packages[I].NarInfo = Manifest.Packages[N].NarInfo then
        begin
          ErrorText := 'narinfo повторно використову╓ться: ' +
            Manifest.Packages[I].NarInfo;
          Exit;
        end;
    end;

    if not BazarManifestRender(Manifest, Canonical, RenderError) then
    begin
      ErrorText := RenderError;
      Exit;
    end;
    if Canonical <> Text then
    begin
      ErrorText := 'ман╕фест не ╓ канон╕чним: потр╕бн╕ стал╕ порядок, LF та завершальний перенос рядка';
      Exit;
    end;
    Result := True;
  finally
    SeenKeys.Free;
  end;
end;

end.
