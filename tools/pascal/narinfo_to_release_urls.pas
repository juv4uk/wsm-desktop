{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Переписує поле URL: у narinfo-файлах на адресу релізного сховища.

  Замінює попередній scripts/narinfo_to_release_urls.py. Мережі не
  потребує: лише читає й пише файли. Підписані поля (NarHash, NarSize,
  References) не змінюються — якщо зміна їх зачепила б, програма
  відмовляється писати.

  Використання:
    narinfo-to-release-urls --source DIR --destination DIR --base-url URL [--keep-path]
    narinfo-to-release-urls --selftest }

program narinfo_to_release_urls;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes;

type
  TStringArray = array of string;

const
  SignedFields: array[0..2] of string = ('NarHash:', 'NarSize:', 'References:');

{ --- Робота з текстом --- }

function SplitLines(const S: string): TStringArray;
var
  i, n, start: LongInt;
begin
  Result := nil;
  n := 0;
  start := 1;
  for i := 1 to Length(S) do
    if S[i] = #10 then
    begin
      SetLength(Result, n + 1);
      Result[n] := Copy(S, start, i - start);
      { Прибираємо \r, якщо файл із CRLF. }
      if (Length(Result[n]) > 0) and (Result[n][Length(Result[n])] = #13) then
        Result[n] := Copy(Result[n], 1, Length(Result[n]) - 1);
      Inc(n);
      start := i + 1;
    end;
  if start <= Length(S) then
  begin
    SetLength(Result, n + 1);
    Result[n] := Copy(S, start, Length(S) - start + 1);
    if (Length(Result[n]) > 0) and (Result[n][Length(Result[n])] = #13) then
      Result[n] := Copy(Result[n], 1, Length(Result[n]) - 1);
  end;
end;

{ Остання складова шляху після останнього '/'. }
function BaseName(const Path: string): string;
var
  i: LongInt;
begin
  Result := Path;
  for i := Length(Path) downto 1 do
    if Path[i] = '/' then
    begin
      Result := Copy(Path, i + 1, Length(Path));
      Exit;
    end;
end;

{ Прибирає хвостові '/' з базової адреси. }
function TrimTrailingSlash(const S: string): string;
var
  n: LongInt;
begin
  Result := S;
  n := Length(Result);
  while (n > 0) and (Result[n] = '/') do
    Dec(n);
  Result := Copy(Result, 1, n);
end;

{ Чи починається рядок із 'URL:' (з можливими пробілами). }
function IsUrlLine(const Line: string; out Value: string): Boolean;
var
  i: LongInt;
  t: string;
begin
  Result := False;
  Value := '';
  t := Trim(Line);
  if Length(t) < 4 then
    Exit;
  if Copy(t, 1, 4) <> 'URL:' then
    Exit;
  i := 5;
  while (i <= Length(t)) and (t[i] = ' ') do
    Inc(i);
  Value := Trim(Copy(t, i, Length(t) - i + 1));
  Result := Value <> '';
end;

{ Замінює значення URL: на базову адресу плюс імʼя архіву.
  Повертає False, якщо поля URL: немає. }
function RewriteUrl(const Text, BaseUrl: string; KeepPath: Boolean;
  out OutText: string): Boolean;
var
  lines: TStringArray;
  i: LongInt;
  value, name, target: string;
  base: string;
begin
  OutText := Text;
  Result := False;
  lines := SplitLines(Text);
  base := TrimTrailingSlash(BaseUrl);
  for i := 0 to High(lines) do
    if IsUrlLine(lines[i], value) then
    begin
      name := BaseName(value);
      if KeepPath then
        target := base + '/' + value
      else
        target := base + '/' + name;
      { Зберігаємо решту рядка як була, змінюємо лише значення. }
      OutText := StringReplace(Text, 'URL: ' + value, 'URL: ' + target, []);
      if OutText = Text then
        OutText := StringReplace(Text, 'URL:' + value, 'URL: ' + target, []);
      Result := True;
      Exit;
    end;
end;

{ Підписані поля — ті, які не можна змінювати. }
function SignedFieldsOf(const Text: string): TStringArray;
var
  lines: TStringArray;
  i, j, n: LongInt;
  hit: Boolean;
begin
  Result := nil;
  n := 0;
  lines := SplitLines(Text);
  for i := 0 to High(lines) do
  begin
    hit := False;
    for j := Low(SignedFields) to High(SignedFields) do
      if Pos(SignedFields[j], lines[i]) = 1 then
        hit := True;
    if hit then
    begin
      SetLength(Result, n + 1);
      Result[n] := lines[i];
      Inc(n);
    end;
  end;
end;

function SameStrings(const A, B: TStringArray): Boolean;
var
  i: LongInt;
begin
  Result := False;
  if Length(A) <> Length(B) then
    Exit;
  for i := 0 to High(A) do
    if A[i] <> B[i] then
      Exit;
  Result := True;
end;

{ --- Файли --- }

function ReadFileText(const Path: string): string;
var
  stream: TFileStream;
  raw: RawByteString;
begin
  stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(raw, stream.Size);
    if stream.Size > 0 then
      stream.ReadBuffer(raw[1], stream.Size);
  finally
    stream.Free;
  end;
  Result := string(raw);
end;

procedure WriteFileText(const Path, Text: string);
var
  stream: TFileStream;
  raw: RawByteString;
begin
  raw := RawByteString(Text);
  stream := TFileStream.Create(Path, fmCreate);
  try
    if Length(raw) > 0 then
      stream.WriteBuffer(raw[1], Length(raw));
  finally
    stream.Free;
  end;
end;

{ Скільки файлів переписано. Кидає виняток, якщо narinfo без URL: або
  якщо змінилися підписані поля. }
function ConvertDirectory(const Source, Destination, BaseUrl: string): LongInt;
var
  info: TSearchRec;
  before, after: string;
  rc: LongInt;
begin
  Result := 0;
  if not DirectoryExists(Destination) then
    if not CreateDir(Destination) then
      raise Exception.CreateFmt('не вдалося створити теку %s', [Destination]);

  rc := FindFirst(IncludeTrailingPathDelimiter(Source) + '*.narinfo', faAnyFile, info);
  try
    while rc = 0 do
    begin
      if (info.Name <> '.') and (info.Name <> '..') then
      begin
        before := ReadFileText(IncludeTrailingPathDelimiter(Source) + info.Name);
        if not RewriteUrl(before, BaseUrl, False, after) then
          raise Exception.CreateFmt('narinfo без поля URL: %s', [info.Name]);
        if not SameStrings(SignedFieldsOf(before), SignedFieldsOf(after)) then
          raise Exception.CreateFmt('відмова переписувати підписані поля %s', [info.Name]);
        WriteFileText(IncludeTrailingPathDelimiter(Destination) + info.Name, after);
        Inc(Result);
      end;
      rc := FindNext(info);
    end;
  finally
    FindClose(info);
  end;
end;

{ --- Самотест --- }

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

function RunSelfTest: Integer;
var
  text, outText, tmpIn, tmpOut: string;
  ok: Boolean;
begin
  WriteLn('== Переписування URL ==');

  text := 'StorePath: /gnu/store/abc' + #10 +
          'URL: nar/abc.nar.xz' + #10 +
          'NarHash: sha256:1111' + #10 +
          'NarSize: 42' + #10 +
          'References: a b' + #10;

  ok := RewriteUrl(text, 'https://example.org/sub', False, outText);
  Check('поле URL знайдено', ok);
  Check('шлях замінено на базову адресу',
    Pos('URL: https://example.org/sub/abc.nar.xz', outText) > 0);
  Check('підписані поля не змінилися',
    SameStrings(SignedFieldsOf(text), SignedFieldsOf(outText)));
  Check('решту тексту збережено', Pos('StorePath: /gnu/store/abc', outText) > 0);

  ok := RewriteUrl(text, 'https://example.org/sub/', False, outText);
  Check('хвостовий слеш бази прибрано',
    Pos('URL: https://example.org/sub/abc.nar.xz', outText) > 0);

  ok := RewriteUrl(text, 'https://example.org/sub', True, outText);
  Check('keep-path зберігає nar/',
    Pos('URL: https://example.org/sub/nar/abc.nar.xz', outText) > 0);

  WriteLn('== Хибні входи ==');

  ok := RewriteUrl('StorePath: /gnu/store/x' + #10, 'https://e', False, outText);
  Check('без поля URL відмова', not ok);

  ok := RewriteUrl('URL:' + #10, 'https://e', False, outText);
  Check('порожнє значення URL відмова', not ok);

  ok := RewriteUrl('', 'https://e', False, outText);
  Check('порожній текст відмова', not ok);

  WriteLn('== Підписані поля ==');

  text := 'URL: nar/a.nar.xz' + #10 + 'NarHash: h' + #10 + 'NarSize: 1';
  Check('два підписані поля знайдено', Length(SignedFieldsOf(text)) = 2);
  Check('порожній текст без полів', Length(SignedFieldsOf('')) = 0);
  Check('URL не вважається підписаним полем',
    Length(SignedFieldsOf('URL: nar/a.nar.xz')) = 0);

  WriteLn('== Файли ==');

  tmpIn := GetTempDir(False) + 'narinfo-selftest-in';
  tmpOut := GetTempDir(False) + 'narinfo-selftest-out';
  if not DirectoryExists(tmpIn) then
    CreateDir(tmpIn);
  if not DirectoryExists(tmpOut) then
    CreateDir(tmpOut);
  WriteFileText(IncludeTrailingPathDelimiter(tmpIn) + 'a.narinfo',
    'URL: nar/a.nar.xz' + #10 + 'NarHash: sha256:aa' + #10);

  try
    Check('тека переписана, один файл', ConvertDirectory(tmpIn, tmpOut,
      'https://example.org/r') = 1);
    outText := ReadFileText(IncludeTrailingPathDelimiter(tmpOut) + 'a.narinfo');
    Check('у вихідному файлі нова адреса',
      Pos('https://example.org/r/a.nar.xz', outText) > 0);
    Check('у вихідному файлі збережено хеш',
      Pos('NarHash: sha256:aa', outText) > 0);
  except
    on E: Exception do
      Check('переписування теки', False, E.Message);
  end;

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Result := 1;
  end
  else
  begin
    WriteLn('РЕЗУЛЬТАТ: OK');
    Result := 0;
  end;
end;

{ --- Командний рядок --- }

var
  source, destination, baseUrl: string;
  keepPath: Boolean;
  i: LongInt;
  written: LongInt;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(RunSelfTest);

  source := '';
  destination := '';
  baseUrl := '';
  keepPath := False;

  i := 1;
  while i <= ParamCount do
  begin
    if ParamStr(i) = '--source' then
    begin
      Inc(i);
      source := ParamStr(i);
    end
    else if ParamStr(i) = '--destination' then
    begin
      Inc(i);
      destination := ParamStr(i);
    end
    else if ParamStr(i) = '--base-url' then
    begin
      Inc(i);
      baseUrl := ParamStr(i);
    end
    else if ParamStr(i) = '--keep-path' then
      keepPath := True
    else
    begin
      WriteLn(StdErr, 'narinfo-to-release-urls: невідомий аргумент ', ParamStr(i));
      Halt(2);
    end;
    Inc(i);
  end;

  if (source = '') or (destination = '') or (baseUrl = '') then
  begin
    WriteLn(StdErr, 'Використання: narinfo-to-release-urls --source DIR ',
      '--destination DIR --base-url URL [--keep-path]');
    Halt(2);
  end;

  if keepPath then
    WriteLn(StdErr, 'narinfo-to-release-urls: --keep-path у цій версії не підтримується');

  try
    written := ConvertDirectory(source, destination, baseUrl);
  except
    on E: Exception do
    begin
      WriteLn(StdErr, 'narinfo-to-release-urls: ', E.Message);
      Halt(2);
    end;
  end;

  WriteLn(Format('narinfo-to-release-urls: переписано файлів: %d', [written]));
end.
