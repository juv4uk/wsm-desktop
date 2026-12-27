{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Контекстне меню "вуса" (ADR 0030): чиста логіка без малювання й без файлів.

  Від носика під вказівником розходяться по три котячі вуса ліворуч і праворуч.
  Кожен вус це кнопка дії або підменю: підменю відкривається новими вусами на
  кінці вуса. Напрям визначається цілими числами: порівнянням |dx| і |dy|.
  Рух прямо вгору чи вниз нічого не вибирає. Ім'я модуля лишилося від "зорі".
  Над носиком двоє котячих очей: у них заховані пасхалки.
}
unit vy_star;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  StarDirCount = 8;
  { напрямки на екрані (Y вниз): 0 схід, 1 північний схід, 2 північ, 3 північний захід,
    4 захід, 5 південний захід, 6 південь, 7 південний схід }
  StarDX: array[0..StarDirCount - 1] of LongInt = (1, 1, 0, -1, -1, -1, 0, 1);
  StarDY: array[0..StarDirCount - 1] of LongInt = (0, -1, -1, -1, 0, 1, 1, 1);

  { Кінці вусів відносно носика, за напрямком. 2 і 6 (вгору й вниз) вусів не мають. }
  StarTipDX: array[0..StarDirCount - 1] of LongInt = (58, 52, 0, -52, -58, -52, 0, 52);
  StarTipDY: array[0..StarDirCount - 1] of LongInt = (0, -26, 0, -26, 0, 26, 0, 26);

  StarReach = 44;   { стільки вбік досить, щоб вус із підменю розкрився }
  StarDead = 12;    { радіус носика: в ньому нічого не вибрано }
  StarEyeDX = 13;   { очі ліворуч і праворуч над носиком }
  StarEyeDY = -20;
  StarEyeR = 8;
  seLeft = 1;       { присвята Шоколадці }
  seRight = 2;      { добре слово від кота }

  stMenuRoot = 0;
  stMenuZoom = 1;
  stMenuGo = 2;
  StarMenuCount = 3;       { сталі меню столу }
  stMenuApp = 3;           { вуса активної програми: складаються перед відкриттям (vy_app) }
  StarAppMax = 6;          { стільки вусів на носику }

  { дії: 0 нічого, 100.. масштаб (індекс рівня), 200.. "Перейти до" (індекс точки),
    300 "На місце", 301 діалог "Стіл" }
  saNone = 0;
  saZoom = 100;
  saGo = 200;
  saHome = 300;
  saDesk = 301;
  saApp = 400;             { 400 + номер дії програми }

  StarZoomCount = 5;
  StarZoomLevel: array[0..StarZoomCount - 1] of LongInt = (0, 5, 10, 15, 21);
  StarZoomName: array[0..StarZoomCount - 1] of string = (
    'Зблизька (1:1)', 'Близько', 'Звичайний', 'Далеко', 'Уся галактика');

type
  TStarItem = record
    Dir: LongInt;        { напрямок променя }
    { string[64], а не string[24]: підписи це UTF-8, кирилична літера це два
      байти, тож "Центр галактики" (30 байтів) обрізалося посеред символу й
      перетворювалося на U+FFFD. Перевіряє vy_star_selftest. }
    Text: string[64];
    Act: LongInt;        { дія для листка }
    Sub: LongInt;        { номер підменю або -1 }
  end;

{ Напрям 0..7 за зсувом від носика; -1 у носику та прямо вгору чи вниз. }
function StarDirection(DX, DY: LongInt): LongInt;
{ Око під вказівником: seLeft, seRight або 0. }
function StarEye(DX, DY: LongInt): LongInt;
{ Скільки променів у меню. }
function StarItemCount(Menu: LongInt): LongInt;
function StarItem(Menu, K: LongInt): TStarItem;
{ Індекс променя в напрямку Dir або -1. }
function StarFind(Menu, Dir: LongInt): LongInt;
{ Наповнення stMenuApp: вуса займаються згори вниз, спершу праворуч. }
procedure StarAppClear;
procedure StarAppAdd(const Text: string; Act: LongInt);

implementation

uses
  vy_galaxy;

function StarDirection(DX, DY: LongInt): LongInt;
var
  AX, AY: Int64;
