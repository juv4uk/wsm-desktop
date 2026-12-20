{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Теми вигляду (#1444): вбудована не зм╕ню╓ н╕чого, тема м╕ня╓ лише те, що в н╕й ╓,
  зламана лиша╓ вбудовану й поясню╓ чому. }
program vy_theme_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, Classes, vy_frame, vy_text, vy_icons, vy_settings, vy_wm, vy_scene, vy_theme, vy_galaxy;

var
  Checks, Fails: LongInt;
  Root: string;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Fails);
    WriteLn('НЕ ПРОЙШЛО: ', Name);
  end;
end;

procedure Put(const Rel, Text: string);
var
  F: TFileStream;
  Path: string;
begin
  Path := Root + SetDirSeparators(Rel);
  ForceDirectories(ExtractFileDir(Path));
  F := TFileStream.Create(Path, fmCreate);
  try
    if Text <> '' then
      F.WriteBuffer(Text[1], Length(Text));
  finally
    F.Free;
  end;
end;

procedure Remove(const Dir: string);
var
  R: TSearchRec;
begin
  if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*', faAnyFile, R) = 0 then
  begin
    repeat
      if (R.Name = '.') or (R.Name = '..') then
        Continue;
      if (R.Attr and faDirectory) <> 0 then
        Remove(IncludeTrailingPathDelimiter(Dir) + R.Name)
      else
        DeleteFile(IncludeTrailingPathDelimiter(Dir) + R.Name);
    until FindNext(R) <> 0;
    FindClose(R);
  end;
  RemoveDir(Dir);
end;

{ Кадр з текстом ╕ вс╕ма значками: на ньому видно будь-яку зм╕ну шрифту чи значка. }
function Sample: string;
var
  F: TFrame;
  I, X, Y: LongInt;
begin
  FrameInit(F, 300, 80);
  DrawText(F, 0, 0, 'ABC абв', True);
  for I := 0 to IconCount - 1 do
    DrawIcon(F, I * 34, 20, I, False);
  SetLength(Result, F.Width * F.Height);
  for Y := 0 to F.Height - 1 do
    for X := 0 to F.Width - 1 do
      if FrameGetPhys(F, X, Y) then
        Result[Y * F.Width + X + 1] := '#'
      else
        Result[Y * F.Width + X + 1] := '.';
end;

function IconText(const Row: string): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 1 to IconSize do
    Result := Result + Row + LineEnding;
end;

var
  Built, Cur, Err, BazarDirs, PackageTheme: string;
  Wide, I: LongInt;
  Wm: TWm;
  F, G: TFrame;
  Prefs, Back: TPrefs;

