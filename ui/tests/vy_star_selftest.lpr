{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперевірка логіки зоряного меню (vy_star).

  Модуль чистий: жодного малювання, файлів чи вводу-виводу. Перевіряємо саме
  те, на чому він може тихо зламатися:

  - межа "мертвої" зони центру (радіус 12: рівно 12 це вже напрямок, 11 ні);
  - пороги 22°, які відрізняють горизонтальний і вертикальний промінь від
    діагонального, з обох боків порога;
  - відсутність переповнення на великих зсувах (модуль рахує в Int64);
  - узгодженість StarDX/StarDY зі StarDirection (усі вісім напрямків і
    протилежні їм);
  - порожній і хибний вхід: невідоме меню, індекс поза межами, напрямок,
    якого в меню немає;
  - інваріанти меню: напрямки в межах 0..7 і не повторюються, листок має дію,
    підменю не має дії.

  Кожна перевірка ловить конкретну регресію: без виправлення вона червона,
  з виправленням зелена.

  Запуск: vy_star_selftest --selftest }

program vy_star_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_star, vy_galaxy;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
  DirText := 'напрямок=' + IntToStr(D);
end;

function PointText(DX, DY, Got: LongInt): string;
begin
  PointText := Format('(%d,%d) -> %d', [DX, DY, Got]);
end;

procedure CheckDir(const Name: string; DX, DY, Want: LongInt);
var
  Got: LongInt;
begin
  Got := StarDirection(DX, DY);
  Check(Name, Got = Want, PointText(DX, DY, Got) + ', треба ' + IntToStr(Want));
end;

{ Центр меню це "мертва" зона: у ній нічого не вибрано. Межа рівно 12. }
procedure TestDeadZone;
begin
  CheckDir('центр не має напрямку', 0, 0, -1);
  CheckDir('близька точка всередині мертвої зони', 5, 5, -1);
  CheckDir('остання точка мертвої зони по осі X', 11, 0, -1);
  CheckDir('остання точка мертвої зони по осі Y', 0, -11, -1);
  CheckDir('остання точка мертвої зони по діагоналі', 8, 8, -1);
  CheckDir('рівно радіус уже дає напрямок (схід)', 12, 0, 0);
  CheckDir('прямо вниз вуса немає', 0, 12, -1);
  CheckDir('прямо вгору вуса немає', 0, -12, -1);
  CheckDir('рівно радіус уже дає напрямок (захід)', -12, 0, 4);
end;

{ Середні вуса й пороги: пологий рух це середній вус, крутий це вже нічий. }
procedure TestCardinalAndThresholds;
begin
  CheckDir('схід', 100, 0, 0);
  CheckDir('захід', -100, 0, 4);
  CheckDir('прямо вгору нічого', 0, -100, -1);
  CheckDir('прямо вниз нічого', 0, 100, -1);

  { AY*4 < AX: середній вус. }
  CheckDir('середній правий у межах порога', 100, 24, 0);
  CheckDir('на порозі вже нижній правий', 100, 25, 7);
  CheckDir('середній лівий у межах порога', -100, 24, 4);
  CheckDir('за порогом нижній лівий', -100, 26, 5);

  { AY > AX*2: між вусами порожньо. }
  CheckDir('крутий униз ще вус', 50, 100, 7);
  CheckDir('крутіший за поріг уже нічий', 49, 100, -1);
  CheckDir('крутий угору ще вус', -50, -100, 3);
  CheckDir('крутіший угору нічий', -49, -100, -1);
end;

procedure TestDiagonals;
begin
  CheckDir('північний схід', 100, -100, 1);
  CheckDir('північний захід', -100, -100, 3);
  CheckDir('південний захід', -100, 100, 5);
  CheckDir('південний схід', 100, 100, 7);
  CheckDir('рівна діагональ на межі мертвої зони', 12, -12, 1);
  CheckDir('ледь помітний перекіс у бік сходу', 13, -12, 1);
end;

{ Кожен кінець вуса має вибирати саме свій вус: інакше рух уздовж вуса хибив би. }
procedure TestDirectionTableAgrees;
var
  D, Got: LongInt;
