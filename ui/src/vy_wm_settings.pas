{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Вікна налаштувань: перелік, клавіатура, стіл, док, годинник, доступ агентів,
  мережа, миша й екран. Кожне вікно це пара Open і Take; менеджер вікон лише
  кличе їх. }
unit vy_wm_settings;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_about, vy_wm_pages, vy_wm_panels, vy_wm_types,
  vy_region, vy_wm, vy_wm_menu, vy_wm_dock, vy_wm_star, vy_wm_windows, vy_wm_core;

{ Вікно "Налаштування" (Lisa: усе в одному місці): список сторінок "Екран" і "Клавіатура". "Відкрити"
  відкриває обрану сторінку. Нові сторінки додаються сюди ж. }
procedure WmSettingsOpen(var Wm: TWm; var Damage: TRegion);
{ Вибір, з чого почати наступного разу. }
procedure WmBootOpen(var Wm: TWm; var Damage: TRegion);
procedure WmBootTake(var Wm: TWm; var Damage: TRegion);
{ Вікно "Екран" (ADR 0018): полотно й масштаб. "Застосувати" ставить Wm.ScreenApply, решту робить
  оболонка (вона знає справжній екран). Cfg це поточний вибір, щоб показати його в списках. }
procedure WmSettingsTake(var Wm: TWm; var Damage: TRegion);
{ Сторінка "Клавіатура": затримка й темп автоповтору, поле для спроби. "Застосувати" ставить
  Wm.KeyApply й залишає вікно відкритим, щоб одразу випробувати; решту робить оболонка. }
procedure WmKeyboardOpen(var Wm: TWm; var Damage: TRegion);
procedure WmKeyboardTake(var Wm: TWm; var Damage: TRegion);
{ Сторінка "Стіл": фон (візерунок або галактика), позитив чи негатив, "Перейти до". }
procedure WmDeskOpen(var Wm: TWm; var Damage: TRegion);
{ Сторінка "Дата й час": формат годинника; дата й час лише показуються. }
procedure WmDeskTake(var Wm: TWm; var Damage: TRegion);
procedure WmDockSettingsOpen(var Wm: TWm; var Damage: TRegion);
procedure WmDockSettingsTake(var Wm: TWm; var Damage: TRegion);
procedure WmClockOpen(var Wm: TWm; var Damage: TRegion);
{ Переписує час і пояс у відкритому вікні після застосування. }
procedure WmClockRefresh(var Wm: TWm; var Damage: TRegion);
procedure WmClockTake(var Wm: TWm; var Damage: TRegion);
{ Сторінка "Доступ агентів" (issue 1251): що дозволено агентові. Рівень призначає лише
  людина тут; агентового шляху зміни немає (vy_access, AccessSet з asGui). }
procedure WmAccessOpen(var Wm: TWm; var Damage: TRegion);
procedure WmAccessTake(var Wm: TWm; var Damage: TRegion);
procedure WmNetworkOpen(var Wm: TWm; var Damage: TRegion);
procedure WmNetworkTake(var Wm: TWm; var Damage: TRegion);
procedure WmMouseOpen(var Wm: TWm; var Damage: TRegion);
procedure WmMouseTake(var Wm: TWm; var Damage: TRegion);
procedure WmScreenOpen(var Wm: TWm; var Damage: TRegion);
procedure WmScreenTake(var Wm: TWm; var Damage: TRegion);
{ Після зміни екрана: вікно "Лишити цей вигляд?" зі зворотним відліком. Безпечне значення (Enter, Esc)
  повертає попередній вигляд, бо людина могла обрати те, на чому нічого не видно. }
