{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program wsm_narinfo_to_release_urls;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

{
  Переписує поле URL у narinfo так, щоб NAR-архів указував на Release asset.
  Поля NarHash, NarSize та References, які входять у підписаний fingerprint,
  перевіряються до запису. Мережевих звернень програма не виконує.
}

uses
  {$ifdef unix}cwstring,{$endif}
  Classes, SysUtils
{$IFDEF UNIX}
  , BaseUnix
{$ENDIF};

const
  NarInfoMaxBytes = 1024 * 1024;

type
  TFileList = TStringList;

var
  { Замість raise: перша помилка запам'ятовується, викликачі перевіряють Failed. }
  Failed: Boolean;
  FailureText: string;

procedure Fail(const MessageText: string);
begin
  if not Failed then
  begin
    Failed := True;
    FailureText := MessageText;
  end;
end;

function IsSpace(const C: Char): Boolean;
begin
  IsSpace := C in [#9, #10, #11, #12, #13, ' '];
end;

function NormalizeNewlines(const Value: string): string;
var
  I: SizeInt;
begin
  NormalizeNewlines := '';
  I := 1;
  while I <= Length(Value) do
  begin
    if Value[I] = #13 then
    begin
      NormalizeNewlines := NormalizeNewlines + #10;
      if (I < Length(Value)) and (Value[I + 1] = #10) then
        Inc(I);
    end
    else
      NormalizeNewlines := NormalizeNewlines + Value[I];
    Inc(I);
  end;
end;

function FindURLLine(const Value: string; var LineStart, ContentEnd,
  ValueStart, ValueLength: SizeInt; var OriginalURL: string): Boolean;
var
  LineEnd, P, ValueEnd, I: SizeInt;
  Valid: Boolean;
begin
  FindURLLine := False;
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
  KeepPath: Boolean): string;
var
  LineStart, ContentEnd, ValueStart, ValueLength: SizeInt;
  OriginalURL, Base, Suffix, Target: string;
  Slash: SizeInt;
begin
  if not FindURLLine(Value, LineStart, ContentEnd, ValueStart,
    ValueLength, OriginalURL) then
  begin
    Fail('narinfo не містить коректного поля URL:');
    Exit;
  end;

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
  RewriteURL := Copy(Value, 1, LineStart - 1) + 'URL: ' + Target +
    Copy(Value, ContentEnd + 1, MaxInt);
end;

function SignedPrefix(const Value: string): string;
var
  I, LineStart, LineEnd, ContentEnd, SignatureStart: SizeInt;
  SignatureCount, StorePathCount, NarHashCount, ReferencesCount: SizeInt;
  Line: string;
begin
  SignedPrefix := '';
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
      begin
        Fail('narinfo має некоректне поле Signature:');
        Exit;
      end;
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
        begin
          Fail('підписаний StorePath має містити непорожнє значення');
          Exit;
        end;
      end
      else if Copy(Line, 1, Length('NarHash:')) = 'NarHash:' then
      begin
        Inc(NarHashCount);
        if (Copy(Line, 1, Length('NarHash: ')) <> 'NarHash: ') or
           (Length(Line) <= Length('NarHash: ')) then
        begin
          Fail('підписаний NarHash має містити непорожнє значення');
          Exit;
        end;
      end
      else if Copy(Line, 1, Length('References:')) = 'References:' then
      begin
        Inc(ReferencesCount);
        if Copy(Line, 1, Length('References: ')) <> 'References: ' then
        begin
          Fail('підписаний References має мати формат поля narinfo');
          Exit;
        end;
      end;
    end;

    if LineEnd > Length(Value) then
      Break;
    I := LineEnd + 1;
  end;

  if SignatureCount <> 1 then
  begin
    Fail('narinfo має містити рівно одне поле Signature:');
    Exit;
  end;
  if StorePathCount <> 1 then
  begin
    Fail('перед Signature має бути рівно одне поле StorePath:');
    Exit;
  end;
  if NarHashCount <> 1 then
  begin
    Fail('перед Signature має бути рівно одне поле NarHash:');
    Exit;
  end;
  if ReferencesCount <> 1 then
  begin
    Fail('перед Signature має бути рівно одне поле References:');
    Exit;
  end;

  SignedPrefix := Copy(Value, 1, SignatureStart - 1);
end;

function IsRegularInputFile(const FileName: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  IsRegularInputFile := (fpLStat(FileName, St) = 0) and fpS_ISREG(St.st_mode);
end;
{$ELSE}
begin
  IsRegularInputFile := FileExists(FileName) and not DirectoryExists(FileName);
end;
{$ENDIF}

function PathExistsNoFollow(const FileName: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  PathExistsNoFollow := fpLStat(FileName, St) = 0;
end;
{$ELSE}
begin
  PathExistsNoFollow := FileExists(FileName) or DirectoryExists(FileName);
end;
{$ENDIF}

function ReadTextFile(const FileName: string): string;
var
  Stream: TFileStream;
  FileSize: Int64;
begin
  if not IsRegularInputFile(FileName) then
  begin
    Fail('narinfo має бути звичайним файлом: ' + ExtractFileName(FileName));
    Exit;
  end;
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
    FileSize := Stream.Size;
    if (FileSize <= 0) or (FileSize > NarInfoMaxBytes) then
    begin
      Fail('розмір narinfo має бути в межах 1..1 MiB: ' + ExtractFileName(FileName));
      Stream.Free;
      Exit;
    end;
    SetLength(ReadTextFile, SizeInt(FileSize));
    if FileSize > 0 then
      Stream.ReadBuffer(ReadTextFile[1], LongInt(FileSize));
  Stream.Free;
  ReadTextFile := NormalizeNewlines(ReadTextFile);
end;

procedure WriteTextFile(const FileName, Value: string);
var
  Stream: TFileStream;
begin
  Stream := TFileStream.Create(FileName, fmCreate);
    if Length(Value) > 0 then
      Stream.WriteBuffer(Value[1], Length(Value));
  Stream.Free;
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
    repeat
      if (Search.Name <> '.') and (Search.Name <> '..') then
      begin
        ItemPath := IncludeTrailingPathDelimiter(Directory) + Search.Name;
        if (Search.Attr and faDirectory) <> 0 then
        begin
          if (Search.Attr and faSymLink) = 0 then
          begin
            CollectNarinfoFiles(ItemPath, Files);
            if Failed then
            begin
              FindClose(Search);
              Exit;
            end;
          end;
        end
        else if ExtractFileExt(Search.Name) = '.narinfo' then
        begin
          if not IsRegularInputFile(ItemPath) then
          begin
            Fail('narinfo не є звичайним файлом: ' + ExtractFileName(ItemPath));
            FindClose(Search);
            Exit;
          end;
          Files.Add(ItemPath);
        end;
      end;
      SearchResult := FindNext(Search);
    until SearchResult <> 0;
  FindClose(Search);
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
  KeepPath: Boolean): LongInt;
var
  Files: TFileList;
  I: LongInt;
  BeforeText, AfterText, BeforePrefix, AfterPrefix, TargetPath: string;
begin
  ConvertDirectory := 0;
  if not ForceDirectories(Destination) then
  begin
    Fail('не вдалося створити каталог призначення: ' + Destination);
    Exit;
  end;

  if not DirectoryExists(Source) then
    Exit;

  Files := TFileList.Create;
  CollectNarinfoFiles(Source, Files);
  if not Failed then
  begin
    SortPaths(Files);
    for I := 0 to Files.Count - 1 do
    begin
      BeforeText := ReadTextFile(Files[I]);
      if Failed then Break;
      BeforePrefix := SignedPrefix(BeforeText);
      if Failed then Break;
      AfterText := RewriteURL(BeforeText, BaseURL, KeepPath);
      if Failed then Break;
      AfterPrefix := SignedPrefix(AfterText);
      if Failed then Break;
      if BeforePrefix <> AfterPrefix then
      begin
        Fail('відмова змінити підписаний префікс до Signature у ' +
          ExtractFileName(Files[I]));
        Break;
      end;

      TargetPath := IncludeTrailingPathDelimiter(Destination) +
        ExtractFileName(Files[I]);
      if PathExistsNoFollow(TargetPath) then
      begin
        Fail('повторюване ім''я narinfo у виході: ' +
          ExtractFileName(Files[I]));
        Break;
      end;
      WriteTextFile(TargetPath, AfterText);
      Inc(ConvertDirectory);
    end;
  end;
  Files.Free;
  if Failed then
    ConvertDirectory := 0;
end;

procedure Check(const Condition: Boolean; const Description: string;
  var Checks: LongInt);
begin
  Inc(Checks);
  if not Condition then
    Fail('самотест: ' + Description);
end;

function SampleNarinfo: string;
begin
  SampleNarinfo :=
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
    FindClose(Search);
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
  Fail('не вдалося створити тимчасовий каталог самотесту');
  CreateTempRoot := '';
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
    'https://example.invalid/releases/download/substitutes///', False);
  Check(Pos('URL: https://example.invalid/releases/download/substitutes/opaque-store-hash.nar.zst',
    Rewritten) > 0, 'URL спрямовано на Release asset', Checks);
  Check(Pos('URL: nar/', Rewritten) = 0,
    'префікс nar/ вилучено за замовчуванням', Checks);

  Rewritten := RewriteURL(Original, 'https://example.invalid/c', True);
  Check(Pos('URL: https://example.invalid/c/nar/zstd/opaque-store-hash', Rewritten) > 0,
    'прапорець зберігає шлях nar/', Checks);

  { guix publish uses an extensionless nar/zstd/<hash> transport URL. }
  Rewritten := RewriteURL('URL: nar/zstd/opaque-store-hash' + #10,
    'https://example.invalid/releases', False);
  Check(Pos('URL: https://example.invalid/releases/opaque-store-hash.nar.zst',
    Rewritten) > 0,
    'до URL guix publish без розширення додається .nar.zst', Checks);

  Rewritten := RewriteURL('URL: nar/zstd/opaque-store-hash' + #10,
    'https://example.invalid/releases', True);
  Check(Pos('URL: https://example.invalid/releases/nar/zstd/opaque-store-hash' +
    #10, Rewritten) > 0,
    '--keep-path зберігає повний початковий шлях без перейменування', Checks);

  { Continue the following signature assertion with the full signed fixture. }
  Rewritten := RewriteURL(Original, 'https://example.invalid/c', True);
  BeforePrefix := SignedPrefix(Original);
  AfterPrefix := SignedPrefix(
    RewriteURL(Original, 'https://example.invalid/x', False));
  Check(BeforePrefix = AfterPrefix,
    'точний підписаний префікс до Signature не змінено', Checks);
  Check(Pos('Signature: 1;example-key;', Rewritten) > 0,
    'Guix Signature лишається у narinfo', Checks);

  Failed := False;
  SignedPrefix(StringReplace(Original, 'Signature: 1;example-key;', '', []));
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'narinfo без Signature відхилено', Checks);

  Failed := False;
  SignedPrefix(Original + 'Signature: 1;duplicate;AAAA' + #10);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'повторне поле Signature відхилено', Checks);

  BadText := StringReplace(Original,
    'StorePath: /gnu/store/8bjy9g0cssjrw9ljz2r8ww1sma95isfj-wsm-tools-0.2.0' + #10,
    '', []);
  Failed := False;
  SignedPrefix(BadText);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'відсутній StorePath у підписаному префіксі відхилено', Checks);

  BadText := StringReplace(Original,
    'NarHash: sha256:0a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f9' + #10,
    '', []);
  Failed := False;
  SignedPrefix(BadText);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'відсутній NarHash у підписаному префіксі відхилено', Checks);

  BadText := StringReplace(Original,
    'References: 5a6b7c8d9e0f1a2b3c4d5e6f7a8b9c0d-wsm-tools-0.2.0' + #10,
    '', []);
  Failed := False;
  SignedPrefix(BadText);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'відсутній References у підписаному префіксі відхилено', Checks);

  BadText := StringReplace(Original,
    'Signature: 1;example-key;',
    'References: duplicate-reference' + #10 + 'Signature: 1;example-key;', []);
  Failed := False;
  SignedPrefix(BadText);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'повторне поле References у підписаному префіксі відхилено', Checks);

  TwoURLs := 'URL: nar/first.nar.zst' + #10 +
    'URL: nar/second.nar.zst' + #10;
  Rewritten := RewriteURL(TwoURLs, 'https://example.invalid/asset', False);
  Check(
    (Pos('URL: https://example.invalid/asset/first.nar.zst', Rewritten) > 0) and
    (Pos('URL: nar/second.nar.zst', Rewritten) > 0),
    'переписується тільки перше поле URL', Checks);

  Failed := False;
  RewriteURL('StorePath: /gnu/store/x' + #10,
    'https://example.invalid', False);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'narinfo без URL відхилено', Checks);

  Failed := False;
  RewriteURL('URL: ' + #10, 'https://example.invalid', False);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'порожнє поле URL відхилено', Checks);

  TempRoot := CreateTempRoot;
  SourceDir := IncludeTrailingPathDelimiter(TempRoot) + 'src';
  NestedDir := IncludeTrailingPathDelimiter(SourceDir) + 'sub';
  DestinationDir := IncludeTrailingPathDelimiter(TempRoot) + 'out';
  if not ForceDirectories(NestedDir) then
    begin
      Fail('не вдалося створити каталог fixture');
      Exit;
    end;
  WriteTextFile(IncludeTrailingPathDelimiter(SourceDir) + 'a.narinfo',
    Original);
  WriteTextFile(IncludeTrailingPathDelimiter(NestedDir) + 'b.narinfo',
    Original);
  WriteTextFile(IncludeTrailingPathDelimiter(SourceDir) + 'not-a-narinfo.txt',
    'ігнорується' + #10);

  Written := ConvertDirectory(SourceDir, DestinationDir,
    'https://example.invalid/c', False);
  Check(Written = 2, 'оброблено всі narinfo у вкладених каталогах', Checks);
  Check(FileExists(IncludeTrailingPathDelimiter(DestinationDir) + 'a.narinfo'),
    'створено вихідний файл верхнього рівня', Checks);
  Check(FileExists(IncludeTrailingPathDelimiter(DestinationDir) + 'b.narinfo'),
    'створено вихідний вкладений файл', Checks);
  Check(not FileExists(
    IncludeTrailingPathDelimiter(DestinationDir) + 'not-a-narinfo.txt'),
    'сторонні файли не копіюються', Checks);

  OutputText := ReadTextFile(
    IncludeTrailingPathDelimiter(DestinationDir) + 'a.narinfo');
  Check(Pos('URL: https://example.invalid/c/opaque-store-hash.nar.zst', OutputText) > 0,
    'перший файл має Release URL', Checks);
  AfterPrefix := SignedPrefix(OutputText);
  Check(BeforePrefix = AfterPrefix,
    'підписаний префікс збережено у вихідному файлі', Checks);

  OutputText := ReadTextFile(
    IncludeTrailingPathDelimiter(DestinationDir) + 'b.narinfo');
  Check(Pos('URL: https://example.invalid/c/opaque-store-hash.nar.zst', OutputText) > 0,
    'вкладений файл має Release URL', Checks);
  AfterPrefix := SignedPrefix(OutputText);
  Check(BeforePrefix = AfterPrefix,
    'підписаний префікс збережено у вкладеному файлі', Checks);

  { A URL before Signature is part of signed data. Rewriting it must fail. }
  BadSourceDir := IncludeTrailingPathDelimiter(TempRoot) + 'src-url-before-signature';
  if not ForceDirectories(BadSourceDir) then
    begin
      Fail('не вдалося створити каталог негативного fixture');
      Exit;
    end;
  BadText := StringReplace(Original,
    'Signature: 1;example-key;AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==' + #10 +
    'URL: nar/zstd/opaque-store-hash' + #10,
    'URL: nar/zstd/opaque-store-hash' + #10 +
    'Signature: 1;example-key;AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA==' + #10,
    []);
  WriteTextFile(IncludeTrailingPathDelimiter(BadSourceDir) + 'bad.narinfo', BadText);
  Failed := False;
  ConvertDirectory(BadSourceDir,
    IncludeTrailingPathDelimiter(TempRoot) + 'out-url-before-signature',
    'https://example.invalid/c', False);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'URL перед Signature не переписується у підписаному префіксі', Checks);

  LargePath := IncludeTrailingPathDelimiter(TempRoot) + 'large.narinfo';
  WriteTextFile(LargePath, StringOfChar('x', NarInfoMaxBytes + 1));
  Failed := False;
  ReadTextFile(LargePath);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'narinfo понад 1 MiB відхиляється', Checks);
  DeleteFile(LargePath);

  DuplicatePath := IncludeTrailingPathDelimiter(NestedDir) + 'a.narinfo';
  WriteTextFile(DuplicatePath, Original);
  CollisionDir := IncludeTrailingPathDelimiter(TempRoot) + 'out-collision';
  Failed := False;
  ConvertDirectory(SourceDir, CollisionDir, 'https://example.invalid/c', False);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'однакові basename narinfo не перезаписують одне одного', Checks);