begin
  for D := 0 to StarDirCount - 1 do
  begin
    if (D = 2) or (D = 6) then
    begin
      Check('вгору й униз вусів немає, напрямок ' + IntToStr(D),
        (StarTipDX[D] = 0) and (StarTipDY[D] = 0), '');
      Continue;
    end;
    Got := StarDirection(StarTipDX[D], StarTipDY[D]);
    Check('кінець вуса вибирає свій вус, напрямок ' + IntToStr(D), Got = D, DirText(Got));
    Check('вус із підменю розкривається біля кінця, напрямок ' + IntToStr(D),
      Abs(StarTipDX[D]) >= StarReach, '');
  end;
end;

{ Модуль рахує в Int64: великі зсуви не мають переповнювати порівняння. }
procedure TestLargeOffsets;
begin
  CheckDir('великий зсув по діагоналі', 2000000000, 2000000000, 7);
  CheckDir('великий зсув на захід', -2000000000, 0, 4);
  CheckDir('великий зсув уздовж осі X з малим Y', 2000000000, 1, 0);
  CheckDir('великий зсув прямо вгору нічий', 0, -2000000000, -1);
end;

procedure TestItemCount;
begin
  Check('кореневе меню має 4 промені', StarItemCount(stMenuRoot) = 4,
    IntToStr(StarItemCount(stMenuRoot)));
  Check('меню масштабу має стільки променів, скільки рівнів',
    StarItemCount(stMenuZoom) = StarZoomCount,
    IntToStr(StarItemCount(stMenuZoom)));
  Check('меню "Перейти до" має стільки променів, скільки точок',
    StarItemCount(stMenuGo) = GoCount, IntToStr(StarItemCount(stMenuGo)));
  Check('меню не більше за кількість напрямків',
    StarItemCount(stMenuRoot) <= StarDirCount, '');
  Check('кореневе меню вкладається в ліміт шести вусів',
    StarItemCount(stMenuRoot) <= StarAppMax, '');
  Check('невідоме меню -1 порожнє', StarItemCount(-1) = 0,
    IntToStr(StarItemCount(-1)));
  Check('невідоме меню 99 порожнє', StarItemCount(99) = 0,
    IntToStr(StarItemCount(99)));
  Check('невідоме меню за межами відомих порожнє',
    StarItemCount(StarMenuCount) = 0, IntToStr(StarItemCount(StarMenuCount)));
end;

procedure TestRootMenu;
var
  It: TStarItem;