procedure WmScreenConfirmOpen(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
procedure WmScreenConfirmTick(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
{ Закриває вікно, якщо воно є (час вийшов). }
procedure WmScreenConfirmClose(var Wm: TWm; var Damage: TRegion);
{ 1 лишити, 2 повернути, -1 ще нічого; після відповіді вікно закрито. }
function WmScreenConfirmTake(var Wm: TWm; var Damage: TRegion): LongInt;

implementation

uses
  vy_os, vy_frame, vy_ctrl, vy_screen, vy_clock, vy_layout, vy_events, vy_access, vy_galaxy, vy_star,
  vy_dock, vy_icons, vy_idle{$IFNDEF WSM_KERNEL}, vy_net{$ENDIF}, vy_bootlist;

var
  BootShown: TBootList;     { перелік, який зараз на екрані }

procedure BootShow(var Wm: TWm; const Note: string; var Damage: TRegion);
var
  L, K: LongInt;
  S: string;
begin
  BootListRead(BootShown);
  DlgInit(Wm.BootDlg);
  Wm.BootDlg.CancelCmd := 2;
  DlgLabel(Wm.BootDlg, 8, 6, Note);
  L := DlgList(Wm.BootDlg, 8, 18, 250, 104);
  for K := 0 to BootShown.Count - 1 do
  begin
    S := BootShown.Item[K].Name;
    if BootShown.Item[K].Current then
      S := '* ' + S;
    DlgListAdd(Wm.BootDlg, L, S);
  end;
  if BootShown.Count = 0 then
    DlgListAdd(Wm.BootDlg, L, 'Прошивка не дала переліку');
  DlgLabel(Wm.BootDlg, 8, 126, '* з цього запущено зараз');
  DlgButton(Wm.BootDlg, 8, 140, 96, 'Вибрати', 1, True);
  DlgButton(Wm.BootDlg, 112, 140, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 272, 168, @Wm.BootDlg, 'Наступний запуск', Wm.BootId, Damage);
end;

procedure WmBootOpen(var Wm: TWm; var Damage: TRegion);
begin
  if RaiseIfOpen(Wm, Wm.BootId, Damage) then
    Exit;
  BootShow(Wm, 'Спрацює один раз, далі як було.', Damage);
end;

procedure WmBootTake(var Wm: TWm; var Damage: TRegion);
var
  I, K, Cmd: LongInt;
begin
  I := WinIndexById(Wm, Wm.BootId);
  if I < 0 then
  begin
    Wm.BootId := 0;
    Exit;
  end;
  K := Wm.BootDlg.Ctl[1].Sel;
  Cmd := DlgTakeResult(Wm.BootDlg);
  if (Cmd <> 1) and (Cmd <> 2) then
    Exit;
  RemoveWindow(Wm, I, Damage);
  Wm.BootId := 0;
  if (Cmd <> 1) or (K < 0) or (K >= BootShown.Count) then
    Exit;
  if BootNextSet(BootShown.Item[K].Num) then
    WmPowerAsk(Wm, cmPowerReboot, Damage)     { перезавантажити зараз чи пізніше }
  else
    BootShow(Wm, 'Прошивка відмовила, нічого не змінено.', Damage);
end;

procedure WmSettingsOpen(var Wm: TWm; var Damage: TRegion);
var
  L: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.SetId, Damage) then
    Exit;
  DlgInit(Wm.SetDlg);
  Wm.SetDlg.CancelCmd := 2;
  DlgLabel(Wm.SetDlg, 8, 6, WmSettingsTitleText);
  L := DlgList(Wm.SetDlg, 8, 18, 150, 124);
  DlgListAdd(Wm.SetDlg, L, 'Екран');
  DlgListAdd(Wm.SetDlg, L, 'Клавіатура');
  DlgListAdd(Wm.SetDlg, L, 'Миша');
  DlgListAdd(Wm.SetDlg, L, 'Мережа');
  DlgListAdd(Wm.SetDlg, L, 'Дата й час');
  DlgListAdd(Wm.SetDlg, L, 'Стіл');
  DlgListAdd(Wm.SetDlg, L, 'Зерно');
  DlgListAdd(Wm.SetDlg, L, 'Кадр');
  DlgListAdd(Wm.SetDlg, L, 'Служби');
  DlgListAdd(Wm.SetDlg, L, 'Система');
  DlgListAdd(Wm.SetDlg, L, 'Доступ агентів');
  DlgListAdd(Wm.SetDlg, L, 'Док');
  DlgButton(Wm.SetDlg, 8, 148, 72, 'Відкрити', 1, True);
  DlgButton(Wm.SetDlg, 86, 148, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 174, 176, @Wm.SetDlg, 'Налаштування', Wm.SetId, Damage);
end;

procedure WmSettingsTake(var Wm: TWm; var Damage: TRegion);
var
  I, Page: LongInt;
begin
  I := WinIndexById(Wm, Wm.SetId);
  if I < 0 then
  begin
    Wm.SetId := 0;
    Exit;
  end;
  Page := Wm.SetDlg.Ctl[1].Sel;
  case DlgTakeResult(Wm.SetDlg) of
    1:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.SetId := 0;
        case Page of
          0: WmScreenOpen(Wm, Damage);
          1: WmKeyboardOpen(Wm, Damage);
          2: WmMouseOpen(Wm, Damage);
          3: WmNetworkOpen(Wm, Damage);
          4: WmClockOpen(Wm, Damage);
          5: WmDeskOpen(Wm, Damage);
          6: WmSeedOpen(Wm, Damage);
          7: WmFrameOpen(Wm, Damage);
          8: WmServicesOpen(Wm, Damage);
          9: WmSystemOpen(Wm, Damage);
          10: WmAccessOpen(Wm, Damage);
          11: WmDockSettingsOpen(Wm, Damage);
        end;
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.SetId := 0;
      end;
  end;
end;

procedure WmKeyboardOpen(var Wm: TWm; var Damage: TRegion);
var
  D, R, K: LongInt;
const
  DelayNames: array[0..RepDelayCount - 1] of string = ('Коротка', 'Середня', 'Довга', 'Дуже довга');
  RateNames: array[0..RepRateCount - 1] of string = ('Повільний', 'Середній', 'Швидкий');
begin
  if RaiseIfOpen(Wm, Wm.KeyId, Damage) then
    Exit;
  DlgInit(Wm.KeyDlg);
  Wm.KeyDlg.CancelCmd := 2;
  DlgLabel(Wm.KeyDlg, 8, 6, 'Затримка до повтору');
  D := DlgList(Wm.KeyDlg, 8, 16, 150, 44);
  for K := 0 to RepDelayCount - 1 do
    DlgListAdd(Wm.KeyDlg, D, DelayNames[K]);
  Wm.KeyDlg.Ctl[D].Sel := RepDelaySel;
  DlgLabel(Wm.KeyDlg, 8, 66, 'Найбільший темп');
  R := DlgList(Wm.KeyDlg, 8, 76, 150, 34);
  for K := 0 to RepRateCount - 1 do
    DlgListAdd(Wm.KeyDlg, R, RateNames[K]);
  Wm.KeyDlg.Ctl[R].Sel := RepRateSel;
  DlgLabel(Wm.KeyDlg, 8, 116, 'Спробуйте тут');
  DlgField(Wm.KeyDlg, 8, 126, 150, '');
  DlgButton(Wm.KeyDlg, 8, 144, 72, 'Застосувати', 1, True);
  DlgButton(Wm.KeyDlg, 86, 144, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 174, 166, @Wm.KeyDlg, 'Клавіатура', Wm.KeyId, Damage);
end;

procedure WmKeyboardTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.KeyId);
  if I < 0 then
  begin
    Wm.KeyId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.KeyDlg) of
    1:
      begin
        Wm.KeyDelaySel := Wm.KeyDlg.Ctl[1].Sel;
        Wm.KeyRateSel := Wm.KeyDlg.Ctl[3].Sel;
        Wm.KeyApply := True;
        RgnAddRect(Damage, WinExtent(Wm.Win[I]));    { вікно лишається, щоб одразу спробувати }
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.KeyId := 0;
      end;
  end;
