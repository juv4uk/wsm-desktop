{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Теми вигляду (#1444). Тема це тека, у як╕й ╓ лише дан╕, без коду:

    theme.conf            обов'язковий; рядки `ключ=значення`, `#` коментар:
                            title=Назва для людини
                            desk.pattern=AA55AA55AA55AA55   в╕зерунок 8x8 тла столу
    font.txt              л╕тери у формат╕ ui/fonts/vyshneva.txt
    icons/<╕м'я>.txt      значок 32x32 знаками '#', '.', пропуск; ╕мена в ThemeIconNames

  Чого в тем╕ нема╓, те береться з вбудовано╖ "Вишн╕". Тема застосову╓ться ц╕лою або н╕як:
  за будь-яко╖ помилки лиша╓ться вбудована, а причина в ThemeError.
}
unit vy_theme;

{$mode objfpc}{$H+}

interface

uses
  vy_frame, vy_icons;

const
  ThemeFileMax = 512 * 1024;   { б╕льших файл╕в тема мати не може }
  ThemeIconNames: array[0..IconCount - 1] of string =
    ('commander', 'settings', 'tasks', 'seed', 'dashboard', 'installer', 'vyshnia');

var
  ThemeName: string = '';     { яку тему вибрано (збер╕га╓ться); '' це вбудована "Вишня" }
  ThemeError: string = '';    { чому вибрана тема не д╕╓; '' якщо все гаразд }
  ThemeTitle: string = #$F7#$C9#$DB#$CE#$D1'';
  DeskPattern: TPattern;      { с╕ре тло столу }
  CalmPattern: TPattern;      { св╕тле тло, з якого система почина╓ }

{ Назва теки теми: без шлях╕в, не довша за 64 байти. }
function ThemeNameValid(const Name: string): Boolean;
{ Каталоги теми з окремого пакета у сховищ╕ Bazar. }
function ThemeBazarDirs(const Root: string): string;
{ Де шукати теми: VY_THEMES, системн╕ каталоги та встановлений пакет Вишнево╖. }
function ThemeDirs: string;
{ Вибира╓ тему за назвою й одразу застосову╓. False: д╕╓ вбудована, причина в ThemeError;
  виб╕р (ThemeName) при цьому лиша╓ться, щоб виправлена тема запрацювала. }
function ThemeSelect(const Name: string): Boolean;
{ Застосову╓ теку теми; '' або опис помилки (тод╕ д╕╓ вбудована). }
function ThemeLoad(const Dir: string): string;
{ Поверта╓ вбудований вигляд (виб╕р не зм╕ню╓). }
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
  ThemeTitle := #$F7#$C9#$DB#$CE#$D1'';
end;

{ Лише звичайний файл розумного розм╕ру: канал чи пристр╕й на м╕сц╕ файла п╕дв╕сив би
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
    Exit(OsExtractFileName(Path) + ': '#$CE#$C5' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC'');
  {$ENDIF}
  { Без try..except: TOsFile поверта╓ код, а не кида╓. }
  try
    OsFileInit(F);
    R := OsFileOpen(F, Path);
    if R <> osOk then
      Exit(OsExtractFileName(Path) + ': ' + OsResultText(R));
    if F.Size > ThemeFileMax then
      Exit(OsExtractFileName(Path) + ': '#$C6#$C1#$CA#$CC' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C9#$CA'');
    R := OsFileReadAll(F, Text);
    if R <> osOk then
    begin
      Text := '';
      Result := OsExtractFileName(Path) + ': ' + OsResultText(R);
    end;
  finally
    OsFileClose(F);
  end;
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
        Exit('theme.conf, '#$D2#$D1#$C4#$CF#$CB' ' + OsIntToStr(I + 1) + ': '#$CF#$DE#$A6#$CB#$D5#$A4#$D4#$D8#$D3#$D1' '#$CB#$CC#$C0#$DE'='#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'');
      Key := OsTrim(Copy(Line, 1, E - 1));
      Value := OsTrim(Copy(Line, E + 1, Length(Line)));
      if Key = 'title' then
        Title := Utf8SafeTruncate(Value, 64)
      else if Key = 'desk.pattern' then
      begin
        if not ParsePattern(Value, Pattern) then
          Exit('theme.conf: desk.pattern '#$C3#$C5' 16 '#$DB#$A6#$D3#$D4#$CE#$C1#$C4#$C3#$D1#$D4#$CB#$CF#$D7#$C9#$C8' '#$C3#$C9#$C6#$D2'');
        HasPattern := True;
      end;
      { нев╕дом╕ ключ╕ ╕гнору╓мо: нов╕ша тема лиша╓ться придатною }
    end;
  end;
end;

{ Р╕вно IconSize рядк╕в; обр╕зан╕ редактором к╕нцев╕ пропуски доповнюються. }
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
      Exit(Name + ': '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$CF' ' + OsIntToStr(IconSize) + ' '#$D2#$D1#$C4#$CB#$C9'');
    for R := 0 to IconSize - 1 do
    begin
      S := L[R];
      if Length(S) > IconSize then
        Exit(Name + ', '#$D2#$D1#$C4#$CF#$CB' ' + OsIntToStr(R + 1) + ': '#$C4#$CF#$D7#$DB#$C9#$CA' '#$DA#$C1' ' + OsIntToStr(IconSize));
      while Length(S) < IconSize do
        S := S + ' ';
      for C := 1 to IconSize do
        if not (S[C] in ['#', '.', ' ']) then
          Exit(Name + ', '#$D2#$D1#$C4#$CF#$CB' ' + OsIntToStr(R + 1) + ': '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF' '#$CC#$C9#$DB#$C5' # . '#$A6' '#$D0#$D2#$CF#$D0#$D5#$D3#$CB'');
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
    Exit(#$CE#$C5#$CD#$C1#$A4' theme.conf '#$D5' '#$D4#$C5#$C3#$A6' ' + Dir);
  Title := '';
  Pattern := PatGray50;
  HasPattern := False;
  Result := ReadThemeFile(Base + 'theme.conf', Text);
  if Result = '' then
    Result := ParseConf(Text, Title, Pattern, HasPattern);
  if Result <> '' then
    Exit;

  { спершу все прочитати й перев╕рити, ╕ лише тод╕ застосовувати }
  SetLength(Glyphs, 0);
  if OsFileExists(Base + 'font.txt') = osOk then
  begin
    Result := ReadThemeFile(Base + 'font.txt', Text);
    if Result <> '' then
      Exit;
    { FontParse б╕льше не кида╓: помилку в╕дда╓ в зм╕нну. Це не
      зручн╕ше - це ╓диний спос╕б, яким модуль може працювати в ядр╕,
      де винятк╕в нема╓. }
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
    ThemeError := #$CE#$C5#$C7#$CF#$C4#$D1#$DD#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$D4#$C5#$CD#$C9'';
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
  ThemeError := #$D4#$C5#$CD#$D5' "' + Name + '" '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF'';
  Result := False;
end;

initialization
  DeskPattern := PatGray50;
  CalmPattern := CalmBuiltIn;
end.
