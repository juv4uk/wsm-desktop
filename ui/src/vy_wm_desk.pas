{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Стіл «Вишні»: іконки програм і картки встановлених пакетів.

  Винесено з vy_wm (крок 10 #1585), щоб менеджер вікон не тримав ще й стіл.
  Типи беруться з vy_wm_types, vy_icons, vy_desk_packages і vy_fm; хелпери
  вікон (WinExtent, RemoveWindow, OpenDlgWindow, WmAddDialog) — з vy_wm
  у реалізації.
}
unit vy_wm_desk;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_frame, vy_text, vy_ctrl, vy_icons, vy_desk_packages, vy_fm, vy_fm_fs,
  vy_wm_menu, vy_cmd, vy_events, vy_wm_windows, vy_wm_core;

const
  IconCellW = 84;             { підпис з рамкою не виходить за клітинку }
  IconCellH = 48;

{ Іконки програм на столі (ADR 0024): клітинка іконки з підписом у кадрі зараз. }
procedure WmIconsHome(var Wm: TWm);
procedure WmIconsRestore(var Wm: TWm);
procedure WmIconsStore(var Wm: TWm);
function WmIconRect(const Wm: TWm; I: LongInt): TRect;
{ Яка іконка під точкою (X, Y); -1, якщо там нічого або зверху вікно, стрічка чи док. }
function WmIconAt(const Wm: TWm; X, Y: LongInt): LongInt;
{ Картки встановлених пакетів із /bazar; лише читання. }
procedure WmDeskPackagesLoad(var Wm: TWm; Fs: TFs; const Root: string);
function WmDeskPackageRect(const Wm: TWm; I: LongInt): TRect;
function WmDeskPackageAt(const Wm: TWm; X, Y: LongInt): LongInt;
procedure WmDeskPackageSelect(var Wm: TWm; I: LongInt; var Damage: TRegion);
procedure WmDeskPackageOpen(var Wm: TWm; I: LongInt; var Damage: TRegion);
procedure WmDeskPackageTake(var Wm: TWm; var Damage: TRegion);
procedure WmIconSelect(var Wm: TWm; I: LongInt; var Damage: TRegion);
procedure WmIconDrop(var Wm: TWm; var Damage: TRegion);
procedure DrawDeskIcons(var F: TFrame; const Wm: TWm);
procedure DrawDeskPackages(var F: TFrame; const Wm: TWm);

implementation


{ Початкове місце: колонка біля правого краю. }
procedure WmIconsHome(var Wm: TWm);
var
  I, Rows: LongInt;
begin
  Rows := (Wm.ScreenH - DockH - MenuBarH - 8) div IconCellH;   { скільки вміщається в стовпчик }
  if Rows < 1 then
    Rows := 1;
  for I := 0 to IconCount - 1 do
  begin
    Wm.IconX[I] := Wm.ScreenW - IconCellW - 4 - (I div Rows) * IconCellW;
    Wm.IconY[I] := MenuBarH + 8 + (I mod Rows) * IconCellH;
  end;
end;

function WmIconRect(const Wm: TWm; I: LongInt): TRect;
var
  X0, Y0: LongInt;
begin
  X0 := Wm.IconX[I] - Wm.ViewX;      { іконки їдуть разом зі столом }
  Y0 := Wm.IconY[I] - Wm.ViewY;
  WmIconRect := MakeRect(X0, Y0, X0 + IconCellW, Y0 + IconCellH - 2);
end;

procedure WmDeskPackagesLoad(var Wm: TWm; Fs: TFs; const Root: string);
begin
  DeskPackagesLoad(Fs, Root, Wm.DeskPackages);
  Wm.DeskPackageSel := -1;
  Wm.DeskPackageOpenIndex := -1;
end;

function DeskPackageSlot(const Wm: TWm; Index: LongInt): LongInt;
var
  I, Slot: LongInt;
begin
  DeskPackageSlot := -1;
  if (Index < 0) or (Index >= Wm.DeskPackages.Count) then
    Exit;
  Slot := 0;
  for I := 0 to Index do
    if DeskPackageHasDeskIcon(Wm.DeskPackages.Items[I]) then
    begin
      if I = Index then
        Exit(Slot);
      Inc(Slot);
    end;
end;

function WmDeskPackageRect(const Wm: TWm; I: LongInt): TRect;
var
  Slot, Rows, X0, Y0: LongInt;
begin
  WmDeskPackageRect := MakeRect(0, 0, 0, 0);
  Slot := DeskPackageSlot(Wm, I);
  if Slot < 0 then
    Exit;
  Rows := (Wm.ScreenH - DockH - MenuBarH - 8) div IconCellH;
  if Rows < 1 then
    Rows := 1;
  X0 := 4 + (Slot div Rows) * IconCellW - Wm.ViewX;
  Y0 := MenuBarH + 8 + (Slot mod Rows) * IconCellH - Wm.ViewY;
  WmDeskPackageRect := MakeRect(X0, Y0, X0 + IconCellW, Y0 + IconCellH - 2);
end;

function WmDeskPackageAt(const Wm: TWm; X, Y: LongInt): LongInt;
var
  I: LongInt;
begin
  WmDeskPackageAt := -1;
  if (not Wm.IconsShown) or (Y < MenuBarH) or (Y >= Wm.ScreenH - DockH) then
    Exit;
  if WmTopAt(Wm, X, Y) >= 0 then
    Exit;
  for I := 0 to Wm.DeskPackages.Count - 1 do
    if DeskPackageHasDeskIcon(Wm.DeskPackages.Items[I]) and
       RectContains(WmDeskPackageRect(Wm, I), X, Y) then
      Exit(I);
end;

procedure WmDeskPackageSelect(var Wm: TWm; I: LongInt; var Damage: TRegion);
begin
  if (I < 0) or (I >= Wm.DeskPackages.Count) or
     not DeskPackageHasDeskIcon(Wm.DeskPackages.Items[I]) then
    I := -1;
  if I = Wm.DeskPackageSel then
    Exit;
  if Wm.DeskPackageSel >= 0 then
    RgnAddRect(Damage, WmDeskPackageRect(Wm, Wm.DeskPackageSel));
  Wm.DeskPackageSel := I;
  if I >= 0 then
    RgnAddRect(Damage, WmDeskPackageRect(Wm, I));
end;

function DeskPackageUtf8Short(const S: string; MaxBytes: LongInt): string;
var
  N: LongInt;
begin
  if Length(S) <= MaxBytes then
    Exit(S);
  N := MaxBytes;
  while (N > 0) and ((Ord(S[N + 1]) and $C0) = $80) do
    Dec(N);
  DeskPackageUtf8Short := Copy(S, 1, N);
end;

procedure WmDeskPackageOpen(var Wm: TWm; I: LongInt; var Damage: TRegion);
var
  Existing, M, J, W, H, X, Y, Kind, Cmd: LongInt;
  P: TDeskPackage;
  WinTitle, LabelText: string;
begin
  if (I < 0) or (I >= Wm.DeskPackages.Count) then
    Exit;
  if not DeskPackageHasDeskIcon(Wm.DeskPackages.Items[I]) then
    Exit;
  Existing := WmFindApp(Wm, AppDeskPackage);
  if (Existing >= 0) and (Wm.DeskPackageOpenIndex = I) then
  begin
    WmRaiseApp(Wm, AppDeskPackage, Damage);
    Exit;
  end;
  if Existing >= 0 then
    WmCloseApp(Wm, AppDeskPackage, Damage);

  P := Wm.DeskPackages.Items[I];
  FillChar(Wm.Apps[AppDeskPackage], SizeOf(Wm.Apps[AppDeskPackage]), 0);
  WmAppSetName(Wm, AppDeskPackage, DeskPackageUtf8Short(P.Card.Title, 31));
  for M := 0 to P.Card.MenuCount - 1 do
  begin
    WmAppSetMenuName(Wm, AppDeskPackage, M, P.Card.Menu[M].Title);
    for J := 0 to P.Card.Menu[M].Count - 1 do
    begin
      if P.Card.Menu[M].Items[J].Separator then
        Cmd := MiSeparator
      else if P.Card.Menu[M].Items[J].Command = 'window.close' then
        Cmd := cmClose
      else
        Cmd := MiDisabled; { команди програми потребують виконавця WASM }
      WmAppAddItem(Wm, AppDeskPackage, M, P.Card.Menu[M].Items[J].Text,
        P.Card.Menu[M].Items[J].Hint, Cmd);
    end;
  end;

  W := 240;
  H := 144;
  WinTitle := P.Card.Title;
  if P.Card.WinCount > 0 then
  begin
    W := P.Card.Win[0].W;
    H := P.Card.Win[0].H;
    if P.Card.Win[0].Title <> '' then
      WinTitle := P.Card.Win[0].Title;
  end;
  if W < 96 then W := 96;
  if H < 96 then H := 96;
  DlgInit(Wm.DeskPackageDlg);
  Wm.DeskPackageDlg.CancelCmd := 1;
  DlgLabel(Wm.DeskPackageDlg, 8, 6, 'Пакет: ' + P.Card.Id);
  DlgLabel(Wm.DeskPackageDlg, 8, 18, 'Версія: ' + P.Card.Version);
  DlgLabel(Wm.DeskPackageDlg, 8, 30, 'Ліцензія: ' + P.Card.Licence);
  if P.Card.Run = '' then
    LabelText := 'Виконавчого файла ще немає.'
  else
    LabelText := 'Запуск очікує на WASM-виконавець.';
  DlgLabel(Wm.DeskPackageDlg, 8, 42, LabelText);
  DlgLabel(Wm.DeskPackageDlg, 8, 54, 'Пункти меню описані карткою пакета.');
  DlgButton(Wm.DeskPackageDlg, 8, H - 22, 72, 'Закрити', 1, True);
  X := (Wm.ScreenW - W - 2) div 2;
  Y := (Wm.ScreenH - TitleH - H - 1) div 2;
  if X < 0 then X := 0;
  if Y < MenuBarH then Y := MenuBarH;
  Kind := 7;
  if (P.Card.WinCount > 0) and P.Card.Win[0].Resize then
    Kind := 10;
  if Kind = 10 then
  begin
    if WmAdd(Wm, X, Y, W + 2, TitleH + H + 1, Kind, WinTitle, AppDeskPackage) then
      Wm.Win[Wm.Count - 1].Dlg := @Wm.DeskPackageDlg
    else
      Exit;
  end
  else if not WmAddDialog(Wm, X, Y, W, H, @Wm.DeskPackageDlg, WinTitle, AppDeskPackage) then
    Exit;
  Wm.DeskPackageOpenIndex := I;
  WmMenuReload(Wm);
  RgnAddRect(Damage, MakeRect(X, Y, X + W + 4, Y + TitleH + H + 3));
  RgnAddRect(Damage, MakeRect(0, 0, Wm.ScreenW, MenuBarH));
end;

procedure WmDeskPackageTake(var Wm: TWm; var Damage: TRegion);
begin
  if Wm.DeskPackageOpenIndex < 0 then
    Exit;
  if WmFindApp(Wm, AppDeskPackage) < 0 then
  begin
    Wm.DeskPackageOpenIndex := -1;  { вікно закрили кнопкою заголовка або системною командою }
    DlgInit(Wm.DeskPackageDlg);
    Exit;
  end;
  if DlgTakeResult(Wm.DeskPackageDlg) = 1 then
  begin
    WmCloseApp(Wm, AppDeskPackage, Damage);
    Wm.DeskPackageOpenIndex := -1;
    WmMenuReload(Wm);
  end;
end;

function WmIconAt(const Wm: TWm; X, Y: LongInt): LongInt;
var
  I: LongInt;
begin
  WmIconAt := -1;
  if (not Wm.IconsShown) or (Y < MenuBarH) or (Y >= Wm.ScreenH - DockH) then
    Exit;
  if WmTopAt(Wm, X, Y) >= 0 then
    Exit;
  for I := 0 to IconCount - 1 do
    if RectContains(WmIconRect(Wm, I), X, Y) then
      Exit(I);
end;

procedure WmIconSelect(var Wm: TWm; I: LongInt; var Damage: TRegion);
begin
  if I = Wm.IconSel then
    Exit;
  if Wm.IconSel >= 0 then
    RgnAddRect(Damage, WmIconRect(Wm, Wm.IconSel));
  Wm.IconSel := I;
  if I >= 0 then
    RgnAddRect(Damage, WmIconRect(Wm, I));
end;

{ Місце іконок із налаштувань (за потреби втискається в екран). }
procedure WmIconsRestore(var Wm: TWm);
var
  I: LongInt;
begin
  for I := 0 to IconCount - 1 do
    if (IconSavedX[I] >= 0) and (IconSavedY[I] >= 0) then
    begin
      Wm.IconX[I] := IconSavedX[I];
      Wm.IconY[I] := IconSavedY[I];
      if Wm.IconX[I] > Wm.ScreenW - IconCellW then Wm.IconX[I] := Wm.ScreenW - IconCellW;
      if Wm.IconY[I] > Wm.ScreenH - DockH - IconCellH + 2 then
        Wm.IconY[I] := Wm.ScreenH - DockH - IconCellH + 2;
      if Wm.IconY[I] < MenuBarH then Wm.IconY[I] := MenuBarH;
    end;
end;

procedure WmIconsStore(var Wm: TWm);
var
  I: LongInt;
begin
  for I := 0 to IconCount - 1 do
  begin
    IconSavedX[I] := Wm.IconX[I] - Wm.ViewX;
    IconSavedY[I] := Wm.IconY[I] - Wm.ViewY;
  end;
end;

{ Чи клітинка (X, Y) на екрані перекриває іншу іконку (крім Skip). }
function IconOverlaps(const Wm: TWm; Skip, X, Y: LongInt): Boolean;
var
  I, PackageIndex: LongInt;
  R, PackageRect: TRect;
begin
  IconOverlaps := False;
  for I := 0 to IconCount - 1 do
    if I <> Skip then
    begin
      R := WmIconRect(Wm, I);
      if (X < R.R) and (X + IconCellW > R.L) and (Y < R.B + 2) and (Y + IconCellH > R.T) then
        Exit(True);
    end;

  for PackageIndex := 0 to Wm.DeskPackages.Count - 1 do
    if DeskPackageHasDeskIcon(Wm.DeskPackages.Items[PackageIndex]) then
    begin
      PackageRect := WmDeskPackageRect(Wm, PackageIndex);
      if (X < PackageRect.R) and (X + IconCellW > PackageRect.L) and
         (Y < PackageRect.B + 2) and (Y + IconCellH > PackageRect.T) then
        Exit(True);
    end;

end;

{ Відпускання: якщо місце зайняте, шукаємо найближче вільне, обходячи спіраллю від точки
  відпускання; сама іконка в перевірці не бере участі. Вільного немає: іконка вертається. }
procedure WmIconDrop(var Wm: TWm; var Damage: TRegion);
const
  HInc = 6;
  VInc = 4;
var
  I, R, DX, DY, BX, BY, SX, SY, D, BestD, MaxX, MaxY: LongInt;
  Found: Boolean;
begin
  I := Wm.IconSel;
  Wm.IconDrag := False;
  if (not Wm.IconMoved) or (I < 0) then
    Exit;
  Wm.IconMoved := False;
  Wm.IconsDirty := True;
  SX := Wm.IconX[I] - Wm.ViewX;
  SY := Wm.IconY[I] - Wm.ViewY;
  MaxX := Wm.ScreenW - IconCellW;
  MaxY := Wm.ScreenH - DockH - IconCellH + 2;
  Found := False;
  BX := 0;
  BY := 0;
  BestD := 0;
  for R := 0 to 60 do
  begin
    for DX := -R to R do
      for DY := -R to R do
        if (Abs(DX) = R) or (Abs(DY) = R) then
          if (SX + DX * HInc >= 0) and (SX + DX * HInc <= MaxX) and
             (SY + DY * VInc >= MenuBarH) and (SY + DY * VInc <= MaxY) and
             (not IconOverlaps(Wm, I, SX + DX * HInc, SY + DY * VInc)) then
          begin
            D := DX * DX * HInc * HInc + DY * DY * VInc * VInc;
            if (not Found) or (D < BestD) then
            begin
              Found := True;
              BestD := D;
              BX := SX + DX * HInc;
              BY := SY + DY * VInc;
            end;
          end;
    if Found then
      Break;      { ближчі кільця вже перевірені }
  end;
  RgnAddRect(Damage, WmIconRect(Wm, I));
  if Found then
  begin
    Wm.IconX[I] := BX + Wm.ViewX;
    Wm.IconY[I] := BY + Wm.ViewY;
  end
  else
  begin
    Wm.IconX[I] := Wm.IconOX;
    Wm.IconY[I] := Wm.IconOY;
  end;
  RgnAddRect(Damage, WmIconRect(Wm, I));
end;

{ Іконки програм: значок, під ним підпис. Вибрана іконка в інверсії, як у першого Mac. }
procedure DrawDeskIcons(var F: TFrame; const Wm: TWm);
var
  I, X, Y, W: LongInt;
  R: TRect;
  T: RawByteString;
  Sel: Boolean;
begin
  if not Wm.IconsShown then
    Exit;
  for I := 0 to IconCount - 1 do
  begin
    R := WmIconRect(Wm, I);
    Sel := I = Wm.IconSel;
    X := (R.L + R.R) div 2 - IconSize div 2;
    Y := R.T;
    DrawIcon(F, X, Y, I, Sel);
    { Підписи належать столу, а не модулю малювання піктограм. }
    case I of
      IconCommander: T := 'Командер';
      IconSettings: T := 'Налаштування';
      IconTasks: T := 'Диспетчер';
      IconSeed: T := 'Зерно';
      IconDashboard: T := 'Щиток';
      IconInstaller: T := 'Інсталятор';
      IconCherry: T := 'Вишня';
    else
      T := '';
    end;
    T := FitTextUtf8(T, R.R - R.L - 8);
    W := TextWidthUtf8(T);
    X := (R.L + R.R) div 2 - W div 2;
    Y := R.T + IconSize + 3;
    if Sel then
    begin
      FillRect(F, X - 2, Y - 1, X + W + 2, Y + 9, PatBlack);
      DrawTextUtf8(F, X, Y, T, False);
    end
    else
    begin
      FillRect(F, X - 2, Y - 1, X + W + 2, Y + 9, PatWhite);
      DrawTextUtf8(F, X, Y, T, True);
    end;
  end;
end;

procedure DrawDeskPackages(var F: TFrame; const Wm: TWm);
var
  I, X, Y, W: LongInt;
  R: TRect;
  T: string;
  Sel: Boolean;
begin
  if not Wm.IconsShown then
    Exit;
  for I := 0 to Wm.DeskPackages.Count - 1 do
  begin
    if not DeskPackageHasDeskIcon(Wm.DeskPackages.Items[I]) then
      Continue;
    R := WmDeskPackageRect(Wm, I);
    if (R.R <= 0) or (R.B <= MenuBarH) or
       (R.L >= FrameW(F)) or (R.T >= FrameH(F)) then
      Continue;
    Sel := I = Wm.DeskPackageSel;
    X := (R.L + R.R) div 2 - DeskPackageIconSize div 2;
    Y := R.T;
    DeskPackageDrawIcon(F, Wm.DeskPackages.Items[I], X, Y, Sel);
    T := FitTextUtf8(Wm.DeskPackages.Items[I].Card.Title, R.R - R.L - 8);
    W := TextWidthUtf8(T);
    X := (R.L + R.R) div 2 - W div 2;
    Y := R.T + DeskPackageIconSize + 3;
    if Sel then
    begin
      FillRect(F, X - 2, Y - 1, X + W + 2, Y + 9, PatBlack);
      DrawTextUtf8(F, X, Y, T, False);
    end
    else
    begin
      FillRect(F, X - 2, Y - 1, X + W + 2, Y + 9, PatWhite);
      DrawTextUtf8(F, X, Y, T, True);
    end;
  end;
end;

end.