begin
  StarDirection := -1;
  if Int64(DX) * DX + Int64(DY) * DY < Int64(StarDead) * StarDead then
    Exit;
  AX := Abs(Int64(DX));
  AY := Abs(Int64(DY));
  if AY > AX * 2 then              { майже прямо вгору чи вниз: між вусами порожньо }
    Exit;
  if AY * 4 < AX then              { середній вус }
  begin
    if DX > 0 then StarDirection := 0 else StarDirection := 4;
  end
  else if DX > 0 then
  begin
    if DY < 0 then StarDirection := 1 else StarDirection := 7;
  end
  else
  begin
    if DY < 0 then StarDirection := 3 else StarDirection := 5;
  end;
end;

var
  AppItems: array[0..StarAppMax - 1] of TStarItem;
  AppItemCount: LongInt = 0;

procedure StarAppClear;
begin
  AppItemCount := 0;
end;

procedure StarAppAdd(const Text: string; Act: LongInt);
const
  AppDir: array[0..StarAppMax - 1] of LongInt = (1, 0, 7, 3, 4, 5);
begin
  if AppItemCount >= StarAppMax then
    Exit;
  AppItems[AppItemCount] := Default(TStarItem);
  AppItems[AppItemCount].Dir := AppDir[AppItemCount];
  AppItems[AppItemCount].Text := Text;
  AppItems[AppItemCount].Act := Act;
  AppItems[AppItemCount].Sub := -1;
  Inc(AppItemCount);
end;

function StarEye(DX, DY: LongInt): LongInt;
var
  X: Int64;
begin
  StarEye := 0;
  X := Abs(Int64(DX)) - StarEyeDX;
  if X * X + Int64(DY - StarEyeDY) * (DY - StarEyeDY) > StarEyeR * StarEyeR then
    Exit;
  if DX < 0 then StarEye := seLeft else StarEye := seRight;
end;

function StarItemCount(Menu: LongInt): LongInt;
begin
  case Menu of
    stMenuRoot: StarItemCount := 4;
    stMenuZoom: StarItemCount := StarZoomCount;
    stMenuGo: StarItemCount := GoCount;
    stMenuApp: StarItemCount := AppItemCount;
  else
    StarItemCount := 0;
  end;
end;

procedure Fill(var It: TStarItem; ADir: LongInt; const AText: string; AAct, ASub: LongInt);
begin
  It := Default(TStarItem);
  It.Dir := ADir;
  It.Text := AText;
  It.Act := AAct;
  It.Sub := ASub;
end;

function StarItem(Menu, K: LongInt): TStarItem;
const
  ZoomDir: array[0..StarZoomCount - 1] of LongInt = (3, 4, 5, 1, 0);   { ліворуч згори вниз ближчі, праворуч дальші }
  GoDir: array[0..2] of LongInt = (1, 0, 7);
begin
  StarItem := Default(TStarItem);
  StarItem.Sub := -1;
  case Menu of
    stMenuRoot:
      case K of
        0: Fill(StarItem, 1, 'Масштаб', saNone, stMenuZoom);
        1: Fill(StarItem, 0, 'Перейти до', saNone, stMenuGo);
        2: Fill(StarItem, 7, 'На місце', saHome, -1);
        3: Fill(StarItem, 4, 'Фон і вигляд', saDesk, -1);
      end;
    stMenuZoom:
      if (K >= 0) and (K < StarZoomCount) then
        Fill(StarItem, ZoomDir[K], StarZoomName[K], saZoom + K, -1);
    stMenuGo:
      if (K >= 0) and (K < GoCount) and (K <= 2) then
        Fill(StarItem, GoDir[K], GoNames[K], saGo + K, -1);
    stMenuApp:
      if (K >= 0) and (K < AppItemCount) then
      begin
        StarItem.Dir := AppItems[K].Dir;
        StarItem.Text := AppItems[K].Text;
        StarItem.Act := AppItems[K].Act;
        StarItem.Sub := AppItems[K].Sub;
      end;
  end;
end;

function StarFind(Menu, Dir: LongInt): LongInt;
var
  K: LongInt;
  Item: TStarItem;
begin
  StarFind := -1;
  for K := 0 to StarItemCount(Menu) - 1 do
  begin
    Item := StarItem(Menu, K);
    if Item.Dir = Dir then
      Exit(K);
  end;
end;

end.
