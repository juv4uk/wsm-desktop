{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперев╕рка с╕тки кл╕тинок (vy_cells): граничн╕ випадки й хибн╕ входи.

  Запуск: vy_cells_selftest --selftest }

program vy_cells_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_cells;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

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

procedure TestInitAndClear;
var
  G: TCellGrid;
begin
  GridInit(G, 10, 5);
  Check('розм╕ри збережено', (G.Cols = 10) and (G.Rows = 5),
    IntToStr(G.Cols) + 'x' + IntToStr(G.Rows));

  GridPut(G, 3, 2, Ord('X'), 0);
  Check('символ покладено', G.Cell[2 * GridColsMax + 3].Ch = Ord('X'));

  GridClear(G);
  Check('очищення ставить пропуск', G.Cell[2 * GridColsMax + 3].Ch = 32);
  Check('очищення скида╓ атрибут', G.Cell[2 * GridColsMax + 3].Attr = 0);
end;

procedure TestOutOfBounds;
var
  G: TCellGrid;
  Before: LongInt;
begin
  GridInit(G, 10, 5);
  GridPut(G, 0, 0, Ord('A'), 0);
  Before := G.Cell[0].Ch;

  { Хибн╕ входи не мають н╕чого псувати. }
  GridPut(G, -1, 0, Ord('B'), 0);
  Check('в╕д''╓мна колонка не пише', G.Cell[0].Ch = Before);

  GridPut(G, 0, -1, Ord('B'), 0);
  Check('в╕д''╓мний рядок не пише', G.Cell[0].Ch = Before);

  GridPut(G, 10, 0, Ord('B'), 0);
  Check('колонка за межею не пише', G.Cell[0].Ch = Before);

  GridPut(G, 0, 5, Ord('B'), 0);
  Check('рядок за межею не пише', G.Cell[0].Ch = Before);

  { GridInit не робить с╕тку меншою за 1x1. }
  GridInit(G, 0, 0);
  Check('нульов╕ розм╕ри п╕дн╕маються до 1x1', (G.Cols = 1) and (G.Rows = 1));
  GridPut(G, 1, 0, Ord('C'), 0);
  Check('запис за межею с╕тки 1x1 не пише', G.Cell[1].Ch = 32);
end;

procedure TestGridText;
var
  G: TCellGrid;
  Last: LongInt;
begin
  GridInit(G, 20, 3);
  Last := GridText(G, 2, 1, 'abc', 0);
  Check('текст кладе першу л╕теру', G.Cell[1 * GridColsMax + 2].Ch = Ord('a'));
  Check('текст кладе останню л╕теру', G.Cell[1 * GridColsMax + 4].Ch = Ord('c'));
  Check('поверта╓ колонку за останньою л╕терою', Last = 5, IntToStr(Last));

  { Порожн╕й рядок не ма╓ н╕чого класти й не ма╓ рухати колонку. }
  Last := GridText(G, 7, 1, '', 0);
  Check('порожн╕й рядок не пише', G.Cell[1 * GridColsMax + 7].Ch = 32);
  Check('порожн╕й рядок не руха╓ колонку', Last = 7, IntToStr(Last));
end;

procedure TestPixels;
var
  G: TCellGrid;
begin
  GridInit(G, 10, 4);
  Check('ширина в п╕кселях', GridPixelW(G) = 10 * CellW, IntToStr(GridPixelW(G)));
  Check('висота в п╕кселях', GridPixelH(G) = 4 * CellH, IntToStr(GridPixelH(G)));

  GridInit(G, 0, 0);
  Check('найменша с╕тка завширшки в одну кл╕тинку', GridPixelW(G) = CellW);
  Check('найменша с╕тка заввишки в одну кл╕тинку', GridPixelH(G) = CellH);
end;

procedure TestCp437;
begin
  Check('ASCII не зм╕ню╓ться', Cp437ToUnicode(Ord('A')) = Ord('A'),
    IntToStr(Cp437ToUnicode(Ord('A'))));
  Check('кер╕вний байт да╓ пропуск', Cp437ToUnicode(0) = 32);

  { Горизонтальна риска CP437 0xC4 ма╓ стати Unicode 0x2500. }
  Check('0xC4 це горизонтальна риска', Cp437ToUnicode($C4) = $2500,
    IntToStr(Cp437ToUnicode($C4)));
  Check('риска розп╕зна╓ться як рамка', IsBoxChar(Cp437ToUnicode($C4)));
  Check('л╕тера не ╓ рамкою', not IsBoxChar(Ord('A')));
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
    WriteLn('usage: vy_cells_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_cells: самоперев╕рка');
  TestInitAndClear;
  TestOutOfBounds;
  TestGridText;
  TestPixels;
  TestCp437;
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