{$IFDEF UNIX}
  FifoPath := IncludeTrailingPathDelimiter(SourceDir) + 'fifo.narinfo';
  if fpMkFifo(PChar(FifoPath), &600) <> 0 then
    begin
      Fail('не вдалося створити FIFO fixture');
      Exit;
    end;
  Failed := False;
  ConvertDirectory(SourceDir,
    IncludeTrailingPathDelimiter(TempRoot) + 'out-fifo',
    'https://example.invalid/c', False);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'FIFO narinfo відхиляється до відкриття', Checks);
  fpUnlink(PChar(FifoPath));

  SymlinkPath := IncludeTrailingPathDelimiter(SourceDir) + 'linked.narinfo';
  if fpSymlink(PChar(IncludeTrailingPathDelimiter(SourceDir) + 'a.narinfo'),
    PChar(SymlinkPath)) <> 0 then
    begin
      Fail('не вдалося створити symlink fixture');
      Exit;
    end;
  Failed := False;
  ConvertDirectory(SourceDir,
    IncludeTrailingPathDelimiter(TempRoot) + 'out-symlink',
    'https://example.invalid/c', False);
  Rejected := Failed;
  Failed := False;
  Check(Rejected, 'symlink narinfo відхиляється без читання цілі', Checks);
  fpUnlink(PChar(SymlinkPath));
{$ENDIF}
  RemoveTree(TempRoot);

  WriteLn('Успіх: самотест narinfo пройшов (', Checks, ' перевірок).');
