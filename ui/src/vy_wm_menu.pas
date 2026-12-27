{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Стрічка меню «Вишні» й випадне меню: модель меню програми (назви, пункти,
  черга команд), перемикання меню активної програми, випадаючий список і
  обробка подій миші в ньому.

  Винесено з vy_wm (крок 5 #1585), щоб менеджер вікон не тримав ще й меню.
  Типи беруться з vy_wm_types, а MenuBarRect — з vy_wm у реалізації: інтерфейс
  vy_wm про цей unit не знає, тож обіг замикається лише в реалізації.
}
unit vy_wm_menu;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_frame, vy_text, vy_cells, vy_os, vy_wm_core;

{ Додає пункт до меню Menu (0..MenuTitles-1); False, якщо немає місця. }
function WmMenuAddItem(var Wm: TWm; Menu: LongInt; const Text, Hint: string; Cmd: LongInt): Boolean;
{ Меню програм (глобальне меню). Програма App задає назву й заголовки/пункти свого меню;
  стрічка показує меню програми активного вікна, а коли вікон немає, програми 0.
  WmMenuSync перемикає поточне меню, якщо активна програма змінилась (відкритий список
  при цьому закривається) і повертає True, якщо перемкнуло. WmMenuReload копіює
  меню активної програми примусово (після побудови сцени). }
function WmAppSetName(var Wm: TWm; App: LongInt; const Name: string): Boolean;
function WmAppSetMenuName(var Wm: TWm; App, Menu: LongInt; const Name: string): Boolean;
function WmAppAddItem(var Wm: TWm; App, Menu: LongInt; const Text, Hint: string; Cmd: LongInt): Boolean;
function ActiveApp(const Wm: TWm): LongInt;
function WmMenuSync(var Wm: TWm; var Damage: TRegion): Boolean;
{ Ставить команду програми в чергу (False, якщо черга повна) і бере найстарішу. }
function WmPostAppCmd(var Wm: TWm; App, Cmd: LongInt): Boolean;
function WmTakeAppCmd(var Wm: TWm; var App, Cmd: LongInt): Boolean;
procedure WmMenuReload(var Wm: TWm);
{ Підставляє меню програми (після повного опису); якщо вона активна, стрічка перемикається. }
procedure WmAppReplaceMenu(var Wm: TWm; App: LongInt; const M: TAppMenu; var Damage: TRegion);
{ Положення заголовка меню в стрічці (лівий піксель тексту). }
function MenuTitleX(const Wm: TWm; Menu: LongInt): LongInt;
{ Скільки заголовків у стрічці (риски, поки меню без тексту). }
function MenuTitleCount(const Wm: TWm): LongInt;
{ Прямокутник відкритого списку разом із тінню; порожній, якщо список закрито. }
function DropRect(const Wm: TWm): TRect;
{ Чи видно випадний список: меню відкрите, заголовок вибраний і в ньому є пункти. }
function DropVisible(const Wm: TWm): Boolean;
{ Малює випадний список; нічого не робить, коли його не видно. }
procedure DrawDropdown(var F: TFrame; const Wm: TWm);
{ Додає у Damage стрічку меню й список (якщо відкритий). }
procedure MenuDamage(const Wm: TWm; var Damage: TRegion);
{ Меню: F10 відкриває/закриває, стрілки переходять між заголовками. }
procedure WmMenuToggle(var Wm: TWm; var Damage: TRegion);
procedure WmMenuMove(var Wm: TWm; Dir: LongInt; var Damage: TRegion);
procedure WmMenuClose(var Wm: TWm; var Damage: TRegion);
{ Випадаючий список (M3). v відкриває й іде вниз, ^ угору (пропускає розділювачі й
  вимкнені), Enter виконує, Esc спершу закриває список, потім меню. Action = -1,
  якщо дії немає. }
procedure WmMenuItemMove(var Wm: TWm; Dir: LongInt; var Damage: TRegion);
procedure WmMenuEnter(var Wm: TWm; var Action: LongInt; var Damage: TRegion);
procedure WmMenuEsc(var Wm: TWm; var Damage: TRegion);
{ Миша: True, якщо клік забрано меню (тоді вікна його не бачать). }
function WmMenuPointerDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion; var Action: LongInt): Boolean;
procedure WmMenuHover(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
{ Відпускання кнопки: якщо меню відкрито цим же натисканням (потяг-і-відпусти), пункт під
  вказівником виконується; відпускання на заголовку лишає список відкритим, поза меню закриває.
  True, якщо подію забрало меню. }
function WmMenuPointerUp(var Wm: TWm; X, Y: LongInt; var Damage: TRegion; var Action: LongInt): Boolean;
{ Ставить або знімає галочку біля пункту меню програми (і в поточному меню, якщо воно її). }
procedure WmAppCheckItem(var Wm: TWm; App, Menu, Item: LongInt; Checked: Boolean);

implementation

uses
  vy_wm;   { MenuBarRect }

function WmAppSetName(var Wm: TWm; App: LongInt; const Name: string): Boolean;
begin
  WmAppSetName := (App >= 0) and (App < AppMax);
  if WmAppSetName then
    Wm.Apps[App].Name := Name;
end;

function WmAppSetMenuName(var Wm: TWm; App, Menu: LongInt; const Name: string): Boolean;
begin
  WmAppSetMenuName := (App >= 0) and (App < AppMax) and (Menu >= 0) and (Menu < MenuTitles);
  if WmAppSetMenuName then
    Wm.Apps[App].MenuName[Menu] := Name;
end;

function WmAppAddItem(var Wm: TWm; App, Menu: LongInt; const Text, Hint: string; Cmd: LongInt): Boolean;
begin
  WmAppAddItem := False;
  if (App < 0) or (App >= AppMax) or (Menu < 0) or (Menu >= MenuTitles) or
     (Wm.Apps[App].MenuCount[Menu] >= MenuItemMax) then
    Exit;
  Wm.Apps[App].MenuItems[Menu, Wm.Apps[App].MenuCount[Menu]].Text := Text;
  Wm.Apps[App].MenuItems[Menu, Wm.Apps[App].MenuCount[Menu]].Hint := Hint;
  Wm.Apps[App].MenuItems[Menu, Wm.Apps[App].MenuCount[Menu]].Cmd := Cmd;
  Wm.Apps[App].MenuItems[Menu, Wm.Apps[App].MenuCount[Menu]].Checked := False;
  Inc(Wm.Apps[App].MenuCount[Menu]);
  WmAppAddItem := True;
end;

function ActiveApp(const Wm: TWm): LongInt;
var
  Top: LongInt;
begin
  Top := KeyTop(Wm);
  if Top < 0 then
    Exit(0);
  ActiveApp := Wm.Win[Top].AppId;
  if (ActiveApp < 0) or (ActiveApp >= AppMax) then
    ActiveApp := 0;
end;

function WmPostAppCmd(var Wm: TWm; App, Cmd: LongInt): Boolean;
begin
  WmPostAppCmd := Wm.AppCmdN < AppCmdMax;
  if not WmPostAppCmd then
    Exit;
  Wm.AppCmdApp[Wm.AppCmdN] := App;
  Wm.AppCmdId[Wm.AppCmdN] := Cmd;
  Inc(Wm.AppCmdN);
end;

function WmTakeAppCmd(var Wm: TWm; var App, Cmd: LongInt): Boolean;
var
  I: LongInt;
begin
  WmTakeAppCmd := Wm.AppCmdN > 0;
  App := 0;
  Cmd := 0;
  if not WmTakeAppCmd then
    Exit;
  App := Wm.AppCmdApp[0];
  Cmd := Wm.AppCmdId[0];
  for I := 1 to Wm.AppCmdN - 1 do
  begin
    Wm.AppCmdApp[I - 1] := Wm.AppCmdApp[I];
    Wm.AppCmdId[I - 1] := Wm.AppCmdId[I];
  end;
  Dec(Wm.AppCmdN);
end;

procedure WmMenuReload(var Wm: TWm);
var
  A, I, J, K: LongInt;
begin
  A := ActiveApp(Wm);
  Wm.MenuApp := A;
  K := 0;
  for I := 0 to MenuTitles - 1 do
  begin
    Wm.MenuName[I] := '';
    Wm.MenuCount[I] := 0;
  end;
  { порожні заголовки (програма без "Правки") випадають, решта зсувається вліво }
  for I := 0 to MenuTitles - 1 do
    if Wm.Apps[A].MenuName[I] <> '' then
    begin
      Wm.MenuName[K] := Wm.Apps[A].MenuName[I];
      Wm.MenuCount[K] := Wm.Apps[A].MenuCount[I];
      for J := 0 to MenuItemMax - 1 do
        Wm.MenuItems[K, J] := Wm.Apps[A].MenuItems[I, J];
      Inc(K);
    end;
  Wm.MenuOpen := False;
  Wm.MenuSel := -1;
  Wm.MenuItem := -1;
end;

function WmMenuAddItem(var Wm: TWm; Menu: LongInt; const Text, Hint: string; Cmd: LongInt): Boolean;
begin
  WmMenuAddItem := False;
  if (Menu < 0) or (Menu >= MenuTitles) or (Wm.MenuCount[Menu] >= MenuItemMax) then
    Exit;
  Wm.MenuItems[Menu, Wm.MenuCount[Menu]].Text := Text;
  Wm.MenuItems[Menu, Wm.MenuCount[Menu]].Hint := Hint;
  Wm.MenuItems[Menu, Wm.MenuCount[Menu]].Cmd := Cmd;
  Wm.MenuItems[Menu, Wm.MenuCount[Menu]].Checked := False;
  Inc(Wm.MenuCount[Menu]);
  WmMenuAddItem := True;
end;

{ Скільки заголовків у стрічці: риски, поки меню без тексту, інакше заголовки з назвою. }
function MenuTitleCount(const Wm: TWm): LongInt;
begin
  if Wm.MenuName[0] = '' then
    Exit(DashTitles);
  MenuTitleCount := 0;
  while (MenuTitleCount < MenuTitles) and (Wm.MenuName[MenuTitleCount] <> '') do
    Inc(MenuTitleCount);
end;

function MenuTitleX(const Wm: TWm; Menu: LongInt): LongInt;
var
  I: LongInt;
begin
  if Wm.MenuName[0] = '' then
    Exit(18 + Menu * 16);   { без тексту: риски через 16 пікселів }
  MenuTitleX := 18;
  for I := 0 to Menu - 1 do
    Inc(MenuTitleX, TextWidthUtf8(Wm.MenuName[I]) + 12);
end;

function DropVisible(const Wm: TWm): Boolean;
begin
  DropVisible := Wm.MenuOpen and (Wm.MenuSel >= 0) and (Wm.MenuCount[Wm.MenuSel] > 0);
end;

{ Ширина тіла списку без тіні. }
function DropBodyW(const Wm: TWm; Menu: LongInt): LongInt;
var
  I, Tw, Hw: LongInt;
begin
  Tw := 0;
  Hw := 0;
  for I := 0 to Wm.MenuCount[Menu] - 1 do
  begin
    if TextWidthUtf8(Wm.MenuItems[Menu, I].Text) > Tw then
      Tw := TextWidthUtf8(Wm.MenuItems[Menu, I].Text);
    if TextWidthUtf8(Wm.MenuItems[Menu, I].Hint) > Hw then
      Hw := TextWidthUtf8(Wm.MenuItems[Menu, I].Hint);
  end;
  DropBodyW := 6 + Tw + 6;
  if Hw > 0 then
    Inc(DropBodyW, 10 + Hw);
end;

function DropBodyH(const Wm: TWm; Menu: LongInt): LongInt;
begin
  DropBodyH := 4 + Wm.MenuCount[Menu] * MenuItemH;
end;

{ Лівий край тіла: під заголовком, але не за правий край екрана. }
function DropBodyX(const Wm: TWm; Menu: LongInt): LongInt;
begin
  DropBodyX := MenuTitleX(Wm, Menu) - 3;
  if DropBodyX + DropBodyW(Wm, Menu) + ShadowPx > Wm.ScreenW then
    DropBodyX := Wm.ScreenW - DropBodyW(Wm, Menu) - ShadowPx;
  if DropBodyX < 0 then
    DropBodyX := 0;
end;

function DropRect(const Wm: TWm): TRect;
var
  X: LongInt;
begin
  if not DropVisible(Wm) then
    Exit(MakeRect(0, 0, 0, 0));
  X := DropBodyX(Wm, Wm.MenuSel);
  DropRect := MakeRect(X, MenuBarH, X + DropBodyW(Wm, Wm.MenuSel) + ShadowPx,
    MenuBarH + DropBodyH(Wm, Wm.MenuSel) + ShadowPx);
end;

{ Галочка 4x5 у лівому полі пункту; на чорному (вибраному) пункті біла. }
procedure DrawCheckMark(var F: TFrame; X, Y: LongInt; Inverse: Boolean);
begin
  LineF(F, X, Y + 5, X + 1, Y + 7, not Inverse);
  LineF(F, X + 1, Y + 7, X + 4, Y + 2, not Inverse);
end;

procedure DrawDropdown(var F: TFrame; const Wm: TWm);
var
  M, X, Y, W, H, I, Top: LongInt;
  It: TMenuItem;
begin
  if not DropVisible(Wm) then
    Exit;
  M := Wm.MenuSel;
  X := DropBodyX(Wm, M);
  Y := MenuBarH;
  W := DropBodyW(Wm, M);
  H := DropBodyH(Wm, M);
  FillRect(F, X + ShadowPx, Y + ShadowPx, X + W + ShadowPx, Y + H + ShadowPx, PatBlack);   { тінь }
  FillRect(F, X, Y, X + W, Y + H, PatWhite);
  FrameRect(F, X, Y, X + W, Y + H, True);
  for I := 0 to Wm.MenuCount[M] - 1 do
  begin
    It := Wm.MenuItems[M, I];
    Top := Y + 2 + I * MenuItemH;
    if It.Cmd = MiSeparator then
    begin
      HLine(F, X + 3, X + W - 3, Top + MenuItemH div 2, True);
      Continue;
    end;
    if I = Wm.MenuItem then
    begin
      FillRect(F, X + 1, Top, X + W - 1, Top + MenuItemH, PatBlack);
      DrawTextUtf8(F, X + 6, Top + 1, It.Text, False);
      if It.Hint <> '' then
        DrawTextUtf8(F, X + W - 6 - TextWidthUtf8(It.Hint), Top + 1, It.Hint, False);
    end
    else if It.Cmd = MiDisabled then
    begin
      DrawTextDim(F, X + 6, Top + 1, It.Text);
      if It.Hint <> '' then
        DrawTextDim(F, X + W - 6 - TextWidthUtf8(It.Hint), Top + 1, It.Hint);
    end
    else
    begin
      DrawTextUtf8(F, X + 6, Top + 1, It.Text, True);
      if It.Hint <> '' then
        DrawTextUtf8(F, X + W - 6 - TextWidthUtf8(It.Hint), Top + 1, It.Hint, True);
    end;
    if It.Checked then
      DrawCheckMark(F, X + 2, Top + 1, I = Wm.MenuItem);
  end;
end;

function WmMenuSync(var Wm: TWm; var Damage: TRegion): Boolean;
var
  Drop: TRect;
  WasOpen: Boolean;
begin
  WmMenuSync := ActiveApp(Wm) <> Wm.MenuApp;
  if not WmMenuSync then
    Exit;
  WasOpen := DropVisible(Wm);
  if WasOpen then
    Drop := DropRect(Wm);
  WmMenuReload(Wm);
  RgnAddRect(Damage, MenuBarRect(Wm));
  if WasOpen then
    RgnAddRect(Damage, Drop);
end;

procedure WmAppReplaceMenu(var Wm: TWm; App: LongInt; const M: TAppMenu; var Damage: TRegion);
var
  Drop: TRect;
  WasOpen: Boolean;
begin
  if (App < 0) or (App >= AppMax) then
    Exit;
  Wm.Apps[App].MenuName := M.MenuName;
  Wm.Apps[App].MenuCount := M.MenuCount;
  Wm.Apps[App].MenuItems := M.MenuItems;
  if ActiveApp(Wm) = App then
  begin
    WasOpen := DropVisible(Wm);
    if WasOpen then
      Drop := DropRect(Wm);
    WmMenuReload(Wm);
    RgnAddRect(Damage, MenuBarRect(Wm));
    if WasOpen then
      RgnAddRect(Damage, Drop);
  end;
end;

{ ---- випадаючий список ---- }

{ Додає у Damage стрічку меню й список (якщо відкритий). }
procedure MenuDamage(const Wm: TWm; var Damage: TRegion);
begin
  RgnAddRect(Damage, MenuBarRect(Wm));
  if DropVisible(Wm) then
    RgnAddRect(Damage, DropRect(Wm));
end;

{ Наступний придатний пункт у напрямку Dir від From (по колу); -1, якщо немає. }
function NextItem(const Wm: TWm; Menu, From, Dir: LongInt): LongInt;
var
  K, N, Idx: LongInt;
begin
  N := Wm.MenuCount[Menu];
  NextItem := -1;
  if N = 0 then
    Exit;
  if (From < 0) and (Dir < 0) then
    From := 0;
  for K := 1 to N do
  begin
    Idx := ((From + Dir * K) mod N + N) mod N;
    if Wm.MenuItems[Menu, Idx].Cmd >= 0 then
      Exit(Idx);
  end;
end;

{ Меню складаються раніше, ніж ядро прочитає з прошивки, чи вміє воно вимикати,
  тож пункти живлення вмикаються тут, у мить відкриття списку. }
procedure EnablePowerItems(var Wm: TWm; Menu: LongInt);
var
  I: LongInt;
  Cap: TOsPowerCapability;
begin
  Cap := OsPowerCapability;
  for I := 0 to Wm.MenuCount[Menu] - 1 do
    if Wm.MenuItems[Menu, I].Cmd = MiDisabled then
    begin
      if Cap.CanShutdown and (Wm.MenuItems[Menu, I].Text = 'Вимкнути') then
        Wm.MenuItems[Menu, I].Cmd := cmPowerOff
      else if Cap.CanReboot and (Wm.MenuItems[Menu, I].Text = 'Перезавантажити') then
        Wm.MenuItems[Menu, I].Cmd := cmPowerReboot
      else
        Continue;
      Wm.MenuItems[Menu, I].Hint := '';
    end;
end;

procedure OpenDrop(var Wm: TWm; var Damage: TRegion);
begin
  if (Wm.MenuSel < 0) or (Wm.MenuCount[Wm.MenuSel] = 0) then
    Exit;
  EnablePowerItems(Wm, Wm.MenuSel);
  MenuDamage(Wm, Damage);
  Wm.MenuOpen := True;
  Wm.MenuItem := NextItem(Wm, Wm.MenuSel, -1, 1);
  MenuDamage(Wm, Damage);
end;

procedure WmMenuToggle(var Wm: TWm; var Damage: TRegion);
begin
  MenuDamage(Wm, Damage);
  if Wm.MenuSel < 0 then
    Wm.MenuSel := 0
  else
    Wm.MenuSel := -1;
  Wm.MenuOpen := False;
  Wm.MenuItem := -1;
  MenuDamage(Wm, Damage);
end;

procedure WmMenuMove(var Wm: TWm; Dir: LongInt; var Damage: TRegion);
begin
  if Wm.MenuSel < 0 then
    Exit;
  MenuDamage(Wm, Damage);
  Wm.MenuSel := (Wm.MenuSel + Dir + MenuTitleCount(Wm)) mod MenuTitleCount(Wm);
  if Wm.MenuOpen then
  begin
    if Wm.MenuCount[Wm.MenuSel] > 0 then
      Wm.MenuItem := NextItem(Wm, Wm.MenuSel, -1, 1)
    else
    begin
      Wm.MenuOpen := False;
      Wm.MenuItem := -1;
    end;
  end;
  MenuDamage(Wm, Damage);
end;

procedure WmMenuClose(var Wm: TWm; var Damage: TRegion);
begin
  if Wm.MenuSel < 0 then
    Exit;
  MenuDamage(Wm, Damage);
  Wm.MenuSel := -1;
  Wm.MenuOpen := False;
  Wm.MenuItem := -1;
  MenuDamage(Wm, Damage);
end;

procedure WmMenuItemMove(var Wm: TWm; Dir: LongInt; var Damage: TRegion);
begin
  if Wm.MenuSel < 0 then
    Exit;
  if not Wm.MenuOpen then
  begin
    if Dir > 0 then
      OpenDrop(Wm, Damage);
    Exit;
  end;
  MenuDamage(Wm, Damage);
  Wm.MenuItem := NextItem(Wm, Wm.MenuSel, Wm.MenuItem, Dir);
  MenuDamage(Wm, Damage);
end;

procedure WmMenuEnter(var Wm: TWm; var Action: LongInt; var Damage: TRegion);
begin
  Action := -1;
  if Wm.MenuSel < 0 then
    Exit;
  if Wm.MenuOpen then
  begin
    if Wm.MenuItem >= 0 then
    begin
      Action := Wm.MenuItems[Wm.MenuSel, Wm.MenuItem].Cmd;
      WmMenuClose(Wm, Damage);
    end;
  end
  else if Wm.MenuCount[Wm.MenuSel] > 0 then
    OpenDrop(Wm, Damage)
  else
    WmMenuClose(Wm, Damage);
end;

procedure WmMenuEsc(var Wm: TWm; var Damage: TRegion);
begin
  if Wm.MenuOpen then
  begin
    MenuDamage(Wm, Damage);
    Wm.MenuOpen := False;
    Wm.MenuItem := -1;
    MenuDamage(Wm, Damage);
  end
  else
    WmMenuClose(Wm, Damage);
end;

{ Заголовок із пунктами під вказівником у стрічці або -1. }
function TitleAt(const Wm: TWm; X, Y: LongInt): LongInt;
var
  I, XT, W: LongInt;
begin
  TitleAt := -1;
  if (Y < 0) or (Y >= MenuBarH - 1) or (Wm.MenuName[0] = '') then
    Exit;
  for I := 0 to MenuTitleCount(Wm) - 1 do
  begin
    XT := MenuTitleX(Wm, I);
    W := TextWidthUtf8(Wm.MenuName[I]);
    if (X >= XT - 3) and (X < XT + W + 3) then
    begin
      if Wm.MenuCount[I] > 0 then
        TitleAt := I;
      Exit;
    end;
  end;
end;

{ Пункт під вказівником у тілі списку; -1 поза пунктами, -2 поза тілом. }
function ItemAt(const Wm: TWm; X, Y: LongInt): LongInt;
var
  BX, BW, BH, Idx: LongInt;
begin
  ItemAt := -2;
  if not DropVisible(Wm) then
    Exit;
  BX := DropBodyX(Wm, Wm.MenuSel);
  BW := DropBodyW(Wm, Wm.MenuSel);
  BH := DropBodyH(Wm, Wm.MenuSel);
  if (X < BX) or (X >= BX + BW) or (Y < MenuBarH) or (Y >= MenuBarH + BH) then
    Exit;
  Idx := (Y - MenuBarH - 2) div MenuItemH;
  if (Y - MenuBarH - 2 < 0) or (Idx >= Wm.MenuCount[Wm.MenuSel]) then
    Exit(-1);
  ItemAt := Idx;
end;

function WmMenuPointerDown(var Wm: TWm; X, Y: LongInt; var Damage: TRegion; var Action: LongInt): Boolean;
var
  T, It: LongInt;
begin
  Action := -1;
  WmMenuPointerDown := False;
  Wm.MenuPress := False;
  T := TitleAt(Wm, X, Y);
  if T >= 0 then
  begin
    WmMenuPointerDown := True;
    MenuDamage(Wm, Damage);
    if Wm.MenuOpen and (Wm.MenuSel = T) then
    begin
      Wm.MenuSel := -1;       { повторний клік по тому самому заголовку закриває }
      Wm.MenuOpen := False;
      Wm.MenuItem := -1;
    end
    else
    begin
      Wm.MenuSel := T;
      EnablePowerItems(Wm, Wm.MenuSel);
      Wm.MenuOpen := True;
      Wm.MenuPress := True;
      Wm.MenuItem := -1;
    end;
    MenuDamage(Wm, Damage);
    Exit;
  end;
  if not Wm.MenuOpen then
    Exit;
  It := ItemAt(Wm, X, Y);
  if It = -2 then
    Exit;                      { клік поза списком: нехай закриє ядро й передасть вікнам }
  WmMenuPointerDown := True;
  if (It >= 0) and (Wm.MenuItems[Wm.MenuSel, It].Cmd >= 0) then
  begin
    Action := Wm.MenuItems[Wm.MenuSel, It].Cmd;
    WmMenuClose(Wm, Damage);
  end;
end;

function WmMenuPointerUp(var Wm: TWm; X, Y: LongInt; var Damage: TRegion; var Action: LongInt): Boolean;
var
  It: LongInt;
begin
  Action := -1;
  WmMenuPointerUp := False;
  if not Wm.MenuPress then
    Exit;
  Wm.MenuPress := False;
  if not Wm.MenuOpen then
    Exit;
  WmMenuPointerUp := True;
  if TitleAt(Wm, X, Y) >= 0 then
    Exit;                      { відпустили на заголовку: список лишається відкритим }
  It := ItemAt(Wm, X, Y);
  if It = -2 then
    WmMenuClose(Wm, Damage)    { поза меню: закрити }
  else if (It >= 0) and (Wm.MenuItems[Wm.MenuSel, It].Cmd >= 0) then
  begin
    Action := Wm.MenuItems[Wm.MenuSel, It].Cmd;
    WmMenuClose(Wm, Damage);
  end;
end;

procedure WmAppCheckItem(var Wm: TWm; App, Menu, Item: LongInt; Checked: Boolean);
begin
  if (App < 0) or (App >= AppMax) or (Menu < 0) or (Menu >= MenuTitles) or
     (Item < 0) or (Item >= MenuItemMax) then
    Exit;
  Wm.Apps[App].MenuItems[Menu, Item].Checked := Checked;
  if App = Wm.MenuApp then
    Wm.MenuItems[Menu, Item].Checked := Checked;
end;

procedure WmMenuHover(var Wm: TWm; X, Y: LongInt; var Damage: TRegion);
var
  T, It, NewItem: LongInt;
begin
  if not Wm.MenuOpen then
    Exit;
  T := TitleAt(Wm, X, Y);
  if (T >= 0) and (T <> Wm.MenuSel) then
  begin
    MenuDamage(Wm, Damage);
    Wm.MenuSel := T;
    Wm.MenuItem := -1;
    MenuDamage(Wm, Damage);
    Exit;
  end;
  It := ItemAt(Wm, X, Y);
  if It = -2 then
    Exit;
  NewItem := -1;
  if (It >= 0) and (Wm.MenuItems[Wm.MenuSel, It].Cmd >= 0) then
    NewItem := It;
  if NewItem <> Wm.MenuItem then
  begin
    MenuDamage(Wm, Damage);
    Wm.MenuItem := NewItem;
    MenuDamage(Wm, Damage);
  end;
end;

end.
