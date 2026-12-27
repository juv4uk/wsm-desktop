{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вікна, що не мають власної програми: "Про систему", "Присвята Шоколадці",
  "Кіт каже" й підтвердження вимкнення чи перезавантаження.

  Винесено з vy_wm, щоб менеджер вікон не ріс разом із кожним таким вікном.
  Типи беремо з vy_wm_types, а хелпери вікон (RaiseIfOpen, OpenDlgWindow,
  RemoveWindow, WinIndexById, WinExtent, MenuBarRect, DockRect, WinTitleRect,
  WmMenuSync, ActiveTop, WmAdd) — з vy_wm у реалізації: інтерфейс vy_wm про
  цей unit не знає, тож обіг замикається лише в реалізації.
}
unit vy_wm_about;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_wm_types, vy_region, vy_wm_menu, vy_wm_dock, vy_wm_windows, vy_wm_core;

const
  AboutW = 232;
  AboutH = 122;
  AboutVersion = '0.1.0'; { версія пакета wsm/packages/vyshnia.scm }
  AboutFrames = 8;
  AboutBob: array[0..AboutFrames - 1] of LongInt = (0, 0, 1, 2, 2, 1, 0, 0);

{ Час роботи словами: "3 год 5 хв", "12 хв 4 с", "7 с". }
function FormatUptime(Sec: Int64): string;

