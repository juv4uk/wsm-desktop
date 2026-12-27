{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Теми вигляду (#1444). Тема це тека, у якій є лише дані, без коду:

    theme.conf            обов'язковий; рядки `ключ=значення`, `#` коментар:
                            title=Назва для людини
                            desk.pattern=AA55AA55AA55AA55   візерунок 8x8 тла столу
    font.txt              літери у форматі ui/fonts/vyshneva.txt
    icons/<ім'я>.txt      значок 32x32 знаками '#', '.', пропуск; імена в ThemeIconNames

  Чого в темі немає, те береться з вбудованої "Вишні". Тема застосовується цілою або ніяк:
  за будь-якої помилки лишається вбудована, а причина в ThemeError.
}
unit vy_theme;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_frame, vy_icons;

const
  ThemeFileMax = 512 * 1024;   { більших файлів тема мати не може }
  ThemeIconNames: array[0..IconCount - 1] of string =
    ('commander', 'settings', 'tasks', 'seed', 'dashboard', 'installer', 'vyshnia');

var
  ThemeName: string = '';     { яку тему вибрано (зберігається); '' це вбудована "Вишня" }
  ThemeError: string = '';    { чому вибрана тема не діє; '' якщо все гаразд }
  ThemeTitle: string = 'Вишня';
  DeskPattern: TPattern;      { сіре тло столу }
  CalmPattern: TPattern;      { світле тло, з якого система починає }

{ Назва теки теми: без шляхів, не довша за 64 байти. }
function ThemeNameValid(const Name: string): Boolean;
{ Каталоги теми з окремого пакета у сховищі Bazar. }
function ThemeBazarDirs(const Root: string): string;
{ Де шукати теми: VY_THEMES, системні каталоги та встановлений пакет Вишневої. }
function ThemeDirs: string;
{ Вибирає тему за назвою й одразу застосовує. False: діє вбудована, причина в ThemeError;
  вибір (ThemeName) при цьому лишається, щоб виправлена тема запрацювала. }
function ThemeSelect(const Name: string): Boolean;
{ Застосовує теку теми; '' або опис помилки (тоді діє вбудована). }
function ThemeLoad(const Dir: string): string;
{ Повертає вбудований вигляд (вибір не змінює). }
procedure ThemeReset;

const
  CalmBuiltIn: TPattern = ($80, $00, $08, $00, $80, $00, $08, $00);

implementation

uses
  vy_os_types, vy_os{$IFDEF UNIX}, BaseUnix{$ENDIF}, vy_text, vy_fontparse;

type
  TIconRows = array[0..IconSize - 1] of string;

function ThemeNameValid(const Name: string): Boolean;
var
  I: LongInt;
begin
  Result := (Name <> '') and (Length(Name) <= 64) and (Name[1] <> '.');
  for I := 1 to Length(Name) do
    if Name[I] in [#0..#31, '/', '\', ':', '='] then
      Result := False;
end;

function ThemeBazarDirs(const Root: string): string;
{$IFNDEF WSM_KERNEL}
var
  Search: TOsSearchRec;
  SearchResult: TOsResult;
  Base, Candidate: string;
begin
  Result := '';
  if Root = '' then
    Exit;
  Base := OsIncludeTrailingPathDelimiter(Root);
  SearchResult := OsFindFirst(Base + 'vyshneva-theme-0.1.0-*', OS_FA_ANY, Search);
  if SearchResult <> osOk then
    Exit;
  repeat
    if ((Search.Attr and OS_FA_DIRECTORY) <> 0) and
       (Search.Name <> '.') and (Search.Name <> '..') then
    begin
      Candidate := OsIncludeTrailingPathDelimiter(Base + Search.Name) +
        'share' + OS_PATH_DELIM + 'vyshnia' + OS_PATH_DELIM + 'themes';
      if OsDirExists(Candidate) = osOk then
      begin
        if Result <> '' then
          Result := Result + PathSeparator;
        Result := Result + Candidate;
      end;
    end;
    SearchResult := OsFindNext(Search);
  until SearchResult <> osOk;
  OsFindClose(Search);
end;
{$ELSE}
begin
  Result := '';
end;
{$ENDIF}

function ThemeDirs: string;
var
  BazarRoot, PackageDirs: string;
begin
  Result := OsGetEnv('VY_THEMES');
  if Result <> '' then
    Exit;
  {$IFDEF WINDOWS}
  Result := '';
  {$ELSE}
  Result := '/var/lib/vyshnia/themes:/run/current-system/profile/share/vyshnia/themes';
  {$ENDIF}
  BazarRoot := OsGetEnv('BAZAR_ROOT');
  if BazarRoot = '' then
    BazarRoot := '/bazar';
  PackageDirs := ThemeBazarDirs(BazarRoot);
  if PackageDirs <> '' then
  begin
    if Result <> '' then
      Result := Result + PathSeparator;
    Result := Result + PackageDirs;
  end;
end;

procedure ThemeReset;
begin
  SetThemeFont(nil);
  IconThemeClear;
  DeskPattern := PatGray50;
  CalmPattern := CalmBuiltIn;
  ThemeTitle := 'Вишня';
end;

{ Лише звичайний файл розумного розміру: канал чи пристрій на місці файла підвісив би
  систему. }
function ReadThemeFile(const Path: string; out Text: string): string;
var
  F: TOsFile;
  R: TOsResult;
  {$IFDEF UNIX}
  St: Stat;
  {$ENDIF}
begin
  Result := '';
  Text := '';
  {$IFDEF UNIX}
  if (FpStat(Path, St) <> 0) or not FpS_ISREG(St.st_mode) then
    Exit(OsExtractFileName(Path) + ': не звичайний файл');
  {$ENDIF}
  { Без try..except: TOsFile повертає код, а не кидає. }
  OsFileInit(F);
  R := OsFileOpen(F, Path);
  if R <> osOk then
  begin
    OsFileClose(F);
    Exit(OsExtractFileName(Path) + ': ' + OsResultText(R));
  end;
  if F.Size > ThemeFileMax then
  begin
    OsFileClose(F);
    Exit(OsExtractFileName(Path) + ': файл завеликий');
  end;
  R := OsFileReadAll(F, Text);
  if R <> osOk then
  begin
    Text := '';
    Result := OsExtractFileName(Path) + ': ' + OsResultText(R);
  end;
  OsFileClose(F);
end;

function ParsePattern(const Hex: string; out P: TPattern): Boolean;
var
  I, V: LongInt;
begin
  P := PatGray50;
  if Length(Hex) <> 16 then
    Exit(False);
  for I := 1 to 16 do
    if not (Hex[I] in ['0'..'9', 'A'..'F', 'a'..'f']) then
      Exit(False);
  for I := 0 to 7 do
  begin
    V := OsStrToIntDef('$' + Copy(Hex, I * 2 + 1, 2), 0);
    P[I] := V;
  end;
  Result := True;
end;

function ParseConf(const Text: string; var Title: string; var Pattern: TPattern;
  var HasPattern: Boolean): string;
var
  L: TOsStringArray;
  I, E: LongInt;
  Line, Key, Value: string;
begin
  Result := '';
  L := OsSplitLines(Text);
  begin
    for I := 0 to High(L) do
    begin
      Line := OsTrim(L[I]);
      if (Line = '') or (Line[1] = '#') then
        Continue;
      E := Pos('=', Line);
      if E < 2 then
        Exit('theme.conf, рядок ' + OsIntToStr(I + 1) + ': очікується ключ=значення');
      Key := OsTrim(Copy(Line, 1, E - 1));
      Value := OsTrim(Copy(Line, E + 1, Length(Line)));
      if Key = 'title' then
        Title := Utf8SafeTruncate(Value, 64)
      else if Key = 'desk.pattern' then
      begin
        if not ParsePattern(Value, Pattern) then
          Exit('theme.conf: desk.pattern це 16 шістнадцяткових цифр');
        HasPattern := True;
      end;
      { невідомі ключі ігноруємо: новіша тема лишається придатною }
    end;
  end;
end;

{ Рівно IconSize рядків; обрізані редактором кінцеві пропуски доповнюються. }
function ParseIcon(const Name, Text: string; out Rows: TIconRows): string;
var
  L: TOsStringArray;
  R, C: LongInt;
  S: string;
begin
  Result := '';
  L := OsSplitLines(Text);
  begin
    if Length(L) <> IconSize then
      Exit(Name + ': потрібно ' + OsIntToStr(IconSize) + ' рядки');
    for R := 0 to IconSize - 1 do
    begin
      S := L[R];
      if Length(S) > IconSize then
        Exit(Name + ', рядок ' + OsIntToStr(R + 1) + ': довший за ' + OsIntToStr(IconSize));
      while Length(S) < IconSize do
        S := S + ' ';
      for C := 1 to IconSize do
        if not (S[C] in ['#', '.', ' ']) then
          Exit(Name + ', рядок ' + OsIntToStr(R + 1) + ': дозволено лише # . і пропуск');
      Rows[R] := S;
    end;
  end;
end;

function ThemeLoad(const Dir: string): string;
var
  Base, Text, Title, Path, FErr: string;
  Pattern: TPattern;
  Glyphs: TGlyphs;
  Icons: array[0..IconCount - 1] of TIconRows;
  Has: array[0..IconCount - 1] of Boolean;
  I: LongInt;
  HasPattern: Boolean;
begin
  ThemeReset;
  Base := OsIncludeTrailingPathDelimiter(Dir);
  if OsFileExists(Base + 'theme.conf') <> osOk then
    Exit('немає theme.conf у теці ' + Dir);
  Title := '';
  Pattern := PatGray50;
  HasPattern := False;
  Result := ReadThemeFile(Base + 'theme.conf', Text);
  if Result = '' then
    Result := ParseConf(Text, Title, Pattern, HasPattern);
  if Result <> '' then
    Exit;

  { спершу все прочитати й перевірити, і лише тоді застосовувати }
  SetLength(Glyphs, 0);
  if OsFileExists(Base + 'font.txt') = osOk then
  begin
    Result := ReadThemeFile(Base + 'font.txt', Text);
    if Result <> '' then
      Exit;
    { FontParse більше не кидає: помилку віддає в змінну. Це не
      зручніше - це єдиний спосіб, яким модуль може працювати в ядрі,
      де винятків немає. }
    Glyphs := FontParse(Text, FErr);
    if FErr <> '' then
      Exit('font.txt: ' + FErr);
  end;
  for I := 0 to IconCount - 1 do
  begin
    Path := Base + 'icons' + OS_PATH_DELIM + ThemeIconNames[I] + '.txt';
    Has[I] := OsFileExists(Path) = osOk;
    if not Has[I] then
      Continue;
    Result := ReadThemeFile(Path, Text);
    if Result = '' then
      Result := ParseIcon(ThemeIconNames[I] + '.txt', Text, Icons[I]);
    if Result <> '' then
      Exit;
  end;

  SetThemeFont(Glyphs);
  for I := 0 to IconCount - 1 do
    if Has[I] then
      IconThemeSet(I, Icons[I]);
  if HasPattern then
  begin
    DeskPattern := Pattern;
    CalmPattern := Pattern;
  end;
  if Title <> '' then
    ThemeTitle := Title;
end;

function ThemeSelect(const Name: string): Boolean;
var
  Rest, Dir: string;
  P: LongInt;
begin
  ThemeName := Name;
  ThemeError := '';
  ThemeReset;
  if Name = '' then
    Exit(True);
  if not ThemeNameValid(Name) then
  begin
    ThemeError := 'негодяща назва теми';
    Exit(False);
  end;
  Rest := ThemeDirs;
  while Rest <> '' do
  begin
    P := Pos(PathSeparator, Rest);
    if P = 0 then
      P := Length(Rest) + 1;
    Dir := Copy(Rest, 1, P - 1);
    Delete(Rest, 1, P);
    if (Dir <> '') and (OsDirExists(OsIncludeTrailingPathDelimiter(Dir) + Name) = osOk) then
    begin
      ThemeError := ThemeLoad(OsIncludeTrailingPathDelimiter(Dir) + Name);
      Exit(ThemeError = '');
    end;
  end;
  ThemeError := 'тему "' + Name + '" не знайдено';
  Result := False;
end;

initialization
  DeskPattern := PatGray50;
  CalmPattern := CalmBuiltIn;
end.
