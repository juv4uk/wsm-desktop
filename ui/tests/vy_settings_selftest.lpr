{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка налаштувань: текстовий контракт, PrefsApply/PrefsCollect і
  файловий SettingsSave/SettingsLoad на одноразовому тимчасовому файлі.
  Системний шлях налаштувань і блокові пристрої не відкриваються.
}
program vy_settings_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, Classes, vy_settings, vy_access;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
    if Detail <> '' then
      WriteLn('        ', Detail);
  end;
end;

procedure InitPrefs(out P: TPrefs);
var
  I: LongInt;
begin
  FillChar(P, SizeOf(P), 0);
  AccessFull(P.Access);            { як у системі: типово агентові дозволено все }
  for I := Low(P.IconX) to High(P.IconX) do
  begin
    P.IconX[I] := -1;
    P.IconY[I] := -1;
  end;
end;

function SamePrefs(const A, B: TPrefs): Boolean;
var
  I: LongInt;
  R: TAgentRight;
begin
  Result := False;
  if (A.Screen.Canvas <> B.Screen.Canvas) or
     (A.Screen.ScaleSel <> B.Screen.ScaleSel) or
     (A.KeyDelay <> B.KeyDelay) or
     (A.KeyRate <> B.KeyRate) or
     (A.MouseDouble <> B.MouseDouble) or
     (A.MouseSpeed <> B.MouseSpeed) or
     (A.ClockFmt <> B.ClockFmt) or
     (A.DockShow <> B.DockShow) or
     (A.DockInfo <> B.DockInfo) or
     (A.DockLayout <> B.DockLayout) or
     (A.DeskBg <> B.DeskBg) or
     (A.DeskNeg <> B.DeskNeg) or
     (A.DeskIcons <> B.DeskIcons) or
     (A.Seed <> B.Seed) or
     (A.TrashMode <> B.TrashMode) or
     (A.TrashMaxMB <> B.TrashMaxMB) or
     (A.TrashMaxItems <> B.TrashMaxItems) or
     (A.EggFirst <> B.EggFirst) or
     (A.EggSeen <> B.EggSeen) or
     (A.Theme <> B.Theme) then
    Exit;
  for R := Low(TAgentRight) to High(TAgentRight) do
    if A.Access.Level[R] <> B.Access.Level[R] then
      Exit;
  for I := Low(A.IconX) to High(A.IconX) do
    if (A.IconX[I] <> B.IconX[I]) or (A.IconY[I] <> B.IconY[I]) then
      Exit;
  Result := True;
end;

procedure CheckRejected(const Name, Input: string; var Cfg: TPrefs);
var
  Before: TPrefs;
  ErrorText: string;
begin
  Before := Cfg;
  ErrorText := SettingsParse(Input, Cfg);
  Check(Name + ': помилка повернута', ErrorText <> '', ErrorText);
  Check(Name + ': початкові значення збережені', SamePrefs(Cfg, Before));
end;

procedure CheckAccepted(const Name, Input: string; var Cfg: TPrefs);
var
  ErrorText: string;
begin
  ErrorText := SettingsParse(Input, Cfg);
  Check(Name, ErrorText = '', ErrorText);
end;

procedure CheckFileStore(const Cfg: TPrefs);
var
  Path, ErrorText: string;
  Decoded, Before: TPrefs;
  S: TFileStream;
  BadData: RawByteString;
