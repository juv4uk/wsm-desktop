{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Налаштування системи: читання, запис, формат (ADR 0018).

  Файл це стан служби Вишні: `/var/lib/vyshnia/settings.conf` (клас "Стан служб" у
  STATELESS-CONFIGURATION.md). Відкат покоління його не повертає; скинути налаштування означає
  видалити файл. Формат: рядки `ключ=значення`, `#` коментар, невідомі ключі ігноруються, щоб
  новіша система не ламала старіший файл. Запис атомарний: тимчасовий файл у тому ж каталозі,
  fsync, перейменування. Файл, який не вдалось прочитати, перед перезаписом копіюється в `.bad`.

  Цілісність: рядок `summed=1` обіцяє, що останнім стоїть `sum=` (FNV-1a попередніх рядків);
  файл без обіцянки (старіший) читається як був. Перед заміною справного файла його копія лягає
  в `.bak`, і її читають, коли основний пошкоджений. Відсутній основний файл копії не читає:
  видалення так само скидає налаштування.
}
unit vy_settings;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_screen, vy_events, vy_clock, vy_galaxy, vy_seed, vy_icons, vy_access, vy_easter, vy_theme, vy_dock, vy_fm, vy_idle;

const
  SettingsVersion = 1;

type
  { Усі налаштування системи одним записом: екран і клавіатура (номери вибору, не мілісекунди). }
  TPrefs = record
    Screen: TScreenCfg;
    KeyDelay, KeyRate: LongInt;
    MouseDouble, MouseSpeed: LongInt;
    MouseCaptured: LongInt;                              { 0 вільна, 1 захоплена }
    ClockFmt: LongInt;
    IdleMinutes: LongInt;                                { гасити екран після простою; 0 ніколи }
    ClockZone: LongInt;                                  { номер у ClockZoneNames; 0 = Київ }
    DockShow, DockInfo, DockLayout: LongInt;            { док: видимість, місце годинника, розкладка }
    DeskBg, DeskNeg, Seed: LongInt;
    Access: TAccessProfile;                              { доступ агента (MCP) }
    DeskIcons: LongInt;                                  { стиль значків: 0 плоскі, 1 змішаний }
    TrashMode, TrashMaxMB, TrashMaxItems: LongInt;       { Кошик: 0 вручну, 1 коли бракує місця, 2 за межами }
    EggFirst, EggSeen: LongInt;                          { РРРРММДД: перший запуск і сюрприз }
    Theme: string;                                       { назва теми; '' це вбудована }
    IconX, IconY: array[0..IconCount - 1] of LongInt;   { -1 = початкове місце }
  end;

{ Збирає поточні значення системи (ScreenCfg, RepDelaySel, RepRateSel) і навпаки. }
procedure PrefsCollect(var P: TPrefs);
procedure PrefsApply(const P: TPrefs);

{ Розбирає текст налаштувань у Cfg (значення, яких у тексті немає, лишаються). Повертає '' або
  опис першої помилки; при помилці Cfg не змінюється. }
function SettingsParse(const Text: string; var Cfg: TPrefs): string;
function SettingsSerialize(const Cfg: TPrefs): string;
{ Читає файл. Відсутній файл це не помилка (Cfg лишається). Порожній Path вимикає збереження. }
function SettingsLoad(const Path: string; var Cfg: TPrefs): string;
{ Записує атомарно; повертає '' або опис помилки. }
function SettingsSave(const Path: string; const Cfg: TPrefs): string;
{ Де лежить файл: змінна середовища VY_SETTINGS, інакше системний шлях (на Windows порожній). }
function SettingsDefaultPath: string;

implementation

uses
  SysUtils, Classes;

function SettingsDefaultPath: string;
begin
  SettingsDefaultPath := GetEnvironmentVariable('VY_SETTINGS');
  if SettingsDefaultPath <> '' then
    Exit;
  {$IFDEF WINDOWS}
  SettingsDefaultPath := '';
  {$ELSE}
  SettingsDefaultPath := '/var/lib/vyshnia/settings.conf';
  {$ENDIF}
end;

procedure PrefsCollect(var P: TPrefs);
var
  K: LongInt;
