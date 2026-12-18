{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Контекстне меню "вуса" (ADR 0030): чиста лог╕ка без малювання й без файл╕в.

  В╕д носика п╕д вказ╕вником розходяться по три котяч╕ вуса л╕воруч ╕ праворуч.
  Кожен вус це кнопка д╕╖ або п╕дменю: п╕дменю в╕дкрива╓ться новими вусами на
  к╕нц╕ вуса. Напрям визнача╓ться ц╕лими числами: пор╕внянням |dx| ╕ |dy|.
  Рух прямо вгору чи вниз н╕чого не вибира╓. ╤м'я модуля лишилося в╕д "зор╕".
  Над носиком дво╓ котячих очей: у них захован╕ пасхалки.
}
unit vy_star;

{$mode objfpc}{$H+}

interface

const
  StarDirCount = 8;
  { напрямки на екран╕ (Y вниз): 0 сх╕д, 1 п╕вн╕чний сх╕д, 2 п╕вн╕ч, 3 п╕вн╕чний зах╕д,
    4 зах╕д, 5 п╕вденний зах╕д, 6 п╕вдень, 7 п╕вденний сх╕д }
  StarDX: array[0..StarDirCount - 1] of LongInt = (1, 1, 0, -1, -1, -1, 0, 1);
  StarDY: array[0..StarDirCount - 1] of LongInt = (0, -1, -1, -1, 0, 1, 1, 1);

  { К╕нц╕ вус╕в в╕дносно носика, за напрямком. 2 ╕ 6 (вгору й вниз) вус╕в не мають. }
  StarTipDX: array[0..StarDirCount - 1] of LongInt = (58, 52, 0, -52, -58, -52, 0, 52);
  StarTipDY: array[0..StarDirCount - 1] of LongInt = (0, -26, 0, -26, 0, 26, 0, 26);

  StarRay = 58;     { найдовший вус }
  StarReach = 44;   { ст╕льки вб╕к досить, щоб вус ╕з п╕дменю розкрився }
  StarDead = 12;    { рад╕ус носика: в ньому н╕чого не вибрано }
  StarEyeDX = 13;   { оч╕ л╕воруч ╕ праворуч над носиком }
  StarEyeDY = -20;
  StarEyeR = 8;
  seLeft = 1;       { присвята Шоколадц╕ }
  seRight = 2;      { добре слово в╕д кота }

  stMenuRoot = 0;
  stMenuZoom = 1;
  stMenuGo = 2;
  StarMenuCount = 3;       { стал╕ меню столу }
  stMenuApp = 3;           { вуса активно╖ програми: складаються перед в╕дкриттям (vy_app) }
  StarAppMax = 6;          { ст╕льки вус╕в на носику }

  { д╕╖: 0 н╕чого, 100.. масштаб (╕ндекс р╕вня), 200.. "Перейти до" (╕ндекс точки),
    300 "На м╕сце", 301 д╕алог "Ст╕л" }
  saNone = 0;
  saZoom = 100;
  saGo = 200;
  saHome = 300;
  saDesk = 301;
  saApp = 400;             { 400 + номер д╕╖ програми }

  StarZoomCount = 5;
  StarZoomLevel: array[0..StarZoomCount - 1] of LongInt = (0, 5, 10, 15, 21);
  StarZoomName: array[0..StarZoomCount - 1] of string = (
    #$FA#$C2#$CC#$C9#$DA#$D8#$CB#$C1' (1:1)', #$E2#$CC#$C9#$DA#$D8#$CB#$CF'', #$FA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA'', #$E4#$C1#$CC#$C5#$CB#$CF'', #$F5#$D3#$D1' '#$C7#$C1#$CC#$C1#$CB#$D4#$C9#$CB#$C1'');

type
  TStarItem = record
    Dir: LongInt;        { напрямок променя }
    { string[64], а не string[24]: п╕дписи це UTF-8, кирилична л╕тера це два
      байти, тож "Центр галактики" (30 байт╕в) обр╕залося посеред символу й
      перетворювалося на U+FFFD. Перев╕ря╓ vy_star_selftest. }
    Text: string[64];
    Act: LongInt;        { д╕я для листка }
    Sub: LongInt;        { номер п╕дменю або -1 }
  end;

{ Напрям 0..7 за зсувом в╕д носика; -1 у носику та прямо вгору чи вниз. }
function StarDirection(DX, DY: LongInt): LongInt;
{ Око п╕д вказ╕вником: seLeft, seRight або 0. }
function StarEye(DX, DY: LongInt): LongInt;
{ Ск╕льки промен╕в у меню. }
function StarItemCount(Menu: LongInt): LongInt;
function StarItem(Menu, K: LongInt): TStarItem;
{ ╤ндекс променя в напрямку Dir або -1. }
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
  Result := -1;
  if Int64(DX) * DX + Int64(DY) * DY < Int64(StarDead) * StarDead then
    Exit;
  AX := Abs(Int64(DX));
  AY := Abs(Int64(DY));
  if AY > AX * 2 then              { майже прямо вгору чи вниз: м╕ж вусами порожньо }
    Exit;
  if AY * 4 < AX then              { середн╕й вус }
  begin
    if DX > 0 then Result := 0 else Result := 4;
  end
  else if DX > 0 then
  begin
    if DY < 0 then Result := 1 else Result := 7;
  end
  else
  begin
    if DY < 0 then Result := 3 else Result := 5;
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
  Result := 0;
  X := Abs(Int64(DX)) - StarEyeDX;
  if X * X + Int64(DY - StarEyeDY) * (DY - StarEyeDY) > StarEyeR * StarEyeR then
    Exit;
  if DX < 0 then Result := seLeft else Result := seRight;
end;

function StarItemCount(Menu: LongInt): LongInt;
begin
  case Menu of
    stMenuRoot: Result := 4;
    stMenuZoom: Result := StarZoomCount;
    stMenuGo: Result := GoCount;
    stMenuApp: Result := AppItemCount;
  else
    Result := 0;
  end;
end;

procedure Fill(out It: TStarItem; ADir: LongInt; const AText: string; AAct, ASub: LongInt);
begin
  It := Default(TStarItem);
  It.Dir := ADir;
  It.Text := AText;
  It.Act := AAct;
  It.Sub := ASub;
end;

function StarItem(Menu, K: LongInt): TStarItem;
const
  ZoomDir: array[0..StarZoomCount - 1] of LongInt = (3, 4, 5, 1, 0);   { л╕воруч згори вниз ближч╕, праворуч дальш╕ }
  GoDir: array[0..2] of LongInt = (1, 0, 7);
begin
  Result := Default(TStarItem);
  Result.Sub := -1;
  case Menu of
    stMenuRoot:
      case K of
        0: Fill(Result, 1, #$ED#$C1#$D3#$DB#$D4#$C1#$C2'', saNone, stMenuZoom);
        1: Fill(Result, 0, #$F0#$C5#$D2#$C5#$CA#$D4#$C9' '#$C4#$CF'', saNone, stMenuGo);
        2: Fill(Result, 7, #$EE#$C1' '#$CD#$A6#$D3#$C3#$C5'', saHome, -1);
        3: Fill(Result, 4, #$E6#$CF#$CE' '#$A6' '#$D7#$C9#$C7#$CC#$D1#$C4'', saDesk, -1);
      end;
    stMenuZoom:
      if (K >= 0) and (K < StarZoomCount) then
        Fill(Result, ZoomDir[K], StarZoomName[K], saZoom + K, -1);
    stMenuGo:
      if (K >= 0) and (K < GoCount) and (K <= 2) then
        Fill(Result, GoDir[K], GoNames[K], saGo + K, -1);
    stMenuApp:
      if (K >= 0) and (K < AppItemCount) then
        Result := AppItems[K];
  end;
end;

function StarFind(Menu, Dir: LongInt): LongInt;
var
  K: LongInt;
begin
  Result := -1;
  for K := 0 to StarItemCount(Menu) - 1 do
    if StarItem(Menu, K).Dir = Dir then
      Exit(K);
end;

end.