begin
  Path := GetTempFileName(GetTempDir(True), 'wsm-settings-');
  Check('тимчасовий шлях для SettingsSave отримано', Path <> '');
  if Path = '' then
    Exit;
  try
    ErrorText := SettingsSave(Path, Cfg);
    Check('SettingsSave записує тимчасовий файл', ErrorText = '', ErrorText);

    InitPrefs(Decoded);
    ErrorText := SettingsLoad(Path, Decoded);
    Check('SettingsLoad читає тимчасовий файл', ErrorText = '', ErrorText);
    Check('файловий round-trip зберігає всі поля TPrefs',
      SamePrefs(Cfg, Decoded));

    BadData := 'version=invalid' + LineEnding +
      'screen.canvas=99' + LineEnding;
    S := TFileStream.Create(Path, fmCreate);
    try
      if Length(BadData) > 0 then
        S.WriteBuffer(BadData[1], Length(BadData));
    finally
      S.Free;
    end;

    Before := Decoded;
    ErrorText := SettingsLoad(Path, Decoded);
    Check('пошкоджений файл повертає помилку', ErrorText <> '', ErrorText);
    Check('помилковий файл не змінює активні параметри',
      SamePrefs(Decoded, Before));

    ErrorText := SettingsSave(Path, Cfg);
    Check('SettingsSave замінює пошкоджений файл', ErrorText = '', ErrorText);
    Check('пошкоджений запис збережено у .bad', FileExists(Path + '.bad'));

    InitPrefs(Decoded);
    ErrorText := SettingsLoad(Path, Decoded);
    Check('відновлений файл читається', ErrorText = '', ErrorText);
    Check('відновлений файл зберігає всі поля TPrefs',
      SamePrefs(Cfg, Decoded));
  finally
    DeleteFile(Path + '.tmp');
    DeleteFile(Path + '.bad');
    DeleteFile(Path);
  end;
end;


{ Контрольна сума й запасна копія: пошкоджений файл не губить налаштувань. }
procedure CheckBackup;
var
  Dir, P, Text, E: string;
  A, B, D: TPrefs;
  L: TStringList;

  procedure Put(const S: string);
  var
    F: TFileStream;
  begin
    F := TFileStream.Create(P, fmCreate);
    try
      F.WriteBuffer(S[1], Length(S));
    finally
      F.Free;
    end;
  end;

begin
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'vy_bak_' + IntToStr(GetProcessID);
  P := Dir + PathDelim + 'settings.conf';
  InitPrefs(A); A.MouseSpeed := 1;
  InitPrefs(B); B.MouseSpeed := 2;
  Text := SettingsSerialize(A);
  InitPrefs(D);
  Check('сума: записаний текст читається', SettingsParse(Text, D) = '');
  InitPrefs(D);
  Check('сума: змінений байт відхиляє файл',
        SettingsParse(StringReplace(Text, 'mouse.speed=1', 'mouse.speed=0', []), D) <> '');
  Check('сума: обрізаний файл відхилено',
        SettingsParse(Copy(Text, 1, Pos('keyboard.', Text) - 1), D) <> '');
  L := TStringList.Create;
  try
    L.Text := Text;
    L.LineBreak := #13#10;
    Check('сума: інші кінці рядків не псують', SettingsParse(L.Text, D) = '');
  finally
    L.Free;
  end;
  Check('копія: два записи', (SettingsSave(P, A) = '') and (SettingsSave(P, B) = '') and FileExists(P + '.bak'));
  Put(Copy(SettingsSerialize(B), 1, 120));
  InitPrefs(D);
  E := SettingsLoad(P, D);
  Check('копія: пошкоджений файл читається з .bak і про це сказано', (E <> '') and (D.MouseSpeed = 1), E);
  InitPrefs(D);
  Check('копія: перезапис пошкодженого не псує .bak',
        (SettingsSave(P, B) = '') and (SettingsLoad(P + '.bak', D) = '') and (D.MouseSpeed = 1));
  DeleteFile(P);
  InitPrefs(D); D.MouseSpeed := 3;
  Check('копія: видалений файл скидає налаштування, .bak не читається',
        (SettingsLoad(P, D) = '') and (D.MouseSpeed = 3));
  DeleteFile(P + '.bak'); DeleteFile(P + '.bad');
  RemoveDir(Dir);
end;

