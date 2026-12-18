{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Налаштування системи: читання, запис, формат (ADR 0018).

  Файл це стан служби Вишн╕: `/var/lib/vyshnia/settings.conf` (клас "Стан служб" у
  STATELESS-CONFIGURATION.md). В╕дкат покол╕ння його не поверта╓; скинути налаштування означа╓
  видалити файл. Формат: рядки `ключ=значення`, `#` коментар, нев╕дом╕ ключ╕ ╕гноруються, щоб
  нов╕ша система не ламала стар╕ший файл. Запис атомарний: тимчасовий файл у тому ж каталоз╕,
  fsync, перейменування. Файл, який не вдалось прочитати, перед перезаписом коп╕ю╓ться в `.bad`.
}
unit vy_settings;

{$mode objfpc}{$H+}

interface

uses
  vy_screen, vy_events, vy_clock, vy_galaxy, vy_seed, vy_icons, vy_access, vy_easter, vy_theme, vy_dock, vy_fm;

const
  SettingsVersion = 1;

type
  { Ус╕ налаштування системи одним записом: екран ╕ клав╕атура (номери вибору, не м╕л╕секунди). }
  TPrefs = record
    Screen: TScreenCfg;
    KeyDelay, KeyRate: LongInt;
    MouseDouble, MouseSpeed: LongInt;
    ClockFmt: LongInt;
    DockShow, DockInfo, DockLayout: LongInt;            { док: видим╕сть, м╕сце годинника, розкладка }
    DeskBg, DeskNeg, Seed: LongInt;
    Access: TAccessProfile;                              { доступ агента (MCP) }
    DeskIcons: LongInt;                                  { стиль значк╕в: 0 плоск╕, 1 зм╕шаний }
    TrashMode, TrashMaxMB, TrashMaxItems: LongInt;       { Кошик: 0 вручну, 1 коли браку╓ м╕сця, 2 за межами }
    EggFirst, EggSeen: LongInt;                          { РРРРММДД: перший запуск ╕ сюрприз }
    Theme: string;                                       { назва теми; '' це вбудована }
    IconX, IconY: array[0..IconCount - 1] of LongInt;   { -1 = початкове м╕сце }
  end;

{ Збира╓ поточн╕ значення системи (ScreenCfg, RepDelaySel, RepRateSel) ╕ навпаки. }
procedure PrefsCollect(out P: TPrefs);
procedure PrefsApply(const P: TPrefs);

{ Розбира╓ текст налаштувань у Cfg (значення, яких у текст╕ нема╓, лишаються). Поверта╓ '' або
  опис першо╖ помилки; при помилц╕ Cfg не зм╕ню╓ться. }
function SettingsParse(const Text: string; var Cfg: TPrefs): string;
function SettingsSerialize(const Cfg: TPrefs): string;
{ Чита╓ файл. В╕дсутн╕й файл це не помилка (Cfg лиша╓ться). Порожн╕й Path вимика╓ збереження. }
function SettingsLoad(const Path: string; var Cfg: TPrefs): string;
{ Запису╓ атомарно; поверта╓ '' або опис помилки. }
function SettingsSave(const Path: string; const Cfg: TPrefs): string;
{ Де лежить файл: зм╕нна середовища VY_SETTINGS, ╕накше системний шлях (на Windows порожн╕й). }
function SettingsDefaultPath: string;

implementation

uses
  SysUtils, Classes;

function SettingsDefaultPath: string;
begin
  Result := GetEnvironmentVariable('VY_SETTINGS');
  if Result <> '' then
    Exit;
  {$IFDEF WINDOWS}
  Result := '';
  {$ELSE}
  Result := '/var/lib/vyshnia/settings.conf';
  {$ENDIF}
end;

procedure PrefsCollect(out P: TPrefs);
var
  K: LongInt;
begin
  P.Screen := ScreenCfg;
  P.KeyDelay := RepDelaySel;
  P.KeyRate := RepRateSel;
  P.MouseDouble := DblSel;
  P.MouseSpeed := PtrSel;
  P.ClockFmt := vy_clock.ClockFmt;
  P.DockShow := vy_dock.DockShow;
  P.DockInfo := vy_dock.DockInfo;
  P.DockLayout := Ord(vy_dock.DockLayoutShow);
  P.DeskBg := vy_galaxy.BgMode;
  P.Seed := vy_seed.SeedValue;
  P.DeskIcons := IconStyle;
  P.TrashMode := vy_fm.TrashModePref;
  P.TrashMaxMB := vy_fm.TrashMaxMBPref;
  P.TrashMaxItems := vy_fm.TrashMaxItemsPref;
  P.EggFirst := EggFirstRun;
  P.EggSeen := EggSeenDay;
  P.Theme := ThemeName;
  P.Access := vy_access.AgentProfile;
  for K := 0 to IconCount - 1 do
  begin
    P.IconX[K] := IconSavedX[K];
    P.IconY[K] := IconSavedY[K];
  end;
  if vy_galaxy.BgNegative then
    P.DeskNeg := 1
  else
    P.DeskNeg := 0;
