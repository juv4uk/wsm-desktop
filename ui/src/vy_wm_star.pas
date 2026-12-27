{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Огляд і галактика «Вишні»: масштаб і центр огляду, зсув столу, зоря-меню.

  Винесено з vy_wm (крок 7 #1585), щоб менеджер вікон не тримав ще й огляд.
  Типи й сталі беруться з vy_wm_types, vy_star, vy_galaxy і vy_star_art; вікна
  «Присвята», «Побажання» й «Стіл» — з vy_wm_about і vy_wm_settings у реалізації.
}
unit vy_wm_star;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_frame, vy_text, vy_star, vy_galaxy, vy_star_art;

{ Масштаб, яким справді малюється: у візерунку завжди 0. }
function WmZoomEff(const Wm: TWm): LongInt;
{ Центр огляду в точку (WX, WY) світу на рівні Z. }
procedure WmGoTo(var Wm: TWm; WX, WY: Int64; Z: LongInt; var Damage: TRegion);
{ Переносить стіл так, щоб точка (Right, Up) у кілопарсеках від центру галактики опинилась посередині екрана. }
procedure WmGoToKpc(var Wm: TWm; Right, Up: LongInt; Z: LongInt; var Damage: TRegion);
{ Рівень масштабу змінено на Delta кроків (обмежено 0..ZoomMax); у візерунку не діє. }
procedure WmZoomBy(var Wm: TWm; Delta: LongInt; var Damage: TRegion);
{ Безкінечний стіл (ADR 0020): зсуває всі вікна на (DX, DY), тобто вікно огляду на (-DX, -DY).
  Розгорнуті вікна лишаються на місці (вони завжди заповнюють екран). }
procedure WmPan(var Wm: TWm; DX, DY: LongInt; var Damage: TRegion);
{ Повертає стіл на початкове місце. }
procedure WmPanHome(var Wm: TWm; var Damage: TRegion);
{ Зоря (ADR 0030): відкрити в X, Y, рух підсвічує промінь, відпускання виконує вибір. }
procedure WmStarOpen(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmStarMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
procedure WmStarRelease(var Wm: TWm; var Damage: TRegion);
procedure DrawStar(var F: TFrame; const Wm: TWm);
{ Якщо вікно Idx не лежить повністю на екрані, переносить стіл так, щоб воно опинилось посередині. }
procedure WmReveal(var Wm: TWm; Idx: LongInt; var Damage: TRegion);

implementation

uses
  vy_wm_about, vy_wm_settings;

function WmZoomEff(const Wm: TWm): LongInt;
begin
  if (Wm.BgMode = bgGalaxy) or (Wm.BgMode = bgOrnament) then
    WmZoomEff := Wm.Zoom
  else
    WmZoomEff := 0;
end;

procedure WmGoTo(var Wm: TWm; WX, WY: Int64; Z: LongInt; var Damage: TRegion);
begin
  if Z < 0 then Z := 0;
  if Z > ZoomMax then Z := ZoomMax;
  if WX > ViewMax then WX := ViewMax;
  if WX < -ViewMax then WX := -ViewMax;
  if WY > ViewMax then WY := ViewMax;
  if WY < -ViewMax then WY := -ViewMax;
  Wm.CamX := WX;
  Wm.CamY := WY;
  Wm.Zoom := Z;
  RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
end;

function MilliKpcToPixels(Value: LongInt): Int64;
var
  Magnitude: Int64;
begin
  Magnitude := Abs(Int64(Value)) * PxPerKpc;
  MilliKpcToPixels := (Magnitude + 500) div 1000;
  if Value < 0 then
    MilliKpcToPixels := -MilliKpcToPixels;
end;

procedure WmGoToKpc(var Wm: TWm; Right, Up: LongInt; Z: LongInt; var Damage: TRegion);
begin
  { Right і Up передаються в тисячних кілопарсека; округлення — до пікселя. }
  WmGoTo(Wm, MilliKpcToPixels(Right), -MilliKpcToPixels(Up), Z, Damage);
end;

procedure WmZoomBy(var Wm: TWm; Delta: LongInt; var Damage: TRegion);
var
  Z: LongInt;
begin
  if (Wm.BgMode <> bgGalaxy) and (Wm.BgMode <> bgOrnament) then
    Exit;
  Z := Wm.Zoom + Delta;
  if Z < 0 then Z := 0;
  if Z > ZoomMax then Z := ZoomMax;
  if Z = Wm.Zoom then
    Exit;
  Wm.Zoom := Z;
  RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
end;

procedure StarTip(CX, CY, Dir: LongInt; var TX, TY: LongInt);
begin
  TX := CX + StarTipDX[Dir];
  TY := CY + StarTipDY[Dir];
end;

procedure DrawStar(var F: TFrame; const Wm: TWm);
var
  L, K, N, TX, TY, W, X1, Y1, X2, Y2: LongInt;
  It: TStarItem;
  Selected: Boolean;
begin
  if not Wm.StarOpen then
    Exit;
  { Видно лише вуса поточного рівня: попередні тільки заважали б читати. }
  L := Wm.StarLevel;
  N := StarItemCount(Wm.StarMenu[L]);
  for K := 0 to N - 1 do
  begin
    It := StarItem(Wm.StarMenu[L], K);
    StarTip(Wm.StarCX[L], Wm.StarCY[L], It.Dir, TX, TY);
    Selected := Wm.StarSel[L] = K;
    DrawWhisker(F, Wm.StarCX[L], Wm.StarCY[L], TX, TY, Selected);
    W := TextWidthUtf8(It.Text) + 8;
    if TX > Wm.StarCX[L] then X1 := TX else X1 := TX - W;
    Y1 := TY - 7;
    X2 := X1 + W;
    Y2 := Y1 + 13;
    if X1 < 0 then begin X2 := X2 - X1; X1 := 0; end;
    if X2 >= Wm.ScreenW then begin X1 := X1 - (X2 - Wm.ScreenW + 1); X2 := Wm.ScreenW - 1; end;
    if Y1 < MenuBarH then begin Y2 := Y2 + MenuBarH - Y1; Y1 := MenuBarH; end;
    if Selected then
    begin
      FillRect(F, X1, Y1, X2, Y2, PatBlack);
      DrawTextUtf8(F, X1 + 4, Y1 + 3, It.Text, False);
    end
    else
    begin
      FillRect(F, X1, Y1, X2, Y2, PatWhite);
      DrawTextUtf8(F, X1 + 4, Y1 + 3, It.Text, True);
    end;
  end;
  DrawNose(F, Wm.StarCX[L], Wm.StarCY[L]);
  if L = 0 then
  begin
    DrawEye(F, Wm.StarCX[0] - StarEyeDX, Wm.StarCY[0] + StarEyeDY, Wm.StarEyeOn = seLeft);
    DrawEye(F, Wm.StarCX[0] + StarEyeDX, Wm.StarCY[0] + StarEyeDY, Wm.StarEyeOn = seRight);
  end;
end;

procedure StarDamage(var Wm: TWm; var Damage: TRegion);
begin
  RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
end;

procedure WmStarOpen(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
const
  MarginX = 64;    { вус має вміститися цілим }
  MarginY = 36;
begin
  if (Y < MenuBarH) or Wm.StarOpen then
    Exit;
  Wm.Panning := False;
  if X < MarginX then X := MarginX;
  if X > Wm.ScreenW - MarginX then X := Wm.ScreenW - MarginX;
  if Y < MenuBarH + MarginY then Y := MenuBarH + MarginY;
  if Y > Wm.ScreenH - MarginY then Y := Wm.ScreenH - MarginY;
  Wm.StarOpen := True;
  Wm.StarLevel := 0;
  Wm.StarCX[0] := X;
  Wm.StarCY[0] := Y;
  Wm.StarMenu[0] := stMenuRoot;
  Wm.StarSel[0] := -1;
  Wm.StarEyeOn := 0;
  StarDamage(Wm, Damage);
end;

procedure WmStarMove(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  L, D, K, TX, TY: LongInt;
  It: TStarItem;
  Old: LongInt;
begin
  if not Wm.StarOpen then
    Exit;
  L := Wm.StarLevel;
  Old := Wm.StarSel[L];
  if L = 0 then
  begin
    { очі лежать між вусами, тож перевіряються раніше за напрямок }
    K := StarEye(X - Wm.StarCX[0], Y - Wm.StarCY[0]);
    if K <> Wm.StarEyeOn then
    begin
      Wm.StarEyeOn := K;
      StarDamage(Wm, Damage);
    end;
    if K <> 0 then
    begin
      Wm.StarSel[0] := -1;
      if Old >= 0 then
        StarDamage(Wm, Damage);
      Exit;
    end;
  end;
  D := StarDirection(X - Wm.StarCX[L], Y - Wm.StarCY[L]);
  if D < 0 then
    K := -1
  else
    K := StarFind(Wm.StarMenu[L], D);
  Wm.StarSel[L] := K;
  if K >= 0 then
  begin
    It := StarItem(Wm.StarMenu[L], K);
    StarTip(Wm.StarCX[L], Wm.StarCY[L], It.Dir, TX, TY);
    { дійшли до кінця вуса з підменю або пройшли далі: на цьому кінці виростають нові вуса;
      рух розглядаємо вже в них, тож різкий кидок курсора теж вибирає пункт підменю }
    if (It.Sub >= 0) and (L < 2) and (Abs(X - Wm.StarCX[L]) >= StarReach) then
    begin
      Wm.StarLevel := L + 1;
      Wm.StarCX[L + 1] := TX;
      Wm.StarCY[L + 1] := TY;
      Wm.StarMenu[L + 1] := It.Sub;
      Wm.StarSel[L + 1] := -1;
      StarDamage(Wm, Damage);
      WmStarMove(Wm, X, Y, Damage);
      Exit;
    end;
  end;
  if K <> Old then
    StarDamage(Wm, Damage);
end;

procedure WmStarRelease(var Wm: TWm; var Damage: TRegion);
var
  L, K, Act: LongInt;
begin
  if not Wm.StarOpen then
    Exit;
  L := Wm.StarLevel;
  K := Wm.StarSel[L];
  Act := saNone;
  if K >= 0 then
    Act := StarItem(Wm.StarMenu[L], K).Act;
  Wm.StarOpen := False;
  Wm.StarLevel := 0;
  StarDamage(Wm, Damage);
  if (L = 0) and (Wm.StarEyeOn = seLeft) then
    WmDedicationOpen(Wm, Damage)
  else if (L = 0) and (Wm.StarEyeOn = seRight) then
    WmWishOpen(Wm, Damage);
  Wm.StarEyeOn := 0;
  if (Act >= saZoom) and (Act < saZoom + StarZoomCount) then
    Wm.Zoom := StarZoomLevel[Act - saZoom]
  else if (Act >= saGo) and (Act < saGo + GoCount) then
    WmGoToKpc(Wm, GoRight[Act - saGo], GoUp[Act - saGo], GoZoom[Act - saGo], Damage)
  else if Act = saHome then
    WmPanHome(Wm, Damage)
  else if Act = saDesk then
    WmDeskOpen(Wm, Damage)
  else if Act >= saApp then
    Wm.StarCmd := Act - saApp;
end;

const
  ViewLimit = 1000000000;    { далі зсуву не робимо: цілі числа мають запас }

procedure PanWindows(var Wm: TWm; DX, DY: LongInt; var Damage: TRegion);
var
  I: LongInt;
begin
  if (DX = 0) and (DY = 0) then
    Exit;
  if (Abs(Int64(Wm.ViewX) - DX) > ViewLimit) or (Abs(Int64(Wm.ViewY) - DY) > ViewLimit) then
    Exit;
  Wm.ViewX := Wm.ViewX - DX;
  Wm.ViewY := Wm.ViewY - DY;
  for I := 0 to Wm.Count - 1 do
  begin
    if Wm.Win[I].Dlg <> nil then
      Continue;                        { системні діалоги лишаються на екрані }
    if not Wm.Win[I].Maxed then
    begin
      Wm.Win[I].X := Wm.Win[I].X + DX;
      Wm.Win[I].Y := Wm.Win[I].Y + DY;
    end;
    Wm.Win[I].SX := Wm.Win[I].SX + DX;     { збережена геометрія до розгортання теж їде зі столом }
    Wm.Win[I].SY := Wm.Win[I].SY + DY;
  end;
  RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
end;

procedure WmPan(var Wm: TWm; DX, DY: LongInt; var Damage: TRegion);
var
  Z: LongInt;
  NX, NY: Int64;
begin
  if (DX = 0) and (DY = 0) then
    Exit;
  { камера їде на DX точок екрана, а точка екрана це 2^Z пікселів світу }
  Z := WmZoomEff(Wm);
  NX := Wm.CamX - Int64(DX) * (Int64(1) shl Z);
  NY := Wm.CamY - Int64(DY) * (Int64(1) shl Z);
  if (Abs(NX) > ViewMax) or (Abs(NY) > ViewMax) then
    Exit;
  if (Abs(Int64(Wm.ViewX) - DX) > ViewLimit) or (Abs(Int64(Wm.ViewY) - DY) > ViewLimit) then
    Exit;
  Wm.CamX := NX;
  Wm.CamY := NY;
  PanWindows(Wm, DX, DY, Damage);
end;

procedure WmPanHome(var Wm: TWm; var Damage: TRegion);
begin
  PanWindows(Wm, Wm.ViewX, Wm.ViewY, Damage);
  WmGoTo(Wm, 0, 0, ZoomHome, Damage);
end;

procedure WmReveal(var Wm: TWm; Idx: LongInt; var Damage: TRegion);
var
  W: TWindow;
  DX, DY: LongInt;
begin
  W := Wm.Win[Idx];
  if W.Maxed or W.Minimized then
    Exit;
  if (W.X >= 0) and (W.Y >= MenuBarH) and (W.X + W.W + ShadowPx <= Wm.ScreenW) and
     (W.Y + W.H + ShadowPx <= Wm.ScreenH) then
    Exit;
  DX := (Wm.ScreenW - W.W) div 2 - W.X;
  DY := MenuBarH + (Wm.ScreenH - MenuBarH - W.H) div 2 - W.Y;
  PanWindows(Wm, DX, DY, Damage);
end;

end.
