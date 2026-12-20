{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперев╕рка лог╕ки зоряного меню (vy_star).

  Модуль чистий: жодного малювання, файл╕в чи вводу-виводу. Перев╕ря╓мо саме
  те, на чому в╕н може тихо зламатися:

  - межа "мертво╖" зони центру (рад╕ус 12: р╕вно 12 це вже напрямок, 11 н╕);
  - пороги 22°, як╕ в╕др╕зняють горизонтальний ╕ вертикальний пром╕нь в╕д
    д╕агонального, з обох бок╕в порога;
  - в╕дсутн╕сть переповнення на великих зсувах (модуль раху╓ в Int64);
  - узгоджен╕сть StarDX/StarDY з╕ StarDirection (ус╕ в╕с╕м напрямк╕в ╕
    протилежн╕ ╖м);
  - порожн╕й ╕ хибний вх╕д: нев╕доме меню, ╕ндекс поза межами, напрямок,
    якого в меню нема╓;
  - ╕нвар╕анти меню: напрямки в межах 0..7 ╕ не повторюються, листок ма╓ д╕ю,
    п╕дменю не ма╓ д╕╖.

  Кожна перев╕рка ловить конкретну регрес╕ю: без виправлення вона червона,
  з виправленням зелена.

  Запуск: vy_star_selftest --selftest }

program vy_star_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_star, vy_galaxy;

var
  Checks: Integer = 0;
  Failures: Integer = 0;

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

function DirText(D: LongInt): string;
begin
  Result := 'напрямок=' + IntToStr(D);
end;

function PointText(DX, DY, Got: LongInt): string;
begin
  Result := Format('(%d,%d) -> %d', [DX, DY, Got]);
end;

procedure CheckDir(const Name: string; DX, DY, Want: LongInt);
var
  Got: LongInt;
begin
  Got := StarDirection(DX, DY);
  Check(Name, Got = Want, PointText(DX, DY, Got) + ', треба ' + IntToStr(Want));
end;

{ Центр меню це "мертва" зона: у н╕й н╕чого не вибрано. Межа р╕вно 12. }
procedure TestDeadZone;
begin
  CheckDir('центр не ма╓ напрямку', 0, 0, -1);
  CheckDir('близька точка всередин╕ мертво╖ зони', 5, 5, -1);
  CheckDir('остання точка мертво╖ зони по ос╕ X', 11, 0, -1);
  CheckDir('остання точка мертво╖ зони по ос╕ Y', 0, -11, -1);
  CheckDir('остання точка мертво╖ зони по д╕агонал╕', 8, 8, -1);
  CheckDir('р╕вно рад╕ус уже да╓ напрямок (сх╕д)', 12, 0, 0);
  CheckDir('прямо вниз вуса нема╓', 0, 12, -1);
  CheckDir('прямо вгору вуса нема╓', 0, -12, -1);
  CheckDir('р╕вно рад╕ус уже да╓ напрямок (зах╕д)', -12, 0, 4);
end;

{ Середн╕ вуса й пороги: пологий рух це середн╕й вус, крутий це вже н╕чий. }
procedure TestCardinalAndThresholds;
begin
  CheckDir('сх╕д', 100, 0, 0);
  CheckDir('зах╕д', -100, 0, 4);
  CheckDir('прямо вгору н╕чого', 0, -100, -1);
  CheckDir('прямо вниз н╕чого', 0, 100, -1);

  { AY*4 < AX: середн╕й вус. }
  CheckDir('середн╕й правий у межах порога', 100, 24, 0);
  CheckDir('на пороз╕ вже нижн╕й правий', 100, 25, 7);
  CheckDir('середн╕й л╕вий у межах порога', -100, 24, 4);
  CheckDir('за порогом нижн╕й л╕вий', -100, 26, 5);

  { AY > AX*2: м╕ж вусами порожньо. }
  CheckDir('крутий униз ще вус', 50, 100, 7);
  CheckDir('крут╕ший за пор╕г уже н╕чий', 49, 100, -1);
  CheckDir('крутий угору ще вус', -50, -100, 3);
  CheckDir('крут╕ший угору н╕чий', -49, -100, -1);
