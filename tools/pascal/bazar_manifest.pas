{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Чистий формат покоління системи Bazar.

  Індекс кешу має рядки:
    пакет-версія-7hex <32 nix-base32>.narinfo

  Маніфест зберігає точні ID пакетів і відповідні narinfo. Він не встановлює
  довіру до підписанта: походження й перевірка NAR лишаються обов'язком Bazar.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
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

{ Формує маніфест лише для явно вибраних пакетів; index.txt доводить доступність,
  але не встановлення. Вибір має містити точні, унікальні ID. }
function BazarManifestFromIndex(const IndexText: string; Generation: Int64;
  const Previous: string; const SelectedPackages: array of string;
  var Manifest: TBazarManifest; var ErrorText: string): Boolean;

{ Серіалізує лише канонічний маніфест із відсортованими пакетами. }
function BazarManifestRender(const Manifest: TBazarManifest;
  var Text, ErrorText: string): Boolean;

{ Приймає лише канонічний manifest=1 з безперервними індексами та точними ID. }
function BazarManifestParse(const Text: string; var Manifest: TBazarManifest;
  var ErrorText: string): Boolean;

implementation

{ Маніфесту потрібна лише граматика ID пакета, тому беремо vy_package_id:
  картка пакета (TCard) і її розбір у tools/pascal більше не тягнуться. }
uses
  SysUtils, Classes, vy_package_id;

const
  ManifestMaxBytes = 1024 * 1024;
  Nix32Alphabet = '0123456789abcdfghijklmnpqrsvwxyz';

procedure ClearManifest(var Manifest: TBazarManifest);
var
  I: LongInt;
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

function ByteCompare(const A, B: string): LongInt;
var
  I, N: LongInt;
begin
  N := Length(A);
  if Length(B) < N then
    N := Length(B);
  for I := 1 to N do
    if Ord(A[I]) <> Ord(B[I]) then
    begin
      if Ord(A[I]) < Ord(B[I]) then
        begin ByteCompare := -1; Exit; end
      else
        begin ByteCompare := 1; Exit; end;
    end;
  if Length(A) < Length(B) then
    ByteCompare := -1
  else if Length(A) > Length(B) then
    ByteCompare := 1
  else
    ByteCompare := 0;
end;

function ParseDecimal(const S: string; MaxValue: Int64;
  var Value: Int64): Boolean;
var
  I, Digit: LongInt;
begin
  ParseDecimal := False;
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
  ParseDecimal := Value > 0;
end;

function IsSha256Hex(const S: string): Boolean;
var
  I: LongInt;
begin
  IsSha256Hex := Length(S) = 64;
  if not IsSha256Hex then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9', 'a'..'f']) then
      begin IsSha256Hex := False; Exit; end;
end;

function ValidGenerationLink(Generation: Int64; const Previous: string): Boolean;
begin
  if Generation < 1 then
    begin ValidGenerationLink := False; Exit; end;
  if Generation = 1 then
    ValidGenerationLink := Previous = 'none'
  else
    ValidGenerationLink := IsSha256Hex(Previous);
end;

function ValidNarInfoName(const Name: string): Boolean;
var
  I: LongInt;
begin
  ValidNarInfoName := (Length(Name) = 40) and (Copy(Name, 33, 8) = '.narinfo');
  if not ValidNarInfoName then
    Exit;
  for I := 1 to 32 do
    if Pos(Name[I], Nix32Alphabet) = 0 then
      begin ValidNarInfoName := False; Exit; end;
end;

procedure SortPackages(var Manifest: TBazarManifest);
var
  I, J: LongInt;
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
  var ErrorText: string): Boolean;
var
  I, J: LongInt;
begin
  ValidatePackageOrder := False;
  ErrorText := '';
  if (Manifest.PackageCount < 1) or
     (Manifest.PackageCount > BazarManifestPackageMax) then
  begin
    ErrorText := 'package-count має бути в межах 1..' +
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
        ErrorText := 'ID пакетів мають бути у строгому байтовому порядку без повторів';
        Exit;
      end;
    if not ValidNarInfoName(Manifest.Packages[I].NarInfo) then
    begin
      ErrorText := 'відсутнє або некоректне ім''я narinfo для ' +
        Manifest.Packages[I].Id;
      Exit;
    end;
    for J := 0 to I - 1 do
      if Manifest.Packages[J].NarInfo = Manifest.Packages[I].NarInfo then
      begin
        ErrorText := 'narinfo повторно використовується: ' +
          Manifest.Packages[I].NarInfo;
        Exit;
      end;
  end;
  ValidatePackageOrder := True;
