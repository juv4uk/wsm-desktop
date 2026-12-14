{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Самоперевірка парсера протоколу поверхні Вишні.
  Перевіряє межі сітки, обрізані й хибні рядки, клітинки, меню та події.
  Не створює вікон, не читає файлів і не потребує LCL.

  Запуск: vy_proto_selftest --selftest
}

program vy_proto_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_proto, vy_cells, vy_wm, vy_events;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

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

procedure Reject(var S: TSurface; const Line, Name: string);
var
  BeforeErrors: LongInt;
  Accepted: Boolean;
begin
  BeforeErrors := S.Errors;
  Accepted := SurfApply(S, Line);
  Check(Name + ': рядок відхилено', not Accepted, Line);
  Check(Name + ': помилку враховано', S.Errors = BeforeErrors + 1,
    IntToStr(S.Errors));
end;

procedure TestGridAndRows(var S: TSurface);
var
  Ok: Boolean;
begin
  WriteLn('== Розмір сітки та рядки клітинок ==');
  SurfInit(S, 2, 2);
  Check('початковий розмір сітки', (S.Grid.Cols = 2) and (S.Grid.Rows = 2));
  Check('порожня клітинка ініціалізована пробілом', S.Grid.Cell[0].Ch = 32);

  Reject(S, '', 'порожній рядок');
  Reject(S, '?', 'невідома команда');
  Reject(S, 'S', 'обірвана команда розміру');
  Reject(S, 'S 0 2', 'нульова ширина');
  Reject(S, 'S 81 2', 'ширина понад межу');

  Check('після хибних розмірів сітка не змінилася',
    (S.Grid.Cols = 2) and (S.Grid.Rows = 2));
  Ok := SurfApply(S, 'S 80 30');
  Check('максимальний розмір прийнято',
    Ok and (S.Grid.Cols = GridColsMax) and (S.Grid.Rows = GridRowsMax));
  Ok := SurfApply(S, 'S 2 2');
  Check('сітку можна зменшити', Ok and (S.Grid.Cols = 2) and (S.Grid.Rows = 2));

  Ok := SurfApply(S, 'R 0 0 2 41:00000000 42:00000004');
  Check('два символи в рядку прийнято', Ok);
  Check('перша клітинка має правильний код',
    S.Grid.Cell[0].Ch = $41, IntToStr(S.Grid.Cell[0].Ch));
  Check('друга клітинка має правильний атрибут',
    (S.Grid.Cell[1].Ch = $42) and (S.Grid.Cell[1].Attr = $04));

  Ok := SurfApply(S, 'R 1 1 1 10FFFF:00000008');
  Check('останню клітинку й граничний Unicode прийнято', Ok);
  Check('граничний код Unicode збережено',
    S.Grid.Cell[GridColsMax + 1].Ch = $10FFFF);
  Check('атрибут останньої клітинки збережено',
    S.Grid.Cell[GridColsMax + 1].Attr = $08);

  Ok := SurfApply(S, 'R 0 2 0');
  Check('нуль клітинок після останнього стовпця прийнято', Ok);
  Reject(S, 'R 0 3 0', 'нуль клітинок за межею сітки');
  Reject(S, 'R 2 0 1 41:00000000', 'рядок за межею сітки');
  Reject(S, 'R 0 2 1 41:00000000', 'стовпець за межею сітки');
  Reject(S, 'R 0 0 -1', 'від’ємна кількість клітинок');
  Reject(S, 'R 0 0 1 41', 'обірвана клітинка');
  Reject(S, 'R 0 0 1 ZZ:00000000', 'хибний шістнадцятковий код');

  Check('хибний перший токен не змінив попередню клітинку',
    S.Grid.Cell[0].Ch = $41);
end;

procedure TestTitleCursorAndMenu(var S: TSurface);
var
  Ok: Boolean;
  I: LongInt;
