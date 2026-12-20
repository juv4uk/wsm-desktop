{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка парсера налаштувань. Перев╕ря╓ лише текстовий контракт:
  жодного файлу не чита╓ й не запису╓, глобальн╕ налаштування не застосову╓.
}
program vy_settings_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_settings, vy_access;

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
  AccessFull(P.Access);            { як у систем╕: типово агентов╕ дозволено все }
  for I := Low(P.IconX) to High(P.IconX) do
  begin
    P.IconX[I] := -1;
    P.IconY[I] := -1;
  end;
end;

function SamePrefs(const A, B: TPrefs): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if (A.Screen.Canvas <> B.Screen.Canvas) or
     (A.Screen.ScaleSel <> B.Screen.ScaleSel) or
     (A.KeyDelay <> B.KeyDelay) or
     (A.KeyRate <> B.KeyRate) or
     (A.MouseDouble <> B.MouseDouble) or
     (A.MouseSpeed <> B.MouseSpeed) or
     (A.ClockFmt <> B.ClockFmt) or
     (A.DeskBg <> B.DeskBg) or
     (A.DeskNeg <> B.DeskNeg) or
     (A.DeskIcons <> B.DeskIcons) or
     (A.Seed <> B.Seed) then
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
  Check(Name + ': початков╕ значення збережен╕', SamePrefs(Cfg, Before));
end;

procedure CheckAccepted(const Name, Input: string; var Cfg: TPrefs);
var
  ErrorText: string;
begin
  ErrorText := SettingsParse(Input, Cfg);
  Check(Name, ErrorText = '', ErrorText);
end;

var
  Cfg, Decoded: TPrefs;
  Input, Serialized, ErrorText: string;
  Before: TPrefs;
begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  InitPrefs(Cfg);

  WriteLn('== Нижн╕ меж╕ ==');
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
    'desk.background=0' + LineEnding +
    'desk.negative=0' + LineEnding +
    'seed.value=0' + LineEnding +
    'icon.0.x=0' + LineEnding +
    'icon.0.y=0' + LineEnding;
  CheckAccepted('нульов╕ допустим╕ значення приймаються', Input, Cfg);
  Check('м╕н╕мальний розм╕р полотна', Cfg.Screen.Canvas = 0);
  Check('автоматичний масштаб', Cfg.Screen.ScaleSel = 0);
  Check('нульове зерно', Cfg.Seed = 0);
  Check('нульов╕ координати ╕конки', (Cfg.IconX[0] = 0) and (Cfg.IconY[0] = 0));

  WriteLn('== Верхн╕ меж╕ ==');
  Input :=
    'version=1' + LineEnding +
    'screen.canvas=2' + LineEnding +
    'screen.scale=4' + LineEnding +
    'keyboard.delay=3' + LineEnding +
    'keyboard.rate=2' + LineEnding +
    'mouse.double=3' + LineEnding +
    'mouse.speed=3' + LineEnding +
    'clock.format=2' + LineEnding +
    'desk.background=1' + LineEnding +
    'desk.negative=1' + LineEnding +
    'desk.icons=1' + LineEnding +
    'seed.value=2147483647' + LineEnding +
    'icon.6.x=100000' + LineEnding +
    'icon.6.y=100000' + LineEnding;
  CheckAccepted('максимальн╕ допустим╕ значення приймаються', Input, Cfg);
  Check('останн╕й розм╕р полотна', Cfg.Screen.Canvas = 2);
  Check('найб╕льший масштаб', Cfg.Screen.ScaleSel = 4);
  Check('найб╕льше зерно', Cfg.Seed = 2147483647);
  Check('стиль значк╕в з дизерингом прийма╓ться', Cfg.DeskIcons = 1);
  Check('остання ╕конка на граничних координатах',
    (Cfg.IconX[6] = 100000) and (Cfg.IconY[6] = 100000));

  WriteLn('== Нев╕дом╕ поля й порожн╕й вв╕д ==');
  Before := Cfg;
  ErrorText := SettingsParse('', Cfg);
  Check('порожн╕й вв╕д не ╓ помилкою', ErrorText = '', ErrorText);
  Check('порожн╕й вв╕д не зм╕ню╓ значення', SamePrefs(Cfg, Before));
  ErrorText := SettingsParse('# лише коментар' + LineEnding +
    'future.preference=opaque' + LineEnding, Cfg);
  Check('коментар╕ й нев╕дом╕ поля ╕гноруються', ErrorText = '', ErrorText);
  Check('нев╕доме поле не зм╕ню╓ в╕дом╕ значення', SamePrefs(Cfg, Before));

  WriteLn('== Об╕рван╕ й хибн╕ записи ==');
  CheckRejected('рядок без знака р╕вност╕', 'screen.canvas', Cfg);
  CheckRejected('порожн╕й ключ', '=1', Cfg);
  CheckRejected('порожн╓ значення', 'screen.canvas=', Cfg);
  CheckRejected('об╕рвана верс╕я', 'version=', Cfg);
  CheckRejected('нечислова верс╕я', 'version=abc', Cfg);
  CheckRejected('верс╕я нижче п╕дтримувано╖', 'version=0', Cfg);
  CheckRejected('верс╕я вище п╕дтримувано╖', 'version=2', Cfg);
  CheckRejected('полотно нижче меж╕', 'screen.canvas=-1', Cfg);
  CheckRejected('полотно вище меж╕', 'screen.canvas=3', Cfg);
  CheckRejected('нечислове полотно', 'screen.canvas=large', Cfg);
  CheckRejected('масштаб нижче меж╕', 'screen.scale=-1', Cfg);
  CheckRejected('масштаб вище меж╕', 'screen.scale=5', Cfg);
  CheckRejected('об╕рваний виб╕р затримки', 'keyboard.delay=', Cfg);
  CheckRejected('затримка вище меж╕', 'keyboard.delay=4', Cfg);
  CheckRejected('темп вище меж╕', 'keyboard.rate=3', Cfg);
  CheckRejected('подв╕йний кл╕к вище меж╕', 'mouse.double=4', Cfg);
  CheckRejected('швидк╕сть вказ╕вника вище меж╕', 'mouse.speed=4', Cfg);
  CheckRejected('формат годинника вище меж╕', 'clock.format=3', Cfg);
  CheckRejected('режим фону вище меж╕', 'desk.background=4', Cfg);
  CheckRejected('стиль значк╕в вище меж╕', 'desk.icons=2', Cfg);
  CheckRejected('нечисловий стиль значк╕в', 'desk.icons=x', Cfg);
  CheckRejected('неприпустимий прапорець негативу', 'desk.negative=2', Cfg);
  CheckRejected('в╕д''╓мне зерно', 'seed.value=-1', Cfg);
  CheckRejected('переповнення зерна', 'seed.value=2147483648', Cfg);
  CheckRejected('в╕д''╓мна координата ╕конки', 'icon.6.x=-1', Cfg);
  CheckRejected('координата ╕конки вище меж╕', 'icon.6.y=100001', Cfg);
  CheckRejected('номер ╕конки поза межами', 'icon.7.x=0', Cfg);
  CheckRejected('нечисловий номер ╕конки', 'icon.x=0', Cfg);

  WriteLn('== Атомарн╕сть розбору ==');
  CheckRejected('помилка п╕сля коректного преф╕кса',
    'screen.canvas=0' + LineEnding + 'screen.scale=5', Cfg);

  WriteLn('== Сер╕ал╕зац╕я та зворотний розб╕р ==');
  InitPrefs(Cfg);
  Cfg.Screen.Canvas := 1;
  Cfg.Screen.ScaleSel := 2;
  Cfg.KeyDelay := 2;
  Cfg.KeyRate := 1;
  Cfg.MouseDouble := 3;
  Cfg.MouseSpeed := 2;
  Cfg.ClockFmt := 1;
  Cfg.DeskBg := 1;
  Cfg.DeskNeg := 1;
  Cfg.DeskIcons := 1;
  Cfg.Seed := 2147483647;
  Cfg.IconX[2] := 50;
  Cfg.IconY[2] := 75;
  Cfg.IconX[6] := 100000;
  Cfg.IconY[6] := 100000;
  Serialized := SettingsSerialize(Cfg);

  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check('сер╕ал╕зований документ знову чита╓ться', ErrorText = '', ErrorText);
  Check('сер╕ал╕зац╕я збер╕га╓ вс╕ поля', SamePrefs(Cfg, Decoded));
  Check('сер╕ал╕зац╕я збер╕га╓ стиль значк╕в з дизерингом', Decoded.DeskIcons = 1);

  { доступ агента (MCP): входить у файл налаштувань ╕ чита╓ться назад суворо }
  InitPrefs(Decoded);
  Check('доступ за замовчуванням: усе дозволено',
        AccessDecide(Decoded.Access, arFiles, True) = adAllow);
  Cfg.Access := Decoded.Access;
  AccessSet(Cfg.Access, arFiles, alNone, asGui);
  AccessSet(Cfg.Access, arNet, alAsk, asGui);
  Serialized := SettingsSerialize(Cfg);
  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check('звужений доступ чита╓ться назад', (ErrorText = '') and
        (AccessDecide(Decoded.Access, arFiles, False) = adDeny) and
        (AccessDecide(Decoded.Access, arNet, True) = adAsk) and
        (AccessDecide(Decoded.Access, arScreen, False) = adAllow), ErrorText);
  InitPrefs(Decoded);
  ErrorText := SettingsParse('access.agent.files=усе' + LineEnding, Decoded);
  Check('хибний р╕вень доступу в╕дхиля╓ файл, проф╕ль не зм╕нено',
        (ErrorText <> '') and (AccessDecide(Decoded.Access, arFiles, True) = adAllow));
  ErrorText := SettingsParse('access.agent.nothing=full' + LineEnding, Decoded);
  Check('нев╕доме право доступу в╕дхиля╓ файл', ErrorText <> '');

  { Кошик: режим ╕ меж╕. }
  InitPrefs(Cfg);
  Cfg.TrashMode := 2;
  Cfg.TrashMaxMB := 250;
  Cfg.TrashMaxItems := 40;
  Serialized := SettingsSerialize(Cfg);
  InitPrefs(Decoded);
  ErrorText := SettingsParse(Serialized, Decoded);
  Check('Кошик: режим ╕ меж╕ читаються назад', (ErrorText = '') and
        (Decoded.TrashMode = 2) and (Decoded.TrashMaxMB = 250) and
        (Decoded.TrashMaxItems = 40), ErrorText);
  InitPrefs(Decoded);
  Check('Кошик: режим поза 0..2 в╕дхилено',
        SettingsParse('trash.mode=3' + LineEnding, Decoded) <> '');
  Check('Кошик: м╕нусова межа в╕дхилена',
        SettingsParse('trash.max_mb=-1' + LineEnding, Decoded) <> '');
  Check('Кошик: нечислова межа в╕дхилена',
        SettingsParse('trash.max_items=багато' + LineEnding, Decoded) <> '');
  InitPrefs(Decoded);
  Decoded.TrashMode := 1;
  ErrorText := SettingsParse('# без ключ╕в см╕тника' + LineEnding, Decoded);
  Check('Кошик: в╕дсутн╕ ключ╕ лишають значення', (ErrorText = '') and
        (Decoded.TrashMode = 1));

  WriteLn('Перев╕рок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_SETTINGS_SELFTEST_OK');
end.