end;

function BazarManifestFromIndex(const IndexText: string; Generation: Int64;
  const Previous: string; const SelectedPackages: array of string;
  var Manifest: TBazarManifest; var ErrorText: string): Boolean;
var
  StartAt, LineEnd, Separator, LineNo, I, J, CacheCount: SizeInt;
  Line, Id, InfoName: string;
  Ch: LongInt;
  SelectedFound: array[0..BazarManifestPackageMax - 1] of Boolean;
  SeenIds, SeenNarInfo: array of string;
begin
  ClearManifest(Manifest);
  ErrorText := '';
  BazarManifestFromIndex := False;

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
    ErrorText := 'кількість вибраних пакетів має бути в межах 1..' +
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
      ErrorText := 'некоректний ID у списку вибраних пакетів: ' +
        SelectedPackages[I];
      Exit;
    end;
    for J := 0 to I - 1 do
      if SelectedPackages[J] = SelectedPackages[I] then
      begin
        ErrorText := 'повторний ID у списку вибраних пакетів: ' +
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
        ': пробіли на краях не дозволені';
      Exit;
    end;
    for I := 1 to Length(Line) do
    begin
      Ch := Ord(Line[I]);
      if (Ch < 32) or (Ch > 126) then
      begin
        ErrorText := 'index.txt, рядок ' + IntToStr(LineNo) +
          ': недозволений керівний або не-ASCII символ';
        Exit;
      end;
    end;

    Separator := Pos(' ', Line);
    if (Separator <= 1) or
       (Pos(' ', Copy(Line, Separator + 1, MaxInt)) > 0) then
    begin
      ErrorText := 'index.txt, рядок ' + IntToStr(LineNo) +
        ': очікується рівно два поля, розділені одним пробілом';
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
        ': некоректне ім''я narinfo "' + InfoName + '"';
      Exit;
    end;
    if CacheCount >= BazarManifestPackageMax then
    begin
      ErrorText := 'index.txt містить забагато пакетів';
      Exit;
    end;

    for J := 0 to CacheCount - 1 do
    begin
      if SeenIds[J] = Id then
      begin
        ErrorText := 'index.txt містить повторний ID пакета: ' + Id;
        Exit;
      end;
      if SeenNarInfo[J] = InfoName then
      begin
        ErrorText := 'index.txt повторно використовує narinfo: ' + InfoName;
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
      ErrorText := 'вибраний пакет відсутній у index.txt: ' +
        SelectedPackages[I];
      Exit;
    end;

  if Manifest.PackageCount = 0 then
  begin
    ErrorText := 'список вибраних пакетів не містить жодного пакета';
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
  BazarManifestFromIndex := ValidatePackageOrder(Manifest, ErrorText);
end;

function BazarManifestRender(const Manifest: TBazarManifest;
  var Text, ErrorText: string): Boolean;
var
  I: LongInt;
begin
  Text := '';
  ErrorText := '';
  BazarManifestRender := False;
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
  BazarManifestRender := True;
end;

function BazarManifestParse(const Text: string; var Manifest: TBazarManifest;
  var ErrorText: string): Boolean;
