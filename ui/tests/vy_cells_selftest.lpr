{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самоперев╕рка с╕тки кл╕тинок (vy_cells): граничн╕ випадки й хибн╕ входи.

  Запуск: vy_cells_selftest --selftest }

program vy_cells_selftest;

{$mode objfpc}{$H+}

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
  Check(#$D2#$CF#$DA#$CD#$A6#$D2#$C9' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'', (G.Cols = 10) and (G.Rows = 5),
    IntToStr(G.Cols) + 'x' + IntToStr(G.Rows));

  GridPut(G, 3, 2, Ord('X'), 0);
  Check(#$D3#$C9#$CD#$D7#$CF#$CC' '#$D0#$CF#$CB#$CC#$C1#$C4#$C5#$CE#$CF'', G.Cell[2 * GridColsMax + 3].Ch = Ord('X'));

  GridClear(G);
  Check(#$CF#$DE#$C9#$DD#$C5#$CE#$CE#$D1' '#$D3#$D4#$C1#$D7#$C9#$D4#$D8' '#$D0#$D2#$CF#$D0#$D5#$D3#$CB'', G.Cell[2 * GridColsMax + 3].Ch = 32);
  Check(#$CF#$DE#$C9#$DD#$C5#$CE#$CE#$D1' '#$D3#$CB#$C9#$C4#$C1#$A4' '#$C1#$D4#$D2#$C9#$C2#$D5#$D4'', G.Cell[2 * GridColsMax + 3].Attr = 0);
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
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$CB#$CF#$CC#$CF#$CE#$CB#$C1' '#$CE#$C5' '#$D0#$C9#$DB#$C5'', G.Cell[0].Ch = Before);

  GridPut(G, 0, -1, Ord('B'), 0);
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$D0#$C9#$DB#$C5'', G.Cell[0].Ch = Before);

  GridPut(G, 10, 0, Ord('B'), 0);
  Check(#$CB#$CF#$CC#$CF#$CE#$CB#$C1' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$CE#$C5' '#$D0#$C9#$DB#$C5'', G.Cell[0].Ch = Before);

  GridPut(G, 0, 5, Ord('B'), 0);
  Check(#$D2#$D1#$C4#$CF#$CB' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$CE#$C5' '#$D0#$C9#$DB#$C5'', G.Cell[0].Ch = Before);

  { GridInit не робить с╕тку меншою за 1x1. }
  GridInit(G, 0, 0);
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$A6' '#$D2#$CF#$DA#$CD#$A6#$D2#$C9' '#$D0#$A6#$C4#$CE#$A6#$CD#$C1#$C0#$D4#$D8#$D3#$D1' '#$C4#$CF' 1x1', (G.Cols = 1) and (G.Rows = 1));
  GridPut(G, 1, 0, Ord('C'), 0);
  Check(#$DA#$C1#$D0#$C9#$D3' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$D3#$A6#$D4#$CB#$C9' 1x1 '#$CE#$C5' '#$D0#$C9#$DB#$C5'', G.Cell[1].Ch = 32);
end;

procedure TestGridText;
var
  G: TCellGrid;
  Last: LongInt;
begin
  GridInit(G, 20, 3);
  Last := GridText(G, 2, 1, 'abc', 0);
  Check(#$D4#$C5#$CB#$D3#$D4' '#$CB#$CC#$C1#$C4#$C5' '#$D0#$C5#$D2#$DB#$D5' '#$CC#$A6#$D4#$C5#$D2#$D5'', G.Cell[1 * GridColsMax + 2].Ch = Ord('a'));
  Check(#$D4#$C5#$CB#$D3#$D4' '#$CB#$CC#$C1#$C4#$C5' '#$CF#$D3#$D4#$C1#$CE#$CE#$C0' '#$CC#$A6#$D4#$C5#$D2#$D5'', G.Cell[1 * GridColsMax + 4].Ch = Ord('c'));
  Check(#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CB#$CF#$CC#$CF#$CE#$CB#$D5' '#$DA#$C1' '#$CF#$D3#$D4#$C1#$CE#$CE#$D8#$CF#$C0' '#$CC#$A6#$D4#$C5#$D2#$CF#$C0'', Last = 5, IntToStr(Last));

  { Порожн╕й рядок не ма╓ н╕чого класти й не ма╓ рухати колонку. }
  Last := GridText(G, 7, 1, '', 0);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$D0#$C9#$DB#$C5'', G.Cell[1 * GridColsMax + 7].Ch = 32);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$CE#$C5' '#$D2#$D5#$C8#$C1#$A4' '#$CB#$CF#$CC#$CF#$CE#$CB#$D5'', Last = 7, IntToStr(Last));
end;

procedure TestPixels;
var
  G: TCellGrid;
begin
  GridInit(G, 10, 4);
  Check(#$DB#$C9#$D2#$C9#$CE#$C1' '#$D7' '#$D0#$A6#$CB#$D3#$C5#$CC#$D1#$C8'', GridPixelW(G) = 10 * CellW, IntToStr(GridPixelW(G)));
  Check(#$D7#$C9#$D3#$CF#$D4#$C1' '#$D7' '#$D0#$A6#$CB#$D3#$C5#$CC#$D1#$C8'', GridPixelH(G) = 4 * CellH, IntToStr(GridPixelH(G)));

  GridInit(G, 0, 0);
  Check(#$CE#$C1#$CA#$CD#$C5#$CE#$DB#$C1' '#$D3#$A6#$D4#$CB#$C1' '#$DA#$C1#$D7#$DB#$C9#$D2#$DB#$CB#$C9' '#$D7' '#$CF#$C4#$CE#$D5' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$D5'', GridPixelW(G) = CellW);
  Check(#$CE#$C1#$CA#$CD#$C5#$CE#$DB#$C1' '#$D3#$A6#$D4#$CB#$C1' '#$DA#$C1#$D7#$D7#$C9#$DB#$CB#$C9' '#$D7' '#$CF#$C4#$CE#$D5' '#$CB#$CC#$A6#$D4#$C9#$CE#$CB#$D5'', GridPixelH(G) = CellH);
end;

procedure TestCp437;
begin
  Check('ASCII '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4#$D4#$D8#$D3#$D1'', Cp437ToUnicode(Ord('A')) = Ord('A'),
    IntToStr(Cp437ToUnicode(Ord('A'))));
  Check(#$CB#$C5#$D2#$A6#$D7#$CE#$C9#$CA' '#$C2#$C1#$CA#$D4' '#$C4#$C1#$A4' '#$D0#$D2#$CF#$D0#$D5#$D3#$CB'', Cp437ToUnicode(0) = 32);

  { Горизонтальна риска CP437 0xC4 ма╓ стати Unicode 0x2500. }
  Check('0xC4 '#$C3#$C5' '#$C7#$CF#$D2#$C9#$DA#$CF#$CE#$D4#$C1#$CC#$D8#$CE#$C1' '#$D2#$C9#$D3#$CB#$C1'', Cp437ToUnicode($C4) = $2500,
    IntToStr(Cp437ToUnicode($C4)));
  Check(#$D2#$C9#$D3#$CB#$C1' '#$D2#$CF#$DA#$D0#$A6#$DA#$CE#$C1#$A4#$D4#$D8#$D3#$D1' '#$D1#$CB' '#$D2#$C1#$CD#$CB#$C1'', IsBoxChar(Cp437ToUnicode($C4)));
  Check(#$CC#$A6#$D4#$C5#$D2#$C1' '#$CE#$C5' '#$A4' '#$D2#$C1#$CD#$CB#$CF#$C0'', not IsBoxChar(Ord('A')));
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_cells_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_cells: '#$D3#$C1#$CD#$CF#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'');
  TestInitAndClear;
  TestOutOfBounds;
  TestGridText;
  TestPixels;
  TestCp437;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(0);
end.
