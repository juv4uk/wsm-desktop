{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$codepage koi8-u}
{
  Досл╕дн╕ накреслення укра╖нсько╖ мало╖ "з" на с╕тц╕ 16x16.

  Це окремий аркуш пошуку, НЕ частина робочого шрифту "Вишнева":
  ui/fonts/vyshneva.txt та vy_fontdata.pas не зм╕нюються.

  Три власн╕ конструкц╕╖:
    ZeWave16       - хвиля з двома асиметричними дугами;
    ZeTailed16     - д╕агональний рух ╕з нижн╕м хвостом;
    ZeDoubleHook16 - подв╕йний гак ╕з р╕зними верхн╕м ╕ нижн╕м просв╕тами.

  ╤сторичний контекст: мала U+A641 (U+A641) - засв╕дчена хвостата форма
  т╕╓╖ само╖ л╕тери; див. Unicode Technical Note #41:
  https://www.unicode.org/notes/tn41/tn41-1.pdf

  Тут запозичено лише напрям досл╕дження форми, не контури чи зображення.
}
unit ukr_ze_16x16_study;

{$mode objfpc}{$H+}

interface

const
  ZeGridSize = 16;

type
  TZeBitmap16 = array[0..ZeGridSize - 1] of string[ZeGridSize];

const
  { Вар╕ант A: плавний рух, центральне звуження, нижн╕й зворотний гак. }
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

  { Вар╕ант B: виразна д╕агональ ╕ хв╕ст; не повторю╓ три горизонтал╕ цифри 3. }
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

  { Вар╕ант C: два р╕зн╕ гаки, з'╓днан╕ зм╕щеною шийкою. }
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

{ Перев╕ря╓ розм╕р рядк╕в ╕ допустим╕ п╕ксел╕ ('#' та '.'). }
function ZeBitmap16Valid(const Glyph: TZeBitmap16): Boolean;

{ Поверта╓ к╕льк╕сть зафарбованих кл╕тин; -1 для некоректно╖ матриц╕. }
function ZeBitmap16InkCount(const Glyph: TZeBitmap16): LongInt;

{ К╕льк╕сть 4-зв'язних компонент╕в штриха; -1 для некоректно╖ матриц╕. }
function ZeBitmap16ComponentCount(const Glyph: TZeBitmap16): LongInt;

{ Самоперев╕рка вс╕х трьох вар╕ант╕в, ╖хньо╖ в╕дм╕нност╕ й ц╕л╕сност╕ штриха. }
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

  { 4-зв'язн╕сть: дотик лише кутами не маску╓ розрив штриха. }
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
    (ZeBitmap16InkCount(ZeWave16) = 65) and
    (ZeBitmap16InkCount(ZeTailed16) = 70) and
    (ZeBitmap16InkCount(ZeDoubleHook16) = 83) and
    (ZeBitmap16ComponentCount(ZeWave16) = 1) and
    (ZeBitmap16ComponentCount(ZeTailed16) = 1) and
    (ZeBitmap16ComponentCount(ZeDoubleHook16) = 1) and
    (not SameGlyph16(ZeWave16, ZeTailed16)) and
    (not SameGlyph16(ZeWave16, ZeDoubleHook16)) and
    (not SameGlyph16(ZeTailed16, ZeDoubleHook16));
end;

end.