var
  SeenKeys: TStringList;

  { Тіло винесено в Body: доти воно лежало в try..finally, який звільняв
    SeenKeys на кожному виході. У FPC mode винятків немає (#3417), тож те
    саме робить Free після виклику. }
  function Body: Boolean;
  var
    SeenPackages: array[1..BazarManifestPackageMax] of Boolean;
    StartAt, LineEnd, EqPos, LineNo, I, N: SizeInt;
    Line, Key, Value, Rest, Canonical, RenderError: string;
    GenerationValue, CountValue, IndexValue: Int64;
    HaveGeneration, HavePrevious, HaveCount, First: Boolean;
  begin
    Body := False;
    FillChar(SeenPackages, SizeOf(SeenPackages), 0);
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
        ErrorText := 'маніфест, рядок ' + IntToStr(LineNo) +
          ': порожні рядки та крайові пробіли не дозволені';
        Exit;
      end;
      EqPos := Pos('=', Line);
      if (EqPos < 2) or
         (Pos('=', Copy(Line, EqPos + 1, MaxInt)) > 0) then
      begin
        ErrorText := 'маніфест, рядок ' + IntToStr(LineNo) +
          ': очікується одне ключ=значення';
        Exit;
      end;
      Key := Copy(Line, 1, EqPos - 1);
      Value := Copy(Line, EqPos + 1, MaxInt);
      if Value = '' then
      begin
        ErrorText := 'маніфест, рядок ' + IntToStr(LineNo) +
          ': значення не може бути порожнім';
        Exit;
      end;

      if First then
      begin
        First := False;
        if (Key <> 'manifest') or (Value <> '1') then
        begin
          ErrorText := 'перший рядок має бути manifest=1';
          Exit;
        end;
        SeenKeys.Add(Key);
        Continue;
      end;

      if SeenKeys.IndexOf(Key) >= 0 then
      begin
        ErrorText := 'маніфест, рядок ' + IntToStr(LineNo) +
          ': ключ повторюється: ' + Key;
        Exit;
      end;
      SeenKeys.Add(Key);

      if Key = 'generation' then
      begin
        HaveGeneration := ParseDecimal(Value, High(Int64), GenerationValue);
        if not HaveGeneration then
        begin
          ErrorText := 'generation має бути додатним канонічним цілим числом';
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
          ErrorText := 'package-count має бути в межах 1..' +
            IntToStr(BazarManifestPackageMax);
          Exit;
        end;
      end
      else if Copy(Key, 1, 8) = 'package.' then
      begin
        Rest := Copy(Key, 9, MaxInt);
        if not ParseDecimal(Rest, BazarManifestPackageMax, IndexValue) then
        begin
          ErrorText := 'номер package.N має бути канонічним числом 1..' +
            IntToStr(BazarManifestPackageMax);
          Exit;
        end;
        N := IndexValue;
        if SeenPackages[N] then
        begin
          ErrorText := 'номер package.N повторюється: ' + IntToStr(N);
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
          ErrorText := 'номер narinfo.N має бути канонічним числом 1..' +
            IntToStr(BazarManifestPackageMax);
          Exit;
        end;
        N := IndexValue;
        if Manifest.Packages[N - 1].NarInfo <> '' then
        begin
          ErrorText := 'номер narinfo.N повторюється: ' + IntToStr(N);
          Exit;
        end;
        if not ValidNarInfoName(Value) then
        begin
          ErrorText := 'некоректне ім''я narinfo: ' + Value;
          Exit;
        end;
        Manifest.Packages[N - 1].NarInfo := Value;
      end
      else
      begin
        ErrorText := 'невідомий ключ маніфесту: ' + Key;
        Exit;
      end;
    end;

    if First or (not HaveGeneration) or (not HavePrevious) or (not HaveCount) then
    begin
      ErrorText := 'маніфест не містить усіх обов''язкових заголовків';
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
        ErrorText := 'у нумерації package.N є дірка: відсутній package.' +
          IntToStr(I);
        Exit;
      end;
      if Manifest.Packages[I - 1].NarInfo = '' then
      begin
        ErrorText := 'у нумерації narinfo.N є дірка: відсутній narinfo.' +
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
          ErrorText := 'narinfo повторно використовується: ' +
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
      ErrorText := 'маніфест не є канонічним: потрібні сталі порядок, LF та завершальний перенос рядка';
      Exit;
    end;
    Body := True;
  end;

begin
  ClearManifest(Manifest);
  ErrorText := '';
  BazarManifestParse := False;
  if (Text = '') or (Length(Text) > ManifestMaxBytes) then
  begin
    ErrorText := 'маніфест має бути непорожнім і не більшим за 1 MiB';
    Exit;
  end;

  SeenKeys := TStringList.Create;
  BazarManifestParse := Body;
  SeenKeys.Free;
end;

end.