var
  Cfg, Decoded: TPrefs;
  Input, Serialized, ErrorText: string;
  Before: TPrefs;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  InitPrefs(Cfg);

  WriteLn('== Нижні межі ==');
  Input :=
    '# коментар' + LineEnding +
    'version=1' + LineEnding +
    'screen.canvas=0' + LineEnding +
    'screen.scale=0' + LineEnding +
    'keyboard.delay=0' + LineEnding +
    'keyboard.rate=0' + LineEnding +
    'mouse.double=0' + LineEnding +
    'mouse.speed=0' + LineEnding +
    'clock.format=0' + LineEnding +
    'dock.show=0' + LineEnding +
    'dock.info=0' + LineEnding +
    'dock.layout=0' + LineEnding +
    'desk.background=0' + LineEnding +
    'desk.negative=0' + LineEnding +
    'seed.value=0' + LineEnding +
    'icon.0.x=0' + LineEnding +
    'icon.0.y=0' + LineEnding;
  CheckAccepted('нульові допустимі значення приймаються', Input, Cfg);
  Check('мінімальний розмір полотна', Cfg.Screen.Canvas = 0);
  Check('автоматичний масштаб', Cfg.Screen.ScaleSel = 0);
  Check('нульове зерно', Cfg.Seed = 0);
  Check('нульові координати іконки', (Cfg.IconX[0] = 0) and (Cfg.IconY[0] = 0));

  WriteLn('== Верхні межі ==');
  Input :=
    'version=1' + LineEnding +
    'screen.canvas=2' + LineEnding +
    'screen.scale=4' + LineEnding +
    'keyboard.delay=3' + LineEnding +
    'keyboard.rate=2' + LineEnding +
    'mouse.double=3' + LineEnding +
    'mouse.speed=3' + LineEnding +
    'clock.format=2' + LineEnding +
    'clock.zone=9' + LineEnding +
    'mouse.captured=1' + LineEnding +
    'dock.show=1' + LineEnding +
    'dock.info=1' + LineEnding +
    'dock.layout=1' + LineEnding +
    'desk.background=1' + LineEnding +
    'desk.negative=1' + LineEnding +
    'desk.icons=1' + LineEnding +
    'seed.value=2147483647' + LineEnding +
    'icon.6.x=100000' + LineEnding +
    'icon.6.y=100000' + LineEnding;
  CheckAccepted('максимальні допустимі значення приймаються', Input, Cfg);
  Check('останній розмір полотна', Cfg.Screen.Canvas = 2);
  Check('найбільший масштаб', Cfg.Screen.ScaleSel = 4);
  Check('видимість дока приймає верхню межу', Cfg.DockShow = 1);
  Check('розташування годинника приймає верхню межу', Cfg.DockInfo = 1);
  Check('розкладка дока приймає верхню межу', Cfg.DockLayout = 1);
  Check('найбільше зерно', Cfg.Seed = 2147483647);
  Check('стиль значків з дизерингом приймається', Cfg.DeskIcons = 1);
  Check('остання іконка на граничних координатах',
    (Cfg.IconX[6] = 100000) and (Cfg.IconY[6] = 100000));

  WriteLn('== Невідомі поля й порожній ввід ==');
  Before := Cfg;
  ErrorText := SettingsParse('', Cfg);
  Check('порожній ввід не є помилкою', ErrorText = '', ErrorText);
  Check('порожній ввід не змінює значення', SamePrefs(Cfg, Before));
  ErrorText := SettingsParse('# лише коментар' + LineEnding +
    'future.preference=opaque' + LineEnding, Cfg);
  Check('коментарі й невідомі поля ігноруються', ErrorText = '', ErrorText);
  Check('невідоме поле не змінює відомі значення', SamePrefs(Cfg, Before));

  WriteLn('== Обірвані й хибні записи ==');
  CheckRejected('рядок без знака рівності', 'screen.canvas', Cfg);
  CheckRejected('порожній ключ', '=1', Cfg);
  CheckRejected('порожнє значення', 'screen.canvas=', Cfg);
  CheckRejected('обірвана версія', 'version=', Cfg);
  CheckRejected('нечислова версія', 'version=abc', Cfg);
  CheckRejected('версія нижче підтримуваної', 'version=0', Cfg);
  CheckRejected('версія вище підтримуваної', 'version=2', Cfg);
  CheckRejected('полотно нижче межі', 'screen.canvas=-1', Cfg);
  CheckRejected('полотно вище межі', 'screen.canvas=3', Cfg);
  CheckRejected('нечислове полотно', 'screen.canvas=large', Cfg);
  CheckRejected('масштаб нижче межі', 'screen.scale=-1', Cfg);
  CheckRejected('масштаб вище межі', 'screen.scale=5', Cfg);
  CheckRejected('обірваний вибір затримки', 'keyboard.delay=', Cfg);
  CheckRejected('затримка вище межі', 'keyboard.delay=4', Cfg);
  CheckRejected('темп вище межі', 'keyboard.rate=3', Cfg);
  CheckRejected('подвійний клік вище межі', 'mouse.double=4', Cfg);
  CheckRejected('швидкість вказівника вище межі', 'mouse.speed=4', Cfg);
  CheckRejected('формат годинника вище межі', 'clock.format=3', Cfg);
  CheckRejected('часовий пояс вище межі', 'clock.zone=10', Cfg);
  CheckRejected('режим миші вище межі', 'mouse.captured=2', Cfg);
  CheckRejected('видимість дока вище межі', 'dock.show=2', Cfg);
  CheckRejected('інформація дока вище межі', 'dock.info=2', Cfg);
  CheckRejected('розкладка дока нижче межі', 'dock.layout=-1', Cfg);
  CheckRejected('розкладка дока вище межі', 'dock.layout=2', Cfg);
  CheckRejected('режим фону вище межі', 'desk.background=4', Cfg);
  CheckRejected('стиль значків вище межі', 'desk.icons=2', Cfg);
  CheckRejected('нечисловий стиль значків', 'desk.icons=x', Cfg);
  CheckRejected('неприпустимий прапорець негативу', 'desk.negative=2', Cfg);
  CheckRejected('від''ємне зерно', 'seed.value=-1', Cfg);
  CheckRejected('переповнення зерна', 'seed.value=2147483648', Cfg);
  CheckRejected('від''ємна координата іконки', 'icon.6.x=-1', Cfg);
  CheckRejected('координата іконки вище межі', 'icon.6.y=100001', Cfg);
  CheckRejected('номер іконки поза межами', 'icon.7.x=0', Cfg);
  CheckRejected('нечисловий номер іконки', 'icon.x=0', Cfg);

  ErrorText := SettingsParse('theme.name=../escape' + LineEnding, Cfg);
  Check('небезпечний шлях теми відхиляється до вбудованої теми',
        (ErrorText = '') and (Cfg.Theme = ''), ErrorText);

  WriteLn('== Атомарність розбору ==');
  CheckRejected('помилка після коректного префікса',
    'screen.canvas=0' + LineEnding + 'screen.scale=5', Cfg);

  WriteLn('== Серіалізація та зворотний розбір ==');
  InitPrefs(Cfg);
  Cfg.Screen.Canvas := 1;
  Cfg.Screen.ScaleSel := 2;
  Cfg.KeyDelay := 2;
  Cfg.KeyRate := 1;
  Cfg.MouseDouble := 3;
  Cfg.MouseSpeed := 2;
  Cfg.ClockFmt := 1;
  Cfg.DockShow := 1;
  Cfg.DockInfo := 1;
  Cfg.DockLayout := 1;
  Cfg.DeskBg := 1;
  Cfg.DeskNeg := 1;
  Cfg.DeskIcons := 1;
  Cfg.Seed := 2147483647;
  Cfg.Access.Level[arScreen] := alRead;
  Cfg.Access.Level[arFiles] := alNone;
  Cfg.Access.Level[arNet] := alAsk;
  Cfg.TrashMode := 2;
  Cfg.TrashMaxMB := 250;
  Cfg.TrashMaxItems := 40;
  Cfg.EggFirst := 20261220;
  Cfg.EggSeen := 20261221;
  Cfg.Theme := 'settings-selftest';
  Cfg.IconX[2] := 50;
  Cfg.IconY[2] := 75;
  Cfg.IconX[6] := 100000;
  Cfg.IconY[6] := 100000;
  Serialized := SettingsSerialize(Cfg);

  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check('серіалізований документ знову читається', ErrorText = '', ErrorText);
  Check('серіалізація зберігає всі поля', SamePrefs(Cfg, Decoded));
  Check('серіалізація зберігає стиль значків з дизерингом', Decoded.DeskIcons = 1);

  { доступ агента (MCP): входить у файл налаштувань і читається назад суворо }
  InitPrefs(Decoded);
  Check('доступ за замовчуванням: усе дозволено',
        AccessDecide(Decoded.Access, arFiles, True) = adAllow);
  Cfg.Access := Decoded.Access;
  AccessSet(Cfg.Access, arFiles, alNone, asGui);
  AccessSet(Cfg.Access, arNet, alAsk, asGui);
  Serialized := SettingsSerialize(Cfg);
  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check('звужений доступ читається назад', (ErrorText = '') and
        (AccessDecide(Decoded.Access, arFiles, False) = adDeny) and
        (AccessDecide(Decoded.Access, arNet, True) = adAsk) and
        (AccessDecide(Decoded.Access, arScreen, False) = adAllow), ErrorText);
  InitPrefs(Decoded);
  ErrorText := SettingsParse('access.agent.files=усе' + LineEnding, Decoded);
  Check('хибний рівень доступу відхиляє файл, профіль не змінено',
        (ErrorText <> '') and (AccessDecide(Decoded.Access, arFiles, True) = adAllow));
  ErrorText := SettingsParse('access.agent.nothing=full' + LineEnding, Decoded);
  Check('невідоме право доступу відхиляє файл', ErrorText <> '');

  { Кошик: режим і межі. }
  InitPrefs(Cfg);
  Cfg.TrashMode := 2;
  Cfg.TrashMaxMB := 250;
  Cfg.TrashMaxItems := 40;
  Serialized := SettingsSerialize(Cfg);
  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check('Кошик: режим і межі читаються назад', (ErrorText = '') and
        (Decoded.TrashMode = 2) and (Decoded.TrashMaxMB = 250) and
        (Decoded.TrashMaxItems = 40), ErrorText);
  InitPrefs(Decoded);
  Check('Кошик: режим поза 0..2 відхилено',
        SettingsParse('trash.mode=3' + LineEnding, Decoded) <> '');
  Check('Кошик: мінусова межа відхилена',
        SettingsParse('trash.max_mb=-1' + LineEnding, Decoded) <> '');
  Check('Кошик: нечислова межа відхилена',
        SettingsParse('trash.max_items=багато' + LineEnding, Decoded) <> '');
  InitPrefs(Decoded);
  Decoded.TrashMode := 1;
  ErrorText := SettingsParse('# без ключів смітника' + LineEnding, Decoded);
  Check('Кошик: відсутні ключі лишають значення', (ErrorText = '') and
        (Decoded.TrashMode = 1));

  WriteLn('== Застосування і збирання живих налаштувань ==');
  InitPrefs(Cfg);
  Cfg.Screen.Canvas := 1;
  Cfg.Screen.ScaleSel := 2;
  Cfg.KeyDelay := 2;
  Cfg.KeyRate := 1;
  Cfg.MouseDouble := 3;
  Cfg.MouseSpeed := 2;
  Cfg.ClockFmt := 1;
  Cfg.DockShow := 1;
  Cfg.DockInfo := 1;
  Cfg.DockLayout := 1;
  Cfg.DeskBg := 1;
  Cfg.DeskNeg := 1;
  Cfg.DeskIcons := 1;
  Cfg.Seed := 2147483647;
  Cfg.Access.Level[arScreen] := alRead;
  Cfg.Access.Level[arFiles] := alNone;
  Cfg.Access.Level[arNet] := alAsk;
  Cfg.TrashMode := 2;
  Cfg.TrashMaxMB := 250;
  Cfg.TrashMaxItems := 40;
  Cfg.EggFirst := 20261220;
  Cfg.EggSeen := 20261221;
  Cfg.Theme := ''; { вбудована тема: без файлового пошуку }
  Cfg.IconX[2] := 50;
  Cfg.IconY[2] := 75;
  Cfg.IconX[6] := 100000;
  Cfg.IconY[6] := 100000;
  PrefsApply(Cfg);
  PrefsCollect(Decoded);
  Check('PrefsApply і PrefsCollect зберігають усі поля живого стану',
    SamePrefs(Cfg, Decoded));

  WriteLn('== Файлове збереження у тимчасовій теці ==');
  CheckFileStore(Cfg);

  WriteLn('== Контрольна сума й запасна копія ==');
  CheckBackup;

  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_SETTINGS_SELFTEST_OK');
end.
