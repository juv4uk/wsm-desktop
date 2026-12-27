{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка текстового протоколу поверхні (vy_proto).
  Перевіряє межі сітки, коректні повідомлення, обрізані та хибні рядки,
  побудову меню й кодування подій. Не відкриває файлів і пристроїв.

  Запуск: vy_proto_selftest --selftest
}
program vy_proto_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_proto, vy_cells, vy_events, vy_layout, vy_wm;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

{ Короткі рядки FPC мають CP_ACP. Протокол натомість несе UTF-8 байти:
  прибираємо метадані codepage без перекодування і порівнюємо саме байти. }
function ProtocolBytes(const Value: UTF8String): RawByteString;
begin
  ProtocolBytes := RawByteString(Value);
  SetCodePage(ProtocolBytes, CP_NONE, False);
end;

function SameUtf8Bytes(const Actual: ShortString;
  const Expected: UTF8String): Boolean;
var
  I: LongInt;
begin
  SameUtf8Bytes := False;
  if Length(Actual) <> Length(Expected) then
    Exit;
  for I := 1 to Length(Actual) do
    if Ord(Actual[I]) <> Ord(Expected[I]) then
      Exit;
  SameUtf8Bytes := True;
end;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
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

procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
end;

procedure CheckRejected(const Name, Line: string; var Surface: TSurface);
var
  BeforeErrors: LongInt;
begin
  BeforeErrors := Surface.Errors;
  Check(Name + ': рядок відхилено', not SurfApply(Surface, Line), Line);
  Check(Name + ': помилка врахована', Surface.Errors = BeforeErrors + 1,
    IntToStr(Surface.Errors) + ' замість ' + IntToStr(BeforeErrors + 1));
end;

procedure TestSurfaceAndGrid;
var
  Surface: TSurface;
begin
  SurfInit(Surface, 0, 0);
  Check('нульовий початковий розмір обмежено мінімумом',
    (Surface.Grid.Cols = 1) and (Surface.Grid.Rows = 1));

  SurfInit(Surface, 4, 3);
  Check('початковий розмір збережено',
    (Surface.Grid.Cols = 4) and (Surface.Grid.Rows = 3));
  Check('стан починається без помилок', Surface.Errors = 0);

  Check('розмір сітки приймає верхню межу',
    SurfApply(Surface, 'S 80 30'));
  Check('верхні межі застосовано',
    (Surface.Grid.Cols = GridColsMax) and (Surface.Grid.Rows = GridRowsMax));
  Check('розмір сітки приймає нижню межу',
    SurfApply(Surface, 'S 1 1'));
  Check('нижні межі застосовано',
    (Surface.Grid.Cols = 1) and (Surface.Grid.Rows = 1));

  SurfInit(Surface, 4, 3);
  Check('рядок клітинок приймає два значення',
    SurfApply(Surface, 'R 0 0 2 41:00000001 42:00000002'));
  Check('перша клітинка записана',
    (Surface.Grid.Cell[0].Ch = $41) and (Surface.Grid.Cell[0].Attr = 1));
  Check('друга клітинка записана',
    (Surface.Grid.Cell[1].Ch = $42) and (Surface.Grid.Cell[1].Attr = 2));

  CheckRejected('ширина без висоти', 'S 80', Surface);
  CheckRejected('нульова ширина', 'S 0 3', Surface);
  CheckRejected('ширина понад межу', 'S 81 30', Surface);
  CheckRejected('висота понад межу', 'S 80 31', Surface);
  CheckRejected('рядок за нижньою межею', 'R 3 0 1 43:00000000', Surface);
  CheckRejected('стовпець за правою межею', 'R 0 4 1 43:00000000', Surface);
  CheckRejected('від''ємна кількість клітинок', 'R 0 0 -1', Surface);
  CheckRejected('обрізаний рядок без клітинки', 'R 0 0 1', Surface);
  CheckRejected('не hex код клітинки', 'R 0 0 1 GG:00000000', Surface);
  CheckRejected('не hex атрибут', 'R 0 0 1 41:0000000Z', Surface);
  Check('хибні рядки не переписали попередню клітинку',
    (Surface.Grid.Cell[0].Ch = $41) and (Surface.Grid.Cell[0].Attr = 1));
end;

procedure TestTextCursorAndMenu;
var
  Surface: TSurface;
  I: LongInt;
  Line: RawByteString;