procedure Broken(const Name, Why: string);
begin
  Err := ThemeLoad(Root + Name);
  Check(Err <> '', Why + ': помилка названа');
  Check(Sample = Built, Why + ': лиша╓ться вбудований вигляд');
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Fails := 0;
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-theme-' + IntToStr(GetProcessID) +
    PathDelim;
  Built := Sample;
  Wide := TextWidth('A');

  { тема з одним значком м╕ня╓ лише його }
  Put('one/theme.conf', 'title=Проба' + LineEnding);
  Put('one/icons/tasks.txt', IconText('##'));      { коротк╕ рядки доповнюються }
  Check(ThemeLoad(Root + 'one') = '', 'тема з одним значком чита╓ться');
  Check(ThemeTitle = 'Проба', 'назва з theme.conf');
  Cur := Sample;
  Check(Cur <> Built, 'значок зм╕нився');
  Check(Copy(Cur, 1, 300 * 20) = Copy(Built, 1, 300 * 20), 'текст не зм╕нився');
  ThemeReset;
  Check((Sample = Built) and (ThemeTitle = 'Вишня'), 'скидання поверта╓ Вишню');

  { Ресурси теми знаходяться всередин╕ окремого пакета в сховищ╕ Bazar. }
  Put('bazar/vyshneva-theme-0.1.0-abcdef0/share/vyshnia/themes/vyshneva/theme.conf',
    'title=Пакетна Вишнева' + LineEnding);
  Put('bazar/vyshneva-theme-0.1.0-abcdef0/share/vyshnia/themes/vyshneva/font.txt',
    'U+0041 A y=0' + LineEnding + '########' + LineEnding);
  Put('bazar/vyshneva-theme-0.1.0-abcdef0/share/vyshnia/themes/vyshneva/icons/tasks.txt',
    IconText('##'));
  BazarDirs := ThemeBazarDirs(Root + 'bazar');
  Check((BazarDirs <> '') and
    (Pos('vyshneva-theme-0.1.0-abcdef0', BazarDirs) > 0),
    'каталог теми знайдено за ID встановленого Bazar-пакета');
  PackageTheme := BazarDirs + PathDelim + 'vyshneva';
  Err := ThemeLoad(PackageTheme);
  Check(Err = '', 'тему з окремого Bazar-пакета прочитано: ' + Err);
  Check((ThemeTitle = 'Пакетна Вишнева') and (TextWidth('A') = 8),
    'пакет п╕д''╓днав назву та зовн╕шн╕й шрифт');
  Check(Sample <> Built, 'пакетний значок застосовано');
  ThemeReset;
  Check(Sample = Built, 'скидання прибира╓ пакетн╕ ресурси');

  { св╕й шрифт: л╕тера теми з перевагою, решта з Вишнево╖ }
  Put('font/theme.conf', '# лише шрифт' + LineEnding);
  Put('font/font.txt', 'U+0041 A y=0' + LineEnding + '########' + LineEnding);
  Err := ThemeLoad(Root + 'font');
  Check(Err = '', 'тема з╕ шрифтом чита╓ться: ' + Err);
  Check((TextWidth('A') = 8) and (TextWidth('B') = TextWidth('B')), 'ширина з теми');
  Check(HasGlyph(Ord('B')) and HasGlyph($0430), 'в╕дсутн╕ л╕тери з Вишнево╖');
  Check(Sample <> Built, 'текст намальовано новим шрифтом');
  FrameInitScaled(F, 20, 12, 2);
  DrawText(F, 0, 0, 'A', True);
  Check(FrameGet(F, 7, 0), 'великий масштаб бере л╕теру теми');
  ThemeReset;
  Check((TextWidth('A') = Wide) and (Sample = Built), 'шрифт повернувся');
  FrameInitScaled(G, 20, 12, 2);
  DrawText(G, 0, 0, 'A', True);
  Check(not FrameGet(G, 7, 0), 'кеш великих л╕тер скинуто разом з темою');

  { тло столу }
  FrameInit(F, 120, 80);
  FrameInit(G, 120, 80);
  WmInit(Wm, 120, 80);
  Wm.BgMode := 0;
  WmPaintAll(Wm, F);
  Put('pat/theme.conf', 'desk.pattern=FF00FF00FF00FF00' + LineEnding);
  Check(ThemeLoad(Root + 'pat') = '', 'тема з в╕зерунком чита╓ться');
  WmPaintAll(Wm, G);
  Check(FrameGet(G, 3, 40) and FrameGet(G, 4, 40) and not FrameGet(G, 3, 41) and
    (FrameGet(F, 3, 40) <> FrameGet(F, 4, 40)), 'тло столу з теми');
  Check(ThemeLoad(Root + 'pat') = '', 'тема з в╕зерунком ще раз');
  Wm.BgMode := bgCalm;
  WmPaintAll(Wm, G);
  Check(FrameGet(G, 3, 40) and not FrameGet(G, 3, 41), 'в╕зерунок теми й на св╕тлому тл╕');
  ThemeReset;
  WmPaintAll(Wm, G);
  Check(FrameGet(G, 0, 40) and not FrameGet(G, 1, 40) and not FrameGet(G, 0, 41),
    'типове св╕тле тло: р╕дк╕ крапки');

  { зламане: ц╕ла тема або н╕чого }
  Put('nofont/theme.conf', '');
  Put('nofont/font.txt', 'не шрифт' + LineEnding);
  Put('nofont/icons/tasks.txt', IconText('##'));
  Broken('nofont', 'поганий шрифт');
  Put('badicon/theme.conf', '');
  Put('badicon/icons/tasks.txt', 'xxx' + LineEnding);
  Broken('badicon', 'поганий значок');
  Put('badconf/theme.conf', 'см╕ття' + LineEnding);
  Broken('badconf', 'поганий theme.conf');
  Put('badpat/theme.conf', 'desk.pattern=12' + LineEnding);
  Broken('badpat', 'поганий в╕зерунок');
  Put('huge/theme.conf', '');
  Put('huge/font.txt', StringOfChar('#', ThemeFileMax + 1));
  Broken('huge', 'завеликий файл');
  Broken('nothing', 'нема╓ теки');

  { назви: жодних шлях╕в }
  Check(ThemeNameValid('Моя тема') and ThemeNameValid('dark-2'), 'звичайн╕ назви');
  Check(not ThemeNameValid('') and not ThemeNameValid('..') and not ThemeNameValid('a/b') and
    not ThemeNameValid('a\b') and not ThemeNameValid('.x') and
    not ThemeNameValid(StringOfChar('a', 65)), 'негодящ╕ назви');
  Check(not ThemeSelect('нема-тако╖') and (ThemeError <> '') and (ThemeName = 'нема-тако╖') and
    (Sample = Built), 'в╕дсутня тема: Вишня, виб╕р лиша╓ться');
  Check(ThemeSelect('') and (ThemeError = ''), 'вбудована за порожньою назвою');

  { виб╕р пережива╓ запис налаштувань }
  ThemeName := 'Моя тема';
  PrefsCollect(Prefs);
  Back := Prefs;
  Back.Theme := '';
  Check((SettingsParse(SettingsSerialize(Prefs), Back) = '') and (Back.Theme = 'Моя тема'),
    'theme.name збер╕га╓ться');
  Check((SettingsParse('theme.name=../etc', Back) = '') and (Back.Theme = ''),
    'негодяща назва в налаштуваннях це вбудована');
  ThemeName := '';

  Remove(ExcludeTrailingPathDelimiter(Root));
  if Fails = 0 then
    WriteLn('vy_theme: ус╕ ', Checks, ' перев╕рок пройшли')
  else
  begin
    WriteLn('vy_theme: не пройшло ', Fails, ' з ', Checks);
    Halt(1);
  end;
end.
