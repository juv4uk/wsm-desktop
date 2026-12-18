{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_narinfo_to_release_urls;

{$mode objfpc}{$H+}{$codepage UTF8}

{
  Перепису╓ поле URL у narinfo так, щоб NAR-арх╕в указував на Release asset.
  Поля NarHash, NarSize та References, як╕ входять у п╕дписаний fingerprint,
  перев╕ряються до запису. Мережевих звернень програма не викону╓.
}

uses
  Classes, SysUtils
{$IFDEF UNIX}
  , BaseUnix
{$ENDIF};

const
  NarInfoMaxBytes = 1024 * 1024;

type
  TFileList = TStringList;

function IsSpace(const C: Char): Boolean;
begin
  Result := C in [#9, #10, #11, #12, #13, ' '];
end;

function NormalizeNewlines(const Value: string): string;
var
  I: SizeInt;
begin
  Result := '';
  I := 1;
  while I <= Length(Value) do
  begin
    if Value[I] = #13 then
    begin
      Result := Result + #10;
      if (I < Length(Value)) and (Value[I + 1] = #10) then
        Inc(I);
    end
    else
      Result := Result + Value[I];
    Inc(I);
  end;
end;

function FindURLLine(const Value: string; out LineStart, ContentEnd,
  ValueStart, ValueLength: SizeInt; out OriginalURL: string): Boolean;
var
  LineEnd, P, ValueEnd, I: SizeInt;
  Valid: Boolean;
begin
  Result := False;
  LineStart := 0;
  ContentEnd := 0;
  ValueStart := 0;
  ValueLength := 0;
  OriginalURL := '';

  I := 1;
  while I <= Length(Value) do
  begin
    LineStart := I;
    LineEnd := I;
    while (LineEnd <= Length(Value)) and (Value[LineEnd] <> #10) do
      Inc(LineEnd);

    ContentEnd := LineEnd - 1;
    if (ContentEnd >= LineStart) and (Value[ContentEnd] = #13) then
      Dec(ContentEnd);

    if (ContentEnd - LineStart + 1 >= 4) and
       (Copy(Value, LineStart, 4) = 'URL:') then
    begin
      P := LineStart + 4;
      while (P <= ContentEnd) and IsSpace(Value[P]) do
        Inc(P);
      ValueStart := P;
      while (P <= ContentEnd) and not IsSpace(Value[P]) do
        Inc(P);
      ValueEnd := P - 1;

      Valid := ValueEnd >= ValueStart;
      while (P <= ContentEnd) and IsSpace(Value[P]) do
        Inc(P);
      if P <= ContentEnd then
        Valid := False;

      if Valid then
      begin
        ValueLength := ValueEnd - ValueStart + 1;
        OriginalURL := Copy(Value, ValueStart, ValueLength);
        Exit(True);
      end;
    end;

    if LineEnd > Length(Value) then
      Break;
    I := LineEnd + 1;
  end;
end;

function RewriteURL(const Value, BaseURL: string;
  KeepPath: Boolean = False): string;
var
  LineStart, ContentEnd, ValueStart, ValueLength: SizeInt;
  OriginalURL, Base, Suffix, Target: string;
  Slash: SizeInt;
begin
  if not FindURLLine(Value, LineStart, ContentEnd, ValueStart,
    ValueLength, OriginalURL) then
    raise Exception.Create('narinfo '#$CE#$C5' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$CF#$C7#$CF' '#$D0#$CF#$CC#$D1' URL:');

  Base := BaseURL;
  while (Length(Base) > 0) and (Base[Length(Base)] = '/') do
    Delete(Base, Length(Base), 1);

  if KeepPath then
    Suffix := OriginalURL
  else
  begin
    Slash := LastDelimiter('/', OriginalURL);
    Suffix := Copy(OriginalURL, Slash + 1, MaxInt);
    { guix publish emits URL: nar/zstd/<hash> without the archive suffix.
      Release assets are stored as <hash>.nar.zst, matching the former tool. }
    if Length(Suffix) < Length('.nar.zst') then
      Suffix := Suffix + '.nar.zst'
    else if Copy(Suffix, Length(Suffix) - Length('.nar.zst') + 1,
      Length('.nar.zst')) <> '.nar.zst' then
      Suffix := Suffix + '.nar.zst';
  end;

  Target := Base + '/' + Suffix;
  Result := Copy(Value, 1, LineStart - 1) + 'URL: ' + Target +
    Copy(Value, ContentEnd + 1, MaxInt);
end;

function SignedPrefix(const Value: string): string;
var
  I, LineStart, LineEnd, ContentEnd, SignatureStart: SizeInt;
  SignatureCount, StorePathCount, NarHashCount, ReferencesCount: SizeInt;
  Line: string;
begin
  Result := '';
  SignatureStart := 0;
  SignatureCount := 0;
  StorePathCount := 0;
  NarHashCount := 0;
  ReferencesCount := 0;
  I := 1;

  { Keep the exact bytes before Signature. Rewriting a URL that appears before
    Signature would alter signed data and must be rejected, not normalized away. }
  while I <= Length(Value) do
  begin
    LineStart := I;
    LineEnd := I;
    while (LineEnd <= Length(Value)) and (Value[LineEnd] <> #10) do
      Inc(LineEnd);
    ContentEnd := LineEnd - 1;
    if (ContentEnd >= LineStart) and (Value[ContentEnd] = #13) then
      Dec(ContentEnd);

    Line := Copy(Value, LineStart, ContentEnd - LineStart + 1);
    if Copy(Line, 1, Length('Signature:')) = 'Signature:' then
    begin
      Inc(SignatureCount);
      if (Copy(Line, 1, Length('Signature: ')) <> 'Signature: ') or
         (Length(Line) <= Length('Signature: ')) then
        raise Exception.Create('narinfo '#$CD#$C1#$A4' '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C5' '#$D0#$CF#$CC#$C5' Signature:');
      if SignatureStart = 0 then
        SignatureStart := LineStart;
    end
    else if SignatureStart = 0 then
    begin
      if Copy(Line, 1, Length('StorePath:')) = 'StorePath:' then
      begin
        Inc(StorePathCount);
        if (Copy(Line, 1, Length('StorePath: ')) <> 'StorePath: ') or
           (Length(Line) <= Length('StorePath: ')) then
          raise Exception.Create(#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$C9#$CA' StorePath '#$CD#$C1#$A4' '#$CD#$A6#$D3#$D4#$C9#$D4#$C9' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'');
      end
      else if Copy(Line, 1, Length('NarHash:')) = 'NarHash:' then
      begin
        Inc(NarHashCount);
        if (Copy(Line, 1, Length('NarHash: ')) <> 'NarHash: ') or
           (Length(Line) <= Length('NarHash: ')) then
          raise Exception.Create(#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$C9#$CA' NarHash '#$CD#$C1#$A4' '#$CD#$A6#$D3#$D4#$C9#$D4#$C9' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'');
      end
      else if Copy(Line, 1, Length('References:')) = 'References:' then
      begin
        Inc(ReferencesCount);
        if Copy(Line, 1, Length('References: ')) <> 'References: ' then
          raise Exception.Create(#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$C9#$CA' References '#$CD#$C1#$A4' '#$CD#$C1#$D4#$C9' '#$C6#$CF#$D2#$CD#$C1#$D4' '#$D0#$CF#$CC#$D1' narinfo');
      end;
    end;

    if LineEnd > Length(Value) then
      Break;
    I := LineEnd + 1;
  end;

  if SignatureCount <> 1 then
    raise Exception.Create('narinfo '#$CD#$C1#$A4' '#$CD#$A6#$D3#$D4#$C9#$D4#$C9' '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$CE#$C5' '#$D0#$CF#$CC#$C5' Signature:');
  if StorePathCount <> 1 then
    raise Exception.Create(#$D0#$C5#$D2#$C5#$C4' Signature '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$CE#$C5' '#$D0#$CF#$CC#$C5' StorePath:');
  if NarHashCount <> 1 then
    raise Exception.Create(#$D0#$C5#$D2#$C5#$C4' Signature '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$CE#$C5' '#$D0#$CF#$CC#$C5' NarHash:');
  if ReferencesCount <> 1 then
    raise Exception.Create(#$D0#$C5#$D2#$C5#$C4' Signature '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D2#$A6#$D7#$CE#$CF' '#$CF#$C4#$CE#$C5' '#$D0#$CF#$CC#$C5' References:');

  Result := Copy(Value, 1, SignatureStart - 1);
end;

function IsRegularInputFile(const FileName: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := (fpLStat(FileName, St) = 0) and fpS_ISREG(St.st_mode);
end;
{$ELSE}
begin
  Result := FileExists(FileName) and not DirectoryExists(FileName);
end;
{$ENDIF}

function PathExistsNoFollow(const FileName: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := fpLStat(FileName, St) = 0;
end;
{$ELSE}
begin
  Result := FileExists(FileName) or DirectoryExists(FileName);
end;
{$ENDIF}

function ReadTextFile(const FileName: string): string;
var
  Stream: TFileStream;
  FileSize: Int64;
begin
  if not IsRegularInputFile(FileName) then
    raise Exception.Create('narinfo '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CD' '#$C6#$C1#$CA#$CC#$CF#$CD': ' +
      ExtractFileName(FileName));
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    FileSize := Stream.Size;
    if (FileSize <= 0) or (FileSize > NarInfoMaxBytes) then
      raise Exception.Create(#$D2#$CF#$DA#$CD#$A6#$D2' narinfo '#$CD#$C1#$A4' '#$C2#$D5#$D4#$C9' '#$D7' '#$CD#$C5#$D6#$C1#$C8' 1..1 MiB: ' +
        ExtractFileName(FileName));
    SetLength(Result, SizeInt(FileSize));
    if FileSize > 0 then
      Stream.ReadBuffer(Result[1], LongInt(FileSize));
  finally
    Stream.Free;
  end;
  Result := NormalizeNewlines(Result);
end;

procedure WriteTextFile(const FileName, Value: string);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(FileName, fmCreate);
  try
    if Length(Value) > 0 then
      Stream.WriteBuffer(Value[1], Length(Value));
  finally
    Stream.Free;
  end;
end;

procedure CollectNarinfoFiles(const Directory: string; Files: TFileList);
var
  Search: TSearchRec;
  SearchResult: LongInt;
  ItemPath: string;
begin
  SearchResult := FindFirst(
    IncludeTrailingPathDelimiter(Directory) + '*', faAnyFile, Search);
  if SearchResult <> 0 then
    Exit;
  try
    repeat
      if (Search.Name <> '.') and (Search.Name <> '..') then
      begin
        ItemPath := IncludeTrailingPathDelimiter(Directory) + Search.Name;
        if (Search.Attr and faDirectory) <> 0 then
        begin
          if (Search.Attr and faSymLink) = 0 then
            CollectNarinfoFiles(ItemPath, Files);
        end
        else if ExtractFileExt(Search.Name) = '.narinfo' then
        begin
          if not IsRegularInputFile(ItemPath) then
            raise Exception.Create('narinfo '#$CE#$C5' '#$A4' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CD' '#$C6#$C1#$CA#$CC#$CF#$CD': ' +
              ExtractFileName(ItemPath));
          Files.Add(ItemPath);
        end;
      end;
      SearchResult := FindNext(Search);
    until SearchResult <> 0;
  finally
    FindClose(Search);
  end;
end;

procedure SortPaths(Files: TFileList);
var
  I, J: LongInt;
begin
  for I := 0 to Files.Count - 2 do
    for J := I + 1 to Files.Count - 1 do
      if CompareStr(Files[I], Files[J]) > 0 then
        Files.Exchange(I, J);
end;

function ConvertDirectory(const Source, Destination, BaseURL: string;
  KeepPath: Boolean = False): LongInt;
var
  Files: TFileList;
  I: LongInt;
  BeforeText, AfterText, BeforePrefix, AfterPrefix, TargetPath: string;
begin
  Result := 0;
  if not ForceDirectories(Destination) then
    raise Exception.Create(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D0#$D2#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1': ' +
      Destination);

  if not DirectoryExists(Source) then
    Exit;

  Files := TFileList.Create;
  try
    CollectNarinfoFiles(Source, Files);
    SortPaths(Files);
    for I := 0 to Files.Count - 1 do
    begin
      BeforeText := ReadTextFile(Files[I]);
      BeforePrefix := SignedPrefix(BeforeText);
      AfterText := RewriteURL(BeforeText, BaseURL, KeepPath);
      AfterPrefix := SignedPrefix(AfterText);
      if BeforePrefix <> AfterPrefix then
        raise Exception.Create(
          #$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$DA#$CD#$A6#$CE#$C9#$D4#$C9' '#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$C9#$CA' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3' '#$C4#$CF' Signature '#$D5' ' +
          ExtractFileName(Files[I]));

      TargetPath := IncludeTrailingPathDelimiter(Destination) +
        ExtractFileName(Files[I]);
      if PathExistsNoFollow(TargetPath) then
        raise Exception.Create(#$D0#$CF#$D7#$D4#$CF#$D2#$C0#$D7#$C1#$CE#$C5' '#$A6#$CD''''#$D1' narinfo '#$D5' '#$D7#$C9#$C8#$CF#$C4#$A6': ' +
          ExtractFileName(Files[I]));
      WriteTextFile(TargetPath, AfterText);
      Inc(Result);
    end;
  finally
    Files.Free;
  end;
end;

procedure Check(const Condition: Boolean; const Description: string;
  var Checks: LongInt);
begin
  Inc(Checks);
  if not Condition then
    raise Exception.Create(#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4': ' + Description);
end;

function SampleNarinfo: string;
begin
  Result :=
    'StorePath: /gnu/store/8bjy9g0cssjrw9ljz2r8ww1sma95isfj-wsm-tools-0.2.0' + #10 +
    'NarHash: sha256:0a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f9' + #10 +
    'NarSize: 8388608' + #10 +
    'References: 5a6b7c8d9e0f1a2b3c4d5e6f7a8b9c0d-wsm-tools-0.2.0' + #10 +
    'Signature: 1;example-key;AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==' + #10 +
    'URL: nar/zstd/opaque-store-hash' + #10 +
    'Compression: zstd' + #10 +
    'FileSize: 4194304' + #10;
end;

procedure RemoveTree(const Directory: string);
var
  Search: TSearchRec;
  SearchResult: LongInt;
  ItemPath: string;
begin
  if not DirectoryExists(Directory) then
  begin
    DeleteFile(Directory);
    Exit;
  end;

  SearchResult := FindFirst(
    IncludeTrailingPathDelimiter(Directory) + '*', faAnyFile, Search);
  if SearchResult = 0 then
  begin
    try
      repeat
        if (Search.Name <> '.') and (Search.Name <> '..') then
        begin
          ItemPath := IncludeTrailingPathDelimiter(Directory) + Search.Name;
          if ((Search.Attr and faDirectory) <> 0) and
             ((Search.Attr and faSymLink) = 0) then
            RemoveTree(ItemPath)
          else
            DeleteFile(ItemPath);
        end;
        SearchResult := FindNext(Search);
      until SearchResult <> 0;
    finally
      FindClose(Search);
    end;
  end;
  RemoveDir(Directory);
end;

function CreateTempRoot: string;
var
  I: LongInt;
  Candidate: string;
begin
  for I := 0 to 99 do
  begin
    Candidate := IncludeTrailingPathDelimiter(GetTempDir(False)) +
      'wsmnarinfo-' + IntToStr(Int64(GetTickCount64)) + '-' + IntToStr(I);
    if CreateDir(Candidate) then
      Exit(Candidate);
  end;
  raise Exception.Create(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' '#$D4#$C9#$CD#$DE#$C1#$D3#$CF#$D7#$C9#$CA' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4#$D5'');
end;

procedure RunSelfTests;
var
  Checks, Written: LongInt;
  Original, Rewritten, BeforePrefix, AfterPrefix, TwoURLs, BadText: string;
  TempRoot, SourceDir, NestedDir, DestinationDir, OutputText: string;
  FifoPath, SymlinkPath, LargePath, DuplicatePath, CollisionDir: string;
  BadSourceDir: string;
  Rejected: Boolean;
begin
  Checks := 0;
  Original := SampleNarinfo;

  Rewritten := RewriteURL(Original,
    'https://example.invalid/releases/download/substitutes///');
  Check(Pos('URL: https://example.invalid/releases/download/substitutes/opaque-store-hash.nar.zst',
    Rewritten) > 0, 'URL '#$D3#$D0#$D2#$D1#$CD#$CF#$D7#$C1#$CE#$CF' '#$CE#$C1' Release asset', Checks);
  Check(Pos('URL: nar/', Rewritten) = 0,
    #$D0#$D2#$C5#$C6#$A6#$CB#$D3' nar/ '#$D7#$C9#$CC#$D5#$DE#$C5#$CE#$CF' '#$DA#$C1' '#$DA#$C1#$CD#$CF#$D7#$DE#$D5#$D7#$C1#$CE#$CE#$D1#$CD'', Checks);

  Rewritten := RewriteURL(Original, 'https://example.invalid/c', True);
  Check(Pos('URL: https://example.invalid/c/nar/zstd/opaque-store-hash', Rewritten) > 0,
    #$D0#$D2#$C1#$D0#$CF#$D2#$C5#$C3#$D8' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$DB#$CC#$D1#$C8' nar/', Checks);

  { guix publish uses an extensionless nar/zstd/<hash> transport URL. }
  Rewritten := RewriteURL('URL: nar/zstd/opaque-store-hash' + #10,
    'https://example.invalid/releases');
  Check(Pos('URL: https://example.invalid/releases/opaque-store-hash.nar.zst',
    Rewritten) > 0,
    #$C4#$CF' URL guix publish '#$C2#$C5#$DA' '#$D2#$CF#$DA#$DB#$C9#$D2#$C5#$CE#$CE#$D1' '#$C4#$CF#$C4#$C1#$A4#$D4#$D8#$D3#$D1' .nar.zst', Checks);

  Rewritten := RewriteURL('URL: nar/zstd/opaque-store-hash' + #10,
    'https://example.invalid/releases', True);
  Check(Pos('URL: https://example.invalid/releases/nar/zstd/opaque-store-hash' +
    #10, Rewritten) > 0,
    '--keep-path '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4' '#$D0#$CF#$D7#$CE#$C9#$CA' '#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C9#$CA' '#$DB#$CC#$D1#$C8' '#$C2#$C5#$DA' '#$D0#$C5#$D2#$C5#$CA#$CD#$C5#$CE#$D5#$D7#$C1#$CE#$CE#$D1'', Checks);

  { Continue the following signature assertion with the full signed fixture. }
  Rewritten := RewriteURL(Original, 'https://example.invalid/c', True);
  BeforePrefix := SignedPrefix(Original);
  AfterPrefix := SignedPrefix(
    RewriteURL(Original, 'https://example.invalid/x'));
  Check(BeforePrefix = AfterPrefix,
    #$D4#$CF#$DE#$CE#$C9#$CA' '#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$C9#$CA' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3' '#$C4#$CF' Signature '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$CF'', Checks);
  Check(Pos('Signature: 1;example-key;', Rewritten) > 0,
    'Guix Signature '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D5' narinfo', Checks);

  Rejected := False;
  try
    SignedPrefix(StringReplace(Original, 'Signature: 1;example-key;', '', []));
  except
    on E: Exception do
      Rejected := True;
  end;
  Check(Rejected, 'narinfo '#$C2#$C5#$DA' Signature '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Checks);

  Rejected := False;
  try
    SignedPrefix(Original + 'Signature: 1;duplicate;AAAA' + #10);
  except
    on E: Exception do
      Rejected := True;
  end;
  Check(Rejected, #$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D0#$CF#$CC#$C5' Signature '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Checks);

  BadText := StringReplace(Original,
    'StorePath: /gnu/store/8bjy9g0cssjrw9ljz2r8ww1sma95isfj-wsm-tools-0.2.0' + #10,
    '', []);
  Rejected := False;
  try
    SignedPrefix(BadText);
  except
    on E: Exception do
      Rejected := True;
  end;
  Check(Rejected, #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' StorePath '#$D5' '#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$CF#$CD#$D5' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Checks);

  BadText := StringReplace(Original,
    'NarHash: sha256:0a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f9' + #10,
    '', []);
  Rejected := False;
  try
    SignedPrefix(BadText);
  except
    on E: Exception do
      Rejected := True;
  end;
  Check(Rejected, #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' NarHash '#$D5' '#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$CF#$CD#$D5' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Checks);

  BadText := StringReplace(Original,
    'References: 5a6b7c8d9e0f1a2b3c4d5e6f7a8b9c0d-wsm-tools-0.2.0' + #10,
    '', []);
  Rejected := False;
  try
    SignedPrefix(BadText);
  except
    on E: Exception do
      Rejected := True;
  end;
  Check(Rejected, #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' References '#$D5' '#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$CF#$CD#$D5' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Checks);

  BadText := StringReplace(Original,
    'Signature: 1;example-key;',
    'References: duplicate-reference' + #10 + 'Signature: 1;example-key;', []);
  Rejected := False;
  try
    SignedPrefix(BadText);
  except
    on E: Exception do
      Rejected := True;
  end;
  Check(Rejected, #$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D0#$CF#$CC#$C5' References '#$D5' '#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$CF#$CD#$D5' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Checks);

  TwoURLs := 'URL: nar/first.nar.zst' + #10 +
    'URL: nar/second.nar.zst' + #10;
  Rewritten := RewriteURL(TwoURLs, 'https://example.invalid/asset');
  Check(
    (Pos('URL: https://example.invalid/asset/first.nar.zst', Rewritten) > 0) and
    (Pos('URL: nar/second.nar.zst', Rewritten) > 0),
    #$D0#$C5#$D2#$C5#$D0#$C9#$D3#$D5#$A4#$D4#$D8#$D3#$D1' '#$D4#$A6#$CC#$D8#$CB#$C9' '#$D0#$C5#$D2#$DB#$C5' '#$D0#$CF#$CC#$C5' URL', Checks);

  Rejected := False;
  try
    RewriteURL('StorePath: /gnu/store/x' + #10,
      'https://example.invalid');
  except
    on E: Exception do
      Rejected := True;
  end;
  Check(Rejected, 'narinfo '#$C2#$C5#$DA' URL '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Checks);

  Rejected := False;
  try
    RewriteURL('URL: ' + #10, 'https://example.invalid');
  except
    on E: Exception do
      Rejected := True;
  end;
  Check(Rejected, #$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$D0#$CF#$CC#$C5' URL '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', Checks);

  TempRoot := CreateTempRoot;
  try
    SourceDir := IncludeTrailingPathDelimiter(TempRoot) + 'src';
    NestedDir := IncludeTrailingPathDelimiter(SourceDir) + 'sub';
    DestinationDir := IncludeTrailingPathDelimiter(TempRoot) + 'out';
    if not ForceDirectories(NestedDir) then
      raise Exception.Create(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' fixture');
    WriteTextFile(IncludeTrailingPathDelimiter(SourceDir) + 'a.narinfo',
      Original);
    WriteTextFile(IncludeTrailingPathDelimiter(NestedDir) + 'b.narinfo',
      Original);
    WriteTextFile(IncludeTrailingPathDelimiter(SourceDir) + 'not-a-narinfo.txt',
      #$A6#$C7#$CE#$CF#$D2#$D5#$A4#$D4#$D8#$D3#$D1'' + #10);

    Written := ConvertDirectory(SourceDir, DestinationDir,
      'https://example.invalid/c');
    Check(Written = 2, #$CF#$C2#$D2#$CF#$C2#$CC#$C5#$CE#$CF' '#$D7#$D3#$A6' narinfo '#$D5' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$C9#$C8' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7#$C1#$C8'', Checks);
    Check(FileExists(IncludeTrailingPathDelimiter(DestinationDir) + 'a.narinfo'),
      #$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF' '#$D7#$C9#$C8#$A6#$C4#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$D7#$C5#$D2#$C8#$CE#$D8#$CF#$C7#$CF' '#$D2#$A6#$D7#$CE#$D1'', Checks);
    Check(FileExists(IncludeTrailingPathDelimiter(DestinationDir) + 'b.narinfo'),
      #$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF' '#$D7#$C9#$C8#$A6#$C4#$CE#$C9#$CA' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC'', Checks);
    Check(not FileExists(
      IncludeTrailingPathDelimiter(DestinationDir) + 'not-a-narinfo.txt'),
      #$D3#$D4#$CF#$D2#$CF#$CE#$CE#$A6' '#$C6#$C1#$CA#$CC#$C9' '#$CE#$C5' '#$CB#$CF#$D0#$A6#$C0#$C0#$D4#$D8#$D3#$D1'', Checks);

    OutputText := ReadTextFile(
      IncludeTrailingPathDelimiter(DestinationDir) + 'a.narinfo');
    Check(Pos('URL: https://example.invalid/c/opaque-store-hash.nar.zst', OutputText) > 0,
      #$D0#$C5#$D2#$DB#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$CD#$C1#$A4' Release URL', Checks);
    AfterPrefix := SignedPrefix(OutputText);
    Check(BeforePrefix = AfterPrefix,
      #$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$C9#$CA' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF' '#$D5' '#$D7#$C9#$C8#$A6#$C4#$CE#$CF#$CD#$D5' '#$C6#$C1#$CA#$CC#$A6'', Checks);

    OutputText := ReadTextFile(
      IncludeTrailingPathDelimiter(DestinationDir) + 'b.narinfo');
    Check(Pos('URL: https://example.invalid/c/opaque-store-hash.nar.zst', OutputText) > 0,
      #$D7#$CB#$CC#$C1#$C4#$C5#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC' '#$CD#$C1#$A4' Release URL', Checks);
    AfterPrefix := SignedPrefix(OutputText);
    Check(BeforePrefix = AfterPrefix,
      #$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$C9#$CA' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF' '#$D5' '#$D7#$CB#$CC#$C1#$C4#$C5#$CE#$CF#$CD#$D5' '#$C6#$C1#$CA#$CC#$A6'', Checks);

    { A URL before Signature is part of signed data. Rewriting it must fail. }
    BadSourceDir := IncludeTrailingPathDelimiter(TempRoot) + 'src-url-before-signature';
    if not ForceDirectories(BadSourceDir) then
      raise Exception.Create(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$CE#$C5#$C7#$C1#$D4#$C9#$D7#$CE#$CF#$C7#$CF' fixture');
    BadText := StringReplace(Original,
      'Signature: 1;example-key;AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==' + #10 +
      'URL: nar/zstd/opaque-store-hash' + #10,
      'URL: nar/zstd/opaque-store-hash' + #10 +
      'Signature: 1;example-key;AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==' + #10,
      []);
    WriteTextFile(IncludeTrailingPathDelimiter(BadSourceDir) + 'bad.narinfo', BadText);
    Rejected := False;
    try
      ConvertDirectory(BadSourceDir,
        IncludeTrailingPathDelimiter(TempRoot) + 'out-url-before-signature',
        'https://example.invalid/c');
    except
      on E: Exception do
        Rejected := True;
    end;
    Check(Rejected, 'URL '#$D0#$C5#$D2#$C5#$C4' Signature '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D0#$C9#$D3#$D5#$A4#$D4#$D8#$D3#$D1' '#$D5' '#$D0#$A6#$C4#$D0#$C9#$D3#$C1#$CE#$CF#$CD#$D5' '#$D0#$D2#$C5#$C6#$A6#$CB#$D3#$A6'', Checks);

    LargePath := IncludeTrailingPathDelimiter(TempRoot) + 'large.narinfo';
    WriteTextFile(LargePath, StringOfChar('x', NarInfoMaxBytes + 1));
    Rejected := False;
    try
      ReadTextFile(LargePath);
    except
      on E: Exception do
        Rejected := True;
    end;
    Check(Rejected, 'narinfo '#$D0#$CF#$CE#$C1#$C4' 1 MiB '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', Checks);
    DeleteFile(LargePath);

    DuplicatePath := IncludeTrailingPathDelimiter(NestedDir) + 'a.narinfo';
    WriteTextFile(DuplicatePath, Original);
    CollisionDir := IncludeTrailingPathDelimiter(TempRoot) + 'out-collision';
    Rejected := False;
    try
      ConvertDirectory(SourceDir, CollisionDir, 'https://example.invalid/c');
    except
      on E: Exception do
        Rejected := True;
    end;
    Check(Rejected, #$CF#$C4#$CE#$C1#$CB#$CF#$D7#$A6' basename narinfo '#$CE#$C5' '#$D0#$C5#$D2#$C5#$DA#$C1#$D0#$C9#$D3#$D5#$C0#$D4#$D8' '#$CF#$C4#$CE#$C5' '#$CF#$C4#$CE#$CF#$C7#$CF'', Checks);

{$IFDEF UNIX}
    FifoPath := IncludeTrailingPathDelimiter(SourceDir) + 'fifo.narinfo';
    if fpMkFifo(PChar(FifoPath), &600) <> 0 then
      raise Exception.Create(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' FIFO fixture');
    Rejected := False;
    try
      ConvertDirectory(SourceDir,
        IncludeTrailingPathDelimiter(TempRoot) + 'out-fifo',
        'https://example.invalid/c');
    except
      on E: Exception do
        Rejected := True;
    end;
    Check(Rejected, 'FIFO narinfo '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1'', Checks);
    fpUnlink(PChar(FifoPath));

    SymlinkPath := IncludeTrailingPathDelimiter(SourceDir) + 'linked.narinfo';
    if fpSymlink(PChar(IncludeTrailingPathDelimiter(SourceDir) + 'a.narinfo'),
      PChar(SymlinkPath)) <> 0 then
      raise Exception.Create(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' symlink fixture');
    Rejected := False;
    try
      ConvertDirectory(SourceDir,
        IncludeTrailingPathDelimiter(TempRoot) + 'out-symlink',
        'https://example.invalid/c');
    except
      on E: Exception do
        Rejected := True;
    end;
    Check(Rejected, 'symlink narinfo '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1' '#$C2#$C5#$DA' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$C3#$A6#$CC#$A6'', Checks);
    fpUnlink(PChar(SymlinkPath));
{$ENDIF}
  finally
    RemoveTree(TempRoot);
  end;

  WriteLn(#$F5#$D3#$D0#$A6#$C8': '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4' narinfo '#$D0#$D2#$CF#$CA#$DB#$CF#$D7' (', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB').');
end;

procedure PrintUsage;
begin
  WriteLn(StdErr,
    #$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': wsm-narinfo-to-release-urls --source '#$EB#$E1#$F4#$E1#$EC#$EF#$E7' ' +
    '--destination '#$EB#$E1#$F4#$E1#$EC#$EF#$E7' --base-url URL [--keep-path]');
  WriteLn(StdErr,
    #$F3#$C1#$CD#$CF#$D4#$C5#$D3#$D4': wsm-narinfo-to-release-urls --selftest');
end;

function Main: LongInt;
var
  SourceDir, DestinationDir, BaseURL: string;
  KeepPath, HaveSource, HaveDestination, HaveBaseURL: Boolean;
  I, Written: LongInt;
  Argument: string;
begin
  Result := 2;
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    try
      RunSelfTests;
      Exit(0);
    except
      on E: Exception do
      begin
        WriteLn(StdErr, #$F0#$CF#$CD#$C9#$CC#$CB#$C1': ', E.Message);
        Exit(1);
      end;
    end;
  end;

  SourceDir := '';
  DestinationDir := '';
  BaseURL := '';
  KeepPath := False;
  HaveSource := False;
  HaveDestination := False;
  HaveBaseURL := False;

  I := 1;
  while I <= ParamCount do
  begin
    Argument := ParamStr(I);
    if Argument = '--keep-path' then
      KeepPath := True
    else if (Argument = '--source') or
            (Argument = '--destination') or
            (Argument = '--base-url') then
    begin
      Inc(I);
      if I > ParamCount then
      begin
        PrintUsage;
        Exit(2);
      end;
      if Argument = '--source' then
      begin
        SourceDir := ParamStr(I);
        HaveSource := True;
      end
      else if Argument = '--destination' then
      begin
        DestinationDir := ParamStr(I);
        HaveDestination := True;
      end
      else
      begin
        BaseURL := ParamStr(I);
        HaveBaseURL := True;
      end;
    end
    else if Argument = '--help' then
    begin
      PrintUsage;
      Exit(0);
    end
    else
    begin
      WriteLn(StdErr, #$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4': ', Argument);
      PrintUsage;
      Exit(2);
    end;
    Inc(I);
  end;

  if not (HaveSource and HaveDestination and HaveBaseURL) then
  begin
    PrintUsage;
    Exit(2);
  end;

  try
    Written := ConvertDirectory(SourceDir, DestinationDir, BaseURL, KeepPath);
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'narinfo-to-release-urls: ', E.Message);
      Exit(2);
    end;
  end;

  WriteLn('narinfo-to-release-urls: '#$D0#$C5#$D2#$C5#$D0#$C9#$D3#$C1#$CE#$CF' '#$C6#$C1#$CA#$CC#$A6#$D7': ', Written);
  Result := 0;
end;

begin
  Halt(Main);
end.