end;

procedure WmDeskOpen(var Wm: TWm; var Damage: TRegion);
var
  B, V, G, K, Zm, Near, Ic: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.DeskId, Damage) then
    Exit;
  DlgInit(Wm.DeskDlg);
  Wm.DeskDlg.CancelCmd := 2;
  DlgLabel(Wm.DeskDlg, 8, 6, 'Фон');
  B := DlgList(Wm.DeskDlg, 8, 16, 150, 44);
  DlgListAdd(Wm.DeskDlg, B, 'Звичайний візерунок');
  DlgListAdd(Wm.DeskDlg, B, 'Наша галактика');
  DlgListAdd(Wm.DeskDlg, B, 'Орнамент SENS');
  DlgListAdd(Wm.DeskDlg, B, 'Світлий (типовий)');
  Wm.DeskDlg.Ctl[B].Sel := BgMode;
  DlgLabel(Wm.DeskDlg, 8, 68, 'Вигляд');
  V := DlgList(Wm.DeskDlg, 8, 78, 150, 24);
  DlgListAdd(Wm.DeskDlg, V, 'Позитив (світлі зорі)');
  DlgListAdd(Wm.DeskDlg, V, 'Негатив (темні зорі)');
  if BgNegative then
    Wm.DeskDlg.Ctl[V].Sel := 1
  else
    Wm.DeskDlg.Ctl[V].Sel := 0;
  DlgLabel(Wm.DeskDlg, 8, 108, 'Масштаб');
  Zm := DlgList(Wm.DeskDlg, 8, 118, 150, 64);
  Near := 0;
  for K := 0 to StarZoomCount - 1 do
  begin
    DlgListAdd(Wm.DeskDlg, Zm, StarZoomName[K]);
    if Abs(StarZoomLevel[K] - Wm.Zoom) < Abs(StarZoomLevel[Near] - Wm.Zoom) then
      Near := K;
  end;
  Wm.DeskDlg.Ctl[Zm].Sel := Near;
  DlgLabel(Wm.DeskDlg, 8, 188, 'Значки');
  Ic := DlgList(Wm.DeskDlg, 8, 198, 150, 24);
  DlgListAdd(Wm.DeskDlg, Ic, 'Плоскі');
  DlgListAdd(Wm.DeskDlg, Ic, 'З дизерингом (об''ємні)');
  Wm.DeskDlg.Ctl[Ic].Sel := IconStyle;
  DlgLabel(Wm.DeskDlg, 8, 228, 'Перейти до');
  G := DlgList(Wm.DeskDlg, 8, 238, 150, 40);
  for K := 0 to GoCount - 1 do
    DlgListAdd(Wm.DeskDlg, G, GoNames[K]);
  DlgButton(Wm.DeskDlg, 8, 284, 72, 'Застосувати', 1, True);
  DlgButton(Wm.DeskDlg, 86, 284, 72, 'Перейти', 3, False);
  DlgButton(Wm.DeskDlg, 8, 300, 72, 'На місце', 4, False);
  DlgButton(Wm.DeskDlg, 86, 300, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 174, 324, @Wm.DeskDlg, 'Стіл', Wm.DeskId, Damage);