end;

procedure PrefsApply(const P: TPrefs);
var
  K: LongInt;
begin
  ScreenCfg := P.Screen;
  RepApply(P.KeyDelay, P.KeyRate);
  MouseApply(P.MouseDouble, P.MouseSpeed);
  ClockApply(P.ClockFmt);
  DockApply(P.DockShow, P.DockInfo, P.DockLayout);
  BgApply(P.DeskBg, P.DeskNeg = 1);
  SeedApply(P.Seed);
  IconStyleApply(P.DeskIcons);
  vy_fm.TrashModePref := P.TrashMode;
  vy_fm.TrashMaxMBPref := P.TrashMaxMB;
  vy_fm.TrashMaxItemsPref := P.TrashMaxItems;
  EggFirstRun := P.EggFirst;
  EggSeenDay := P.EggSeen;
  ThemeSelect(P.Theme);   { зламана тема лиша╓ вбудовану, причина в ThemeError }
  vy_access.AgentProfile := P.Access;
  for K := 0 to IconCount - 1 do
  begin
    IconSavedX[K] := P.IconX[K];
    IconSavedY[K] := P.IconY[K];
  end;
end;

function SettingsSerialize(const Cfg: TPrefs): string;
var
  K: LongInt;
begin
  Result := '# '#$F7#$C9#$DB#$CE#$D1': '#$CE#$C1#$CC#$C1#$DB#$D4#$D5#$D7#$C1#$CE#$CE#$D1' '#$D3#$C9#$D3#$D4#$C5#$CD#$C9'. '#$F3#$CB#$C9#$CE#$D5#$D4#$C9': '#$D7#$C9#$C4#$C1#$CC#$C9#$D4#$C9' '#$C3#$C5#$CA' '#$C6#$C1#$CA#$CC'.' + LineEnding +
    'version=' + IntToStr(SettingsVersion) + LineEnding +
    'screen.canvas=' + IntToStr(Cfg.Screen.Canvas) + LineEnding +
    'screen.scale=' + IntToStr(Cfg.Screen.ScaleSel) + LineEnding +
    'keyboard.delay=' + IntToStr(Cfg.KeyDelay) + LineEnding +
    'keyboard.rate=' + IntToStr(Cfg.KeyRate) + LineEnding +
    'mouse.double=' + IntToStr(Cfg.MouseDouble) + LineEnding +
    'mouse.speed=' + IntToStr(Cfg.MouseSpeed) + LineEnding +
    'clock.format=' + IntToStr(Cfg.ClockFmt) + LineEnding +
    'dock.show=' + IntToStr(Cfg.DockShow) + LineEnding +
    'dock.info=' + IntToStr(Cfg.DockInfo) + LineEnding +
    'dock.layout=' + IntToStr(Cfg.DockLayout) + LineEnding +
    'desk.background=' + IntToStr(Cfg.DeskBg) + LineEnding +
    'desk.negative=' + IntToStr(Cfg.DeskNeg) + LineEnding +
    'desk.icons=' + IntToStr(Cfg.DeskIcons) + LineEnding +
    'trash.mode=' + IntToStr(Cfg.TrashMode) + LineEnding +
    'trash.max_mb=' + IntToStr(Cfg.TrashMaxMB) + LineEnding +
    'trash.max_items=' + IntToStr(Cfg.TrashMaxItems) + LineEnding +
    'seed.value=' + IntToStr(Cfg.Seed) + LineEnding +
    'theme.name=' + Cfg.Theme + LineEnding +
    'easter.first=' + IntToStr(Cfg.EggFirst) + LineEnding +
    'easter.seen=' + IntToStr(Cfg.EggSeen) + LineEnding + AccessSerialize(Cfg.Access);
  for K := 0 to IconCount - 1 do
    if (Cfg.IconX[K] >= 0) and (Cfg.IconY[K] >= 0) then
      Result := Result + 'icon.' + IntToStr(K) + '.x=' + IntToStr(Cfg.IconX[K]) + LineEnding +
        'icon.' + IntToStr(K) + '.y=' + IntToStr(Cfg.IconY[K]) + LineEnding;
