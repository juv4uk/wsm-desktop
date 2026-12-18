{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Сітка клітинок: поверхня для текстових програм (#948, ADR 0012).

  Програма на кшталт `fp` (IDE Free Pascal) не малює пікселів: вона кладе в сітку
  символ і атрибути кожної клітинки, а оболонка малює сітку у своєму вікні
  моноширинним шрифтом. Клітинка 7 на 9 пікселів: літера «Вишневої» по центру
  (ширина до 6) і порожній правий стовпець. Рамки й блоки малюються кодом, а не
  шрифтом, тому з'єднуються без розривів.

  Атрибути: інверсія, підкреслення, притемнення. Жирний зарезервований і поки малюється
  як звичайний: подвоєння на піксель склеює густі літери (ш, щ, ф) у чорні плями.
  Колір у 1-бітному екрані зводиться до цих атрибутів.
}
unit vy_cells;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

const
  CellW = 7;
  CellH = 9;
  GridColsMax = 80;
  GridRowsMax = 30;

  AttrInverse = 1;
  AttrBold = 2;   { зарезервовано, малюється як звичайний }
  AttrUnderline = 4;
  AttrDim = 8;

type
  TCell = record
    Ch: LongInt;     { код Unicode; 0 і 32 це порожня клітинка }
    Attr: LongInt;   { сума Attr... }
  end;

  TCellGrid = record
    Cols, Rows: LongInt;
    Cell: array[0..GridColsMax * GridRowsMax - 1] of TCell;
  end;
  PCellGrid = ^TCellGrid;

{ Внутрішня байтова поверхня KOI8-U. Символ клітинки — рівно один
  стандартний байт KOI8-U; Unicode-кодову точку отримуємо лише під час
  малювання через штатний FPC RTL. Цей тип не приймає UTF-8. }
  TKoi8UCell = record
    Value: Byte;      { незмінений байт KOI8-U }
    Attr: LongInt;    { сума Attr... }
  end;

  TKoi8UGrid = record
    Cols, Rows: LongInt;
    Cell: array[0..GridColsMax * GridRowsMax - 1] of TKoi8UCell;
  end;



type
  { Типізований рядок має CP 21866 у метаданих; таблиця належить FPC RTL. }
  TKoi8URawString = type AnsiString(21866);

var
  Koi8UCodePointMap: array[0..255] of Cardinal;

procedure BuildKoi8UCodePointMap;
var
  Encoded: TKoi8URawString;
  Decoded: UnicodeString;
  I: LongInt;
begin
  for I := 0 to 255 do
    Koi8UCodePointMap[I] := $FFFD;
  SetLength(Encoded, 256);
  for I := 0 to 255 do
    Encoded[I + 1] := AnsiChar(I);
  { Єдине джерело перетворення — штатні cpkoi8_u + fpwidestring.
    Кеш нижче лише зберігає результат RTL для рендерера; власної
    таблиці кодування в джерелі немає. }
  Decoded := UnicodeString(Encoded);
  if Length(Decoded) = 256 then
    for I := 0 to 255 do
      Koi8UCodePointMap[I] := Ord(Decoded[I + 1]);
end;

function Koi8UCodePoint(Value: Byte): Cardinal;
begin
  Result := Koi8UCodePointMap[Value];
end;

procedure GridInit(var G: TCellGrid; Cols, Rows: LongInt);
procedure GridClear(var G: TCellGrid);
{ Кладе символ у клітинку; поза сіткою нічого не робить. }
procedure GridPut(var G: TCellGrid; Col, Row, Ch, Attr: LongInt);
{ Кладе рядок UTF-8 від клітинки (Col, Row); повертає Col за останньою літерою. }
function GridText(var G: TCellGrid; Col, Row: LongInt; const S: string; Attr: LongInt): LongInt;
{ Пікселі, які займає сітка. }
function GridPixelW(const G: TCellGrid): LongInt;
function GridPixelH(const G: TCellGrid): LongInt;
{ Одна клітинка в пікселях (X, Y лівий верхній кут). }
procedure DrawCell(var F: TFrame; X, Y: LongInt; const C: TCell);
{ Уся сітка з лівим верхнім кутом (X, Y). }
procedure DrawGrid(var F: TFrame; X, Y: LongInt; const G: TCellGrid);
{ Чи малює клітинка цей символ сама (рамки, блоки). }
function IsBoxChar(Code: LongInt): Boolean;
{ Код CP437 (так Free Vision кладе символи) у Unicode. }
function Cp437ToUnicode(B: LongInt): LongInt;

{ Нова сітка приймає лише байти KOI8-U: один байт — одна клітинка.
  Вона відокремлена від сумісного Unicode/UTF-8 TCellGrid. }
procedure Koi8UGridInit(var G: TKoi8UGrid; Cols, Rows: LongInt);
procedure Koi8UGridClear(var G: TKoi8UGrid);
procedure Koi8UGridPut(var G: TKoi8UGrid; Col, Row: LongInt;
  Value: Byte; Attr: LongInt);
function Koi8UGridText(var G: TKoi8UGrid; Col, Row: LongInt;
  const Bytes: array of Byte; Attr: LongInt): LongInt;
function Koi8UGridPixelW(const G: TKoi8UGrid): LongInt;
function Koi8UGridPixelH(const G: TKoi8UGrid): LongInt;
procedure DrawKoi8UCell(var F: TFrame; X, Y: LongInt; const C: TKoi8UCell);
procedure DrawKoi8UGrid(var F: TFrame; X, Y: LongInt; const G: TKoi8UGrid);

implementation

uses
  vy_text, fpwidestring, cpkoi8_u;

procedure GridInit(var G: TCellGrid; Cols, Rows: LongInt);
begin
  if Cols < 1 then Cols := 1;
  if Cols > GridColsMax then Cols := GridColsMax;
  if Rows < 1 then Rows := 1;
  if Rows > GridRowsMax then Rows := GridRowsMax;
  G.Cols := Cols;
  G.Rows := Rows;
  GridClear(G);
end;

procedure GridClear(var G: TCellGrid);
var
  I: LongInt;
begin
  for I := 0 to High(G.Cell) do
  begin
    G.Cell[I].Ch := 32;
    G.Cell[I].Attr := 0;
  end;
end;

procedure GridPut(var G: TCellGrid; Col, Row, Ch, Attr: LongInt);
begin
  if (Col < 0) or (Col >= G.Cols) or (Row < 0) or (Row >= G.Rows) then
    Exit;
  G.Cell[Row * GridColsMax + Col].Ch := Ch;
  G.Cell[Row * GridColsMax + Col].Attr := Attr;
end;

function GridText(var G: TCellGrid; Col, Row: LongInt; const S: string; Attr: LongInt): LongInt;
var
  P: LongInt;
begin
  P := 1;
  while P <= Length(S) do
  begin
    GridPut(G, Col, Row, NextCodePoint(S, P), Attr);
    Inc(Col);
  end;
  Result := Col;
end;

function GridPixelW(const G: TCellGrid): LongInt;
begin
  Result := G.Cols * CellW;
end;

function GridPixelH(const G: TCellGrid): LongInt;
begin
  Result := G.Rows * CellH;
end;

{ ---- рамки ---- }

type
  TBoxDef = record
    Code: LongInt;
    L, R, U, D: Byte;   { 0 немає, 1 одинарна, 2 подвійна }
  end;

const
  BoxDefs: array[0..43] of TBoxDef = (
    (Code: $2500; L: 1; R: 1; U: 0; D: 0), (Code: $2502; L: 0; R: 0; U: 1; D: 1),
    (Code: $250C; L: 0; R: 1; U: 0; D: 1), (Code: $2510; L: 1; R: 0; U: 0; D: 1),
    (Code: $2514; L: 0; R: 1; U: 1; D: 0), (Code: $2518; L: 1; R: 0; U: 1; D: 0),
    (Code: $251C; L: 0; R: 1; U: 1; D: 1), (Code: $2524; L: 1; R: 0; U: 1; D: 1),
    (Code: $252C; L: 1; R: 1; U: 0; D: 1), (Code: $2534; L: 1; R: 1; U: 1; D: 0),
    (Code: $253C; L: 1; R: 1; U: 1; D: 1),
    (Code: $2550; L: 2; R: 2; U: 0; D: 0), (Code: $2551; L: 0; R: 0; U: 2; D: 2),
    (Code: $2552; L: 0; R: 2; U: 0; D: 1), (Code: $2553; L: 0; R: 1; U: 0; D: 2),
    (Code: $2554; L: 0; R: 2; U: 0; D: 2), (Code: $2555; L: 2; R: 0; U: 0; D: 1),
    (Code: $2556; L: 1; R: 0; U: 0; D: 2), (Code: $2557; L: 2; R: 0; U: 0; D: 2),
    (Code: $2558; L: 0; R: 2; U: 1; D: 0), (Code: $2559; L: 0; R: 1; U: 2; D: 0),
    (Code: $255A; L: 0; R: 2; U: 2; D: 0), (Code: $255B; L: 2; R: 0; U: 1; D: 0),
    (Code: $255C; L: 1; R: 0; U: 2; D: 0), (Code: $255D; L: 2; R: 0; U: 2; D: 0),
    (Code: $255E; L: 0; R: 2; U: 1; D: 1), (Code: $255F; L: 0; R: 1; U: 2; D: 2),
    (Code: $2560; L: 0; R: 2; U: 2; D: 2), (Code: $2561; L: 2; R: 0; U: 1; D: 1),
    (Code: $2562; L: 1; R: 0; U: 2; D: 2), (Code: $2563; L: 2; R: 0; U: 2; D: 2),
    (Code: $2564; L: 2; R: 2; U: 0; D: 1), (Code: $2565; L: 1; R: 1; U: 0; D: 2),
    (Code: $2566; L: 2; R: 2; U: 0; D: 2), (Code: $2567; L: 2; R: 2; U: 1; D: 0),
    (Code: $2568; L: 1; R: 1; U: 2; D: 0), (Code: $2569; L: 2; R: 2; U: 2; D: 0),
    (Code: $256A; L: 2; R: 2; U: 1; D: 1), (Code: $256B; L: 1; R: 1; U: 2; D: 2),
    (Code: $256C; L: 2; R: 2; U: 2; D: 2),
    (Code: $2574; L: 1; R: 0; U: 0; D: 0), (Code: $2575; L: 0; R: 0; U: 1; D: 0),
    (Code: $2576; L: 0; R: 1; U: 0; D: 0), (Code: $2577; L: 0; R: 0; U: 0; D: 1));

  CenterX = 3;
  CenterY = 4;

function FindBox(Code: LongInt; out B: TBoxDef): Boolean;
var
  I: LongInt;
begin
  for I := 0 to High(BoxDefs) do
    if BoxDefs[I].Code = Code then
    begin
      B := BoxDefs[I];
      Exit(True);
    end;
  Result := False;
end;

function IsBlockChar(Code: LongInt): Boolean;
begin
  Result := (Code = $2580) or (Code = $2584) or (Code = $2588) or (Code = $258C) or
            (Code = $2590) or (Code = $2591) or (Code = $2592) or (Code = $2593);
end;

function IsBoxChar(Code: LongInt): Boolean;
var
  B: TBoxDef;
begin
  Result := FindBox(Code, B) or IsBlockChar(Code);
end;

{ Піксель клітинки (Px, Py) належить рамці B? Лінії будуються з чотирьох рук;
  кінець штриха на центрі залежить від перпендикулярних рук (див. ui/README.md). }
function BoxPixel(const B: TBoxDef; Px, Py: LongInt): Boolean;
var
  VMin, VMax, HMin, HMax, Y0, Y1, X0, X1: LongInt;
  MaxV, MaxH: Byte;

  function HasRow(W: Byte; Y: LongInt): Boolean;
  begin
    Result := ((W = 1) and (Y = CenterY)) or ((W = 2) and ((Y = CenterY - 1) or (Y = CenterY + 1)));
  end;

  function HasCol(W: Byte; X: LongInt): Boolean;
  begin
    Result := ((W = 1) and (X = CenterX)) or ((W = 2) and ((X = CenterX - 1) or (X = CenterX + 1)));
  end;

  function SideV(Y: LongInt): Byte;   { вертикальна рука з того боку осі, де рядок Y }
  begin
    if Y < CenterY then Result := B.U
    else if Y > CenterY then Result := B.D
    else if B.U > B.D then Result := B.U
    else Result := B.D;
  end;

  function SideH(X: LongInt): Byte;
  begin
    if X < CenterX then Result := B.L
    else if X > CenterX then Result := B.R
    else if B.L > B.R then Result := B.L
    else Result := B.R;
  end;

begin
  Result := False;
  MaxV := B.U;
  if B.D > MaxV then MaxV := B.D;
  MaxH := B.L;
  if B.R > MaxH then MaxH := B.R;
  if MaxV = 2 then begin VMin := CenterX - 1; VMax := CenterX + 1; end
  else begin VMin := CenterX; VMax := CenterX; end;
  if MaxH = 2 then begin HMin := CenterY - 1; HMax := CenterY + 1; end
  else begin HMin := CenterY; HMax := CenterY; end;

  { горизонтальні руки }
  if (B.L > 0) and HasRow(B.L, Py) then
  begin
    if MaxV = 0 then
      X1 := CenterX
    else if SideV(Py) > 0 then
      X1 := VMin
    else
      X1 := VMax;
    if (MaxV = 0) and (B.R > 0) then
      X1 := CenterX;
    if Px <= X1 then Exit(True);
  end;
  if (B.R > 0) and HasRow(B.R, Py) then
  begin
    if MaxV = 0 then
      X0 := CenterX
    else if SideV(Py) > 0 then
      X0 := VMax
    else
      X0 := VMin;
    if Px >= X0 then Exit(True);
  end;
  { вертикальні руки }
  if (B.U > 0) and HasCol(B.U, Px) then
  begin
    if MaxH = 0 then
      Y1 := CenterY
    else if SideH(Px) > 0 then
      Y1 := HMin
    else
      Y1 := HMax;
    if Py <= Y1 then Exit(True);
  end;
  if (B.D > 0) and HasCol(B.D, Px) then
  begin
    if MaxH = 0 then
      Y0 := CenterY
    else if SideH(Px) > 0 then
      Y0 := HMax
    else
      Y0 := HMin;
    if Py >= Y0 then Exit(True);
  end;
end;

function BlockPixel(Code, Px, Py: LongInt): Boolean;
begin
  case Code of
    $2580: Result := Py < 4;
    $2584: Result := Py >= 5;
    $2588: Result := True;
    $258C: Result := Px < 3;
    $2590: Result := Px >= 4;
    $2591: Result := (((Px + 2 * Py) and 3) = 0);
    $2592: Result := ((Px + Py) and 1) = 0;
    $2593: Result := (((Px + 2 * Py) and 3) <> 0);
  else
    Result := False;
  end;
end;

{ ---- CP437 ---- }

const
  {$I vy_cp437.inc}

function Cp437ToUnicode(B: LongInt): LongInt;
begin
  if (B >= 32) and (B < 127) then
    Result := B
  else if (B >= 128) and (B <= 255) then
    Result := Cp437High[B - 128]
  else
    Result := 32;
end;

{ ---- малювання ---- }

function Utf8Of(Code: LongInt): string;
begin
  if Code < $80 then
    Result := Chr(Code)
  else if Code < $800 then
    Result := Chr($C0 or (Code shr 6)) + Chr($80 or (Code and $3F))
  else if Code < $10000 then
    Result := Chr($E0 or (Code shr 12)) + Chr($80 or ((Code shr 6) and $3F)) + Chr($80 or (Code and $3F))
  else
    Result := Chr($F0 or (Code shr 18)) + Chr($80 or ((Code shr 12) and $3F)) +
              Chr($80 or ((Code shr 6) and $3F)) + Chr($80 or (Code and $3F));
end;

procedure DrawCell(var F: TFrame; X, Y: LongInt; const C: TCell);
var
  Inv: Boolean;
  B: TBoxDef;
  Px, Py, Gx, W: LongInt;
  S: string;
  Ink: Boolean;

  procedure Dot(DX, DY: LongInt);
  begin
    FillRect(F, X + DX, Y + DY, X + DX + 1, Y + DY + 1, PatBlack);
  end;
  procedure DotWhite(DX, DY: LongInt);
  begin
    FillRect(F, X + DX, Y + DY, X + DX + 1, Y + DY + 1, PatWhite);
  end;

begin
  Inv := (C.Attr and AttrInverse) <> 0;
  if Inv then
    FillRect(F, X, Y, X + CellW, Y + CellH, PatBlack)
  else
    FillRect(F, X, Y, X + CellW, Y + CellH, PatWhite);
  Ink := not Inv;   { True: чорні пікселі на білому; False: білі на чорному }
  if (C.Ch = 0) or (C.Ch = 32) then
  begin
    if (C.Attr and AttrUnderline) <> 0 then
      for Px := 0 to CellW - 1 do
        if Ink then Dot(Px, CellH - 1) else DotWhite(Px, CellH - 1);
    Exit;
  end;
  if FindBox(C.Ch, B) then
  begin
    for Py := 0 to CellH - 1 do
      for Px := 0 to CellW - 1 do
        if BoxPixel(B, Px, Py) then
          if Ink then Dot(Px, Py) else DotWhite(Px, Py);
  end
  else if IsBlockChar(C.Ch) then
  begin
    for Py := 0 to CellH - 1 do
      for Px := 0 to CellW - 1 do
        if BlockPixel(C.Ch, Px, Py) then
          if Ink then Dot(Px, Py) else DotWhite(Px, Py);
  end
  else
  begin
    S := Utf8Of(C.Ch);
    W := GlyphW(C.Ch);
    Gx := (6 - W) div 2;
    if Gx < 0 then Gx := 0;
    if (C.Attr and AttrDim) <> 0 then
      DrawTextDim(F, X + Gx, Y, S)
    else
    begin
      DrawText(F, X + Gx, Y, S, Ink);
    end;
  end;
  if (C.Attr and AttrUnderline) <> 0 then
    for Px := 0 to CellW - 1 do
      if Ink then Dot(Px, CellH - 1) else DotWhite(Px, CellH - 1);
end;

procedure DrawGrid(var F: TFrame; X, Y: LongInt; const G: TCellGrid);
var
  Col, Row: LongInt;
begin
  for Row := 0 to G.Rows - 1 do
    for Col := 0 to G.Cols - 1 do
      DrawCell(F, X + Col * CellW, Y + Row * CellH, G.Cell[Row * GridColsMax + Col]);
end;

procedure Koi8UGridInit(var G: TKoi8UGrid; Cols, Rows: LongInt);
begin
  if Cols < 1 then Cols := 1;
  if Cols > GridColsMax then Cols := GridColsMax;
  if Rows < 1 then Rows := 1;
  if Rows > GridRowsMax then Rows := GridRowsMax;
  G.Cols := Cols;
  G.Rows := Rows;
  Koi8UGridClear(G);
end;

procedure Koi8UGridClear(var G: TKoi8UGrid);
var
  I: LongInt;
begin
  for I := 0 to High(G.Cell) do
  begin
    G.Cell[I].Value := $20;
    G.Cell[I].Attr := 0;
  end;
end;

procedure Koi8UGridPut(var G: TKoi8UGrid; Col, Row: LongInt;
  Value: Byte; Attr: LongInt);
begin
  if (Col < 0) or (Col >= G.Cols) or (Row < 0) or (Row >= G.Rows) then
    Exit;
  G.Cell[Row * GridColsMax + Col].Value := Value;
  G.Cell[Row * GridColsMax + Col].Attr := Attr;
end;

function Koi8UGridText(var G: TKoi8UGrid; Col, Row: LongInt;
  const Bytes: array of Byte; Attr: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(Bytes) do
  begin
    Koi8UGridPut(G, Col, Row, Bytes[I], Attr);
    Inc(Col);
  end;
  Result := Col;
end;

function Koi8UGridPixelW(const G: TKoi8UGrid): LongInt;
begin
  Result := G.Cols * CellW;
end;

function Koi8UGridPixelH(const G: TKoi8UGrid): LongInt;
begin
  Result := G.Rows * CellH;
end;

procedure DrawKoi8UCell(var F: TFrame; X, Y: LongInt; const C: TKoi8UCell);
var
  UnicodeCell: TCell;
begin
  { Сирий байт лишається в TKoi8UCell. Кодову точку на межі малювання
    дає штатне перетворення FPC RTL cpkoi8_u + fpwidestring. }
  UnicodeCell.Ch := LongInt(Koi8UCodePoint(C.Value));
  UnicodeCell.Attr := C.Attr;
  DrawCell(F, X, Y, UnicodeCell);
end;

procedure DrawKoi8UGrid(var F: TFrame; X, Y: LongInt; const G: TKoi8UGrid);
var
  Col, Row: LongInt;
begin
  for Row := 0 to G.Rows - 1 do
    for Col := 0 to G.Cols - 1 do
      DrawKoi8UCell(F, X + Col * CellW, Y + Row * CellH,
        G.Cell[Row * GridColsMax + Col]);
end;

initialization
  { Побудувати кеш один раз до запуску UI-подій; це також уникає гонки
    першого декодування, якщо рендерер буде викликано з кількох потоків. }
  BuildKoi8UCodePointMap;

end.