begin
  SurfInit(Surface, 8, 4);

  Check('назва вікна приймається',
    SurfApply(Surface, ProtocolBytes('T Вікно')));
  Check('назва вікна збережена',
    SameUtf8Bytes(Surface.Title, 'Вікно'));
  Check('курсор приймає три числа', SurfApply(Surface, 'P 7 3 1'));
  Check('координати й видимість курсора збережено',
    (Surface.CurX = 7) and (Surface.CurY = 3) and Surface.CurVisible);
  CheckRejected('обрізане повідомлення курсора', 'P 8', Surface);
  Check('обрізаний курсор не змінив попередній стан',
    (Surface.CurX = 7) and (Surface.CurY = 3) and Surface.CurVisible);

  Check('початок меню скидає попередній вміст',
    SurfApply(Surface, 'MB'));
  Check('після MB меню порожнє й не готове',
    (Surface.Menu.MenuCount[0] = 0) and not Surface.MenuReady);
  Check('назва меню приймається',
    SurfApply(Surface, ProtocolBytes('MT 0 Файл')));
  Check('назва меню збережена',
    SameUtf8Bytes(Surface.Menu.MenuName[0], 'Файл'));
  CheckRejected('індекс меню за верхньою межею', 'MT 10 Поза', Surface);
  CheckRejected('назва меню без індексу', 'MT', Surface);

  Line := ProtocolBytes('MI 0 42 ctrl+s' + #9 + 'Зберегти');
  Check('пункт меню з командою приймається', SurfApply(Surface, Line));
  Check('пункт меню зберігає команду, підказку й текст',
    (Surface.Menu.MenuCount[0] = 1) and
    (Surface.Menu.MenuItems[0, 0].Cmd = CmdAppBase + 42) and
    (Surface.Menu.MenuItems[0, 0].Hint = 'ctrl+s') and
    SameUtf8Bytes(Surface.Menu.MenuItems[0, 0].Text, 'Зберегти'));

  Line := 'MI 0 x без клавіші' + #9 + 'Недоступно';
  Check('вимкнений пункт приймається', SurfApply(Surface, Line));
  Check('вимкнений пункт має MiDisabled',
    Surface.Menu.MenuItems[0, 1].Cmd = MiDisabled);

  Line := 'MI 0 - ' + #9 + 'Розділювач';
  Check('розділювач приймається', SurfApply(Surface, Line));
  Check('розділювач має MiSeparator',
    Surface.Menu.MenuItems[0, 2].Cmd = MiSeparator);

  CheckRejected('пункт меню без табуляції', 'MI 0 7 без-табу', Surface);
  CheckRejected('нечислова дія меню', 'MI 0 z hint' + #9 + 'Хибно', Surface);
  CheckRejected('індекс меню за верхньою межею', 'MI 10 7 hint' + #9 + 'Хибно', Surface);

  for I := 1 to MenuItemMax - 3 do
  begin
    Line := 'MI 0 5 F5' + #9 + 'Пункт';
    Check('додавання пункту меню ' + IntToStr(I), SurfApply(Surface, Line));
  end;
  Check('меню вміщує рівно MenuItemMax пунктів',
    Surface.Menu.MenuCount[0] = MenuItemMax);
  CheckRejected('переповнення пунктів меню',
    'MI 0 5 F5' + #9 + 'Зайвий', Surface);

  Check('меню позначається готовим', SurfApply(Surface, 'ME'));
  Check('ME встановлює MenuReady', Surface.MenuReady);
  Check('кадр позначається завершеним', SurfApply(Surface, 'F'));
  Check('F встановлює Dirty', Surface.Dirty);
  Check('закриття приймається', SurfApply(Surface, 'Q'));
  Check('Q встановлює CloseRequested', Surface.CloseRequested);
  CheckRejected('невідома команда протоколу', '?', Surface);

  Check('MB очищає меню після заповнення', SurfApply(Surface, 'MB'));
  Check('після повторного MB лічильник нульовий',
    Surface.Menu.MenuCount[0] = 0);
end;

procedure TestEventEncoding;
var
  Cells: array[0..0] of TCell;
begin
  LayoutCur := LayoutUs;
  Check('латинська клавіша кодується фізичним скан-кодом',
    PhysKey(Ord('a'), 0) = $03001E61);
  Check('Shift змінює символ і прапорець',
    PhysKey(Ord('a'), modShift) = $03011E41);
  Check('Ctrl+Alt+F1 зарезервовано за системою',
    PhysKey(kF1, modCtrl or modAlt) = 0);
  Check('Super не передається програмі',
    PhysKey(Ord('a'), modSuper) = 0);
  Check('невідома фізична клавіша відхиляється',
    PhysKey(-1, 0) = 0);

  Check('рядок клавіші оболонки', vy_proto.EvKey(123) = 'K 123');
  Check('рядок миші оболонки', vy_proto.EvMouse(2, 3, 1) = 'X 2 3 1');
  Check('рядок команди оболонки', vy_proto.EvCommand(142) = 'C 142');
  Check('рядок зміни розміру оболонки', vy_proto.EvSize(80, 30) = 'Z 80 30');
  Check('рядок закриття оболонки', vy_proto.EvClose = 'Q');
  Check('повідомлення розміру програми', vy_proto.MsgSize(80, 30) = 'S 80 30');
  Check('повідомлення завершення кадру', vy_proto.MsgFlush = 'F');

  Cells[0].Ch := Ord('A');
  Cells[0].Attr := 3;
  Check('повідомлення клітинок має hex-поля',
    vy_proto.MsgCells(2, 1, Cells) = 'R 2 1 1 41:3',
    vy_proto.MsgCells(2, 1, Cells));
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
    WriteLn('Використання: vy_proto_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_proto: самоперевірка');
  TestSurfaceAndGrid;
  TestTextCursorAndMenu;
  TestEventEncoding;
  WriteLn;
  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_PROTO_SELFTEST_OK');
end.