end;

procedure TestDiagonals;
begin
  CheckDir('п╕вн╕чний сх╕д', 100, -100, 1);
  CheckDir('п╕вн╕чний зах╕д', -100, -100, 3);
  CheckDir('п╕вденний зах╕д', -100, 100, 5);
  CheckDir('п╕вденний сх╕д', 100, 100, 7);
  CheckDir('р╕вна д╕агональ на меж╕ мертво╖ зони', 12, -12, 1);
  CheckDir('ледь пом╕тний перек╕с у б╕к сходу', 13, -12, 1);
end;

{ Кожен к╕нець вуса ма╓ вибирати саме св╕й вус: ╕накше рух уздовж вуса хибив би. }
procedure TestDirectionTableAgrees;
var
  D, Got: LongInt;
begin
  for D := 0 to StarDirCount - 1 do
  begin
    if (D = 2) or (D = 6) then
    begin
      Check('вгору й униз вус╕в нема╓, напрямок ' + IntToStr(D),
        (StarTipDX[D] = 0) and (StarTipDY[D] = 0));
      Continue;
    end;
    Got := StarDirection(StarTipDX[D], StarTipDY[D]);
    Check('к╕нець вуса вибира╓ св╕й вус, напрямок ' + IntToStr(D), Got = D, DirText(Got));
    Check('вус ╕з п╕дменю розкрива╓ться б╕ля к╕нця, напрямок ' + IntToStr(D),
      Abs(StarTipDX[D]) >= StarReach);
  end;
end;

{ Модуль раху╓ в Int64: велик╕ зсуви не мають переповнювати пор╕вняння. }
procedure TestLargeOffsets;
begin
  CheckDir('великий зсув по д╕агонал╕', 2000000000, 2000000000, 7);
  CheckDir('великий зсув на зах╕д', -2000000000, 0, 4);
  CheckDir('великий зсув уздовж ос╕ X з малим Y', 2000000000, 1, 0);
  CheckDir('великий зсув прямо вгору н╕чий', 0, -2000000000, -1);
end;

procedure TestItemCount;
begin
  Check('кореневе меню ма╓ 4 промен╕', StarItemCount(stMenuRoot) = 4,
    IntToStr(StarItemCount(stMenuRoot)));
  Check('меню масштабу ма╓ ст╕льки промен╕в, ск╕льки р╕вн╕в',
    StarItemCount(stMenuZoom) = StarZoomCount,
    IntToStr(StarItemCount(stMenuZoom)));
  Check('меню "Перейти до" ма╓ ст╕льки промен╕в, ск╕льки точок',
    StarItemCount(stMenuGo) = GoCount, IntToStr(StarItemCount(stMenuGo)));
  Check('меню не б╕льше за к╕льк╕сть напрямк╕в',
    StarItemCount(stMenuRoot) <= StarDirCount);
  Check('кореневе меню вклада╓ться в л╕м╕т шести вус╕в',
    StarItemCount(stMenuRoot) <= StarAppMax);
  Check('нев╕доме меню -1 порожн╓', StarItemCount(-1) = 0,
    IntToStr(StarItemCount(-1)));
  Check('нев╕доме меню 99 порожн╓', StarItemCount(99) = 0,
    IntToStr(StarItemCount(99)));
  Check('нев╕доме меню за межами в╕домих порожн╓',
    StarItemCount(StarMenuCount) = 0, IntToStr(StarItemCount(StarMenuCount)));
end;

procedure TestRootMenu;
var
  It: TStarItem;