end;

procedure WmDeskTake(var Wm: TWm; var Damage: TRegion);
var
  I, Go, K: LongInt;
begin
  I := WinIndexById(Wm, Wm.DeskId);
  if I < 0 then
  begin
    Wm.DeskId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.DeskDlg) of
    1:
      begin
        Wm.DeskBgSel := Wm.DeskDlg.Ctl[1].Sel;
        Wm.DeskViewSel := Wm.DeskDlg.Ctl[3].Sel;
        Wm.DeskIconSel := Wm.DeskDlg.Ctl[7].Sel;
        Wm.DeskApply := True;
        K := Wm.DeskDlg.Ctl[5].Sel;
        if (K >= 0) and (K < StarZoomCount) and (Wm.Zoom <> StarZoomLevel[K]) then
        begin
          Wm.Zoom := StarZoomLevel[K];
          RgnAddRect(Damage, MakeRect(0, MenuBarH, Wm.ScreenW, Wm.ScreenH));
        end;
        RgnAddRect(Damage, WinExtent(Wm.Win[I]));
      end;
    3:
      begin
        Go := Wm.DeskDlg.Ctl[9].Sel;
        if (Go >= 0) and (Go < GoCount) then
          WmGoToKpc(Wm, GoRight[Go], GoUp[Go], GoZoom[Go], Damage);
      end;
    4: WmPanHome(Wm, Damage);
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.DeskId := 0;
      end;
  end;
end;

procedure WmDockSettingsOpen(var Wm: TWm; var Damage: TRegion);
var
  L: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.DockId, Damage) then
    Exit;
  DlgInit(Wm.DockDlg);
  Wm.DockDlg.CancelCmd := 2;
  DlgLabel(Wm.DockDlg, 8, 6, 'Док');
  L := DlgList(Wm.DockDlg, 8, 16, 150, 24);
  DlgListAdd(Wm.DockDlg, L, 'Видно завжди');
  DlgListAdd(Wm.DockDlg, L, 'Спливає біля краю');
  Wm.DockDlg.Ctl[L].Sel := DockShow;
  DlgLabel(Wm.DockDlg, 8, 46, 'Годинник і розкладка');
  L := DlgList(Wm.DockDlg, 8, 56, 150, 24);
  DlgListAdd(Wm.DockDlg, L, 'У доку');
  DlgListAdd(Wm.DockDlg, L, 'У стрічці меню');
  Wm.DockDlg.Ctl[L].Sel := DockInfo;
  DlgCheck(Wm.DockDlg, 8, 86, 'Показувати розкладку', DockLayoutShow);
  DlgButton(Wm.DockDlg, 8, 100, 72, 'Застосувати', 1, True);
  DlgButton(Wm.DockDlg, 86, 100, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 174, 122, @Wm.DockDlg, 'Док', Wm.DockId, Damage);
end;

procedure WmDockSettingsTake(var Wm: TWm; var Damage: TRegion);
var
  I, Layout: LongInt;
