{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Самотест парсера протоколу поверхні vy_proto.
  Перевіряє коректні повідомлення, граничні розміри, обірвані та хибні рядки.
  Лише пам'ять; не відкриває пристроїв і не використовує LCL.
}
program vy_proto_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_proto, vy_wm, vy_cells;

var
  Surface: TSurface;
  TotalChecks, FailedChecks: LongInt;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(TotalChecks);
  if not Condition then
  begin
    Inc(FailedChecks);
    WriteLn('FAIL: ', Name);
  end;
end;

procedure Reject(const Name, Line: string);
var
  BeforeErrors: LongInt;
begin
  BeforeErrors := Surface.Errors;
  Check(Name + ': відхилено', not SurfApply(Surface, Line));
  Check(Name + ': помилку враховано один раз',
    Surface.Errors = BeforeErrors + 1);
end;

procedure CheckSurfaceDimensions;
begin
  SurfInit(Surface, 2, 2);
  Check('початкові розміри', (Surface.Grid.Cols = 2) and
    (Surface.Grid.Rows = 2));
  Check('початковий стан прапорців',
    (not Surface.Dirty) and (not Surface.MenuReady) and
    (not Surface.CloseRequested) and (Surface.Errors = 0));

  Check('зміна розміру', SurfApply(Surface, 'S 3 2'));
  Check('нові розміри збережено', (Surface.Grid.Cols = 3) and
    (Surface.Grid.Rows = 2));

  Check('граничний максимальний розмір', SurfApply(Surface, 'S 80 30'));
  Check('максимальний розмір збережено', (Surface.Grid.Cols = 80) and
    (Surface.Grid.Rows = 30));

  Reject('ширина понад межу', 'S 81 30');
  Check('помилкова ширина не змінила сітку',
    (Surface.Grid.Cols = 80) and (Surface.Grid.Rows = 30));
  Reject('нульова ширина', 'S 0 1');
  Reject('обірване повідомлення розміру', 'S 12');
  Check('обірване повідомлення не змінило сітку',
    (Surface.Grid.Cols = 80) and (Surface.Grid.Rows = 30));
end;

procedure CheckCellRows;
begin
  Check('мінімальна сітка', SurfApply(Surface, 'S 1 1'));
  Check('коректний код клітинки',
    SurfApply(Surface, 'R 0 0 1 41:1'));
  Check('клітинку записано',
    (Surface.Grid.Cell[0].Ch = $41) and
    (Surface.Grid.Cell[0].Attr = 1));

  Reject('обірваний рядок без клітинки', 'R 0 0 1');
  Check('обірваний рядок не стер попередню клітинку',
    (Surface.Grid.Cell[0].Ch = $41) and
    (Surface.Grid.Cell[0].Attr = 1));

  Reject('хибний шістнадцятковий символ', 'R 0 0 1 GG:1');
  Reject('надто довгий шістнадцятковий символ',
    'R 0 0 1 123456789:1');
  Reject('рядок за межами висоти', 'R 1 0 1 42:0');
  Reject('клітинка за межами ширини', 'R 0 1 1 42:0');
  Reject('від''ємна кількість клітинок', 'R 0 0 -1');
  Reject('нечисловий номер рядка', 'R x 0 1 42:0');
end;

procedure CheckTitleAndCursor;
var
  LongTitle: string;
begin
  Check('назва вікна', SurfApply(Surface, 'T Головне вікно'));
  Check('назву збережено', Surface.Title = 'Головне вікно');

  LongTitle := StringOfChar('Я', 140);
  Check('довга назва приймається', SurfApply(Surface, 'T ' + LongTitle));
  Check('коротка назва обмежена 127 байтами',
    Length(Surface.Title) = 127);
  Check('порожня назва приймається', SurfApply(Surface, 'T'));
  Check('порожню назву збережено', Surface.Title = '');

  Reject('обірвана позиція курсора', 'P 1 1');
  Check('помилковий курсор не змінив початкові координати',
    (Surface.CurX = 0) and (Surface.CurY = 0));
  Check('позиція курсора', SurfApply(Surface, 'P 2 1 1'));
  Check('координати й видимість курсора',
    (Surface.CurX = 2) and (Surface.CurY = 1) and
    Surface.CurVisible);
  Check('невидимий курсор', SurfApply(Surface, 'P 0 0 0'));
  Check('прапорець видимості скинуто', not Surface.CurVisible);