begin
  It := StarItem(stMenuRoot, 0);
  Check('корінь: "Масштаб" праворуч угорі відкриває підменю',
    (It.Dir = 1) and (It.Sub = stMenuZoom) and (It.Act = saNone),
    DirText(It.Dir) + ' sub=' + IntToStr(It.Sub));
  Check('корінь: "Масштаб" має підпис', It.Text = 'Масштаб', It.Text);

  It := StarItem(stMenuRoot, 1);
  Check('корінь: "Перейти до" на сході відкриває підменю',
    (It.Dir = 0) and (It.Sub = stMenuGo) and (It.Act = saNone),
    DirText(It.Dir) + ' sub=' + IntToStr(It.Sub));

  It := StarItem(stMenuRoot, 2);
  Check('корінь: "На місце" праворуч унизу це дія, не підменю',
    (It.Dir = 7) and (It.Sub = -1) and (It.Act = saHome),
    DirText(It.Dir) + ' act=' + IntToStr(It.Act));

  It := StarItem(stMenuRoot, 3);
  Check('корінь: "Фон і вигляд" на заході це дія, не підменю',
    (It.Dir = 4) and (It.Sub = -1) and (It.Act = saDesk),
    DirText(It.Dir) + ' act=' + IntToStr(It.Act));

  Check('очі: ліве й праве над носиком, між ними й нижче порожньо',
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
    Check('масштаб: пункт ' + IntToStr(K) + ' це дія рівня',
      (It.Act = saZoom + K) and (It.Sub = -1),
      'act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
    Check('масштаб: пункт ' + IntToStr(K) + ' має підпис рівня',
      It.Text = StarZoomName[K], It.Text);
  end;
  Check('масштаб: найближчий рівень ліворуч угорі',
    StarItem(stMenuZoom, 0).Dir = 3, DirText(StarItem(stMenuZoom, 0).Dir));
  Check('масштаб: найдальший рівень праворуч',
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
    Check('перехід: пункт ' + IntToStr(K) + ' це дія точки',
      (It.Act = saGo + K) and (It.Sub = -1),
      'act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
    Check('перехід: пункт ' + IntToStr(K) + ' має підпис точки',
      It.Text = GoNames[K], It.Text);
  end;
  Check('перехід: точка 0 на півночі',
    StarItem(stMenuGo, 0).Dir = 1, DirText(StarItem(stMenuGo, 0).Dir));
  Check('перехід: остання точка на південному сході',
    StarItem(stMenuGo, GoCount - 1).Dir = 7,
    DirText(StarItem(stMenuGo, GoCount - 1).Dir));
end;

{ Хибний індекс не має вигадувати пункт: порожній підпис, жодної дії,
  жодного підменю. }
procedure TestItemOutOfRange;
var
  It: TStarItem;

  procedure ExpectEmpty(const What: string; Menu, K: LongInt);
  begin
    It := StarItem(Menu, K);
    Check('порожній пункт: ' + What,
      (It.Text = '') and (It.Act = saNone) and (It.Sub = -1),
      'text="' + It.Text + '" act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
  end;

begin
  ExpectEmpty('корінь, індекс -1', stMenuRoot, -1);
  ExpectEmpty('корінь, індекс 5 (за останнім)', stMenuRoot, 5);
  ExpectEmpty('масштаб, індекс за останнім', stMenuZoom, StarZoomCount);
  ExpectEmpty('перехід, індекс за останнім', stMenuGo, GoCount);
  ExpectEmpty('невідоме меню, індекс 0', 99, 0);
  ExpectEmpty('невідоме меню, індекс -7', -7, -7);
end;

{ Пошук променя за напрямком: кожен наявний пункт знаходиться за власним
  напрямком, а вільний напрямок дає -1. }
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

  Check('пошук: лівий нижній вус у корені вільний',
    StarFind(stMenuRoot, 5) = -1, IntToStr(StarFind(stMenuRoot, 5)));
  Check('пошук: напрямок -1 не знаходиться',
    StarFind(stMenuRoot, -1) = -1, IntToStr(StarFind(stMenuRoot, -1)));
  Check('пошук: напрямок 8 не знаходиться',
    StarFind(stMenuRoot, 8) = -1, IntToStr(StarFind(stMenuRoot, 8)));
  Check('пошук: невідоме меню не знаходить нічого',
    StarFind(99, 0) = -1, IntToStr(StarFind(99, 0)));
end;

{ Інваріанти, спільні для всіх меню: напрямки в межах 0..7, не повторюються;
  листок має дію, підменю дії не має; підменю існує. }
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
      Check(Format('меню %d, пункт %d: листок має дію, підменю не має', [Menu, K]),
        ((It.Sub >= 0) and (It.Act = saNone)) or
        ((It.Sub < 0) and (It.Act <> saNone)),
        'act=' + IntToStr(It.Act) + ' sub=' + IntToStr(It.Sub));
      if It.Sub >= 0 then
        Check(Format('меню %d, пункт %d: підменю існує', [Menu, K]),
          (It.Sub >= 0) and (It.Sub < StarMenuCount) and
          (StarItemCount(It.Sub) > 0), IntToStr(It.Sub));
      Check(Format('меню %d, пункт %d: підпис непорожній', [Menu, K]),
        It.Text <> '', 'text="' + It.Text + '"');
      { Пункт не має збігатися з іншим пунктом того самого меню. }
      for J := K + 1 to StarItemCount(Menu) - 1 do
      begin
        Other := StarItem(Menu, J);
        if (Other.Dir = It.Dir) or (Other.Text = It.Text) then
          Dup := True;
      end;
    end;
    Check(Format('меню %d: пункти різні (напрямок і підпис)', [Menu]), not Dup, '');
  end;
end;

{ Рівні масштабу зростають і лежать у межах галактики. }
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
  Check('рівні масштабу зростають', Growing, '');
  Check('рівні масштабу в межах 0..ZoomMax', InRange, '');
  Check('найближчий рівень це 1:1', StarZoomLevel[0] = 0,
    IntToStr(StarZoomLevel[0]));
  Check('найдальший рівень це вся галактика',
    StarZoomLevel[StarZoomCount - 1] = ZoomMax,
    IntToStr(StarZoomLevel[StarZoomCount - 1]));
end;


procedure TestAppMenu;
const
  ExpectedDir: array[0..StarAppMax - 1] of LongInt = (1, 0, 7, 3, 4, 5);
var
  K: LongInt;
  It: TStarItem;
  ExpectedText: string;
  Dirs: array[0..5] of LongInt;
  Dup: Boolean;
  I, J: LongInt;
begin
  StarAppClear;
  Check('порожнє меню програм', StarItemCount(stMenuApp) = 0,
    IntToStr(StarItemCount(stMenuApp)));

  StarAppAdd('Термінал', 101);
  StarAppAdd('Стол', 102);
  Check('додано дві дії', StarItemCount(stMenuApp) = 2,
    IntToStr(StarItemCount(stMenuApp)));

  It := StarItem(stMenuApp, 0);
  Check('текст першої дії', It.Text = 'Термінал', It.Text);
  Check('команда першої дії', It.Act = 101, IntToStr(It.Act));
  Check('підменю немає', It.Sub = -1, IntToStr(It.Sub));

  { Кожна дія сідає на СВІЙ вус: інакше два пункти накладуться і
    один стане недосяжним. }
  Dup := False;
  for K := 0 to StarItemCount(stMenuApp) - 1 do
    Dirs[K] := StarItem(stMenuApp, K).Dir;
  for I := 0 to StarItemCount(stMenuApp) - 1 do
    for J := I + 1 to StarItemCount(stMenuApp) - 1 do
      if Dirs[I] = Dirs[J] then
        Dup := True;
  Check('напрямки різні', not Dup, '');

  { Шостий вус - межа носика. }
  StarAppClear;
  for K := 0 to StarAppMax + 2 do
    StarAppAdd('Дія ' + IntToStr(K), 200 + K);
  Check('більше шести не приймається', StarItemCount(stMenuApp) = StarAppMax,
    IntToStr(StarItemCount(stMenuApp)));
  for K := 0 to StarAppMax - 1 do
  begin
    It := StarItem(stMenuApp, K);
    ExpectedText := 'Дія ' + IntToStr(K);
    Check('програма ' + IntToStr(K) + ': збережено текст',
      It.Text = ExpectedText, It.Text);
    Check('програма ' + IntToStr(K) + ': збережено дію',
      It.Act = 200 + K, IntToStr(It.Act));
    Check('програма ' + IntToStr(K) + ': збережено напрямок',
      It.Dir = ExpectedDir[K], IntToStr(It.Dir));
    Check('програма ' + IntToStr(K) + ': збережено відсутність підменю',
      It.Sub = -1, IntToStr(It.Sub));
  end;

  StarAppClear;
  Check('очищення скидає меню', StarItemCount(stMenuApp) = 0,
    IntToStr(StarItemCount(stMenuApp)));
end;

procedure TestAppFind;
var
  K, Idx: LongInt;
  Ok: Boolean;
begin
  { StarFind за напрямком мусить повертати рівно той індекс, чий це
    вус. Інакше натиск на вус відкриє не ту дію. }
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
  Check('кожен вус знаходить свій пункт', Ok, '');

  { Напрямок, якого в меню немає, не має вказувати на чужий пункт. }
  Check('вільний вус не знаходиться',
    StarFind(stMenuApp, 2) = -1, IntToStr(StarFind(stMenuApp, 2)));

  { Порожнє меню: жоден напрямок не знаходиться. }
  StarAppClear;
  Check('порожнє меню нічого не знаходить',
    StarFind(stMenuApp, 1) = -1, IntToStr(StarFind(stMenuApp, 1)));
end;

procedure TestItemBounds;
var
  Menus: array[0..3] of LongInt;
  M, K, N: LongInt;
  It: TStarItem;
  Ok: Boolean;
begin
  { StarItem мусить бути безпечним за будь-якого індексу: повертати
    порожній пункт, а не читати поза масивом і не віддавати половину
    сусіднього. Обходимо кожне меню з обох боків. }
  Menus[0] := stMenuRoot;
  Menus[1] := stMenuZoom;
  Menus[2] := stMenuGo;
  Menus[3] := stMenuApp;

  StarAppClear;
  StarAppAdd('Єдина', 1);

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
  Check('поза межами - порожній пункт у кожному меню', Ok, '');

  { Невідоме меню теж не має нічого вигадувати. }
  It := StarItem(99, 0);
  Check('невідоме меню дає порожній пункт',
    (It.Text = '') and (It.Sub = -1) and (It.Dir = 0), '');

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
  { Кожен пункт масштабу мусить мати підпис, свій напрямок і код дії
    saZoom + K. Порожній підпис означав би вус без напису. }
  N := StarItemCount(stMenuZoom);
  Check('меню масштабу непорожнє', N > 0, IntToStr(N));

  Ok := True;
  Dup := False;
  for K := 0 to N - 1 do
  begin
    It := StarItem(stMenuZoom, K);
    if (It.Text = '') or (It.Act <> saZoom + K) or (It.Sub <> -1) then
      Ok := False;
    Dirs[K] := It.Dir;
  end;
  Check('кожен пункт масштабу має підпис і свій код', Ok, '');

  for I := 0 to N - 1 do
    for J := I + 1 to N - 1 do
      if Dirs[I] = Dirs[J] then
        Dup := True;
  Check('напрямки масштабу різні', not Dup, '');

  { Те саме для "Перейти до". }
  N := StarItemCount(stMenuGo);
  Check('меню переходу непорожнє', N > 0, IntToStr(N));

  Ok := True;
  Dup := False;
  for K := 0 to N - 1 do
  begin
    It := StarItem(stMenuGo, K);
    if (It.Text = '') or (It.Act <> saGo + K) or (It.Sub <> -1) then
      Ok := False;
    Dirs[K] := It.Dir;
  end;
  Check('кожен пункт переходу має підпис і свій код', Ok, '');

  for I := 0 to N - 1 do
    for J := I + 1 to N - 1 do
      if Dirs[I] = Dirs[J] then
        Dup := True;
  Check('напрямки переходу різні', not Dup, '');
end;

procedure TestSubTargets;
var
  Menus: array[0..3] of LongInt;
  K, M, N, Sub: LongInt;
  It: TStarItem;
  Ok, Found: Boolean;
begin
  { Кожен Sub мусить указувати на РЕАЛЬНЕ меню, а не на вигаданий
    номер: інакше вус веде в порожнечу, і підменю не відкриється. }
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
        { Окрема змінна: FPC забороняє присвоювати змінній циклу. }
        for N := 0 to High(Menus) do
          if Menus[N] = Sub then
            Found := True;
        if not Found then
          Ok := False;
      end;
    end;
  Check('кожен Sub вказує на наявне меню', Ok, '');

  { Пункт із підменю не має водночас мати власну дію - інакше
    незрозуміло, що станеться при натиску. }
  Ok := True;
  for M := 0 to High(Menus) do
    for K := 0 to StarItemCount(Menus[M]) - 1 do
    begin
      It := StarItem(Menus[M], K);
      if (It.Sub <> -1) and (It.Act <> saNone) then
        Ok := False;
    end;
  Check('пункт із підменю не має власної дії', Ok, '');

  { Зворотне: пункт без підменю мусить мати дію, інакше він мертвий. }
  Ok := True;
  for M := 0 to High(Menus) do
    for K := 0 to StarItemCount(Menus[M]) - 1 do
    begin
      It := StarItem(Menus[M], K);
      if (It.Sub = -1) and (It.Act = saNone) then
        Ok := False;
    end;
  Check('пункт без підменю має дію', Ok, '');
end;

procedure TestEye;
begin
  { Очі сидять на (+-13, -20) з радіусом 8. Курсор у центрі - ока нема. }
  Check('центр не в оці', StarEye(0, 0) = 0, IntToStr(StarEye(0, 0)));
  Check('між очима ока нема', StarEye(0, -20) = 0, IntToStr(StarEye(0, -20)));

  { Точні центри очей. }
  Check('ліве око', StarEye(-13, -20) = seLeft, IntToStr(StarEye(-13, -20)));
  Check('праве око', StarEye(13, -20) = seRight, IntToStr(StarEye(13, -20)));

  { Межа ВХОДИТЬ: умова "> R*R", а не ">=". }
  Check('рівно на межі лівого ока', StarEye(-13 + 8, -20) = seLeft,
    IntToStr(StarEye(-13 + 8, -20)));
  Check('за межею на один піксель', StarEye(-13 + 9, -20) = 0,
    IntToStr(StarEye(-13 + 9, -20)));

  { Симетрія: та сама відстань ліворуч і праворуч дає те саме око. }
  Check('симетрія по вертикалі', StarEye(-13, -20 - 8) = seLeft,
    IntToStr(StarEye(-13, -20 - 8)));
  Check('за вертикальною межею', StarEye(-13, -20 - 9) = 0,
    IntToStr(StarEye(-13, -20 - 9)));

  { Далеко від носика - жодного ока. }
  Check('далеко', StarEye(200, 200) = 0, IntToStr(StarEye(200, 200)));
end;
var
  WantSelftest: Boolean;
  I: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_star_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_star: самоперевірка логіки зоряного меню');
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
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
