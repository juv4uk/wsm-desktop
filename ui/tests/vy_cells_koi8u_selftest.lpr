{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест байтової сітки KOI8-U та її межі зі штатним FPC RTL. }

program vy_cells_koi8u_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils, fpwidestring, cpkoi8_u, vy_frame, vy_cells;

type
  TKoi8URawString = type AnsiString(21866);

var
  Checks: LongInt;
  Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

function CodePointForByte(Value: Byte): Cardinal;
var
  Raw: TKoi8URawString;
  Unicode: UnicodeString;
begin
  Result := $FFFFFFFF;
  SetLength(Raw, 1);
  Raw[1] := AnsiChar(Value);
  if StringCodePage(Raw) <> 21866 then
    Exit;
  Unicode := UnicodeString(Raw);
  if Length(Unicode) = 1 then
    Result := Ord(Unicode[1]);
end;

procedure TestStandardAnchors;
var
  I: LongInt;
  Cp: Cardinal;
  Seen: array[0..$FFFF] of Boolean;
  UniqueCount: LongInt;
begin
  FillChar(Seen, SizeOf(Seen), 0);
  UniqueCount := 0;
  for I := 0 to 255 do
  begin
    Cp := CodePointForByte(Byte(I));
    Check('RTL декодує байт KOI8-U ' + IntToStr(I), Cp <= $FFFF);
    if Cp <= $FFFF then
    begin
      if not Seen[Cp] then
      begin
        Seen[Cp] := True;
        Inc(UniqueCount);
      end;
    end;
    if I < 128 then
      Check('нижня половина зберігає ASCII ' + IntToStr(I), Cp = LongWord(I));
  end;
  Check('усі 256 байтів мають різні кодові точки', UniqueCount = 256);

  { Українські літери, що відрізняють KOI8-U від KOI8-R. }
  Check('A4 = є', CodePointForByte($A4) = $0454);
  Check('A6 = і', CodePointForByte($A6) = $0456);
  Check('A7 = ї', CodePointForByte($A7) = $0457);
  Check('AD = ґ', CodePointForByte($AD) = $0491);
  Check('B4 = Є', CodePointForByte($B4) = $0404);
  Check('B6 = І', CodePointForByte($B6) = $0406);
  Check('B7 = Ї', CodePointForByte($B7) = $0407);
  Check('BD = Ґ', CodePointForByte($BD) = $0490);
  Check('80 = горизонтальна риска', CodePointForByte($80) = $2500);
  Check('A5 = верхній лівий кут', CodePointForByte($A5) = $2554);
  Check('AE = нижній правий кут', CodePointForByte($AE) = $255D);
  Check('BE = перехрестя подвійних ліній', CodePointForByte($BE) = $256C);
end;

procedure TestByteGrid;
var
  G: TKoi8UGrid;
  RowBytes: array[0..GridColsMax - 1] of Byte;
  Row, Col, Index, Last: LongInt;
  Before: Byte;
begin
  Koi8UGridInit(G, GridColsMax, 4);
  Check('ширина сітки в пікселях', Koi8UGridPixelW(G) = GridColsMax * CellW);
  Check('висота сітки в пікселях', Koi8UGridPixelH(G) = 4 * CellH);

  { Усі 256 байтів кладуться без UTF-8-розбору: кожен байт займає клітинку. }
  for Row := 0 to 3 do
  begin
    for Col := 0 to GridColsMax - 1 do
    begin
      Index := Row * GridColsMax + Col;
      if Index < 256 then
        RowBytes[Col] := Byte(Index)
      else
        RowBytes[Col] := $20;
    end;
    Last := Koi8UGridText(G, 0, Row, RowBytes, AttrUnderline);
    Check('довжина рядка в байтах дорівнює числу клітинок', Last = GridColsMax);
  end;

  for Index := 0 to 255 do
    Check('сирий байт збережено без змін ' + IntToStr(Index),
      (G.Cell[Index].Value = Byte(Index)) and
      (G.Cell[Index].Attr = AttrUnderline));

  Before := G.Cell[0].Value;
  Koi8UGridPut(G, -1, 0, $C1, 0);
  Koi8UGridPut(G, 0, -1, $C1, 0);
  Koi8UGridPut(G, G.Cols, 0, $C1, 0);
  Koi8UGridPut(G, 0, G.Rows, $C1, 0);
  Check('поза межами сітки байт не змінюється', G.Cell[0].Value = Before);

  Koi8UGridClear(G);
  Check('очищення KOI8-U-сітки ставить пробіл',
    (G.Cell[0].Value = $20) and
    (G.Cell[GridColsMax * 4 - 1].Value = $20));
  Check('очищення KOI8-U-сітки скидає атрибути',
    (G.Cell[0].Attr = 0) and
    (G.Cell[GridColsMax * 4 - 1].Attr = 0));

  Koi8UGridInit(G, 0, 0);
  Check('нульові розміри обмежуються до 1x1',
    (G.Cols = 1) and (G.Rows = 1));
end;

procedure TestRendererParity;
var
  Actual, Expected: TFrame;
  KCell: TKoi8UCell;
  UCell: TCell;
  I, X, Y: LongInt;
  Same: Boolean;
begin
  { Для кожного байта KOI8-U новий шлях має малювати ту саму кодову точку,
    що й пряме перетворення FPC RTL. Таблиця кодування не дублюється. }
  for I := 0 to 255 do
  begin
    KCell.Value := Byte(I);
    KCell.Attr := I and (AttrInverse or AttrUnderline or AttrDim);
    UCell.Ch := LongInt(CodePointForByte(Byte(I)));
    UCell.Attr := KCell.Attr;

    FrameInit(Actual, CellW, CellH);
    FrameInit(Expected, CellW, CellH);
    DrawKoi8UCell(Actual, 0, 0, KCell);
    DrawCell(Expected, 0, 0, UCell);

    Same := True;
    for Y := 0 to CellH - 1 do
      for X := 0 to CellW - 1 do
        if FrameGet(Actual, X, Y) <> FrameGet(Expected, X, Y) then
          Same := False;
    Check('рендер байта збігається з RTL-шляхом ' + IntToStr(I), Same);
  end;
end;

var
  WantSelftest: Boolean;
  I: LongInt;
begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_cells_koi8u_selftest --selftest');
    Halt(2);
  end;

  Checks := 0;
  Failures := 0;
  WriteLn('vy_cells: самоперевірка KOI8-U');
  TestStandardAnchors;
  TestByteGrid;
  TestRendererParity;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures <> 0 then
    Halt(1);
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