end;

function SettingsParse(const Text: string; var Cfg: TPrefs): string;
var
  L: TStringList;
  I, P, V, K, Err: LongInt;
  Line, Key, Value, AccErr: string;
  Tmp: TPrefs;
begin
  Result := '';
  Tmp := Cfg;
  L := TStringList.Create;
  try
    L.Text := Text;
    for I := 0 to L.Count - 1 do
    begin
      Line := Trim(L[I]);
      if (Line = '') or (Line[1] = '#') then
        Continue;
      P := Pos('=', Line);
      if P < 2 then
        Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': '#$CE#$C5#$CD#$C1#$A4' '#$DA#$CE#$C1#$CB#$C1' '#$22'='#$22);
      Key := Trim(Copy(Line, 1, P - 1));
      Value := Trim(Copy(Line, P + 1, MaxInt));
      if Key = 'version' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 1) or (V > SettingsVersion) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': '#$CE#$C5#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$D7#$C1#$CE#$C1' '#$D7#$C5#$D2#$D3#$A6#$D1' ' + Value);
      end
      else if Key = 'screen.canvas' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V >= CanvasCount) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': screen.canvas '#$D0#$CF#$DA#$C1' 0..' + IntToStr(CanvasCount - 1));
        Tmp.Screen.Canvas := V;
      end
      else if Key = 'screen.scale' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V > ScaleMax) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': screen.scale '#$D0#$CF#$DA#$C1' 0..' + IntToStr(ScaleMax));
        Tmp.Screen.ScaleSel := V;
      end
      else if Key = 'keyboard.delay' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V >= RepDelayCount) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': keyboard.delay '#$D0#$CF#$DA#$C1' 0..' + IntToStr(RepDelayCount - 1));
        Tmp.KeyDelay := V;
      end
      else if Key = 'keyboard.rate' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V >= RepRateCount) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': keyboard.rate '#$D0#$CF#$DA#$C1' 0..' + IntToStr(RepRateCount - 1));
        Tmp.KeyRate := V;
      end
      else if Key = 'mouse.double' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V >= DblCount) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': mouse.double '#$D0#$CF#$DA#$C1' 0..' + IntToStr(DblCount - 1));
        Tmp.MouseDouble := V;
      end
      else if Key = 'mouse.speed' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V >= PtrCount) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': mouse.speed '#$D0#$CF#$DA#$C1' 0..' + IntToStr(PtrCount - 1));
        Tmp.MouseSpeed := V;
      end
      else if Key = 'clock.format' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V >= ClockFmtCount) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': clock.format '#$D0#$CF#$DA#$C1' 0..' + IntToStr(ClockFmtCount - 1));
        Tmp.ClockFmt := V;
      end
      else if Key = 'dock.show' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V >= DockShowCount) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': dock.show '#$D0#$CF#$DA#$C1' 0..' + IntToStr(DockShowCount - 1));
        Tmp.DockShow := V;
      end
      else if Key = 'dock.info' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V >= DockInfoCount) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': dock.info '#$D0#$CF#$DA#$C1' 0..' + IntToStr(DockInfoCount - 1));
        Tmp.DockInfo := V;
      end
      else if Key = 'trash.mode' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V > 2) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': trash.mode '#$D0#$CF#$DA#$C1' 0..2');
        Tmp.TrashMode := V;
      end
      else if Key = 'trash.max_mb' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V > 1000000) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': trash.max_mb '#$D0#$CF#$DA#$C1' 0..1000000');
        Tmp.TrashMaxMB := V;
      end
      else if Key = 'trash.max_items' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V > 100000) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': trash.max_items '#$D0#$CF#$DA#$C1' 0..100000');
        Tmp.TrashMaxItems := V;
      end
      else if Key = 'dock.layout' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V > 1) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': dock.layout '#$D0#$CF#$DA#$C1' 0..1');
        Tmp.DockLayout := V;
      end
      else if Key = 'desk.background' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V >= BgModeCount) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': desk.background '#$D0#$CF#$DA#$C1' 0..' + IntToStr(BgModeCount - 1));
        Tmp.DeskBg := V;
      end
      else if Key = 'desk.negative' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V > 1) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': desk.negative '#$D0#$CF#$DA#$C1' 0..1');
        Tmp.DeskNeg := V;
      end
      else if Key = 'desk.icons' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V >= IconStyleCount) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': desk.icons '#$D0#$CF#$DA#$C1' 0..' + IntToStr(IconStyleCount - 1));
        Tmp.DeskIcons := V;
      end
      else if Key = 'seed.value' then
      begin
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': seed.value '#$CE#$C5' '#$DE#$C9#$D3#$CC#$CF' '#$D7#$A6#$C4' 0');
        Tmp.Seed := V;
      end
      else if Key = 'theme.name' then
      begin
        if ThemeNameValid(Value) then
          Tmp.Theme := Value
        else
          Tmp.Theme := '';
      end
      else if (Key = 'easter.first') or (Key = 'easter.seen') then
      begin
        { пасхалки не варт╕ в╕дмови читати налаштування: погане значення це "ще не було" }
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) then
          V := 0;
        if Key = 'easter.first' then Tmp.EggFirst := V else Tmp.EggSeen := V;
      end
      else if (Copy(Key, 1, 5) = 'icon.') and ((Copy(Key, Length(Key) - 1, 2) = '.x') or
              (Copy(Key, Length(Key) - 1, 2) = '.y')) then
      begin
        Val(Copy(Key, 6, Length(Key) - 7), K, Err);
        if (Err <> 0) or (K < 0) or (K >= IconCount) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': ' + Key + ': '#$CE#$CF#$CD#$C5#$D2' '#$A6#$CB#$CF#$CE#$CB#$C9' '#$D0#$CF#$DA#$C1' 0..' + IntToStr(IconCount - 1));
        Val(Value, V, Err);
        if (Err <> 0) or (V < 0) or (V > 100000) then
          Exit(#$D2#$D1#$C4#$CF#$CB' ' + IntToStr(I + 1) + ': ' + Key + ' '#$D0#$CF#$DA#$C1' 0..100000');
        if Key[Length(Key)] = 'x' then
          Tmp.IconX[K] := V
        else
          Tmp.IconY[K] := V;
      end;
      { нев╕дом╕ ключ╕ ╕гнору╓мо }
    end;
    { access.agent.*: суворо; хибний проф╕ль в╕дхиля╓ весь файл, а не мовчки дозволя╓ }
    if not AccessParse(Text, Tmp.Access, AccErr) then
      Exit(AccErr);
    Cfg := Tmp;
  finally
    L.Free;
  end;
end;

function ReadAll(const Path: string; out Text: string): Boolean;
var
  S: TFileStream;
begin
  Text := '';
  Result := False;
  if not FileExists(Path) then
    Exit;
  S := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Text, S.Size);
    if S.Size > 0 then
      S.ReadBuffer(Text[1], S.Size);
    Result := True;
  finally
    S.Free;
  end;