end;

procedure PrintUsage;
begin
  WriteLn(StdErr,
    'Використання: wsm-narinfo-to-release-urls --source КАТАЛОГ ' +
    '--destination КАТАЛОГ --base-url URL [--keep-path]');
  WriteLn(StdErr,
    'Самотест: wsm-narinfo-to-release-urls --selftest');
end;

function Main: LongInt;
var
  SourceDir, DestinationDir, BaseURL: string;
  KeepPath, HaveSource, HaveDestination, HaveBaseURL: Boolean;
  I, Written: LongInt;
  Argument: string;
begin
  Main := 2;
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    Failed := False;
    FailureText := '';
    RunSelfTests;
    if Failed then
    begin
      WriteLn(StdErr, 'Помилка: ', FailureText);
      Exit(1);
    end;
    Exit(0);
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
      WriteLn(StdErr, 'Невідомий аргумент: ', Argument);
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

  Failed := False;
  FailureText := '';
  Written := ConvertDirectory(SourceDir, DestinationDir, BaseURL, KeepPath);
  if Failed then
  begin
    WriteLn(StdErr, 'narinfo-to-release-urls: ', FailureText);
    Exit(2);
  end;

  WriteLn('narinfo-to-release-urls: переписано файлів: ', Written);
  Main := 0;
end;

begin
  Halt(Main);
end.