begin
  P.Screen := ScreenCfg;
  P.KeyDelay := RepDelaySel;
  P.KeyRate := RepRateSel;
  P.MouseDouble := DblSel;
  P.MouseSpeed := PtrSel;
  P.MouseCaptured := PtrCaptured;
  P.ClockFmt := vy_clock.ClockFmt;
  P.ClockZone := vy_clock.ClockZone;
  P.DockShow := vy_dock.DockShow;
  P.IdleMinutes := vy_idle.IdleMinutes;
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
  PtrCaptured := P.MouseCaptured;
  ClockApply(P.ClockFmt);
  ClockZoneApply(P.ClockZone);
  vy_idle.IdleMinutes := P.IdleMinutes;
  DockApply(P.DockShow, P.DockInfo, P.DockLayout);
  BgApply(P.DeskBg, P.DeskNeg = 1);
  SeedApply(P.Seed);
  IconStyleApply(P.DeskIcons);
  vy_fm.TrashModePref := P.TrashMode;
  vy_fm.TrashMaxMBPref := P.TrashMaxMB;
  vy_fm.TrashMaxItemsPref := P.TrashMaxItems;
  EggFirstRun := P.EggFirst;
  EggSeenDay := P.EggSeen;
  ThemeSelect(P.Theme);   { зламана тема лишає вбудовану, причина в ThemeError }
  vy_access.AgentProfile := P.Access;
  for K := 0 to IconCount - 1 do
  begin
    IconSavedX[K] := P.IconX[K];
    IconSavedY[K] := P.IconY[K];
  end;
end;

{ FNV-1a непорожніх рядків без пробілів по краях: кінці рядків її не міняють. }
{$push}{$Q-}{$R-}
function Digest(L: TStrings): string;
var
  I, J: LongInt;
  H: LongWord;
  Line: string;
begin
  H := 2166136261;
  for I := 0 to L.Count - 1 do
  begin
    Line := Trim(L[I]);
    if Line = '' then
      Continue;
    for J := 1 to Length(Line) do
      H := (H xor Ord(Line[J])) * 16777619;
    H := (H xor 10) * 16777619;
  end;
  Digest := IntToHex(H, 8);
end;
{$pop}

{ '' або чому тексту не можна вірити. }
function CheckSum(const Text: string): string;
var
  L: TStringList;
  Written: string;
begin
  CheckSum := '';
  L := TStringList.Create;
  L.Text := Text;
  while (L.Count > 0) and (Trim(L[L.Count - 1]) = '') do
    L.Delete(L.Count - 1);
  if (L.Count > 0) and (Copy(Trim(L[L.Count - 1]), 1, 4) = 'sum=') then
  begin
    Written := Copy(Trim(L[L.Count - 1]), 5, MaxInt);
    L.Delete(L.Count - 1);
    if Written <> Digest(L) then
      CheckSum := 'контрольна сума не збігається';
  end
  else if L.IndexOf('summed=1') >= 0 then
    CheckSum := 'файл обірваний: немає контрольної суми';
  L.Free;
end;

function SettingsSerialize(const Cfg: TPrefs): string;
var
  K: LongInt;
  L: TStringList;
begin
  SettingsSerialize := '# Вишня: налаштування системи. Скинути: видалити цей файл.' + LineEnding +
    'version=' + IntToStr(SettingsVersion) + LineEnding +
    'summed=1' + LineEnding +
    'screen.canvas=' + IntToStr(Cfg.Screen.Canvas) + LineEnding +
    'screen.scale=' + IntToStr(Cfg.Screen.ScaleSel) + LineEnding +
    'keyboard.delay=' + IntToStr(Cfg.KeyDelay) + LineEnding +
    'keyboard.rate=' + IntToStr(Cfg.KeyRate) + LineEnding +
    'mouse.double=' + IntToStr(Cfg.MouseDouble) + LineEnding +
    'mouse.speed=' + IntToStr(Cfg.MouseSpeed) + LineEnding +
    'mouse.captured=' + IntToStr(Cfg.MouseCaptured) + LineEnding +
    'clock.format=' + IntToStr(Cfg.ClockFmt) + LineEnding +
    'clock.zone=' + IntToStr(Cfg.ClockZone) + LineEnding +
    'screen.idle=' + IntToStr(Cfg.IdleMinutes) + LineEnding +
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
      SettingsSerialize := SettingsSerialize + 'icon.' + IntToStr(K) + '.x=' + IntToStr(Cfg.IconX[K]) + LineEnding +
        'icon.' + IntToStr(K) + '.y=' + IntToStr(Cfg.IconY[K]) + LineEnding;
  L := TStringList.Create;
  L.Text := SettingsSerialize;
  SettingsSerialize := SettingsSerialize + 'sum=' + Digest(L) + LineEnding;
  L.Free;