begin
  I := WinIndexById(Wm, Wm.DockId);
  if I < 0 then
  begin
    Wm.DockId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.DockDlg) of
    1:
      begin
        Layout := 0;
        if DlgChecked(Wm.DockDlg, 4) then
          Layout := 1;
        DockApply(Wm.DockDlg.Ctl[1].Sel, Wm.DockDlg.Ctl[3].Sel, Layout);
        Wm.DockDirty := True;
        WmDockApply(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.DockId := 0;
      end;
  end;
end;

const
  { Номери елементів діалогу "Дата й час" (підписи теж рахуються). }
  ClockCtlNow = 0;
  ClockCtlZoneNow = 1;
  ClockCtlFmt = 3;
  ClockCtlZone = 5;

procedure WmClockOpen(var Wm: TWm; var Damage: TRegion);
var
  L, Z, K, Y: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.ClockId, Damage) then
    Exit;
  DlgInit(Wm.ClockDlg);
  Wm.ClockDlg.CancelCmd := 2;
  DlgLabel(Wm.ClockDlg, 8, 6, 'Зараз: ' + ClockNowDateText + ' ' + ClockNowTimeLong);
  DlgLabel(Wm.ClockDlg, 8, 16, 'Пояс: ' + ClockNowZoneText);
  DlgLabel(Wm.ClockDlg, 8, 30, 'Годинник');
  L := DlgList(Wm.ClockDlg, 8, 40, 150, 34);
  DlgListAdd(Wm.ClockDlg, L, '24 години');
  DlgListAdd(Wm.ClockDlg, L, '12 годин');
  DlgListAdd(Wm.ClockDlg, L, 'Не показувати');
  Wm.ClockDlg.Ctl[L].Sel := ClockFmt;
  Y := 80;
  if ClockZoneSettable then
  begin
    DlgLabel(Wm.ClockDlg, 8, 80, 'Часовий пояс');
    Z := DlgList(Wm.ClockDlg, 8, 90, 150, 104);
    for K := 0 to ClockZoneCount - 1 do
      DlgListAdd(Wm.ClockDlg, Z, ClockZoneNames[K]);
    Wm.ClockDlg.Ctl[Z].Sel := ClockZone;
    Y := 200;
  end;
  DlgButton(Wm.ClockDlg, 8, Y, 72, 'Застосувати', 1, True);
  DlgButton(Wm.ClockDlg, 86, Y, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 174, Y + 22, @Wm.ClockDlg, 'Дата й час', Wm.ClockId, Damage);
end;

procedure WmClockRefresh(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.ClockId);
  if (Wm.ClockId = 0) or (I < 0) then
    Exit;
  Wm.ClockDlg.Ctl[ClockCtlNow].Text := 'Зараз: ' + ClockNowDateText + ' ' + ClockNowTimeLong;
  Wm.ClockDlg.Ctl[ClockCtlZoneNow].Text := 'Пояс: ' + ClockNowZoneText;
  RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure WmClockTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.ClockId);
  if I < 0 then
  begin
    Wm.ClockId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.ClockDlg) of
    1:
      begin
        Wm.ClockSel := Wm.ClockDlg.Ctl[ClockCtlFmt].Sel;
        if ClockZoneSettable then
          Wm.ClockZoneSel := Wm.ClockDlg.Ctl[ClockCtlZone].Sel
        else
          Wm.ClockZoneSel := ClockZone;
        Wm.ClockApply := True;
        RgnAddRect(Damage, WinExtent(Wm.Win[I]));
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.ClockId := 0;
      end;
  end;
end;

const
  AccessRightUa: array[TAgentRight] of string =
    ('Екран', 'Ввід', 'Вікна', 'Файли', 'Пакети', 'Налаштування', 'Служби', 'Мережа');
  AccessLevelUa: array[TAccessLevel] of string = ('Нічого', 'Читання', 'Питати', 'Усе');

procedure WmAccessOpen(var Wm: TWm; var Damage: TRegion);
var
  R: TAgentRight;
  L, M: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.AccessId, Damage) then
    Exit;
  DlgInit(Wm.AccessDlg);
  Wm.AccessDlg.CancelCmd := 2;
  if AgentProfile.Stopped then
    DlgLabel(Wm.AccessDlg, 8, 6, 'Агента зупинено')
  else
    DlgLabel(Wm.AccessDlg, 8, 6, 'Що дозволено агентові');
  L := DlgList(Wm.AccessDlg, 8, 18, 140, 84);
  for R := Low(TAgentRight) to High(TAgentRight) do
    DlgListAdd(Wm.AccessDlg, L, AccessRightUa[R] + ': ' + AccessLevelUa[AgentProfile.Level[R]]);
  Wm.AccessDlg.Ctl[L].Sel := Wm.AccessSel;
  M := DlgList(Wm.AccessDlg, 156, 18, 66, 44);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alNone]);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alRead]);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alAsk]);
  DlgListAdd(Wm.AccessDlg, M, AccessLevelUa[alFull]);
  Wm.AccessDlg.Ctl[M].Sel := Ord(AgentProfile.Level[TAgentRight(Wm.AccessSel)]);
  DlgButton(Wm.AccessDlg, 8, 108, 72, 'Призначити', 1, True);
  DlgButton(Wm.AccessDlg, 86, 108, 72, 'Закрити', 2, False);
  if AgentProfile.Stopped then
    DlgButton(Wm.AccessDlg, 164, 108, 60, 'Пустити', 3, False)
  else
    DlgButton(Wm.AccessDlg, 164, 108, 60, 'Зупинити', 3, False);
  OpenDlgWindow(Wm, 232, 130, @Wm.AccessDlg, 'Доступ агентів', Wm.AccessId, Damage);
