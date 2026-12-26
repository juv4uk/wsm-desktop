{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперевірка сітки клітинок (vy_cells): граничні випадки й хибні входи.

  Запуск: vy_cells_selftest --selftest }

program vy_cells_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_cells;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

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

procedure TestInitAndClear;
var
  G: TCellGrid;
begin
  GridInit(G, 10, 5);
  Check('розміри збережено', (G.Cols = 10) and (G.Rows = 5),
    IntToStr(G.Cols) + 'x' + IntToStr(G.Rows));

  GridPut(G, 3, 2, Ord('X'), 0);
  Check('символ покладено', G.Cell[2 * GridColsMax + 3].Ch = Ord('X'), '');

  GridClear(G);
  Check('очищення ставить пропуск', G.Cell[2 * GridColsMax + 3].Ch = 32, '');
  Check('очищення скидає атрибут', G.Cell[2 * GridColsMax + 3].Attr = 0, '');
end;

procedure TestOutOfBounds;
var
  G: TCellGrid;
  Before: LongInt;
begin
  GridInit(G, 10, 5);
  GridPut(G, 0, 0, Ord('A'), 0);
  Before := G.Cell[0].Ch;

  { Хибні входи не мають нічого псувати. }
  GridPut(G, -1, 0, Ord('B'), 0);
  Check('від''ємна колонка не пише', G.Cell[0].Ch = Before, '');

  GridPut(G, 0, -1, Ord('B'), 0);
  Check('від''ємний рядок не пише', G.Cell[0].Ch = Before, '');

  GridPut(G, 10, 0, Ord('B'), 0);
  Check('колонка за межею не пише', G.Cell[0].Ch = Before, '');

  GridPut(G, 0, 5, Ord('B'), 0);
  Check('рядок за межею не пише', G.Cell[0].Ch = Before, '');

  { GridInit не робить сітку меншою за 1x1. }
  GridInit(G, 0, 0);
  Check('нульові розміри піднімаються до 1x1', (G.Cols = 1) and (G.Rows = 1), '');
  GridPut(G, 1, 0, Ord('C'), 0);
  Check('запис за межею сітки 1x1 не пише', G.Cell[1].Ch = 32, '');
end;

procedure TestGridText;
var
  G: TCellGrid;
  Last: LongInt;
begin
  GridInit(G, 20, 3);
  Last := GridText(G, 2, 1, 'abc', 0);
  Check('текст кладе першу літеру', G.Cell[1 * GridColsMax + 2].Ch = Ord('a'), '');
  Check('текст кладе останню літеру', G.Cell[1 * GridColsMax + 4].Ch = Ord('c'), '');
  Check('повертає колонку за останньою літерою', Last = 5, IntToStr(Last));

  { Порожній рядок не має нічого класти й не має рухати колонку. }
  Last := GridText(G, 7, 1, '', 0);
  Check('порожній рядок не пише', G.Cell[1 * GridColsMax + 7].Ch = 32, '');
  Check('порожній рядок не рухає колонку', Last = 7, IntToStr(Last));
end;

procedure TestPixels;
var
  G: TCellGrid;
begin
  GridInit(G, 10, 4);
  Check('ширина в пікселях', GridPixelW(G) = 10 * CellW, IntToStr(GridPixelW(G)));
  Check('висота в пікселях', GridPixelH(G) = 4 * CellH, IntToStr(GridPixelH(G)));

  GridInit(G, 0, 0);
  Check('найменша сітка завширшки в одну клітинку', GridPixelW(G) = CellW, '');
  Check('найменша сітка заввишки в одну клітинку', GridPixelH(G) = CellH, '');
end;

procedure TestCp437;
begin
  Check('ASCII не змінюється', Cp437ToUnicode(Ord('A')) = Ord('A'),
    IntToStr(Cp437ToUnicode(Ord('A'))));
  Check('керівний байт дає пропуск', Cp437ToUnicode(0) = 32, '');

  { Горизонтальна риска CP437 0xC4 має стати Unicode 0x2500. }
  Check('0xC4 це горизонтальна риска', Cp437ToUnicode($C4) = $2500,
    IntToStr(Cp437ToUnicode($C4)));
  Check('риска розпізнається як рамка', IsBoxChar(Cp437ToUnicode($C4)), '');
  Check('літера не є рамкою', not IsBoxChar(Ord('A')), '');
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
    WriteLn('usage: vy_cells_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_cells: самоперевірка');
  TestInitAndClear;
  TestOutOfBounds;
  TestGridText;
  TestPixels;
  TestCp437;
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
