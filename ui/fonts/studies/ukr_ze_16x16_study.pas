{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Дослідні накреслення української малої «з» на сітці 16×16.

  Це окремий аркуш пошуку, НЕ частина робочого шрифту «Вишнева»:
  ui/fonts/vyshneva.txt та vy_fontdata.pas не змінюються.

  Чотири власні конструкції:
    ZeWave16         — хвиля з двома асиметричними дугами;
    ZeTailed16       — діагональний рух із нижнім хвостом;
    ZeDoubleHook16   — подвійний гак із різними верхнім і нижнім просвітами;
    ZeDiagonalTail16 — окремий діагональний штрих із нижнім хвостом.

  Історичний контекст: мала ꙁ (U+A641) — засвідчена хвостата форма
  тієї самої літери; див. Unicode Technical Note #41:
  https://www.unicode.org/notes/tn41/tn41-1.pdf

  Тут запозичено лише напрям дослідження форми, не контури чи зображення.
}
unit ukr_ze_16x16_study;

{$mode objfpc}{$H+}

interface

const
  ZeGridSize = 16;

type
  TZeBitmap16 = array[0..ZeGridSize - 1] of string[ZeGridSize];

const
  { Варіант A: плавний рух, центральне звуження, нижній зворотний гак. }
  ZeWave16: TZeBitmap16 = (
    '................',
    '......######....',
    '....########....',
    '...###..........',
    '...##...........',
    '...##...........',
    '...###..........',
    '...#####........',
    '.....######.....',
    '........####....',
    '..........##....',
    '...##.....###...',
    '...##.....##....',
    '...#########....',
    '.....######.....',
    '................'
  );

  { Варіант B: виразна діагональ і хвіст; не повторює три горизонталі цифри 3. }
  ZeTailed16: TZeBitmap16 = (
    '................',
    '................',
    '....#######.....',
    '.....########...',
    '...........###..',
    '............###.',
    '..........####..',
    '.......######...',
    '.....######.....',
    '.....###........',
    '....##..........',
    '....##..........',
    '....###...####..',
    '.....#########..',
    '......####.####.',
    '............##..'
  );

  { Варіант C: два різні гаки, з'єднані зміщеною шийкою. }
  ZeDoubleHook16: TZeBitmap16 = (
    '................',
    '......######....',
    '....########....',
    '...###.....##...',
    '...##......##...',
    '...##......###..',
    '...####....##...',
    '....#########...',
    '......######....',
    '....#########...',
    '....##.....###..',
    '....##.....##...',
    '....#########...',
    '.....#######....',
    '................',
    '................'
  );

  { Варіант D: діагональний рух із нижнім хвостом; власний ескіз, не калька. }
  ZeDiagonalTail16: TZeBitmap16 = (
    '................',
    '...#######......',
    '....########....',
    '....########....',
    '........####....',
    '.......#####....',
    '......#####.....',
    '.....#####......',
    '....####........',
    '....###.........',
    '....######......',
    '....########....',
    '.....#######....',
    '.........###....',
    '................',
    '................'
  );

{ Перевіряє розмір рядків і допустимі пікселі ('#' та '.'). }
function ZeBitmap16Valid(const Glyph: TZeBitmap16): Boolean;

{ Повертає кількість зафарбованих клітин; -1 для некоректної матриці. }
function ZeBitmap16InkCount(const Glyph: TZeBitmap16): LongInt;

{ Кількість 4-зв'язних компонентів штриха; -1 для некоректної матриці. }
function ZeBitmap16ComponentCount(const Glyph: TZeBitmap16): LongInt;

{ Самоперевірка всіх трьох варіантів, їхньої відмінності й цілісності штриха. }
function ZeStudy16SelfTest: Boolean;

implementation

function ZeBitmap16Valid(const Glyph: TZeBitmap16): Boolean;
var
  X, Y: LongInt;
begin
  Result := False;
  for Y := 0 to ZeGridSize - 1 do
  begin
    if Length(Glyph[Y]) <> ZeGridSize then
      Exit;
    for X := 1 to ZeGridSize do
      if not (Glyph[Y][X] in ['#', '.']) then
        Exit;
  end;
  Result := True;
end;

function ZeBitmap16InkCount(const Glyph: TZeBitmap16): LongInt;
var
  X, Y: LongInt;
begin
  Result := -1;
  if not ZeBitmap16Valid(Glyph) then
    Exit;
  Result := 0;
  for Y := 0 to ZeGridSize - 1 do
    for X := 1 to ZeGridSize do
      if Glyph[Y][X] = '#' then
        Inc(Result);
end;

function ZeBitmap16ComponentCount(const Glyph: TZeBitmap16): LongInt;
var
  Visited: array[0..ZeGridSize - 1, 0..ZeGridSize - 1] of Boolean;
  QueueX, QueueY: array[0..ZeGridSize * ZeGridSize - 1] of LongInt;
  ScanX, ScanY, CurrentX, CurrentY, NextX, NextY, DX, DY: LongInt;
  Head, Tail: LongInt;
begin
  Result := -1;
  if not ZeBitmap16Valid(Glyph) then
    Exit;
  FillChar(Visited, SizeOf(Visited), 0);
  Result := 0;

  { 4-зв'язність: дотик лише кутами не маскує розрив штриха. }
  for ScanY := 0 to ZeGridSize - 1 do
    for ScanX := 0 to ZeGridSize - 1 do
      if (Glyph[ScanY][ScanX + 1] = '#') and not Visited[ScanY, ScanX] then
      begin
        Inc(Result);
        Head := 0;
        Tail := 1;
        QueueX[0] := ScanX;
        QueueY[0] := ScanY;
        Visited[ScanY, ScanX] := True;

        while Head < Tail do
        begin
          CurrentX := QueueX[Head];
          CurrentY := QueueY[Head];
          Inc(Head);

          for DY := -1 to 1 do
            for DX := -1 to 1 do
              if (((DX = 0) and (DY <> 0)) or ((DY = 0) and (DX <> 0))) then
              begin
                NextX := CurrentX + DX;
                NextY := CurrentY + DY;
                if (NextX >= 0) and (NextX < ZeGridSize) and
                   (NextY >= 0) and (NextY < ZeGridSize) and
                   (Glyph[NextY][NextX + 1] = '#') and
                   not Visited[NextY, NextX] then
                begin
                  Visited[NextY, NextX] := True;
                  QueueX[Tail] := NextX;
                  QueueY[Tail] := NextY;
                  Inc(Tail);
                end;
              end;
        end;
      end;
end;

function SameGlyph16(const A, B: TZeBitmap16): Boolean;
var
  Y: LongInt;
begin
  for Y := 0 to ZeGridSize - 1 do
    if A[Y] <> B[Y] then
      Exit(False);
  Result := True;
end;

function ZeStudy16SelfTest: Boolean;
begin
  Result :=
    ZeBitmap16Valid(ZeWave16) and
    ZeBitmap16Valid(ZeTailed16) and
    ZeBitmap16Valid(ZeDoubleHook16) and
    ZeBitmap16Valid(ZeDiagonalTail16) and
    (ZeBitmap16InkCount(ZeWave16) = 65) and
    (ZeBitmap16InkCount(ZeTailed16) = 70) and
    (ZeBitmap16InkCount(ZeDoubleHook16) = 83) and
    (ZeBitmap16InkCount(ZeDiagonalTail16) = 73) and
    (ZeBitmap16ComponentCount(ZeWave16) = 1) and
    (ZeBitmap16ComponentCount(ZeTailed16) = 1) and
    (ZeBitmap16ComponentCount(ZeDoubleHook16) = 1) and
    (ZeBitmap16ComponentCount(ZeDiagonalTail16) = 1) and
    (not SameGlyph16(ZeWave16, ZeTailed16)) and
    (not SameGlyph16(ZeWave16, ZeDoubleHook16)) and
    (not SameGlyph16(ZeTailed16, ZeDoubleHook16)) and
    (not SameGlyph16(ZeWave16, ZeDiagonalTail16)) and
    (not SameGlyph16(ZeTailed16, ZeDiagonalTail16)) and
    (not SameGlyph16(ZeDoubleHook16, ZeDiagonalTail16));
end;

end.