end;

function SettingsParse(const Text: string; var Cfg: TPrefs): string;
var
  L: TStringList;
  I, P, V, K, Err: LongInt;
  Line, Key, Value, AccErr: string;
  Tmp: TPrefs;
begin
  SettingsParse := CheckSum(Text);
  if SettingsParse <> '' then
    Exit;
  Tmp := Cfg;
  L := TStringList.Create;
  L.Text := Text;
  for I := 0 to L.Count - 1 do
  begin
    Line := Trim(L[I]);
    if (Line = '') or (Line[1] = '#') then
      Continue;
    P := Pos('=', Line);
    if P < 2 then
      begin
        L.Free;
        Exit('рядок ' + IntToStr(I + 1) + ': немає знака "="');
      end;
    Key := Trim(Copy(Line, 1, P - 1));
    Value := Trim(Copy(Line, P + 1, MaxInt));
    if Key = 'version' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 1) or (V > SettingsVersion) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': непідтримувана версія ' + Value);
        end;
    end
    else if Key = 'screen.canvas' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V >= CanvasCount) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': screen.canvas поза 0..' + IntToStr(CanvasCount - 1));
        end;
      Tmp.Screen.Canvas := V;
    end
    else if Key = 'screen.scale' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V > ScaleMax) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': screen.scale поза 0..' + IntToStr(ScaleMax));
        end;
      Tmp.Screen.ScaleSel := V;
    end
    else if Key = 'keyboard.delay' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V >= RepDelayCount) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': keyboard.delay поза 0..' + IntToStr(RepDelayCount - 1));
        end;
      Tmp.KeyDelay := V;
    end
    else if Key = 'keyboard.rate' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V >= RepRateCount) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': keyboard.rate поза 0..' + IntToStr(RepRateCount - 1));
        end;
      Tmp.KeyRate := V;
    end
    else if Key = 'mouse.double' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V >= DblCount) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': mouse.double поза 0..' + IntToStr(DblCount - 1));
        end;
      Tmp.MouseDouble := V;
    end
    else if Key = 'mouse.speed' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V >= PtrCount) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': mouse.speed поза 0..' + IntToStr(PtrCount - 1));
        end;
      Tmp.MouseSpeed := V;
    end
    else if Key = 'mouse.captured' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V > 1) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': mouse.captured поза 0..1');
        end;
      Tmp.MouseCaptured := V;
    end
    else if Key = 'clock.format' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V >= ClockFmtCount) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': clock.format поза 0..' + IntToStr(ClockFmtCount - 1));
        end;
      Tmp.ClockFmt := V;
    end
    else if Key = 'clock.zone' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V >= ClockZoneCount) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': clock.zone поза 0..' + IntToStr(ClockZoneCount - 1));
        end;
      Tmp.ClockZone := V;
    end
    else if Key = 'dock.show' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V >= DockShowCount) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': dock.show поза 0..' + IntToStr(DockShowCount - 1));
        end;
      Tmp.DockShow := V;
    end
    else if Key = 'dock.info' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V >= DockInfoCount) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': dock.info поза 0..' + IntToStr(DockInfoCount - 1));
        end;
      Tmp.DockInfo := V;
    end
    else if Key = 'trash.mode' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V > 2) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': trash.mode поза 0..2');
        end;
      Tmp.TrashMode := V;
    end
    else if Key = 'trash.max_mb' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V > 1000000) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': trash.max_mb поза 0..1000000');
        end;
      Tmp.TrashMaxMB := V;
    end
    else if Key = 'trash.max_items' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V > 100000) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': trash.max_items поза 0..100000');
        end;
      Tmp.TrashMaxItems := V;
    end
    else if Key = 'dock.layout' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V > 1) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': dock.layout поза 0..1');
        end;
      Tmp.DockLayout := V;
    end
    else if Key = 'desk.background' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V >= BgModeCount) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': desk.background поза 0..' + IntToStr(BgModeCount - 1));
        end;
      Tmp.DeskBg := V;
    end
    else if Key = 'desk.negative' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V > 1) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': desk.negative поза 0..1');
        end;
      Tmp.DeskNeg := V;
    end
    else if Key = 'screen.idle' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V > 1000) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': screen.idle поза 0..1000');
        end;
      Tmp.IdleMinutes := V;
    end
    else if Key = 'desk.icons' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V >= IconStyleCount) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': desk.icons поза 0..' + IntToStr(IconStyleCount - 1));
        end;
      Tmp.DeskIcons := V;
    end
    else if Key = 'seed.value' then
    begin
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': seed.value не число від 0');
        end;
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
      { пасхалки не варті відмови читати налаштування: погане значення це "ще не було" }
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
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': ' + Key + ': номер іконки поза 0..' + IntToStr(IconCount - 1));
        end;
      Val(Value, V, Err);
      if (Err <> 0) or (V < 0) or (V > 100000) then
        begin
          L.Free;
          Exit('рядок ' + IntToStr(I + 1) + ': ' + Key + ' поза 0..100000');
        end;
      if Key[Length(Key)] = 'x' then
        Tmp.IconX[K] := V
      else
        Tmp.IconY[K] := V;
    end;
    { невідомі ключі ігноруємо }
  end;
  { access.agent.*: суворо; хибний профіль відхиляє весь файл, а не мовчки дозволяє }
  if not AccessParse(Text, Tmp.Access, AccErr) then
    begin
      L.Free;
      Exit(AccErr);
    end;
  Cfg := Tmp;
  L.Free;
