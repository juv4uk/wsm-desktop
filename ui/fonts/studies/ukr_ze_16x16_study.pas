{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Дослідні накреслення української малої «з» на сітці 16×16.

  Це окремий аркуш пошуку, НЕ частина робочого шрифту «Вишнева»:
  ui/fonts/vyshneva.txt та vy_fontdata.pas не змінюються.

  Три власні конструкції:
    ZeWave16       — хвиля з двома асиметричними дугами;
    ZeTailed16     — діагональний рух із нижнім хвостом;
    ZeDoubleHook16 — подвійний гак із різними верхнім і нижнім просвітами.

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
    '....##.....###...',
    '....##.....##....',
    '....#########...',
    '.....#######.....',
    '................',
    '................'
  );

{ Перевіряє розмір рядків і допустимі пікселі ('#' та '.'). }
function ZeBitmap16Valid(const Glyph: TZeBitmap16): Boolean;

{ Самоперевірка всіх трьох варіантів і їхньої відмінності. }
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
    (not SameGlyph16(ZeWave16, ZeTailed16)) and
    (not SameGlyph16(ZeWave16, ZeDoubleHook16)) and
    (not SameGlyph16(ZeTailed16, ZeDoubleHook16));
end;

end.