begin
  It := StarItem(stMenuRoot, 0);
  Check('кор╕нь: "Масштаб" праворуч угор╕ в╕дкрива╓ п╕дменю',
    (It.Dir = 1) and (It.Sub = stMenuZoom) and (It.Act = saNone),
    DirText(It.Dir) + ' sub=' + IntToStr(It.Sub));
  Check('кор╕нь: "Масштаб" ма╓ п╕дпис', It.Text = 'Масштаб', It.Text);

  It := StarItem(stMenuRoot, 1);
  Check('кор╕нь: "Перейти до" на сход╕ в╕дкрива╓ п╕дменю',
    (It.Dir = 0) and (It.Sub = stMenuGo) and (It.Act = saNone),
    DirText(It.Dir) + ' sub=' + IntToStr(It.Sub));

  It := StarItem(stMenuRoot, 2);
  Check('кор╕нь: "На м╕сце" праворуч унизу це д╕я, не п╕дменю',
    (It.Dir = 7) and (It.Sub = -1) and (It.Act = saHome),
    DirText(It.Dir) + ' act=' + IntToStr(It.Act));

  It := StarItem(stMenuRoot, 3);
  Check('кор╕нь: "Фон ╕ вигляд" на заход╕ це д╕я, не п╕дменю',
    (It.Dir = 4) and (It.Sub = -1) and (It.Act = saDesk),
    DirText(It.Dir) + ' act=' + IntToStr(It.Act));

  Check('оч╕: л╕ве й праве над носиком, м╕ж ними й нижче порожньо',
    (StarEye(-StarEyeDX, StarEyeDY) = seLeft) and (StarEye(StarEyeDX, StarEyeDY) = seRight) and
    (StarEye(0, StarEyeDY) = 0) and (StarEye(0, 0) = 0) and (StarEye(StarTipDX[1], StarTipDY[1]) = 0),
    'StarEye');
end;

procedure TestZoomMenu;
var
  K: LongInt;
  It: TStarItem;