end;

procedure CheckMenuProtocol;
var
  I: LongInt;
  Line: string;
begin
  Check('початок меню', SurfApply(Surface, 'MB'));
  Check('меню очищено', Surface.Menu.MenuCount[0] = 0);
  Check('назва меню', SurfApply(Surface, 'MT 0 Файл'));
  Check('назву меню збережено',
    Surface.Menu.MenuName[0] = 'Файл');
  Reject('індекс меню поза межею', 'MT 10 Некоректно');

  Check('звичайний пункт меню',
    SurfApply(Surface, 'MI 0 7 Ctrl+O' + #9 + 'Відкрити'));
  Check('команду меню нормалізовано',
    Surface.Menu.MenuItems[0, 0].Cmd = CmdAppBase + 7);
  Check('підказку та текст меню збережено',
    (Surface.Menu.MenuItems[0, 0].Hint = 'Ctrl+O') and
    (Surface.Menu.MenuItems[0, 0].Text = 'Відкрити'));

  Check('вимкнений пункт меню',
    SurfApply(Surface, 'MI 0 x disabled' + #9 + 'Недоступно'));
  Check('вимкнений стан збережено',
    Surface.Menu.MenuItems[0, 1].Cmd = MiDisabled);

  Check('розділювач меню',
    SurfApply(Surface, 'MI 0 - separator' + #9 + 'Розділювач'));
  Check('розділювач збережено',
    Surface.Menu.MenuItems[0, 2].Cmd = MiSeparator);

  Reject('пункт меню без табуляції', 'MI 0 8 без табуляції');
  Reject('від''ємна команда меню',
    'MI 0 -1 hint' + #9 + 'Некоректно');

  Check('повторний початок очищує меню', SurfApply(Surface, 'MB'));
  Check('лічильник пунктів очищено', Surface.Menu.MenuCount[0] = 0);
  for I := 0 to MenuItemMax - 1 do
  begin
    Line := 'MI 0 ' + IntToStr(I) + ' hint' + #9 + 'Пункт ' +
      IntToStr(I);
    Check('додавання пункту ' + IntToStr(I), SurfApply(Surface, Line));
  end;
  Check('досягнуто граничну кількість пунктів',
    Surface.Menu.MenuCount[0] = MenuItemMax);
  Reject('пункт понад ліміт меню',
    'MI 0 99 hint' + #9 + 'Зайвий пункт');

  Check('кінець побудови меню', SurfApply(Surface, 'ME'));
  Check('меню позначено готовим', Surface.MenuReady);
end;

procedure CheckFrameAndClose;
begin
  Check('кадр завершено', SurfApply(Surface, 'F'));
  Check('прапорець кадру встановлено', Surface.Dirty);
  Check('запит закриття', SurfApply(Surface, 'Q'));
  Check('закриття позначено', Surface.CloseRequested);
  Reject('невідома команда протоколу', '? невідомо');
  Reject('порожній рядок', '');
end;

begin
  TotalChecks := 0;
  FailedChecks := 0;
  CheckSurfaceDimensions;
  CheckCellRows;
  CheckTitleAndCursor;
  CheckMenuProtocol;
  CheckFrameAndClose;

  if FailedChecks = 0 then
  begin
    WriteLn('VY_PROTO_SELFTEST_OK (', TotalChecks, ' перевірок)');
    Halt(0);
  end;

  WriteLn('VY_PROTO_SELFTEST_FAIL: ', FailedChecks, ' з ', TotalChecks);
  Halt(1);
end.