end;

procedure WmAccessTake(var Wm: TWm; var Damage: TRegion);
var
  I, Sel, Lvl: LongInt;
begin
  I := WinIndexById(Wm, Wm.AccessId);
  if I < 0 then
  begin
    Wm.AccessId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.AccessDlg) of
    1:
      begin
        Sel := Wm.AccessDlg.Ctl[1].Sel;
        Lvl := Wm.AccessDlg.Ctl[2].Sel;
        if (Sel >= 0) and (Sel < AgentRightCount) and (Lvl >= 0) and (Lvl <= Ord(High(TAccessLevel))) then
        begin
          { єдине місце, де профіль міняється: джерело завжди "інтерфейс" }
          AccessSet(AgentProfile, TAgentRight(Sel), TAccessLevel(Lvl), asGui);
          Wm.AccessSel := Sel;
          Wm.AccessApply := True;
        end;
        { перевідкриваємо, щоб у списку було видно нові рівні }
        RemoveWindow(Wm, I, Damage);
        Wm.AccessId := 0;
        WmAccessOpen(Wm, Damage);
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.AccessId := 0;
      end;
    3:
      begin
        { вимикач агента: одним жестом, рівні прав лишаються }
        AccessStop(AgentProfile, not AgentProfile.Stopped, asGui);
        Wm.AccessApply := True;
        RemoveWindow(Wm, I, Damage);
        Wm.AccessId := 0;
        WmAccessOpen(Wm, Damage);
      end;
  end;
end;

{$IFDEF WSM_KERNEL}
{ У ядрі немає ні мережі, ні служб: WmNetworkOpen там нічого не показує.
  Заглушка чесніша за процедуру, яка тягне vy_net і vy_shepherd
  у збірку ядра. }
procedure WmNetworkOpen(var Wm: TWm; var Damage: TRegion);
begin
end;
{$ELSE}
procedure WmNetworkOpen(var Wm: TWm; var Damage: TRegion);
var
  Info: TNetInfo;
  L, K, H: LongInt;
  S: string;
begin
  if RaiseIfOpen(Wm, Wm.NetId, Damage) then
    Exit;
  NetRead(Info, NetSysDir, NetFibFile);
  DlgInit(Wm.NetDlg);
  Wm.NetDlg.CancelCmd := 2;
  DlgLabel(Wm.NetDlg, 8, 6, 'Мережеві пристрої');
  H := 4 + 10 * 3;
  L := DlgList(Wm.NetDlg, 8, 16, 240, H);
  if Info.Count = 0 then
    DlgListAdd(Wm.NetDlg, L, '(пристроїв не знайдено)')
  else
    for K := 0 to Info.Count - 1 do
      DlgListAdd(Wm.NetDlg, L, NetIfaceLine(Info.Iface[K]));
  S := 'Адреса: ';
  if Info.AddrCount = 0 then
    S := S + 'немає'
  else
    for K := 0 to Info.AddrCount - 1 do
    begin
      if K > 0 then
        S := S + ', ';
      S := S + string(Info.Addr[K]);
    end;
  DlgLabel(Wm.NetDlg, 8, 16 + H + 6, S);
  DlgButton(Wm.NetDlg, 8, 16 + H + 20, 72, 'Оновити', 1, True);
  DlgButton(Wm.NetDlg, 86, 16 + H + 20, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 264, 16 + H + 44, @Wm.NetDlg, 'Мережа', Wm.NetId, Damage);
end;
{$ENDIF}

procedure WmNetworkTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.NetId);
  if I < 0 then
  begin
    Wm.NetId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.NetDlg) of
    1:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.NetId := 0;
        WmNetworkOpen(Wm, Damage);       { перечитати стан }
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.NetId := 0;
      end;
  end;
end;

procedure WmMouseOpen(var Wm: TWm; var Damage: TRegion);
var
  D, P, K, M, Y: LongInt;
