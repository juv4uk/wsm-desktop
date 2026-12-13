{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Еталонна сцена M0 (#948): стіл, стрічка меню і три вікна, що накладаються.
  Вікна малюються від заднього до переднього; областей відсікання ще немає
  (віха M1), тому передні вікна просто затирають задні.

  Тексту немає: піксельний шрифт з кирилицею ще не вибрано. Назви замінені
  чорними рисками.
}
unit vy_scene;

{$mode objfpc}{$H+}

interface

uses
  vy_frame;

const
  SceneWidth = 120;
  SceneHeight = 80;

{ Назви сцен: empty, rect, desktop. }
function BuildScene(const Name: string; out F: TFrame): Boolean;

implementation

const
  CherryRows: array[0..8] of string = (
    '.....#...',
    '....#....',
    '...#.....',
    '..#####..',
    '.#######.',
    '##.######',
    '#########',
    '.#######.',
    '..#####..');

{ Кнопки справа в порядку «згорнути, розгорнути, закрити», кожна 7x7. }
procedure DrawButtons(var F: TFrame; Right, Top: LongInt);
var
  Close, Maxi, Mini, I: LongInt;
begin
  Close := Right - 8;
  Maxi := Right - 16;
  Mini := Right - 24;
  FrameRect(F, Mini, Top, Mini + 7, Top + 7, True);
  HLine(F, Mini + 2, Mini + 5, Top + 4, True);
  FrameRect(F, Maxi, Top, Maxi + 7, Top + 7, True);
  FrameRect(F, Maxi + 2, Top + 2, Maxi + 5, Top + 5, True);
  FrameRect(F, Close, Top, Close + 7, Top + 7, True);
  for I := 1 to 5 do
  begin
    FrameSet(F, Close + I, Top + I, True);
    FrameSet(F, Close + 6 - I, Top + I, True);
  end;
end;

procedure DrawWindow(var F: TFrame; X, Y, W, H: LongInt; Active: Boolean);
begin
  { тінь }
  FillRect(F, X + 2, Y + 2, X + W + 2, Y + H + 2, PatBlack);
  { тіло й рамка }
  FillRect(F, X, Y, X + W, Y + H, PatWhite);
  FrameRect(F, X, Y, X + W, Y + H, True);
  { заголовок 10 пікселів: активний у смужку, неактивний білий }
  HLine(F, X, X + W, Y + 9, True);
  if Active then
    FillRect(F, X + 1, Y + 1, X + W - 1, Y + 9, PatStripes);
  { місце під назву: біла плашка з рискою }
  FillRect(F, X + 4, Y + 1, X + 24, Y + 9, PatWhite);
  HLine(F, X + 6, X + 20, Y + 4, True);
  { кнопки справа, на білій підкладці }
  FillRect(F, X + W - 27, Y + 1, X + W - 1, Y + 9, PatWhite);
  DrawButtons(F, X + W - 3, Y + 1);
end;

function BuildScene(const Name: string; out F: TFrame): Boolean;
var
  I: LongInt;
begin
  Result := True;
  FrameInit(F, SceneWidth, SceneHeight);
  if Name = 'empty' then
    Exit;
  if Name = 'rect' then
  begin
    FillRect(F, 20, 16, 100, 64, PatGray25);
    FrameRect(F, 20, 16, 100, 64, True);
    Exit;
  end;
  if Name <> 'desktop' then
  begin
    Result := False;
    Exit;
  end;
  { стіл }
  FillRect(F, 0, 0, SceneWidth, SceneHeight, PatGray50);
  { стрічка меню: «вишня», три пункти меню }
  FillRect(F, 0, 0, SceneWidth, 10, PatWhite);
  HLine(F, 0, SceneWidth, 10, True);
  DrawSprite(F, 3, 0, CherryRows);
  for I := 0 to 2 do
    HLine(F, 18 + I * 16, 18 + I * 16 + 12, 4, True);
  { вікна від заднього до переднього }
  DrawWindow(F, 8, 16, 52, 36, False);
  DrawWindow(F, 40, 28, 56, 40, False);
  FillRect(F, 42, 40, 94, 66, PatGray25);
  DrawWindow(F, 22, 44, 44, 30, True);
  HLine(F, 26, 60, 58, True);
  HLine(F, 26, 52, 62, True);
  HLine(F, 26, 56, 66, True);
end;

end.