begin
  for K := 0 to StarZoomCount - 1 do
  begin
    It := StarItem(stMenuZoom, K);
    Check('масштаб: пункт ' + IntToStr(K) + ' це д╕я р╕вня',
      (It.Act = saZoom + K) and (It.Sub = -1),
      'act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
    Check('масштаб: пункт ' + IntToStr(K) + ' ма╓ п╕дпис р╕вня',
      It.Text = StarZoomName[K], It.Text);
  end;
  Check('масштаб: найближчий р╕вень л╕воруч угор╕',
    StarItem(stMenuZoom, 0).Dir = 3, DirText(StarItem(stMenuZoom, 0).Dir));
  Check('масштаб: найдальший р╕вень праворуч',
    StarItem(stMenuZoom, StarZoomCount - 1).Dir = 0,
    DirText(StarItem(stMenuZoom, StarZoomCount - 1).Dir));
end;

procedure TestGoMenu;
var
  K: LongInt;
  It: TStarItem;
begin
  for K := 0 to GoCount - 1 do
  begin
    It := StarItem(stMenuGo, K);
    Check('перех╕д: пункт ' + IntToStr(K) + ' це д╕я точки',
      (It.Act = saGo + K) and (It.Sub = -1),
      'act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
    Check('перех╕д: пункт ' + IntToStr(K) + ' ма╓ п╕дпис точки',
      It.Text = GoNames[K], It.Text);
  end;
  Check('перех╕д: точка 0 на п╕вноч╕',
    StarItem(stMenuGo, 0).Dir = 1, DirText(StarItem(stMenuGo, 0).Dir));
  Check('перех╕д: остання точка на п╕вденному сход╕',
    StarItem(stMenuGo, GoCount - 1).Dir = 7,
    DirText(StarItem(stMenuGo, GoCount - 1).Dir));
end;

{ Хибний ╕ндекс не ма╓ вигадувати пункт: порожн╕й п╕дпис, жодно╖ д╕╖,
  жодного п╕дменю. }
procedure TestItemOutOfRange;
var
  It: TStarItem;

  procedure ExpectEmpty(const What: string; Menu, K: LongInt);
  begin
    It := StarItem(Menu, K);
    Check('порожн╕й пункт: ' + What,
      (It.Text = '') and (It.Act = saNone) and (It.Sub = -1),
      'text="' + It.Text + '" act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
  end;

begin
  ExpectEmpty('кор╕нь, ╕ндекс -1', stMenuRoot, -1);
  ExpectEmpty('кор╕нь, ╕ндекс 5 (за останн╕м)', stMenuRoot, 5);
  ExpectEmpty('масштаб, ╕ндекс за останн╕м', stMenuZoom, StarZoomCount);
  ExpectEmpty('перех╕д, ╕ндекс за останн╕м', stMenuGo, GoCount);
  ExpectEmpty('нев╕доме меню, ╕ндекс 0', 99, 0);
  ExpectEmpty('нев╕доме меню, ╕ндекс -7', -7, -7);
end;

{ Пошук променя за напрямком: кожен наявний пункт знаходиться за власним
  напрямком, а в╕льний напрямок да╓ -1. }
procedure TestFind;
var
  Menu, K, Dir, Back: LongInt;
begin
  for Menu := 0 to StarMenuCount - 1 do
    for K := 0 to StarItemCount(Menu) - 1 do
    begin
      Dir := StarItem(Menu, K).Dir;
      Back := StarFind(Menu, Dir);
      Check(Format('пошук: меню %d, пункт %d за напрямком %d', [Menu, K, Dir]),
        Back = K, 'знайдено ' + IntToStr(Back));
    end;

  Check('пошук: л╕вий нижн╕й вус у корен╕ в╕льний',
    StarFind(stMenuRoot, 5) = -1, IntToStr(StarFind(stMenuRoot, 5)));
  Check('пошук: напрямок -1 не знаходиться',
    StarFind(stMenuRoot, -1) = -1, IntToStr(StarFind(stMenuRoot, -1)));
  Check('пошук: напрямок 8 не знаходиться',
    StarFind(stMenuRoot, 8) = -1, IntToStr(StarFind(stMenuRoot, 8)));
  Check('пошук: нев╕доме меню не знаходить н╕чого',
    StarFind(99, 0) = -1, IntToStr(StarFind(99, 0)));
end;

{ ╤нвар╕анти, сп╕льн╕ для вс╕х меню: напрямки в межах 0..7, не повторюються;
  листок ма╓ д╕ю, п╕дменю д╕╖ не ма╓; п╕дменю ╕сну╓. }
procedure TestMenuInvariants;
var
  Menu, K, J, Dir: LongInt;
  It, Other: TStarItem;
  Seen: array[0..StarDirCount - 1] of Boolean;
  Dup: Boolean;
begin
  for Menu := 0 to StarMenuCount - 1 do
  begin
    for Dir := 0 to StarDirCount - 1 do
      Seen[Dir] := False;
    Dup := False;
    for K := 0 to StarItemCount(Menu) - 1 do
    begin
      It := StarItem(Menu, K);
      Check(Format('меню %d, пункт %d: напрямок у межах 0..7', [Menu, K]),
        (It.Dir >= 0) and (It.Dir < StarDirCount), DirText(It.Dir));
      if (It.Dir >= 0) and (It.Dir < StarDirCount) then
      begin
        if Seen[It.Dir] then
          Dup := True;
        Seen[It.Dir] := True;
      end;
      Check(Format('меню %d, пункт %d: листок ма╓ д╕ю, п╕дменю не ма╓', [Menu, K]),
        ((It.Sub >= 0) and (It.Act = saNone)) or
        ((It.Sub < 0) and (It.Act <> saNone)),
        'act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
      if It.Sub >= 0 then
        Check(Format('меню %d, пункт %d: п╕дменю ╕сну╓', [Menu, K]),
          (It.Sub >= 0) and (It.Sub < StarMenuCount) and
          (StarItemCount(It.Sub) > 0), IntToStr(It.Sub));
      Check(Format('меню %d, пункт %d: п╕дпис непорожн╕й', [Menu, K]),
        It.Text <> '', 'text="' + It.Text + '"');
      { Пункт не ма╓ зб╕гатися з ╕ншим пунктом того самого меню. }
      for J := K + 1 to StarItemCount(Menu) - 1 do
      begin
        Other := StarItem(Menu, J);
        if (Other.Dir = It.Dir) or (Other.Text = It.Text) then
          Dup := True;
      end;
    end;
    Check(Format('меню %d: пункти р╕зн╕ (напрямок ╕ п╕дпис)', [Menu]), not Dup);
  end;
end;

{ Р╕вн╕ масштабу зростають ╕ лежать у межах галактики. }
procedure TestZoomLevels;
var
  K: LongInt;
  Growing, InRange: Boolean;
begin
  Growing := True;
  InRange := True;
  for K := 0 to StarZoomCount - 1 do
  begin
    if StarZoomLevel[K] < 0 then
      InRange := False;
    if StarZoomLevel[K] > ZoomMax then
      InRange := False;
    if K > 0 then
      if StarZoomLevel[K] <= StarZoomLevel[K - 1] then
        Growing := False;
  end;
  Check('р╕вн╕ масштабу зростають', Growing);
  Check('р╕вн╕ масштабу в межах 0..ZoomMax', InRange);
  Check('найближчий р╕вень це 1:1', StarZoomLevel[0] = 0,
    IntToStr(StarZoomLevel[0]));
  Check('найдальший р╕вень це вся галактика',
    StarZoomLevel[StarZoomCount - 1] = ZoomMax,
    IntToStr(StarZoomLevel[StarZoomCount - 1]));
end;


procedure TestAppMenu;
var
  K: LongInt;
  It: TStarItem;
  Dirs: array[0..5] of LongInt;
  Dup: Boolean;
  I, J: LongInt;
begin
  StarAppClear;
  Check('порожн╓ меню програм', StarItemCount(stMenuApp) = 0,
    IntToStr(StarItemCount(stMenuApp)));

  StarAppAdd('Терм╕нал', 101);
  StarAppAdd('Стол', 102);
  Check('додано дв╕ д╕╖', StarItemCount(stMenuApp) = 2,
    IntToStr(StarItemCount(stMenuApp)));

  It := StarItem(stMenuApp, 0);
  Check('текст першо╖ д╕╖', It.Text = 'Терм╕нал', It.Text);
  Check('команда першо╖ д╕╖', It.Act = 101, IntToStr(It.Act));
  Check('п╕дменю нема╓', It.Sub = -1, IntToStr(It.Sub));

  { Кожна д╕я с╕да╓ на СВ╤Й вус: ╕накше два пункти накладуться ╕
    один стане недосяжним. }
  Dup := False;
  for K := 0 to StarItemCount(stMenuApp) - 1 do
    Dirs[K] := StarItem(stMenuApp, K).Dir;
  for I := 0 to StarItemCount(stMenuApp) - 1 do
    for J := I + 1 to StarItemCount(stMenuApp) - 1 do
      if Dirs[I] = Dirs[J] then
        Dup := True;
  Check('напрямки р╕зн╕', not Dup);

  { Шостий вус - межа носика. }
  StarAppClear;
  for K := 0 to StarAppMax + 2 do
    StarAppAdd('Д╕я ' + IntToStr(K), 200 + K);
  Check('б╕льше шести не прийма╓ться', StarItemCount(stMenuApp) = StarAppMax,
    IntToStr(StarItemCount(stMenuApp)));

  StarAppClear;
  Check('очищення скида╓ меню', StarItemCount(stMenuApp) = 0,
    IntToStr(StarItemCount(stMenuApp)));
end;

procedure TestAppFind;
var
  K, Idx: LongInt;
  Ok: Boolean;
begin
  { StarFind за напрямком мусить повертати р╕вно той ╕ндекс, чий це
    вус. ╤накше натиск на вус в╕дкри╓ не ту д╕ю. }
  StarAppClear;
  StarAppAdd('Перша', 11);
  StarAppAdd('Друга', 12);
  StarAppAdd('Третя', 13);

  Ok := True;
  for K := 0 to StarItemCount(stMenuApp) - 1 do
  begin
    Idx := StarFind(stMenuApp, StarItem(stMenuApp, K).Dir);
    if Idx <> K then
      Ok := False;
  end;
  Check('кожен вус знаходить св╕й пункт', Ok);

  { Напрямок, якого в меню нема╓, не ма╓ вказувати на чужий пункт. }
  Check('в╕льний вус не знаходиться',
    StarFind(stMenuApp, 2) = -1, IntToStr(StarFind(stMenuApp, 2)));

  { Порожн╓ меню: жоден напрямок не знаходиться. }
  StarAppClear;
  Check('порожн╓ меню н╕чого не знаходить',
    StarFind(stMenuApp, 1) = -1, IntToStr(StarFind(stMenuApp, 1)));
end;

procedure TestItemBounds;
var
  Menus: array[0..3] of LongInt;
  M, K, N: LongInt;
  It: TStarItem;
  Ok: Boolean;
begin
  { StarItem мусить бути безпечним за будь-якого ╕ндексу: повертати
    порожн╕й пункт, а не читати поза масивом ╕ не в╕ддавати половину
    сус╕днього. Обходимо кожне меню з обох бок╕в. }
  Menus[0] := stMenuRoot;
  Menus[1] := stMenuZoom;
  Menus[2] := stMenuGo;
  Menus[3] := stMenuApp;

  StarAppClear;
  StarAppAdd('╢дина', 1);

  Ok := True;
  for M := 0 to High(Menus) do
  begin
    N := StarItemCount(Menus[M]);
    for K := -3 to N + 3 do
      if (K < 0) or (K >= N) then
      begin
        It := StarItem(Menus[M], K);
        if (It.Text <> '') or (It.Sub <> -1) or (It.Dir <> 0) then
          Ok := False;
      end;
  end;
  Check('поза межами - порожн╕й пункт у кожному меню', Ok);

  { Нев╕доме меню теж не ма╓ н╕чого вигадувати. }
  It := StarItem(99, 0);
  Check('нев╕доме меню да╓ порожн╕й пункт',
    (It.Text = '') and (It.Sub = -1) and (It.Dir = 0));

  { А в межах - заповнений. }
  It := StarItem(stMenuRoot, 0);
  Check('у межах пункт заповнений', It.Text <> '', It.Text);

  StarAppClear;
end;

procedure TestZoomAndGoContents;
var
  K, N: LongInt;
  It: TStarItem;
  Ok: Boolean;
  Dirs: array[0..7] of LongInt;
  Dup: Boolean;
  I, J: LongInt;
begin
  { Кожен пункт масштабу мусить мати п╕дпис, св╕й напрямок ╕ код д╕╖
    saZoom + K. Порожн╕й п╕дпис означав би вус без напису. }
  N := StarItemCount(stMenuZoom);
  Check('меню масштабу непорожн╓', N > 0, IntToStr(N));

  Ok := True;
  Dup := False;
  for K := 0 to N - 1 do
  begin
    It := StarItem(stMenuZoom, K);
    if (It.Text = '') or (It.Act <> saZoom + K) or (It.Sub <> -1) then
      Ok := False;
    Dirs[K] := It.Dir;
  end;
  Check('кожен пункт масштабу ма╓ п╕дпис ╕ св╕й код', Ok);

  for I := 0 to N - 1 do
    for J := I + 1 to N - 1 do
      if Dirs[I] = Dirs[J] then
        Dup := True;
  Check('напрямки масштабу р╕зн╕', not Dup);

  { Те саме для "Перейти до". }
  N := StarItemCount(stMenuGo);
  Check('меню переходу непорожн╓', N > 0, IntToStr(N));

  Ok := True;
  Dup := False;
  for K := 0 to N - 1 do
  begin
    It := StarItem(stMenuGo, K);
    if (It.Text = '') or (It.Act <> saGo + K) or (It.Sub <> -1) then
      Ok := False;
    Dirs[K] := It.Dir;
  end;
  Check('кожен пункт переходу ма╓ п╕дпис ╕ св╕й код', Ok);

  for I := 0 to N - 1 do
    for J := I + 1 to N - 1 do
      if Dirs[I] = Dirs[J] then
        Dup := True;
  Check('напрямки переходу р╕зн╕', not Dup);
end;

procedure TestSubTargets;
var
  Menus: array[0..3] of LongInt;
  K, M, N, Sub: LongInt;
  It: TStarItem;
  Ok, Found: Boolean;
begin
  { Кожен Sub мусить указувати на РЕАЛЬНЕ меню, а не на вигаданий
    номер: ╕накше вус веде в порожнечу, ╕ п╕дменю не в╕дкри╓ться. }
  Menus[0] := stMenuRoot;
  Menus[1] := stMenuZoom;
  Menus[2] := stMenuGo;
  Menus[3] := stMenuApp;

  Ok := True;
  for M := 0 to High(Menus) do
    for K := 0 to StarItemCount(Menus[M]) - 1 do
    begin
      Sub := StarItem(Menus[M], K).Sub;
      if Sub <> -1 then
      begin
        Found := False;
        { Окрема зм╕нна: FPC забороня╓ присвоювати зм╕нн╕й циклу. }
        for N := 0 to High(Menus) do
          if Menus[N] = Sub then
            Found := True;
        if not Found then
          Ok := False;
      end;
    end;
  Check('кожен Sub вказу╓ на наявне меню', Ok);

  { Пункт ╕з п╕дменю не ма╓ водночас мати власну д╕ю - ╕накше
    незрозум╕ло, що станеться при натиску. }
  Ok := True;
  for M := 0 to High(Menus) do
    for K := 0 to StarItemCount(Menus[M]) - 1 do
    begin
      It := StarItem(Menus[M], K);
      if (It.Sub <> -1) and (It.Act <> saNone) then
        Ok := False;
    end;
  Check('пункт ╕з п╕дменю не ма╓ власно╖ д╕╖', Ok);

  { Зворотне: пункт без п╕дменю мусить мати д╕ю, ╕накше в╕н мертвий. }
  Ok := True;
  for M := 0 to High(Menus) do
    for K := 0 to StarItemCount(Menus[M]) - 1 do
    begin
      It := StarItem(Menus[M], K);
      if (It.Sub = -1) and (It.Act = saNone) then
        Ok := False;
    end;
  Check('пункт без п╕дменю ма╓ д╕ю', Ok);
end;

procedure TestEye;
begin
  { Оч╕ сидять на (+-13, -20) з рад╕усом 8. Курсор у центр╕ - ока нема. }
  Check('центр не в оц╕', StarEye(0, 0) = 0, IntToStr(StarEye(0, 0)));
  Check('м╕ж очима ока нема', StarEye(0, -20) = 0, IntToStr(StarEye(0, -20)));

  { Точн╕ центри очей. }
  Check('л╕ве око', StarEye(-13, -20) = seLeft, IntToStr(StarEye(-13, -20)));
  Check('праве око', StarEye(13, -20) = seRight, IntToStr(StarEye(13, -20)));

  { Межа ВХОДИТЬ: умова "> R*R", а не ">=". }
  Check('р╕вно на меж╕ л╕вого ока', StarEye(-13 + 8, -20) = seLeft,
    IntToStr(StarEye(-13 + 8, -20)));
  Check('за межею на один п╕ксель', StarEye(-13 + 9, -20) = 0,
    IntToStr(StarEye(-13 + 9, -20)));

  { Симетр╕я: та сама в╕дстань л╕воруч ╕ праворуч да╓ те саме око. }
  Check('симетр╕я по вертикал╕', StarEye(-13, -20 - 8) = seLeft,
    IntToStr(StarEye(-13, -20 - 8)));
  Check('за вертикальною межею', StarEye(-13, -20 - 9) = 0,
    IntToStr(StarEye(-13, -20 - 9)));

  { Далеко в╕д носика - жодного ока. }
  Check('далеко', StarEye(200, 200) = 0, IntToStr(StarEye(200, 200)));
end;
var
  WantSelftest: Boolean;
  I: Integer;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_star_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_star: самоперев╕рка лог╕ки зоряного меню');
  TestDeadZone;
  TestCardinalAndThresholds;
  TestDiagonals;
  TestDirectionTableAgrees;
  TestLargeOffsets;
  TestItemCount;
  TestRootMenu;
  TestItemBounds;
  TestSubTargets;
  TestZoomAndGoContents;
  TestZoomMenu;
  TestGoMenu;
  TestItemOutOfRange;
  TestFind;
  TestMenuInvariants;
  TestZoomLevels;
  TestAppMenu;
  TestAppFind;
  TestEye;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('ус╕ перев╕рки пройдено');
  Halt(0);
end.
