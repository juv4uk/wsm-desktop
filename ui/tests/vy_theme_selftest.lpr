{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Теми вигляду (#1444): вбудована не зм╕ню╓ н╕чого, тема м╕ня╓ лише те, що в н╕й ╓,
  зламана лиша╓ вбудовану й поясню╓ чому. }
program vy_theme_selftest;

{$mode objfpc}{$H+}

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
    WriteLn(#$EE#$E5' '#$F0#$F2#$EF#$EA#$FB#$EC#$EF': ', Name);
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
  DrawText(F, 0, 0, 'ABC '#$C1#$C2#$D7'', True);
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
  Check(Err <> '', Why + ': '#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$CE#$C1#$DA#$D7#$C1#$CE#$C1'');
  Check(Sample = Built, Why + ': '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$C2#$D5#$C4#$CF#$D7#$C1#$CE#$C9#$CA' '#$D7#$C9#$C7#$CC#$D1#$C4'');
end;

begin
  Checks := 0;
  Fails := 0;
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-theme-' + IntToStr(GetProcessID) +
    PathDelim;
  Built := Sample;
  Wide := TextWidth('A');

  { тема з одним значком м╕ня╓ лише його }
  Put('one/theme.conf', 'title='#$F0#$D2#$CF#$C2#$C1'' + LineEnding);
  Put('one/icons/tasks.txt', IconText('##'));      { коротк╕ рядки доповнюються }
  Check(ThemeLoad(Root + 'one') = '', #$D4#$C5#$CD#$C1' '#$DA' '#$CF#$C4#$CE#$C9#$CD' '#$DA#$CE#$C1#$DE#$CB#$CF#$CD' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check(ThemeTitle = #$F0#$D2#$CF#$C2#$C1'', #$CE#$C1#$DA#$D7#$C1' '#$DA' theme.conf');
  Cur := Sample;
  Check(Cur <> Built, #$DA#$CE#$C1#$DE#$CF#$CB' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1'');
  Check(Copy(Cur, 1, 300 * 20) = Copy(Built, 1, 300 * 20), #$D4#$C5#$CB#$D3#$D4' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1'');
  ThemeReset;
  Check((Sample = Built) and (ThemeTitle = #$F7#$C9#$DB#$CE#$D1''), #$D3#$CB#$C9#$C4#$C1#$CE#$CE#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$F7#$C9#$DB#$CE#$C0'');

  { Ресурси теми знаходяться всередин╕ окремого пакета в сховищ╕ Bazar. }
  Put('bazar/vyshneva-theme-0.1.0-abcdef0/share/vyshnia/themes/vyshneva/theme.conf',
    'title='#$F0#$C1#$CB#$C5#$D4#$CE#$C1' '#$F7#$C9#$DB#$CE#$C5#$D7#$C1'' + LineEnding);
  Put('bazar/vyshneva-theme-0.1.0-abcdef0/share/vyshnia/themes/vyshneva/font.txt',
    'U+0041 A y=0' + LineEnding + '########' + LineEnding);
  Put('bazar/vyshneva-theme-0.1.0-abcdef0/share/vyshnia/themes/vyshneva/icons/tasks.txt',
    IconText('##'));
  BazarDirs := ThemeBazarDirs(Root + 'bazar');
  Check((BazarDirs <> '') and
    (Pos('vyshneva-theme-0.1.0-abcdef0', BazarDirs) > 0),
    #$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D4#$C5#$CD#$C9' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$DA#$C1' ID '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CF#$C7#$CF' Bazar-'#$D0#$C1#$CB#$C5#$D4#$C1'');
  PackageTheme := BazarDirs + PathDelim + 'vyshneva';
  Err := ThemeLoad(PackageTheme);
  Check(Err = '', #$D4#$C5#$CD#$D5' '#$DA' '#$CF#$CB#$D2#$C5#$CD#$CF#$C7#$CF' Bazar-'#$D0#$C1#$CB#$C5#$D4#$C1' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF': ' + Err);
  Check((ThemeTitle = #$F0#$C1#$CB#$C5#$D4#$CE#$C1' '#$F7#$C9#$DB#$CE#$C5#$D7#$C1'') and (TextWidth('A') = 8),
    #$D0#$C1#$CB#$C5#$D4' '#$D0#$A6#$C4''''#$A4#$C4#$CE#$C1#$D7' '#$CE#$C1#$DA#$D7#$D5' '#$D4#$C1' '#$DA#$CF#$D7#$CE#$A6#$DB#$CE#$A6#$CA' '#$DB#$D2#$C9#$C6#$D4'');
  Check(Sample <> Built, #$D0#$C1#$CB#$C5#$D4#$CE#$C9#$CA' '#$DA#$CE#$C1#$DE#$CF#$CB' '#$DA#$C1#$D3#$D4#$CF#$D3#$CF#$D7#$C1#$CE#$CF'');
  ThemeReset;
  Check(Sample = Built, #$D3#$CB#$C9#$C4#$C1#$CE#$CE#$D1' '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$D0#$C1#$CB#$C5#$D4#$CE#$A6' '#$D2#$C5#$D3#$D5#$D2#$D3#$C9'');

  { св╕й шрифт: л╕тера теми з перевагою, решта з Вишнево╖ }
  Put('font/theme.conf', '# '#$CC#$C9#$DB#$C5' '#$DB#$D2#$C9#$C6#$D4'' + LineEnding);
  Put('font/font.txt', 'U+0041 A y=0' + LineEnding + '########' + LineEnding);
  Err := ThemeLoad(Root + 'font');
  Check(Err = '', #$D4#$C5#$CD#$C1' '#$DA#$A6' '#$DB#$D2#$C9#$C6#$D4#$CF#$CD' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1': ' + Err);
  Check((TextWidth('A') = 8) and (TextWidth('B') = TextWidth('B')), #$DB#$C9#$D2#$C9#$CE#$C1' '#$DA' '#$D4#$C5#$CD#$C9'');
  Check(HasGlyph(Ord('B')) and HasGlyph($0430), #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6' '#$CC#$A6#$D4#$C5#$D2#$C9' '#$DA' '#$F7#$C9#$DB#$CE#$C5#$D7#$CF#$A7'');
  Check(Sample <> Built, #$D4#$C5#$CB#$D3#$D4' '#$CE#$C1#$CD#$C1#$CC#$D8#$CF#$D7#$C1#$CE#$CF' '#$CE#$CF#$D7#$C9#$CD' '#$DB#$D2#$C9#$C6#$D4#$CF#$CD'');
  FrameInitScaled(F, 20, 12, 2);
  DrawText(F, 0, 0, 'A', True);
  Check(FrameGet(F, 7, 0), #$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$C2#$C5#$D2#$C5' '#$CC#$A6#$D4#$C5#$D2#$D5' '#$D4#$C5#$CD#$C9'');
  ThemeReset;
  Check((TextWidth('A') = Wide) and (Sample = Built), #$DB#$D2#$C9#$C6#$D4' '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$D7#$D3#$D1'');
  FrameInitScaled(G, 20, 12, 2);
  DrawText(G, 0, 0, 'A', True);
  Check(not FrameGet(G, 7, 0), #$CB#$C5#$DB' '#$D7#$C5#$CC#$C9#$CB#$C9#$C8' '#$CC#$A6#$D4#$C5#$D2' '#$D3#$CB#$C9#$CE#$D5#$D4#$CF' '#$D2#$C1#$DA#$CF#$CD' '#$DA' '#$D4#$C5#$CD#$CF#$C0'');

  { тло столу }
  FrameInit(F, 120, 80);
  FrameInit(G, 120, 80);
  WmInit(Wm, 120, 80);
  Wm.BgMode := 0;
  WmPaintAll(Wm, F);
  Put('pat/theme.conf', 'desk.pattern=FF00FF00FF00FF00' + LineEnding);
  Check(ThemeLoad(Root + 'pat') = '', #$D4#$C5#$CD#$C1' '#$DA' '#$D7#$A6#$DA#$C5#$D2#$D5#$CE#$CB#$CF#$CD' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'');
  WmPaintAll(Wm, G);
  Check(FrameGet(G, 3, 40) and FrameGet(G, 4, 40) and not FrameGet(G, 3, 41) and
    (FrameGet(F, 3, 40) <> FrameGet(F, 4, 40)), #$D4#$CC#$CF' '#$D3#$D4#$CF#$CC#$D5' '#$DA' '#$D4#$C5#$CD#$C9'');
  Check(ThemeLoad(Root + 'pat') = '', #$D4#$C5#$CD#$C1' '#$DA' '#$D7#$A6#$DA#$C5#$D2#$D5#$CE#$CB#$CF#$CD' '#$DD#$C5' '#$D2#$C1#$DA'');
  Wm.BgMode := bgCalm;
  WmPaintAll(Wm, G);
  Check(FrameGet(G, 3, 40) and not FrameGet(G, 3, 41), #$D7#$A6#$DA#$C5#$D2#$D5#$CE#$CF#$CB' '#$D4#$C5#$CD#$C9' '#$CA' '#$CE#$C1' '#$D3#$D7#$A6#$D4#$CC#$CF#$CD#$D5' '#$D4#$CC#$A6'');
  ThemeReset;
  WmPaintAll(Wm, G);
  Check(FrameGet(G, 0, 40) and not FrameGet(G, 1, 40) and not FrameGet(G, 0, 41),
    #$D4#$C9#$D0#$CF#$D7#$C5' '#$D3#$D7#$A6#$D4#$CC#$C5' '#$D4#$CC#$CF': '#$D2#$A6#$C4#$CB#$A6' '#$CB#$D2#$C1#$D0#$CB#$C9'');

  { зламане: ц╕ла тема або н╕чого }
  Put('nofont/theme.conf', '');
  Put('nofont/font.txt', #$CE#$C5' '#$DB#$D2#$C9#$C6#$D4'' + LineEnding);
  Put('nofont/icons/tasks.txt', IconText('##'));
  Broken('nofont', #$D0#$CF#$C7#$C1#$CE#$C9#$CA' '#$DB#$D2#$C9#$C6#$D4'');
  Put('badicon/theme.conf', '');
  Put('badicon/icons/tasks.txt', 'xxx' + LineEnding);
  Broken('badicon', #$D0#$CF#$C7#$C1#$CE#$C9#$CA' '#$DA#$CE#$C1#$DE#$CF#$CB'');
  Put('badconf/theme.conf', #$D3#$CD#$A6#$D4#$D4#$D1'' + LineEnding);
  Broken('badconf', #$D0#$CF#$C7#$C1#$CE#$C9#$CA' theme.conf');
  Put('badpat/theme.conf', 'desk.pattern=12' + LineEnding);
  Broken('badpat', #$D0#$CF#$C7#$C1#$CE#$C9#$CA' '#$D7#$A6#$DA#$C5#$D2#$D5#$CE#$CF#$CB'');
  Put('huge/theme.conf', '');
  Put('huge/font.txt', StringOfChar('#', ThemeFileMax + 1));
  Broken('huge', #$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$C6#$C1#$CA#$CC'');
  Broken('nothing', #$CE#$C5#$CD#$C1#$A4' '#$D4#$C5#$CB#$C9'');

  { назви: жодних шлях╕в }
  Check(ThemeNameValid(#$ED#$CF#$D1' '#$D4#$C5#$CD#$C1'') and ThemeNameValid('dark-2'), #$DA#$D7#$C9#$DE#$C1#$CA#$CE#$A6' '#$CE#$C1#$DA#$D7#$C9'');
  Check(not ThemeNameValid('') and not ThemeNameValid('..') and not ThemeNameValid('a/b') and
    not ThemeNameValid('a\b') and not ThemeNameValid('.x') and
    not ThemeNameValid(StringOfChar('a', 65)), #$CE#$C5#$C7#$CF#$C4#$D1#$DD#$A6' '#$CE#$C1#$DA#$D7#$C9'');
  Check(not ThemeSelect(#$CE#$C5#$CD#$C1'-'#$D4#$C1#$CB#$CF#$A7'') and (ThemeError <> '') and (ThemeName = #$CE#$C5#$CD#$C1'-'#$D4#$C1#$CB#$CF#$A7'') and
    (Sample = Built), #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$D1' '#$D4#$C5#$CD#$C1': '#$F7#$C9#$DB#$CE#$D1', '#$D7#$C9#$C2#$A6#$D2' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check(ThemeSelect('') and (ThemeError = ''), #$D7#$C2#$D5#$C4#$CF#$D7#$C1#$CE#$C1' '#$DA#$C1' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C0' '#$CE#$C1#$DA#$D7#$CF#$C0'');

  { виб╕р пережива╓ запис налаштувань }
  ThemeName := #$ED#$CF#$D1' '#$D4#$C5#$CD#$C1'';
  PrefsCollect(Prefs);
  Back := Prefs;
  Back.Theme := '';
  Check((SettingsParse(SettingsSerialize(Prefs), Back) = '') and (Back.Theme = #$ED#$CF#$D1' '#$D4#$C5#$CD#$C1''),
    'theme.name '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'');
  Check((SettingsParse('theme.name=../etc', Back) = '') and (Back.Theme = ''),
    #$CE#$C5#$C7#$CF#$C4#$D1#$DD#$C1' '#$CE#$C1#$DA#$D7#$C1' '#$D7' '#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1#$C8' '#$C3#$C5' '#$D7#$C2#$D5#$C4#$CF#$D7#$C1#$CE#$C1'');
  ThemeName := '';

  Remove(ExcludeTrailingPathDelimiter(Root));
  if Fails = 0 then
    WriteLn('vy_theme: '#$D5#$D3#$A6' ', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB' '#$D0#$D2#$CF#$CA#$DB#$CC#$C9'')
  else
  begin
    WriteLn('vy_theme: '#$CE#$C5' '#$D0#$D2#$CF#$CA#$DB#$CC#$CF' ', Fails, ' '#$DA' ', Checks);
    Halt(1);
  end;
end.