const
  DblNames: array[0..DblCount - 1] of string = ('Швидке (0,3 с)', 'Звичайне (0,5 с)', 'Повільне (0,7 с)', 'Дуже повільне (0,9 с)');
  PtrNames: array[0..PtrCount - 1] of string = ('Повільний', 'Звичайний', 'Швидкий', 'Дуже швидкий');
begin
  if RaiseIfOpen(Wm, Wm.MouseId, Damage) then
    Exit;
  DlgInit(Wm.MouseDlg);
  Wm.MouseDlg.CancelCmd := 2;
  DlgLabel(Wm.MouseDlg, 8, 6, 'Подвійне клацання');
  D := DlgList(Wm.MouseDlg, 8, 16, 150, 44);
  for K := 0 to DblCount - 1 do
    DlgListAdd(Wm.MouseDlg, D, DblNames[K]);
  Wm.MouseDlg.Ctl[D].Sel := DblSel;
  DlgLabel(Wm.MouseDlg, 8, 66, 'Швидкість вказівника');
  P := DlgList(Wm.MouseDlg, 8, 76, 150, 44);
  for K := 0 to PtrCount - 1 do
    DlgListAdd(Wm.MouseDlg, P, PtrNames[K]);
  Wm.MouseDlg.Ctl[P].Sel := PtrSel;
  Y := 126;
  if PtrModeSettable then
  begin
    DlgLabel(Wm.MouseDlg, 8, 126, 'Режим; вихід: Ctrl+Alt+G');
    M := DlgList(Wm.MouseDlg, 8, 136, 150, 24);
    DlgListAdd(Wm.MouseDlg, M, 'Вільна, без захоплення');
    DlgListAdd(Wm.MouseDlg, M, 'Захоплена, зі швидкістю');
    Wm.MouseDlg.Ctl[M].Sel := PtrCaptured;
    Y := 168;
  end;
  DlgButton(Wm.MouseDlg, 8, Y, 72, 'Застосувати', 1, True);
  DlgButton(Wm.MouseDlg, 86, Y, 72, 'Закрити', 2, False);
  OpenDlgWindow(Wm, 174, Y + 22, @Wm.MouseDlg, 'Миша', Wm.MouseId, Damage);
end;

procedure WmMouseTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.MouseId);
  if I < 0 then
  begin
    Wm.MouseId := 0;
    Exit;
  end;
  case DlgTakeResult(Wm.MouseDlg) of
    1:
      begin
        Wm.MouseDblSel := Wm.MouseDlg.Ctl[1].Sel;
        Wm.MousePtrSel := Wm.MouseDlg.Ctl[3].Sel;
        if PtrModeSettable then
          Wm.MouseModeSel := Wm.MouseDlg.Ctl[5].Sel
        else
          Wm.MouseModeSel := PtrCaptured;
        Wm.MouseApply := True;
        RgnAddRect(Damage, WinExtent(Wm.Win[I]));
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.MouseId := 0;
      end;
  end;
end;

procedure WmScreenOpen(var Wm: TWm; var Damage: TRegion);
var
  I, Cv, Sc, K, Id: LongInt;