{ Вікно "Про систему": відкривається вишнею у стрічці меню. Анімація лише у видимому вікні. }
procedure WmAboutInfo(const Wm: TWm; var Info: TAboutInfo);
procedure WmAboutOpen(var Wm: TWm; var Damage: TRegion);
procedure WmAboutTick(var Wm: TWm; var Damage: TRegion);
{ Ненав'язлива присвята з контекстного меню. }
procedure WmDedicationOpen(var Wm: TWm; var Damage: TRegion);
procedure WmDedicationTake(var Wm: TWm; var Damage: TRegion);
{ Вимкнення чи перезавантаження з меню: спершу запитання, дія в Take. }
procedure WmPowerAsk(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
procedure WmPowerTake(var Wm: TWm; var Damage: TRegion);
{ Праве котяче око: коротке добре слово. }
procedure WmWishOpen(var Wm: TWm; var Damage: TRegion);
procedure WmWishTake(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_wm, vy_ctrl, vy_layout, vy_frametime, vy_os;

function FormatUptime(Sec: Int64): string;
const
  { Типізовані сталі, а не голі літерали: інакше FPC зводить доданок до
    UnicodeString і попереджає про неявне перетворення. }
  HourTail: string = ' год ';
  MinTail: string = ' хв ';
  MinEnd: string = ' хв';
  SecTail: string = ' с';
begin
  if Sec < 0 then
    Sec := 0;
  if Sec >= 3600 then
    FormatUptime := OsIntToStr(Sec div 3600) + HourTail + OsIntToStr((Sec mod 3600) div 60) + MinEnd
  else if Sec >= 60 then
    FormatUptime := OsIntToStr(Sec div 60) + MinTail + OsIntToStr(Sec mod 60) + SecTail
  else
    FormatUptime := OsIntToStr(Sec) + SecTail;
end;

procedure WmAboutInfo(const Wm: TWm; var Info: TAboutInfo);
const
  { Пасхалка: покличте вікно ще раз, поки воно відкрите. }
  Cherries: array[0..4] of string = (
    'Садок вишневий коло хати,',
    'Хрущі над вишнями гудуть,',
    'Просте росте довше за складне.',
    'У кожній кісточці спить садок.',
    'Дякуємо, що ти тут, друже.');
begin
  if Wm.AboutPicked > 0 then
    Info.Cherry := Cherries[(Wm.AboutPicked - 1) mod 5]
  else
    Info.Cherry := '';
  Info.Version := AboutVersion;
  Info.Canvas := OsIntToStr(Wm.ScreenW) + 'x' + OsIntToStr(Wm.ScreenH);
  if Wm.DisplayScale > 0 then
    Info.Scale := 'x' + OsIntToStr(Wm.DisplayScale)
  else
    Info.Scale := '?';
  Info.KeyboardMode := 'Фізичні клавіші';
  Info.Keyboard := LayoutName(LayoutCur);
  Info.Uptime := FormatUptime((FtNowUs - Wm.StartUs) div 1000000);
end;


procedure WmAboutOpen(var Wm: TWm; var Damage: TRegion);
var
  W, H, I: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.AboutId, Damage) then
  begin
    Inc(Wm.AboutPicked);
    I := WinIndexById(Wm, Wm.AboutId);
    if I >= 0 then
    begin
      WmAboutInfo(Wm, Wm.Win[I].AboutInfo);
      RgnAddRect(Damage, WinExtent(Wm.Win[I]));
    end;
    Exit;
  end;
  Wm.AboutPicked := 0;
  W := AboutW;
  H := AboutH;
  if W > Wm.ScreenW - 2 then
    W := Wm.ScreenW - 2;
  if H > Wm.ScreenH - MenuBarH - 2 then
    H := Wm.ScreenH - MenuBarH - 2;
  if WmAdd(Wm, (Wm.ScreenW - W - 2) div 2,
           MenuBarH + (Wm.ScreenH - MenuBarH - H - 2) div 2,
           W, H, 9, 'Про систему', 0) then
  begin
    Wm.AboutId := Wm.Win[Wm.Count - 1].Id;
    WmAboutInfo(Wm, Wm.Win[Wm.Count - 1].AboutInfo);
    Wm.Win[Wm.Count - 1].AnimFrame := 0;
    RgnAddRect(Damage, WinExtent(Wm.Win[Wm.Count - 1]));
    RgnAddRect(Damage, MenuBarRect(Wm));
    if Wm.DockOpen then
      RgnAddRect(Damage, DockRect(Wm));
    if Wm.Count > 1 then
      RgnAddRect(Damage, WinTitleRect(Wm.Win[Wm.Count - 2]));
    WmMenuSync(Wm, Damage);
  end;
end;

procedure WmAboutTick(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.AboutId);
  if I < 0 then
  begin
    Wm.AboutId := 0;
    Exit;
  end;
  { Не витрачаємо кадри й малювання, поки "Про систему" згорнуте або перекрите. }
  if Wm.Win[I].Minimized or (I <> ActiveTop(Wm)) then
    Exit;
  WmAboutInfo(Wm, Wm.Win[I].AboutInfo);
  Wm.Win[I].AnimFrame := (Wm.Win[I].AnimFrame + 1) mod AboutFrames;
  RgnAddRect(Damage, WinExtent(Wm.Win[I]));
end;

procedure WmDedicationOpen(var Wm: TWm; var Damage: TRegion);
begin
  if RaiseIfOpen(Wm, Wm.DedicationId, Damage) then
    Exit;
  DlgInit(Wm.DedicationDlg);
  Wm.DedicationDlg.CancelCmd := 1;
  DlgLabel(Wm.DedicationDlg, 8, 8, 'Присвячується моїй');
  DlgLabel(Wm.DedicationDlg, 8, 20, 'улюбленій кішці');
  DlgLabel(Wm.DedicationDlg, 8, 32, 'Шоколадці.');
  DlgButton(Wm.DedicationDlg, 68, 52, 72, 'Гаразд', 1, True);
  OpenDlgWindow(Wm, 208, 74, @Wm.DedicationDlg, 'Присвята Шоколадці',
    Wm.DedicationId, Damage);
end;

procedure WmDedicationTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.DedicationId);
  if I < 0 then
  begin
    Wm.DedicationId := 0;
    Exit;
  end;
  if DlgTakeResult(Wm.DedicationDlg) >= 0 then
  begin
    RemoveWindow(Wm, I, Damage);
    Wm.DedicationId := 0;
  end;
end;

procedure WmPowerAsk(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
var
  Cancel: LongInt;
  Question, Title: string;
begin
  if RaiseIfOpen(Wm, Wm.PowerId, Damage) then
    Exit;
  Wm.PowerCmd := Cmd;
  if Cmd = cmPowerOff then
  begin
    Title := 'Вимкнути';
    Question := 'Вимкнути комп''ютер?';
  end
  else
  begin
    Title := 'Перезавантажити';
    Question := 'Перезавантажити комп''ютер?';
  end;
  DlgInit(Wm.PowerDlg);
  Wm.PowerDlg.CancelCmd := 2;
  DlgLabel(Wm.PowerDlg, 8, 6, Question);
  DlgLabel(Wm.PowerDlg, 8, 18, 'Незбережене зникне.');
  DlgButton(Wm.PowerDlg, 20, 34, 60, 'Так', 1, False);
  Cancel := DlgButton(Wm.PowerDlg, 88, 34, 60, 'Скасувати', 2, True);
  Wm.PowerDlg.Focus := Cancel;
  OpenDlgWindow(Wm, 168, 52, @Wm.PowerDlg, Title, Wm.PowerId, Damage);
end;

procedure WmPowerTake(var Wm: TWm; var Damage: TRegion);
var
  I, R: LongInt;
  Action: TOsPowerAction;
  Message: string;
begin
  I := WinIndexById(Wm, Wm.PowerId);
  if I < 0 then
  begin
    Wm.PowerId := 0;
    Exit;
  end;
  R := DlgTakeResult(Wm.PowerDlg);
  if R < 0 then
    Exit;
  RemoveWindow(Wm, I, Damage);
  Wm.PowerId := 0;
  if R <> 1 then
    Exit;
  if Wm.PowerCmd = cmPowerOff then
    Action := osPowerShutdown
  else
    Action := osPowerReboot;
  Message := '';
  OsPowerExecute(Action, Message);   { вдалий виклик не повертається }
end;

procedure WmWishOpen(var Wm: TWm; var Damage: TRegion);
const
  WishCount = 5;
  Wishes: array[0..WishCount - 1, 0..1] of string = (
    ('Мур. Усе вийде,', 'крок за кроком.'),
    ('Випий води', 'і потягнися.'),
    ('Глянь у далечінь:', 'очам треба спочити.'),
    ('Зроблено вже багато.', 'Можна й перепочити.'),
    ('Погладь когось', 'пухнастого.'));
var
  K: LongInt;
begin
  if RaiseIfOpen(Wm, Wm.WishId, Damage) then
    Exit;
  K := Wm.WishNext mod WishCount;
  Wm.WishNext := K + 1;
  DlgInit(Wm.WishDlg);
  Wm.WishDlg.CancelCmd := 1;
  DlgLabel(Wm.WishDlg, 8, 10, Wishes[K, 0]);
  DlgLabel(Wm.WishDlg, 8, 24, Wishes[K, 1]);
  DlgButton(Wm.WishDlg, 68, 44, 72, 'Мур', 1, True);
  OpenDlgWindow(Wm, 208, 66, @Wm.WishDlg, 'Кіт каже', Wm.WishId, Damage);
end;

procedure WmWishTake(var Wm: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  I := WinIndexById(Wm, Wm.WishId);
  if I < 0 then
  begin
    Wm.WishId := 0;
    Exit;
  end;
  if DlgTakeResult(Wm.WishDlg) >= 0 then
  begin
    RemoveWindow(Wm, I, Damage);
    Wm.WishId := 0;
  end;
end;

end.