end;

function ReadAll(const Path: string; var Text: string): Boolean;
var
  S: TFileStream;
begin
  Text := '';
  ReadAll := False;
  if not FileExists(Path) then
    Exit;
  S := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  SetLength(Text, S.Size);
  if S.Size > 0 then
    S.ReadBuffer(Text[1], S.Size);
  ReadAll := True;
  S.Free;
end;

function SettingsLoad(const Path: string; var Cfg: TPrefs): string;
var
  Text: string;
begin
  if Path = '' then
    Exit('');
  if not ReadAll(Path, Text) then
    Exit('');
  SettingsLoad := SettingsParse(Text, Cfg);
  if SettingsLoad = '' then
    Exit;
  { запасна копія: якщо вона читається й розбирається, кажемо про це }
  if ReadAll(Path + '.bak', Text) and (SettingsParse(Text, Cfg) = '') then
    SettingsLoad := SettingsLoad + '; взято запасну копію';
end;

{ Тимчасовий файл, fsync, перейменування. }
function WriteAtomic(const Path, Data: string): string;
var
  Tmp: string;
  H: THandle;
  N: LongInt;
begin
  Tmp := Path + '.tmp';
  H := FileCreate(Tmp);
  if H = THandle(-1) then
    Exit('не вдалось створити ' + Tmp);
  N := FileWrite(H, Data[1], Length(Data));
  if N <> Length(Data) then
  begin
    FileClose(H);
    DeleteFile(Tmp);
    Exit('запис не завершено: ' + Tmp);
  end;
  FileFlush(H);          { fsync до перейменування }
  FileClose(H);
  {$IFDEF WINDOWS}
  DeleteFile(Path);      { Windows не підміняє наявний файл перейменуванням; лише для розробки }
  {$ENDIF}
  if not RenameFile(Tmp, Path) then
    Exit('не вдалось замінити ' + Path);
  WriteAtomic := '';
end;

function SettingsSave(const Path: string; const Cfg: TPrefs): string;
var
  Old: string;
  Probe: TPrefs;
begin
  if Path = '' then
    Exit('');
  ForceDirectories(ExtractFileDir(Path));
  if ReadAll(Path, Old) then
  begin
    Probe := Cfg;
    if SettingsParse(Old, Probe) = '' then
    begin
      SettingsSave := WriteAtomic(Path + '.bak', Old);
      if SettingsSave <> '' then
        Exit;
    end
    else
    begin
      { файл, який не розібрався, не губимо: копія в .bad перед заміною }
      DeleteFile(Path + '.bad');
      RenameFile(Path, Path + '.bad');
    end;
  end;
  SettingsSave := WriteAtomic(Path, SettingsSerialize(Cfg));
end;

end.