end;

function SettingsLoad(const Path: string; var Cfg: TPrefs): string;
var
  Text: string;
begin
  if Path = '' then
    Exit('');
  try
    if not ReadAll(Path, Text) then
      Exit('');
  except
    on E: Exception do
      Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D8' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9' ' + Path + ': ' + E.Message);
  end;
  Result := SettingsParse(Text, Cfg);
end;

function SettingsSave(const Path: string; const Cfg: TPrefs): string;
var
  Tmp, Old, Data: string;
  H: THandle;
  Probe: TPrefs;
  N: LongInt;
begin
  if Path = '' then
    Exit('');
  Data := SettingsSerialize(Cfg);
  try
    ForceDirectories(ExtractFileDir(Path));
    { файл, який не роз╕брався, не губимо: коп╕я в .bad перед зам╕ною }
    if ReadAll(Path, Old) then
    begin
      Probe := Cfg;
      if SettingsParse(Old, Probe) <> '' then
      begin
        DeleteFile(Path + '.bad');
        RenameFile(Path, Path + '.bad');
      end;
    end;
    Tmp := Path + '.tmp';
    H := FileCreate(Tmp);
    if H = THandle(-1) then
      Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D8' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' ' + Tmp);
    N := FileWrite(H, Data[1], Length(Data));
    if N <> Length(Data) then
    begin
      FileClose(H);
      DeleteFile(Tmp);
      Exit(#$DA#$C1#$D0#$C9#$D3' '#$CE#$C5' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CF': ' + Tmp);
    end;
    FileFlush(H);          { fsync до перейменування }
    FileClose(H);
    {$IFDEF WINDOWS}
    DeleteFile(Path);      { Windows не п╕дм╕ня╓ наявний файл перейменуванням; лише для розробки }
    {$ENDIF}
    if not RenameFile(Tmp, Path) then
      Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D8' '#$DA#$C1#$CD#$A6#$CE#$C9#$D4#$C9' ' + Path);
    Result := '';
  except
    on E: Exception do
      Result := #$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D8' '#$DA#$C1#$D0#$C9#$D3#$C1#$D4#$C9' ' + Path + ': ' + E.Message;
  end;
end;

end.