begin
  I := WinIndexById(Wm, Wm.ScrId);
  if I >= 0 then
  begin
    if Wm.Win[I].Minimized then
      RestoreWindow(Wm, I, Damage)
    else
      Raise_(Wm, I, Damage);
    Exit;
  end;
  DlgInit(Wm.ScrDlg);
  Wm.ScrDlg.CancelCmd := 2;
  DlgLabel(Wm.ScrDlg, 8, 6, 'Полотно');
  Cv := DlgList(Wm.ScrDlg, 8, 16, 150, 34);
  for K := 0 to CanvasCount - 1 do
    DlgListAdd(Wm.ScrDlg, Cv, CanvasNames[K]);
  Wm.ScrDlg.Ctl[Cv].Sel := ScreenCfg.Canvas;
  DlgLabel(Wm.ScrDlg, 8, 56, 'Масштаб');
  Sc := DlgList(Wm.ScrDlg, 8, 66, 150, 54);
  for K := 0 to ScaleSelCount - 1 do
    DlgListAdd(Wm.ScrDlg, Sc, ScaleSelName(K));
  Wm.ScrDlg.Ctl[Sc].Sel := ScreenCfg.ScaleSel;
  DlgButton(Wm.ScrDlg, 8, 184, 72, 'Застосувати', 1, True);
  DlgButton(Wm.ScrDlg, 86, 184, 72, 'Закрити', 2, False);
  { після кнопок: номери попередніх елементів не міняються }
  DlgLabel(Wm.ScrDlg, 8, 124, 'Гасити після простою');
  Id := DlgList(Wm.ScrDlg, 8, 134, 150, 44);
  DlgListAdd(Wm.ScrDlg, Id, 'Ніколи');
  for K := 1 to IdleChoiceCount - 1 do
  begin
    DlgListAdd(Wm.ScrDlg, Id, OsIntToStr(IdleChoices[K]) + ' хв');
    if IdleChoices[K] = IdleMinutes then
      Wm.ScrDlg.Ctl[Id].Sel := K;
  end;
  if WmAddDialog(Wm, (Wm.ScreenW - 176) div 2, (Wm.ScreenH - 218) div 2, 174, 206,
                 @Wm.ScrDlg, 'Екран', 0) then
  begin
    Wm.ScrId := Wm.Win[Wm.Count - 1].Id;
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.DockOpen then
      RgnAddRect(Damage, DockRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
    WmMenuSync(Wm, Damage);
  end;
end;

procedure WmScreenTake(var Wm: TWm; var Damage: TRegion);
var
  I, Cv, Sc, K: LongInt;
begin
  I := WinIndexById(Wm, Wm.ScrId);
  if I < 0 then
  begin
    Wm.ScrId := 0;
    Exit;
  end;
  Cv := Wm.ScrDlg.Ctl[1].Sel;
  Sc := Wm.ScrDlg.Ctl[3].Sel;
  case DlgTakeResult(Wm.ScrDlg) of
    1:
      begin
        if (Cv >= 0) and (Cv < CanvasCount) and (Sc >= 0) and (Sc < ScaleSelCount) then
        begin
          { підтвердження потрібне лише коли міняється сам вигляд }
          if (Cv <> ScreenCfg.Canvas) or (Sc <> ScreenCfg.ScaleSel) then
          begin
            Wm.ScreenCanvas := Cv;
            Wm.ScreenScale := Sc;
            Wm.ScreenApply := True;
          end;
          K := Wm.ScrDlg.Ctl[7].Sel;
          if (K >= 0) and (K < IdleChoiceCount) then
            IdleMinutes := IdleChoices[K];
        end;
        RemoveWindow(Wm, I, Damage);
        Wm.ScrId := 0;
      end;
    2:
      begin
        RemoveWindow(Wm, I, Damage);
        Wm.ScrId := 0;
      end;
  end;
end;

function ConfText(Seconds: LongInt): string;
begin
  ConfText := 'Повернення через ' + OsIntToStr(Seconds) + ' с';
end;

procedure WmScreenConfirmOpen(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
var
  Back: LongInt;
begin
  if WinIndexById(Wm, Wm.ConfId) >= 0 then
    Exit;
  DlgInit(Wm.ConfDlg);
  Wm.ConfDlg.CancelCmd := 2;
  DlgLabel(Wm.ConfDlg, 8, 6, 'Лишити цей вигляд екрана?');
  DlgLabel(Wm.ConfDlg, 8, 18, ConfText(Seconds));
  DlgButton(Wm.ConfDlg, 8, 34, 70, 'Лишити', 1, False);
  Back := DlgButton(Wm.ConfDlg, 84, 34, 70, 'Повернути', 2, True);
  Wm.ConfDlg.Focus := Back;
  if WmAddDialog(Wm, (Wm.ScreenW - 172) div 2, (Wm.ScreenH - 72) div 2, 170, 60,
                 @Wm.ConfDlg, 'Екран', 0) then
  begin
    Wm.ConfId := Wm.Win[Wm.Count - 1].Id;
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
  end;
end;

procedure WmScreenConfirmTick(var Wm: TWm; Seconds: LongInt; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.ConfId);
  if I < 0 then
    Exit;
  Wm.ConfDlg.Ctl[1].Text := ConfText(Seconds);
  RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure WmScreenConfirmClose(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.ConfId);
  if I >= 0 then
    RemoveWindow(Wm, I, Damage);
  Wm.ConfId := 0;
end;

function WmScreenConfirmTake(var Wm: TWm; var Damage: TRegion): LongInt;
begin
  WmScreenConfirmTake := -1;
  if WinIndexById(Wm, Wm.ConfId) < 0 then
  begin
    Wm.ConfId := 0;
    Exit;
  end;
  WmScreenConfirmTake := DlgTakeResult(Wm.ConfDlg);
  if WmScreenConfirmTake >= 0 then
    WmScreenConfirmClose(Wm, Damage)
  else
    WmScreenConfirmTake := -1;
end;

end.