begin
  WriteLn('== Заголовок, курсор і меню ==');
  SurfInit(S, 4, 2);
  Ok := SurfApply(S, 'T Вишня');
  Check('заголовок прийнято', Ok and (S.Title = 'Вишня'));
  Ok := SurfApply(S, 'P 3 1 1');
  Check('позицію курсора прийнято',
    Ok and (S.CurX = 3) and (S.CurY = 1) and S.CurVisible);
  Reject(S, 'P 3 1', 'обірвана позиція курсора');
  Check('обірвана позиція не перезаписала курсор',
    (S.CurX = 3) and (S.CurY = 1) and S.CurVisible);

  Ok := SurfApply(S, 'MB');
  Check('початок меню прийнято', Ok and (S.Menu.MenuCount[0] = 0));
  Ok := SurfApply(S, 'MT 0 Файл');
  Check('назву меню прийнято', Ok and (S.Menu.MenuName[0] = 'Файл'));
  Reject(S, 'MT 10 Поза межею', 'індекс меню за межею');
  Reject(S, 'MI 0 8 без роздільника', 'пункт меню без табуляції');

  Ok := SurfApply(S, 'MI 0 7 Ctrl+S' + #9 + 'Зберегти');
  Check('пункт меню прийнято', Ok and (S.Menu.MenuCount[0] = 1));
  Check('дію пункту меню перетворено на команду',
    S.Menu.MenuItems[0, 0].Cmd = CmdAppBase + 7);
  Check('підказку й назву пункту розділено',
    (S.Menu.MenuItems[0, 0].Hint = 'Ctrl+S') and
    (S.Menu.MenuItems[0, 0].Text = 'Зберегти'));

  Ok := SurfApply(S, 'ME');
  Check('кінець меню позначено готовим', Ok and S.MenuReady);
  Ok := SurfApply(S, 'MB');
  Check('нове меню скидає попереднє',
    Ok and (not S.MenuReady) and (S.Menu.MenuCount[0] = 0));
  for I := 0 to MenuItemMax - 1 do
  begin
    Ok := SurfApply(S, 'MI 0 ' + IntToStr(I) + ' підказка' + #9 + 'пункт');
    Check('додано пункт ' + IntToStr(I), Ok);
  end;
  Reject(S, 'MI 0 99 підказка' + #9 + 'зайвий', 'переповнене меню');

  Ok := SurfApply(S, 'F');
  Check('кінець кадру позначає поверхню брудною', Ok and S.Dirty);
  Ok := SurfApply(S, 'Q');
  Check('закриття позначається запитом', Ok and S.CloseRequested);
end;

procedure TestKeyAndOutputRows;
var
  KeyValue: LongInt;
begin
  WriteLn('== Перетворення клавіш і вихідні рядки ==');
  Check('Ctrl+Alt+F1 зарезервовано за системою',
    PhysKey(kF1, modCtrl or modAlt) = 0);
  Check('Super не передається програмі',
    PhysKey(Ord('a'), modSuper) = 0);

  KeyValue := PhysKey(kF1 + 11, 0);
  Check('F12 має граничний скан-код', ((KeyValue shr 8) and $FF) = $58);
  KeyValue := PhysKey(Ord('a'), 0);
  Check('звичайна літера зберігає код символу',
    (KeyValue and $FF) = Ord('a'));
  Check('звичайна літера має скан-код клавіші',
    ((KeyValue shr 8) and $FF) = 30);

  Check('подія закриття має протокольний рядок', EvClose = 'Q');
  Check('завершення кадру має протокольний рядок', MsgFlush = 'F');
  Check('координати миші не гублять знак',
    EvMouse(-1, 0, 3) = 'X -1 0 3');
end;

var
  S: TSurface;
  WantSelftest: Boolean;
  I: LongInt;
begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('Використання: vy_proto_selftest --selftest');
    Halt(2);
  end;

  TestGridAndRows(S);
  TestTitleCursorAndMenu(S);
  TestKeyAndOutputRows;

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', невдач: ', Failures);
  if Failures > 0 then
    Halt(1);
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
