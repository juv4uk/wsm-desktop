{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  ╤нструмент побудови й перев╕рки покол╕ння системи Bazar.

    bazar-manifest build ТЕКА-КЕШУ СПИСОК-ВИБОРУ ВИХ╤ДНИЙ-МАН╤ФЕСТ [ПОПЕРЕДН╤Й-МАН╤ФЕСТ]
    bazar-manifest check МАН╤ФЕСТ

  build бере лише ID з╕ списку вибору, зв╕ря╓ ╖х з index.txt та перев╕ря╓
  narinfo ╕ SHA-256 NAR.xz. Попередн╕й ман╕фест зада╓ generation+1 ╕ SHA-256.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program bazar_manifest_tool;

uses
  SysUtils, Classes, bazar_manifest, bazar_nar, bazar_sha256, bazar_narinfo;

const
  InputMaxBytes = 1024 * 1024;

procedure Fail(const Message_: string);
begin
  WriteLn(StdErr, 'bazar-manifest: ', Message_);
  Halt(1);
end;

function ReadTextFile(const Path: string; out Text, ErrorText: string): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  Text := '';
  ErrorText := '';
  if not IsRegularFile(Path) then
  begin
    ErrorText := 'не звичайний файл або в╕дсутн╕й: ' + Path;
    Exit;
  end;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      if (F.Size <= 0) or (F.Size > InputMaxBytes) then
      begin
        ErrorText := 'розм╕р файла ма╓ бути в межах 1..1 MiB: ' + Path;
        Exit;
      end;
      SetLength(Text, F.Size);
      F.ReadBuffer(Text[1], F.Size);
    finally
      F.Free;
    end;
  except
    on E: Exception do
    begin
      ErrorText := 'не вдалося прочитати ' + Path + ': ' + E.Message;
      Exit;
    end;
  end;
  Result := True;
end;

function ParseQWord(const S: string; out Value: QWord): Boolean;
var
  I, Digit: Integer;
begin
  Result := False;
  Value := 0;
  if (S = '') or (Length(S) > 20) or
     ((Length(S) > 1) and (S[1] = '0')) then
    Exit;
  for I := 1 to Length(S) do
  begin
    if not (S[I] in ['0'..'9']) then
      Exit;
    Digit := Ord(S[I]) - Ord('0');
    if Value > (High(QWord) - QWord(Digit)) div 10 then
      Exit;
    Value := Value * 10 + QWord(Digit);
  end;
  Result := Value > 0;
end;

function ValidNixHash(const Value: string): Boolean;
const
  Alphabet = '0123456789abcdfghijklmnpqrsvwxyz';
var
  I: Integer;
begin
  Result := (Length(Value) = 59) and (Copy(Value, 1, 7) = 'sha256:');
  if not Result then
    Exit;
  for I := 8 to Length(Value) do
    if Pos(Value[I], Alphabet) = 0 then
      Exit(False);
end;

{ Декоду╓ Nix base32 SHA-256 у байти у т╕й сам╕й little-bit order,
  яку використову╓ NarInfoHashNixBase32. }
function NixHashToHex(const Value: string; out Hex: string): Boolean;
const
  Alphabet = '0123456789abcdfghijklmnpqrsvwxyz';
  HexDigits = '0123456789abcdef';
var
  Bytes: array[0..31] of Byte;
  I, J, N, BitPos, BitIndex, Digit: Integer;
begin
  Result := False;
  Hex := '';
  if not ValidNixHash(Value) then
    Exit;
  { У 256 б╕т╕в перша base32 цифра ма╓ лише один значущий б╕т. }
  if not (Value[8] in ['0', '1']) then
    Exit;

  FillChar(Bytes, SizeOf(Bytes), 0);
  for I := 0 to 51 do
  begin
    Digit := Pos(Value[I + 8], Alphabet) - 1;
    N := 51 - I;
    BitPos := N * 5;
    for J := 0 to 4 do
      if (Digit and (1 shl J)) <> 0 then
      begin
        BitIndex := BitPos + J;
        if BitIndex >= 256 then
          Exit;
        Bytes[BitIndex div 8] := Bytes[BitIndex div 8] or
          Byte(1 shl (BitIndex mod 8));
      end;
  end;

  for I := 0 to 31 do
    Hex := Hex + HexDigits[(Bytes[I] shr 4) + 1] +
      HexDigits[(Bytes[I] and $0F) + 1];
  Result := True;
end;

function UniqueNarInfoField(const Text, FieldName: string;
  out Value: string): Boolean;
var
  StartAt, LineEnd: SizeInt;
  Line, Prefix: string;
  Count: Integer;
begin
  Result := False;
  Value := '';
  Count := 0;
  Prefix := FieldName + ': ';
  StartAt := 1;
  while StartAt <= Length(Text) do
  begin
    LineEnd := StartAt;
    while (LineEnd <= Length(Text)) and (Text[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(Text, StartAt, LineEnd - StartAt);
    if (Line <> '') and (Line[Length(Line)] = #13) then
      Delete(Line, Length(Line), 1);
    StartAt := LineEnd + 1;

    if Copy(Line, 1, Length(FieldName) + 1) = FieldName + ':' then
    begin
      if Copy(Line, 1, Length(Prefix)) <> Prefix then
        Exit;
      Inc(Count);
      if Count > 1 then
        Exit;
      Value := Copy(Line, Length(Prefix) + 1, MaxInt);
    end;
  end;
  Result := Count = 1;
end;

function HashFile(const Path: string; out Hex: string; out Size: QWord;
  out ErrorText: string): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  Hex := '';
  Size := 0;
  ErrorText := '';
  if not IsRegularFile(Path) then
  begin
    ErrorText := 'арх╕в не ╓ звичайним файлом: ' + Path;
    Exit;
  end;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      Size := QWord(F.Size);
      Hex := Sha256Stream(F);
    finally
      F.Free;
    end;
  except
    on E: Exception do
    begin
      ErrorText := 'не вдалося хешувати ' + Path + ': ' + E.Message;
      Exit;
    end;
  end;
  Result := True;
end;

function VerifyCachePackage(const CacheDir: string;
  const Package: TBazarManifestPackage; out ErrorText: string): Boolean;
var
  InfoPath, NarPath, InfoText: string;
  StorePath, Url, Compression, FileHash, FileSizeText, NarHash, NarSizeText: string;
  ActualHash, ExpectedHash, NarHashHex: string;
  ActualSize, DeclaredFileSize, DeclaredNarSize: QWord;
begin
  Result := False;
  ErrorText := '';
  InfoPath := IncludeTrailingPathDelimiter(CacheDir) + Package.NarInfo;
  NarPath := IncludeTrailingPathDelimiter(CacheDir) + 'nar' + PathDelim +
    Package.Id + '.nar.xz';

  if not ReadTextFile(InfoPath, InfoText, ErrorText) then
    Exit;
  if not UniqueNarInfoField(InfoText, 'StorePath', StorePath) or
     not UniqueNarInfoField(InfoText, 'URL', Url) or
     not UniqueNarInfoField(InfoText, 'Compression', Compression) or
     not UniqueNarInfoField(InfoText, 'FileHash', FileHash) or
     not UniqueNarInfoField(InfoText, 'FileSize', FileSizeText) or
     not UniqueNarInfoField(InfoText, 'NarHash', NarHash) or
     not UniqueNarInfoField(InfoText, 'NarSize', NarSizeText) then
  begin
    ErrorText := 'narinfo ма╓ в╕дсутн╓ або повторне поле для ' + Package.Id;
    Exit;
  end;

  if StorePath <> '/bazar/' + Package.Id then
  begin
    ErrorText := 'StorePath narinfo не в╕дпов╕да╓ ID ' + Package.Id;
    Exit;
  end;
  if Url <> 'nar/' + Package.Id + '.nar.xz' then
  begin
    ErrorText := 'URL narinfo не в╕дпов╕да╓ ID ' + Package.Id;
    Exit;
  end;
  if Compression <> 'xz' then
  begin
    ErrorText := 'п╕дтриму╓ться лише Compression: xz для ' + Package.Id;
    Exit;
  end;
  if (not ValidNixHash(FileHash)) or (not ValidNixHash(NarHash)) then
  begin
    ErrorText := 'narinfo ма╓ некоректний SHA-256 Nix-base32 для ' + Package.Id;
    Exit;
  end;
  if Copy(Package.NarInfo, 1, 32) <> Copy(NarHash, 8, 32) then
  begin
    ErrorText := '╕м''я narinfo не в╕дпов╕да╓ NarHash для ' + Package.Id;
    Exit;
  end;
  if not NixHashToHex(NarHash, NarHashHex) then
  begin
    ErrorText := 'NarHash не ╓ канон╕чним SHA-256 Nix-base32 для ' + Package.Id;
    Exit;
  end;
  if Copy(Package.Id, Length(Package.Id) - 6, 7) <>
     Copy(NarHashHex, 1, 7) then
  begin
    ErrorText := 'короткий ID пакета не в╕дпов╕да╓ NarHash для ' + Package.Id;
    Exit;
  end;
  if not ParseQWord(FileSizeText, DeclaredFileSize) or
     not ParseQWord(NarSizeText, DeclaredNarSize) then
  begin
    ErrorText := 'narinfo ма╓ некоректний FileSize або NarSize для ' + Package.Id;
    Exit;
  end;

  if not HashFile(NarPath, ActualHash, ActualSize, ErrorText) then
    Exit;
  if ActualSize <> DeclaredFileSize then
  begin
    ErrorText := 'FileSize narinfo не зб╕га╓ться з NAR.xz для ' + Package.Id;
    Exit;
  end;
  ExpectedHash := 'sha256:' + NarInfoHashNixBase32(ActualHash);
  if FileHash <> ExpectedHash then
  begin
    ErrorText := 'FileHash narinfo не зб╕га╓ться з NAR.xz для ' + Package.Id;
    Exit;
  end;
  if DeclaredNarSize = 0 then
  begin
    ErrorText := 'NarSize ма╓ бути додатним для ' + Package.Id;
    Exit;
  end;
  Result := True;
end;

function WriteNewFile(const Path, Text: string; out ErrorText: string): Boolean;
var
  TempPath: string;
  F: TFileStream;
begin
  Result := False;
  ErrorText := '';
  if PathExistsNoFollow(Path) then
  begin
    ErrorText := 'вих╕дний файл уже ╕сну╓: ' + Path;
    Exit;
  end;
  if not DirectoryExists(ExtractFileDir(Path)) then
  begin
    ErrorText := 'каталог для вих╕дного файла не ╕сну╓: ' + ExtractFileDir(Path);
    Exit;
  end;
  TempPath := Path + '.tmp-' + IntToStr(GetTickCount64);
  if PathExistsNoFollow(TempPath) then
  begin
    ErrorText := 'тимчасовий файл уже ╕сну╓: ' + TempPath;
    Exit;
  end;
  try
    F := TFileStream.Create(TempPath, fmCreate);
    try
      if Text <> '' then
        F.WriteBuffer(Text[1], Length(Text));
    finally
      F.Free;
    end;
    if PathExistsNoFollow(Path) then
    begin
      DeleteFile(TempPath);
      ErrorText := 'вих╕дний файл з''явився п╕д час запису: ' + Path;
      Exit;
    end;
    if not RenameFile(TempPath, Path) then
    begin
      DeleteFile(TempPath);
      ErrorText := 'не вдалося атомарно опубл╕кувати ман╕фест: ' + Path;
      Exit;
    end;
  except
    on E: Exception do
    begin
      if FileExists(TempPath) then
        DeleteFile(TempPath);
      ErrorText := 'не вдалося записати ман╕фест: ' + E.Message;
      Exit;
    end;
  end;
  Result := True;
end;

function ParseSelectedPackages(const Text: string; out Packages: TStringList;
  out ErrorText: string): Boolean;
var
  StartAt, LineEnd, I: SizeInt;
  Line: string;
begin
  Packages := TStringList.Create;
  ErrorText := '';
  Result := False;
  if (Text = '') or (Text[Length(Text)] <> #10) or
     (Pos(#13, Text) > 0) or (Pos(#0, Text) > 0) then
  begin
    ErrorText := 'список вибору ма╓ м╕стити непорожн╕ LF-рядки й завершальний LF';
    Exit;
  end;

  StartAt := 1;
  while StartAt <= Length(Text) do
  begin
    LineEnd := StartAt;
    while (LineEnd <= Length(Text)) and (Text[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(Text, StartAt, LineEnd - StartAt);
    StartAt := LineEnd + 1;
    if (Line = '') or (Line <> Trim(Line)) or
       (Pos(' ', Line) > 0) or (Pos(#9, Line) > 0) then
    begin
      ErrorText := 'список вибору м╕стить порожн╕й рядок або проб╕ли';
      Exit;
    end;
    if Packages.Count >= BazarManifestPackageMax then
    begin
      ErrorText := 'список вибору м╕стить забагато пакет╕в';
      Exit;
    end;
    for I := 0 to Packages.Count - 1 do
      if Packages[I] = Line then
      begin
        ErrorText := 'повторний ID у списку вибору: ' + Line;
        Exit;
      end;
    Packages.Add(Line);
  end;

  if Packages.Count = 0 then
  begin
    ErrorText := 'список вибору не м╕стить пакет╕в';
    Exit;
  end;
  Result := True;
end;

procedure BuildCommand;
var
  CacheDir, SelectionPath, OutputPath, PreviousPath: string;
  IndexText, SelectedText, PreviousText: string;
  ManifestText, ErrorText, Digest: string;
  Manifest, PreviousManifest: TBazarManifest;
  SelectedList: TStringList;
  SelectedPackages: array of string;
  I: Integer;
begin
  if (ParamCount < 4) or (ParamCount > 5) then
    Fail('вжиток: bazar-manifest build ТЕКА-КЕШУ СПИСОК-ВИБОРУ ВИХ╤ДНИЙ-МАН╤ФЕСТ [ПОПЕРЕДН╤Й-МАН╤ФЕСТ]');
  CacheDir := ExcludeTrailingPathDelimiter(ExpandFileName(ParamStr(2)));
  SelectionPath := ExpandFileName(ParamStr(3));
  OutputPath := ExpandFileName(ParamStr(4));
  if not DirectoryExists(CacheDir) then
    Fail('нема╓ каталогу кешу: ' + CacheDir);
  if not ReadTextFile(IncludeTrailingPathDelimiter(CacheDir) + 'index.txt',
    IndexText, ErrorText) then
    Fail(ErrorText);
  if not ReadTextFile(SelectionPath, SelectedText, ErrorText) then
    Fail(ErrorText);
  SelectedList := nil;
  if not ParseSelectedPackages(SelectedText, SelectedList, ErrorText) then
    Fail(ErrorText);
  SetLength(SelectedPackages, SelectedList.Count);
  for I := 0 to SelectedList.Count - 1 do
    SelectedPackages[I] := SelectedList[I];

  PreviousPath := '';
  if ParamCount = 5 then
  begin
    PreviousPath := ParamStr(5);
    if not ReadTextFile(PreviousPath, PreviousText, ErrorText) then
      Fail(ErrorText);
    if not BazarManifestParse(PreviousText, PreviousManifest, ErrorText) then
      Fail('попередн╕й ман╕фест не пройшов перев╕рку: ' + ErrorText);
    if PreviousManifest.Generation = High(Int64) then
      Fail('л╕чильник generation вичерпано');
    Manifest.Generation := PreviousManifest.Generation + 1;
    Digest := Sha256String(PreviousText);
  end
  else
  begin
    Manifest.Generation := 1;
    Digest := 'none';
  end;

  if not BazarManifestFromIndex(IndexText, Manifest.Generation, Digest,
    SelectedPackages, Manifest, ErrorText) then
    Fail(ErrorText);
  for I := 0 to Manifest.PackageCount - 1 do
    if not VerifyCachePackage(CacheDir, Manifest.Packages[I], ErrorText) then
      Fail(ErrorText + ' (пакет ' + Manifest.Packages[I].Id + ')');

  if not BazarManifestRender(Manifest, ManifestText, ErrorText) then
    Fail(ErrorText);
  if not WriteNewFile(OutputPath, ManifestText, ErrorText) then
    Fail(ErrorText);
  SelectedList.Free;
  WriteLn('OK generation=', Manifest.Generation,
    ' packages=', Manifest.PackageCount,
    ' sha256=', Sha256String(ManifestText));
end;

procedure CheckCommand;
var
  Text, ErrorText: string;
  Manifest: TBazarManifest;
begin
  if ParamCount <> 2 then
    Fail('вжиток: bazar-manifest check МАН╤ФЕСТ');
  if not ReadTextFile(ParamStr(2), Text, ErrorText) then
    Fail(ErrorText);
  if not BazarManifestParse(Text, Manifest, ErrorText) then
    Fail(ErrorText);
  WriteLn('OK generation=', Manifest.Generation,
    ' packages=', Manifest.PackageCount,
    ' previous=', Manifest.Previous,
    ' sha256=', Sha256String(Text));
end;

begin
  if ParamCount < 1 then
    Fail('вжиток: build або check');
  if ParamStr(1) = 'build' then
    BuildCommand
  else if ParamStr(1) = 'check' then
    CheckCommand
  else
    Fail('нев╕дома команда: ' + ParamStr(1));
end.
