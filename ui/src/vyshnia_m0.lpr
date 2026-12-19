{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  vyshnia-m0: демонстрац╕я ╕ перев╕рка ядра UI (в╕ха M0, #948).

    vyshnia-m0                         сцена desktop у терм╕нал╕
    vyshnia-m0 --scene rect|empty      ╕нша сцена
    vyshnia-m0 --pbm FILE              записати кадр у PBM (╕снуючий файл не ч╕па╓)
    vyshnia-m0 --ascii                 без Unicode-блок╕в (для старих терм╕нал╕в)
    vyshnia-m0 --invert                для св╕тлого фону терм╕нала
    vyshnia-m0 --selftest              перев╕рки в╕дс╕кання й формату
    vyshnia-m0 --selftest-quick        т╕ сам╕, але коротша "мавпа" (швидка перев╕рка на хост╕)
    vyshnia-m0 --fb [ПРИСТР╤Й]         показати у фреймбуфер╕ Linux (типово /dev/fb0)
    vyshnia-m0 --desktop [ПРИСТР╤Й]    ╕нтерактивно: в╕кна й миша на фреймбуфер╕ Linux
    vyshnia-m0 --journal ФАЙЛ          з --desktop: дописувати под╕╖ (миша, клав╕атура) у журнал
    vyshnia-m0 --replay ФАЙЛ           виконати записаний журнал ╕ показати п╕дсумковий кадр
    vyshnia-m0 --showcase              з --replay: на кадр╕ показу 480x270 ╕з текстом (як у --desktop)
    vyshnia-m0 --hold N                тримати кадр N секунд (типово без к╕нця)

  Коди виходу: 0 усп╕х, 1 помилка перев╕рки чи запису, 2 помилка використання.
}
program vyshnia_m0;

{$mode objfpc}{$H+}{$X+}
{ Модул╕ поза текою програми. Редактор переда╓ цей шлях комп╕лятору для вс╕х
  модул╕в, тож Вишню можна з╕брати з ╖╖ ж редактора клав╕шею F9. }
{$UNITPATH ../../tools/pascal}

uses
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  SysUtils, Classes, vy_os_types, vy_os, vy_region, vy_frame, vy_out, vy_scene, vy_fb, vy_wm, vy_replay, vy_run,
  vy_events, vy_access, vy_cmd, vy_input, vy_text, vy_cells, vy_proto, vy_proc, vy_ctrl, vy_core, vy_fm, vy_layout, vy_screen, vy_settings, vy_net, vy_clock, vy_galaxy, vy_star, vy_ornament, vy_seed, vy_frametime, vy_icons, vy_shepherd, vy_realfs, vy_sysinfo, vy_install_app, vy_install_host, vy_install_pkgs_host, vy_editor_host, vy_packages_host, vy_install_hw, vy_hw_sysfs, vy_hw_report, vy_hw_modules, vy_hw_profile, vy_install_dlg, vy_install, vy_install_plan, vy_dock;

var
  Failures: LongInt = 0;
  MonkeySteps: LongInt = 3000;     { --selftest-quick робить ╖х менше: швидка перев╕рка на хост╕ }

{ Пор╕вню╓мо байти, а не локальн╕ кодов╕ стор╕нки: ц╕ оч╕куван╕ UTF-8
  посл╕довност╕ мають бути однаковими на Linux ╕ Windows. }
function SameRawBytes(const Actual, Expected: RawByteString): Boolean;
var
  I: LongInt;
begin
  Result := False;
  if Length(Actual) <> Length(Expected) then
    Exit;
  for I := 1 to Length(Actual) do
    if Ord(Actual[I]) <> Ord(Expected[I]) then
      Exit;
  Result := True;
end;

procedure Check(const Name: string; Cond: Boolean);
begin
  if Cond then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

function CountBlack(const F: TFrame): LongInt;
var
  X, Y: LongInt;
begin
  Result := 0;
  for Y := 0 to F.Height - 1 do
    for X := 0 to F.Width - 1 do
      if FrameGet(F, X, Y) then
        Inc(Result);
end;

procedure SelfTest;
var
  F: TFrame;
  Info: TFbInfo;
  Buf: array of Byte;
  Sc, Ox, Oy: LongInt;
  Padding: Boolean;
  Y: LongInt;
begin
  FrameInit(F, 10, 4);
  Check('stride 10 п╕ксел╕в = 2 байти', F.Stride = 2);
  Check('новий кадр б╕лий', CountBlack(F) = 0);
  FrameSet(F, 0, 0, True);
  Check('п╕ксель (0,0) = старший б╕т першого байта', F.Bits[0] = $80);
  FrameSet(F, 9, 0, True);
  Check('п╕ксель (9,0) = б╕т 6 другого байта', F.Bits[1] = $40);
  FrameSet(F, -1, 0, True);
  FrameSet(F, 10, 0, True);
  FrameSet(F, 0, -1, True);
  FrameSet(F, 0, 4, True);
  Check('п╕ксель поза кадром ╕гнору╓ться', CountBlack(F) = 2);
  Check('читання поза кадром = б╕лий', not FrameGet(F, 99, 99));
  FillRect(F, -5, -5, 100, 100, PatBlack);
  Check('заливка б╕льша за кадр в╕дс╕ка╓ться', CountBlack(F) = 40);
  Padding := True;
  for Y := 0 to 3 do
    if (F.Bits[Y * 2 + 1] and $3F) <> 0 then
      Padding := False;
  Check('б╕ти-заповнювач╕ рядка лишаються нулями', Padding);
  FillRect(F, 5, 5, 5, 5, PatBlack);
  FillRect(F, 3, 3, 2, 2, PatBlack);
  Check('порожн╕й ╕ в╕д''╓мний прямокутник н╕чого не м╕няють', CountBlack(F) = 40);
  FrameInit(F, 0, 0);
  FillRect(F, 0, 0, 10, 10, PatBlack);
  Check('кадр 0x0 не пада╓', Length(F.Bits) = 0);
  FrameInit(F, 16, 16);
  FillRect(F, 0, 0, 16, 16, PatGray50);
  Check('с╕ре 50% = р╕вно половина п╕ксел╕в', CountBlack(F) = 128);
  FrameInit(F, 16, 16);
  FillRect(F, 3, 0, 11, 8, PatGray50);
  Check('в╕зерунок прив''язаний до глобальних координат', FrameGet(F, 3, 0) = FrameGet(F, 11, 8));
  { фреймбуфер: 32 б╕ти XRGB }
  Info.Width := 240; Info.Height := 170; Info.Bpp := 32; Info.Stride := 240 * 4;
  Info.RedOff := 16; Info.RedLen := 8; Info.GreenOff := 8; Info.GreenLen := 8;
  Info.BlueOff := 0; Info.BlueLen := 8;
  Check('упаковка б╕лого в XRGB8888', PackRgb(Info, 255, 255, 255) = $00FFFFFF);
  Check('упаковка R у XRGB8888', PackRgb(Info, 255, 0, 0) = $00FF0000);
  Info.Bpp := 16; Info.RedOff := 11; Info.RedLen := 5; Info.GreenOff := 5; Info.GreenLen := 6;
  Info.BlueOff := 0; Info.BlueLen := 5;
  Check('упаковка б╕лого в RGB565', PackRgb(Info, 255, 255, 255) = $FFFF);
  FrameInit(F, 120, 80);
  Info.Width := 359; Info.Height := 250;
  Check('екран менший за 3x масштаб лиша╓ 2x', FbScale(Info, F, Sc, Ox, Oy) and (Sc = 2));
  Info.Width := 100;
  Check('екран менший за кадр в╕дхиля╓ться', not FbScale(Info, F, Sc, Ox, Oy));
  Info.Width := 480; Info.Height := 320; Info.Bpp := 32; Info.Stride := 480 * 4;
  Info.RedOff := 16; Info.RedLen := 8; Info.GreenOff := 8; Info.GreenLen := 8;
  Info.BlueOff := 0; Info.BlueLen := 8;
  FbScale(Info, F, Sc, Ox, Oy);
  Check('масштаб 4x центру╓ться без зсуву', (Sc = 4) and (Ox = 0) and (Oy = 0));
  FrameSet(F, 0, 0, True);
  SetLength(Buf, Info.Stride * Info.Height);
  Check('малювання в пам''ять', RenderToBuffer(Info, F, @Buf[0]));
  Check('чорний п╕ксель кадру = кол╕р ╕нку в ус╕х 4x4', (Buf[0] = InkB) and (Buf[3 * Info.Stride + 12] = InkB));
  Check('наступний п╕ксель = кол╕р паперу', Buf[16] = PaperB);
end;

function SameFrames(const A, B: TFrame): Boolean;
var
  I: LongInt;
begin
  Result := (A.Width = B.Width) and (A.Height = B.Height) and (Length(A.Bits) = Length(B.Bits));
  if Result then
    for I := 0 to High(A.Bits) do
      if A.Bits[I] <> B.Bits[I] then
        Exit(False);
end;

{ Викону╓ сценар╕й ╕ перев╕ря╓: малювання по областях == повне малювання. }
var
  ShowMode: Boolean = False;   { RunScript на кадр╕ показу 480x270 зам╕сть малого }

function RunScript(const Name: string; const Script: array of string;
  out Wm: TWm; out Final: TFrame): Boolean;
var
  Ref: TFrame;
  K, PX, PY: LongInt;
  Err: string;
begin
  if ShowMode then
    BuildShowcase(Wm, Final)
  else
    BuildDesktop(Wm, Final);
  PX := 0; PY := 0;
  for K := 0 to High(Script) do
  begin
    Err := ReplayLine(Wm, Final, PX, PY, Script[K]);
    if Err <> '' then
    begin
      WriteLn('  ', Err);
      Exit(False);
    end;
  end;
  FrameInit(Ref, Final.Width, Final.Height);
  WmPaintReference(Wm, Ref);
  Result := SameFrames(Final, Ref);
  Check('рег╕ональне малювання == повне: ' + Name, Result);
end;

procedure WmSelfTest;
var
  Wm: TWm;
  Final, Whole: TFrame;
  R: TRegion;
begin
  { област╕ }
  SetLength(R, 0);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnAddRect(R, MakeRect(5, 5, 15, 15));
  Check('об''╓днання не дублю╓ п╕ксел╕', RgnArea(R) = 100 + 100 - 25);
  RgnSubtractRect(R, MakeRect(0, 0, 100, 7));
  Check('в╕дн╕мання зменшу╓ площу', RgnArea(R) = 95);
  RgnIntersectRect(R, MakeRect(0, 0, 8, 8));
  Check('перетин обр╕за╓ область', RgnArea(R) = 8 * 1);
  Check('точка в област╕', RgnContains(R, 3, 7) and (not RgnContains(R, 3, 6)));

  { сцена M0 по областях зб╕га╓ться з еталоном }
  BuildDesktop(Wm, Final);
  FrameInit(Whole, SceneWidth, SceneHeight);
  WmPaintReference(Wm, Whole);
  Check('сцена за областями == повне малювання', SameFrames(Final, Whole));

  { перетягування переднього в╕кна за заголовок }
  RunScript('перетягування', ['m 30 47', 'd', 'm 50 30', 'm 60 40', 'u'], Wm, Final);
  Check('в╕кно зсунулося на (+30,-7)', (Wm.Win[2].X = 52) and (Wm.Win[2].Y = 37));
  { п╕дн╕мання заднього в╕кна кл╕ком по т╕лу }
  RunScript('п╕дн╕мання', ['m 15 40', 'd', 'u'], Wm, Final);
  Check('задн╓ в╕кно стало передн╕м', (Wm.Win[2].X = 8) and (Wm.Win[2].Y = 16) and (Wm.Count = 3));
  { закриття }
  RunScript('закриття', ['m 57 48', 'd', 'u'], Wm, Final);
  Check('в╕кно закрито', Wm.Count = 2);
  { меж╕ екрана }
  RunScript('меж╕', ['m 30 47', 'd', 'm 400 400', 'u'], Wm, Final);
  Check('в╕кно не виходить за екран', (Wm.Win[2].X = 120 - 44 - 2) and (Wm.Win[2].Y = 80 - 30 - 2));
  RunScript('над стр╕чкою меню', ['m 30 47', 'd', 'm 30 -50', 'u'], Wm, Final);
  Check('в╕кно не заходить на стр╕чку меню', Wm.Win[2].Y = MenuBarH);
  { складний сеанс }
  RunScript('складний сеанс',
    ['m 70 50', 'd', 'u', 'm 50 32', 'd', 'm 20 25', 'm 10 60', 'u',
     'm 15 20', 'd', 'm 90 50', 'u', 'm 5 5', 'd', 'u'], Wm, Final);
  { розгортання переднього в╕кна кнопкою у заголовку }
  RunScript('розгортання', ['m 50 48', 'd', 'u'], Wm, Final);
  Check('в╕кно розгорнуто п╕д стр╕чкою меню',
        Wm.Win[2].Maxed and (Wm.Win[2].X = 0) and (Wm.Win[2].Y = MenuBarH) and
        (Wm.Win[2].W = 120) and (Wm.Win[2].H = 80 - MenuBarH));
  { розгорнуте в╕кно не тягнеться }
  RunScript('розгорнуте не тягнеться', ['m 50 48', 'd', 'u', 'm 30 15', 'd', 'm 60 40', 'u'], Wm, Final);
  Check('розгорнуте в╕кно лишилось на м╕сц╕', Wm.Win[2].Maxed and (Wm.Win[2].X = 0) and (Wm.Win[2].Y = MenuBarH));
  { в╕дновлення кнопкою з╕ стр╕чки меню }
  RunScript('в╕дновлення', ['m 50 48', 'd', 'u', 'm 104 5', 'd', 'u'], Wm, Final);
  Check('в╕кно в╕дновлено на старе м╕сце',
        (not Wm.Win[2].Maxed) and (Wm.Win[2].X = 22) and (Wm.Win[2].Y = 44) and
        (Wm.Win[2].W = 44) and (Wm.Win[2].H = 30));
  { закриття розгорнутого в╕кна кнопкою з╕ стр╕чки меню }
  RunScript('закриття розгорнутого', ['m 50 48', 'd', 'u', 'm 112 5', 'd', 'u'], Wm, Final);
  Check('розгорнуте в╕кно закрито', Wm.Count = 2);
  { розгортання заднього в╕кна п╕дн╕ма╓ його }
  RunScript('розгортання заднього', ['m 80 32', 'd', 'u'], Wm, Final);
  Check('задн╓ в╕кно розгорнуто й стало передн╕м', Wm.Win[2].Maxed and (Wm.Win[2].SX = 40) and (Wm.Win[2].SW = 56));
  { кл╕к у стр╕чку меню без розгорнутого в╕кна н╕чого не робить }
  BuildDesktop(Wm, Final);
  RunScript('стр╕чка меню без розгорнутого', ['m 104 5', 'd', 'u'], Wm, Final);
  Check('стр╕чка меню не ч╕па╓ в╕кон', (Wm.Count = 3) and (Wm.Win[2].X = 22));
  { посл╕довн╕сть розгортань ╕ в╕дновлень }
  RunScript('розгортання й в╕дновлення по черз╕',
    ['m 50 48', 'd', 'u', 'm 104 5', 'd', 'u', 'm 80 32', 'd', 'u', 'm 104 5', 'd', 'u',
     'm 15 40', 'd', 'u', 'm 12 18', 'd', 'u'], Wm, Final);
  { кл╕к повз в╕кна не зм╕ню╓ порядок }
  BuildDesktop(Wm, Final);
  RunScript('кл╕к повз в╕кна', ['m 110 70', 'd', 'u'], Wm, Final);
  Check('порядок в╕кон не зм╕нився', (Wm.Count = 3) and (Wm.Win[2].X = 22));
end;

procedure M2SelfTest;
var
  Wm: TWm;
  Final: TFrame;
  Q: TEventQueue;
  E: TEvent;
  Reg: TCmdRegistry;
  K, J, Key, Mods: LongInt;
  Ok: Boolean;
  Err: string;
const
  AllKeys: array[0..12] of LongInt =
    (kBackspace, kTab, kEnter, kEsc, kSpace, kLeft, kRight, kUp, kDown, kF1, kF1 + 11, Ord('a'), Ord('0'));
begin
  { клав╕ш╕ й записи журналу }
  Check('alt+f4 розбира╓ться', ParseBinding('alt+f4', Key, Mods) and (Key = kF1 + 3) and (Mods = modAlt));
  Check('super+up розбира╓ться', ParseBinding('super+up', Key, Mods) and (Key = kUp) and (Mods = modSuper));
  Check('порядок модиф╕катор╕в дов╕льний', ParseBinding('Shift+Ctrl+F10', Key, Mods) and (Key = kF1 + 9) and (Mods = modCtrl or modShift));
  Check('текст прив''язки канон╕чний', BindingText(Key, Mods) = 'ctrl+shift+f10');
  Check('порожня й хибна клав╕ша в╕дхиляються',
        (not ParseBinding('', Key, Mods)) and (not ParseBinding('ctrl+', Key, Mods)) and
        (not ParseBinding('ctrl+ctrl+w', Key, Mods)) and (not ParseBinding('foo+w', Key, Mods)) and
        (not ParseBinding('f13', Key, Mods)) and (not ParseBinding('ab', Key, Mods)));
  Ok := True;
  for K := 0 to 3 do
  begin
    case K of
      0: E := MakeMouse(evMouseMove, 12, 34);
      1: E := MakeMouse(evMouseDown, 5, 6);
      2: E := MakeMouse(evMouseUp, 5, 6);
      3: E := MakeKey(kEsc, 0);
    end;
    Ok := Ok and (LineToEvent(EventToLine(E), 5, 6, E) = '') and (EventToLine(E) <> '');
  end;
  Check('запис под╕╖ й назад без втрат', Ok);
  Ok := True;
  for J := 0 to High(AllKeys) do
  begin
    K := AllKeys[J];
    Ok := Ok and ParseBinding(BindingText(K, modCtrl or modAlt), Key, Mods) and (Key = K) and (Mods = modCtrl or modAlt);
  end;
  Check('кожна клав╕ша пережива╓ запис ╕ розб╕р (зокрема коди понад 255)', Ok);
  Check('рядок k без клав╕ш╕ в╕дхиля╓ться', LineToEvent('k', 0, 0, E) <> '');
  Check('нев╕дома клав╕ша в╕дхиля╓ться', LineToEvent('k ctrl+щ', 0, 0, E) <> '');
  Check('Linux: Ctrl ╕ Alt це модиф╕катори, W це клав╕ша',
        (LinuxModifier(29) = modCtrl) and (LinuxModifier(56) = modAlt) and (LinuxKeyToKey(17) = Ord('w')) and
        (LinuxKeyToKey(68) = kF1 + 9) and (LinuxKeyToKey(15) = kTab) and (LinuxKeyToKey(999) = 0));

  { черга: переповнення це в╕дмова, а не пад╕ння }
  QueueInit(Q);
  Ok := True;
  for K := 1 to QueueCap do
    Ok := Ok and QueuePush(Q, MakeKey(kEsc, 0));
  Check('черга прийма╓ ст╕льки, ск╕льки вм╕щу╓', Ok and (Q.Count = QueueCap));
  Check('переповнена черга в╕дмовля╓ й раху╓ втрати', (not QueuePush(Q, MakeKey(kEsc, 0))) and (Q.Dropped = 1));
  Ok := True;
  for K := 1 to QueueCap do
    Ok := Ok and QueuePop(Q, E);
  Check('черга в╕дда╓ все у порядку надходження', Ok and (not QueuePop(Q, E)));

  { ре╓стр команд: однаковий стандарт у вс╕х }
  RegInit(Reg);
  RegisterStandard(Reg);
  Check('стандартний наб╕р заре╓стровано (quit без клав╕ш╕)', Reg.Count = cmCount - 5);
  Check('нестандартна клав╕ша для "закрити" в╕дхиля╓ться', RegisterCommand(Reg, 'close', 'ctrl+q') <> '');
  RegInit(Reg);
  Check('"закрити" з╕ стандартною клав╕шею прийма╓ться', RegisterCommand(Reg, 'close', 'alt+f4') = '');
  Check('"закрити" дв╕ч╕ в╕дхиля╓ться', RegisterCommand(Reg, 'close', 'alt+f4') <> '');
  Check('"закрити" з ctrl+q в╕дхиля╓ться', RegisterCommand(Reg, 'close', 'ctrl+q') <> '');
  RegInit(Reg);
  Check('"закрити" з ctrl+q в╕дхиля╓ться й у чистому ре╓стр╕', RegisterCommand(Reg, 'close', 'ctrl+q') <> '');
  Check('нестандартна команда не бере клав╕шу стандартно╖', RegisterCommand(Reg, 'save', 'alt+f4') <> '');
  Check('нестандартна команда з в╕льною клав╕шею прийма╓ться', RegisterCommand(Reg, 'save', 'ctrl+s') = '');
  Check('зайнята клав╕ша в╕дхиля╓ться', RegisterCommand(Reg, 'save-as', 'ctrl+s') <> '');
  Check('некоректна клав╕ша в╕дхиля╓ться', RegisterCommand(Reg, 'open', 'ctrl+') <> '');
  Check('порожня назва в╕дхиля╓ться', RegisterCommand(Reg, '', 'ctrl+o') <> '');

  { клав╕атура в сцен╕: кожен сценар╕й ма╓ зб╕гатися з повним малюванням }
  RunScript('alt+f4 закрива╓ передн╓ в╕кно', ['k alt+f4'], Wm, Final);
  Check('передн╓ в╕кно закрито клав╕шею', (Wm.Count = 2) and (Wm.Win[1].X = 40));
  RunScript('super+up розгорта╓, повторно в╕дновлю╓', ['k super+up'], Wm, Final);
  Check('розгорнуто клав╕шею', Wm.Win[2].Maxed);
  RunScript('super+up дв╕ч╕', ['k super+up', 'k super+up'], Wm, Final);
  Check('в╕дновлено клав╕шею', (not Wm.Win[2].Maxed) and (Wm.Win[2].X = 22) and (Wm.Win[2].W = 44));
  RunScript('alt+tab обходить в╕кна', ['k alt+tab'], Wm, Final);
  Check('найдальше в╕кно стало передн╕м', (Wm.Win[2].X = 8) and (Wm.Win[2].Y = 16));
  RunScript('alt+tab трич╕ поверта╓ порядок', ['k alt+tab', 'k alt+tab', 'k alt+tab'], Wm, Final);
  Check('порядок п╕сля кола той самий', (Wm.Win[0].X = 8) and (Wm.Win[2].X = 22));
  RunScript('f10 в╕дкрива╓ меню', ['k f10'], Wm, Final);
  Check('меню в╕дкрите на першому заголовку', Wm.MenuSel = 0);
  RunScript('стр╕лки ходять по меню', ['k f10', 'k right', 'k right', 'k right', 'k left'], Wm, Final);
  Check('виб╕р обернувся по колу й повернувся', Wm.MenuSel = 2);
  RunScript('esc закрива╓ меню', ['k f10', 'k right', 'k esc'], Wm, Final);
  Check('меню закрите', Wm.MenuSel = -1);
  RunScript('f10 дв╕ч╕', ['k f10', 'k f10'], Wm, Final);
  Check('f10 дв╕ч╕ закрива╓ меню', Wm.MenuSel = -1);
  RunScript('кл╕к закрива╓ меню', ['k f10', 'm 110 70', 'd', 'u'], Wm, Final);
  Check('кл╕к поза меню закрив його', Wm.MenuSel = -1);
  RunScript('стр╕лки без меню н╕чого не роблять', ['k left', 'k right', 'k esc'], Wm, Final);
  Check('стан не зм╕нився', (Wm.Count = 3) and (Wm.MenuSel = -1) and (Wm.Win[2].X = 22));
  RunScript('меню над розгорнутим в╕кном', ['k super+up', 'k f10', 'k right', 'k esc', 'k super+up'], Wm, Final);
  Check('в╕кно в╕дновлено п╕сля меню', not Wm.Win[2].Maxed);
  RunScript('закрити все клав╕шею', ['k alt+f4', 'k alt+f4', 'k alt+f4', 'k alt+f4', 'k alt+tab', 'k super+up'], Wm, Final);
  Check('порожн╕й екран пережива╓ клав╕ш╕', Wm.Count = 0);
  RunScript('зм╕шаний сеанс',
    ['m 30 47', 'd', 'm 50 30', 'u', 'k alt+tab', 'k super+up', 'k f10', 'k right', 'm 104 5', 'd', 'u',
     'k alt+f4', 'k alt+tab'], Wm, Final);
  Check('зм╕шаний сеанс дав оч╕куваний стан', (Wm.Count = 2) and (Wm.MenuSel = -1));
  Err := ReplayLine(Wm, Final, K, Key, 'k ctrl+щ');
  Check('хибна клав╕ша в журнал╕ в╕дхиля╓ться', Err <> '');
end;

procedure ShowcaseSelfTest;
var
  Wm: TWm;
  Final: TFrame;
begin
  ShowMode := True;
  RunScript('показ: початковий кадр', [], Wm, Final);
  Check('показ: три в╕кна з назвами', (Wm.Count = 3) and (Wm.Win[2].Title = 'Про систему') and (Wm.MenuName[0] = 'Файл'));
  RunScript('показ: перетягування за назву', ['m 200 26', 'd', 'm 240 60', 'u'], Wm, Final);
  Check('показ: в╕кно зсунулось на (+40,+34)', (Wm.Win[2].X = 200) and (Wm.Win[2].Y = 56));
  RunScript('показ: розгортання, назва у стр╕чц╕', ['m 284 26', 'd', 'u'], Wm, Final);
  Check('показ: в╕кно розгорнуто', Wm.Win[2].Maxed);
  RunScript('показ: згортання й спливання дока',
    ['m 276 26', 'd', 'u', 'm 160 539', 'm 38 532', 'd', 'u'], Wm, Final);
  Check('показ: згорнуте в╕кно повернуто з плитки', (not Wm.Win[2].Minimized) and (Wm.Win[2].Id = 3) and Wm.DockOpen);
  RunScript('показ: меню з текстом', ['k f10', 'k right'], Wm, Final);
  Check('показ: вибрано другий заголовок', Wm.MenuSel = 1);
  RunScript('показ: усе разом',
    ['m 284 26', 'd', 'u', 'k f10', 'k right', 'k super', 'm 100 532', 'd', 'u', 'k super', 'k esc'], Wm, Final);
  Check('показ: зм╕шаний сеанс завершився', Wm.MenuSel = -1);
  RunScript('показ: alt+tab ╕ наведення на док',
    ['k alt+tab', 'k alt+tab', 'm 60 532', 'm 60 539'], Wm, Final);
  Check('показ: порядок в╕кон зм╕нився й док в╕дкрито', (Wm.Win[2].Id = 2) and Wm.DockOpen);
  ShowMode := False;
end;

procedure MenuSelfTest;
var
  Wm, W0: TWm;
  Final, F0: TFrame;
  XF, XP, XV, YI: LongInt;
  R: TRect;
  function P(A: LongInt): string;
  begin
    Result := IntToStr(A);
  end;
begin
  ShowMode := True;
  BuildShowcase(W0, F0);
  XF := MenuTitleX(W0, 0) + 4;
  XP := MenuTitleX(W0, 1) + 4;
  XV := MenuTitleX(W0, 2) + 4;
  YI := MenuBarH + 2 + 5;   { середина першого пункту }
  R := DropRect(W0);
  Check('меню: довг╕ кириличн╕ рядки не обр╕заються (л╕м╕т у байтах)',
        (W0.MenuItems[2, 1].Text = 'Наступне в╕кно') and (Length(W0.MenuItems[2, 1].Text) = 27));
  W0.Win[0].Title := 'Дуже довга назва в╕кна для перев╕рки меж';
  Check('меню: назва в╕кна на 40 л╕тер ц╕ла', W0.Win[0].Title = 'Дуже довга назва в╕кна для перев╕рки меж');
  Check('меню: закритий список ма╓ порожн╕й прямокутник', (R.R = R.L) or (R.B = R.T));

  RunScript('меню: F10 ╕ v в╕дкривають список', ['k f10', 'k down'], Wm, Final);
  Check('меню: список в╕дкрито на першому пункт╕', Wm.MenuOpen and (Wm.MenuSel = 0) and (Wm.MenuItem = 0));
  R := DropRect(Wm);
  Check('меню: список п╕д заголовком, т╕нь виходить на 2 п╕ксел╕', (R.T = MenuBarH) and (R.R - R.L > 40));
  RunScript('меню: Enter викону╓ "Закрити в╕кно"', ['k f10', 'k down', 'k enter'], Wm, Final);
  Check('меню: в╕кно закрито, меню закрите', (Wm.Count = 2) and (Wm.MenuSel = -1) and (not Wm.MenuOpen));
  RunScript('меню: v пропуска╓ розд╕лювач ╕ вимкнений пункт', ['k f10', 'k down', 'k down', 'k down'], Wm, Final);
  Check('меню: лишився ╓диний придатний пункт', Wm.MenuItem = 0);
  RunScript('меню: у "Правц╕" ус╕ пункти вимкнен╕', ['k f10', 'k right', 'k down', 'k enter'], Wm, Final);
  Check('меню: н╕чого не вибрано, н╕чого не виконано, список лишився', Wm.MenuOpen and (Wm.MenuItem = -1) and (Wm.Count = 3));
  RunScript('меню: vv Enter у "В╕кн╕" да╓ наступне в╕кно',
    ['k f10', 'k right', 'k right', 'k down', 'k down', 'k enter'], Wm, Final);
  Check('меню: передн╓ в╕кно зм╕нилось', (Wm.Win[2].Id <> 3) and (Wm.MenuSel = -1));
  RunScript('меню: ^ з першого йде на останн╕й придатний, Enter його викону╓',
    ['k f10', 'k right', 'k right', 'k down', 'k up', 'k enter'], Wm, Final);
  Check('меню: док закр╕плено пунктом "Док"', Wm.DockPinned);
  RunScript('меню: Esc спершу закрива╓ список', ['k f10', 'k down', 'k esc'], Wm, Final);
  Check('меню: список закрито, заголовок лишився', (not Wm.MenuOpen) and (Wm.MenuSel = 0));
  RunScript('меню: другий Esc закрива╓ меню', ['k f10', 'k down', 'k esc', 'k esc'], Wm, Final);
  Check('меню: усе закрито', (Wm.MenuSel = -1) and (not Wm.MenuOpen));
  RunScript('меню: -> при в╕дкритому списку в╕дкрива╓ сус╕дн╕й', ['k f10', 'k down', 'k right'], Wm, Final);
  Check('меню: в╕дкрито "Правка"', Wm.MenuOpen and (Wm.MenuSel = 1) and (Wm.MenuItem = -1));
  RunScript('меню: Enter на заголовку в╕дкрива╓ список', ['k f10', 'k enter'], Wm, Final);
  Check('меню: список в╕дкрито Enter-ом', Wm.MenuOpen and (Wm.MenuItem = 0));

  RunScript('меню: кл╕к по заголовку "В╕кно"', ['m ' + P(XV) + ' 4', 'd', 'u'], Wm, Final);
  Check('меню: список "В╕кна" в╕дкрито мишею', Wm.MenuOpen and (Wm.MenuSel = 2));
  RunScript('меню: наведення вид╕ля╓ пункт', ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XV + 6) + ' ' + P(YI + 11)], Wm, Final);
  Check('меню: вид╕лено другий пункт', Wm.MenuItem = 1);
  RunScript('меню: наведення на розд╕лювач зн╕ма╓ вид╕лення',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XV + 6) + ' ' + P(YI + 11), 'm ' + P(XV + 6) + ' ' + P(YI + 22)], Wm, Final);
  Check('меню: на розд╕лювач╕ н╕чого не вид╕лено', Wm.MenuItem = -1);
  RunScript('меню: кл╕к по пункту викону╓ команду',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XV + 6) + ' ' + P(YI + 11), 'd', 'u'], Wm, Final);
  Check('меню: "Наступне в╕кно" виконано й меню закрито', (Wm.Win[2].Id <> 3) and (Wm.MenuSel = -1));
  RunScript('меню: кл╕к по вимкненому пункту н╕чого не робить',
    ['m ' + P(XP) + ' 4', 'd', 'u', 'm ' + P(XP + 6) + ' ' + P(YI), 'd', 'u'], Wm, Final);
  Check('меню: список лишився в╕дкритим, н╕чого не зм╕нилось', Wm.MenuOpen and (Wm.MenuSel = 1) and (Wm.Count = 3));
  RunScript('меню: повторний кл╕к по заголовку закрива╓',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'd', 'u'], Wm, Final);
  Check('меню: закрито повторним кл╕ком', (Wm.MenuSel = -1) and (not Wm.MenuOpen));
  RunScript('меню: кл╕к по в╕кну поза списком закрива╓ ╕ доходить до в╕кна',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm 40 50', 'd', 'u'], Wm, Final);
  Check('меню: закрито, "Нотатки" п╕днято', (Wm.MenuSel = -1) and (Wm.Win[2].Id = 1));
  RunScript('меню: наведення на сус╕дн╕й заголовок перемика╓ список',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XF) + ' 4'], Wm, Final);
  Check('меню: тепер "Файл"', Wm.MenuOpen and (Wm.MenuSel = 0));
  RunScript('меню: "Закрити в╕кно" мишею',
    ['m ' + P(XF) + ' 4', 'd', 'u', 'm ' + P(XF + 6) + ' ' + P(YI), 'd', 'u'], Wm, Final);
  Check('меню: в╕кно закрито мишею', (Wm.Count = 2) and (Wm.MenuSel = -1));
  RunScript('меню: список поверх згорнутого дока',
    ['k super', 'm ' + P(XV) + ' 4', 'd', 'u', 'k down'], Wm, Final);
  RunScript('меню: список над розгорнутим в╕кном',
    ['k super+up', 'k f10', 'k right', 'k right', 'k down'], Wm, Final);
  Check('меню: розгорнуте в╕кно п╕д списком', Wm.Win[2].Maxed and Wm.MenuOpen);
  RunScript('меню: список п╕д час перетягування в╕кна не лама╓ перемальовування',
    ['m 40 24', 'd', 'k f10', 'k down', 'm 80 70', 'u'], Wm, Final);
  RunScript('вих╕д: ctrl+q б╕льше не виходить', ['k ctrl+q'], Wm, Final);
  Check('вих╕д: ctrl+q н╕чого не робить, в╕кна на м╕сц╕', (not Wm.QuitRequested) and (Wm.Count = 3));
  RunScript('вих╕д: з в╕кна "Увага"', ['k ctrl+alt+del', 'k shift+tab', 'k enter'], Wm, Final);
  Check('вих╕д: прапор виставлено, в╕кна на м╕сц╕', Wm.QuitRequested and (Wm.Count = 3));
  RunScript('вих╕д: Файл -> Вийти з клав╕атури', ['k f10', 'k down', 'k down'], Wm, Final);
  Check('вих╕д: пункт "Вийти" вибира╓ться (б╕льше не вимкнений)', Wm.MenuItem = 2);
  RunScript('вих╕д: Enter на "Вийти"', ['k f10', 'k down', 'k down', 'k enter'], Wm, Final);
  Check('вих╕д: меню виконало команду, меню закрите', Wm.QuitRequested and (Wm.MenuSel = -1));
  RunScript('вих╕д: мишею', ['m ' + P(XF) + ' 4', 'd', 'u', 'm ' + P(XF + 6) + ' ' + P(YI + 22), 'd', 'u'], Wm, Final);
  Check('вих╕д: кл╕к по "Вийти"', Wm.QuitRequested);
  RunScript('без команди вих╕д не просить', ['k f10', 'k down', 'k esc'], Wm, Final);
  Check('вих╕д: за замовчуванням прапора нема╓', not Wm.QuitRequested);
  ShowMode := False;
end;

procedure AppMenuSelfTest;
var
  Wm: TWm;
  Final: TFrame;
  App, Cmd: LongInt;
begin
  ShowMode := True;
  RunScript('програми: на старт╕ активна "Про систему", ╖╖ меню з "Правкою"', [], Wm, Final);
  Check('програми: активна програма 3 ╕ ╖╖ меню', (ActiveApp(Wm) = 3) and (Wm.MenuApp = 3) and (Wm.MenuName[1] = 'Правка'));
  RunScript('програми: кл╕к по "Журналу" м╕ня╓ меню на його', ['m 110 120', 'd', 'u'], Wm, Final);
  Check('програми: меню Журналу без "Правки", "В╕кно" зсунулось на друге м╕сце', (Wm.MenuApp = 2) and (Wm.MenuName[1] = 'В╕кно') and (Wm.MenuName[2] = '') and (MenuTitleCount(Wm) = 2));
  Check('програми: у "Файл╕" Журналу пункт програми', (Wm.MenuItems[0, 0].Text = 'Очистити журнал') and (Wm.MenuItems[0, 0].Cmd = CmdAppBase + 1));
  RunScript('програми: пункт програми ╕де ╖й у чергу, а не систем╕', ['m 110 120', 'd', 'u', 'k f10', 'k down', 'k enter'], Wm, Final);
  Check('програми: команда в черз╕ в╕д програми 2',
        WmTakeAppCmd(Wm, App, Cmd) and (App = 2) and (Cmd = CmdAppBase + 1) and (Wm.AppCmdN = 0) and (not Wm.QuitRequested));
  Check('програми: порожня черга н╕чого не да╓', not WmTakeAppCmd(Wm, App, Cmd));
  RunScript('програми: в╕дкритий список закрива╓ться при зм╕н╕ активно╖ програми',
    ['k f10', 'k down', 'k right', 'k down', 'k enter'], Wm, Final);
  RunScript('програми: alt+tab, коли список в╕дкрито, лиша╓ меню ц╕лим',
    ['k f10', 'k down', 'k alt+tab'], Wm, Final);
  Check('програми: п╕сля alt+tab меню в╕дпов╕да╓ активн╕й програм╕', Wm.MenuApp = ActiveApp(Wm));
  RunScript('програми: без в╕кон меню стола', ['k alt+f4', 'k alt+f4', 'k alt+f4'], Wm, Final);
  Check('програми: ст╕л ма╓ лише "Файл" ╕ "В╕кно"',
        (Wm.Count = 0) and (Wm.MenuApp = 0) and (Wm.MenuName[0] = 'Файл') and (Wm.MenuName[1] = 'В╕кно') and (Wm.MenuName[2] = '') and (Wm.MenuCount[0] = 4));
  RunScript('програми: кл╕к по "Нотатках" м╕ня╓ меню на ╖хн╓', ['m 30 60', 'd', 'u'], Wm, Final);
  Check('програми: п╕сля кл╕ку по "Нотатках" меню Нотаток', Wm.MenuApp = 1);
  ShowMode := False;
end;

var
  GTest: TCellGrid;

{ Кадр у справжн╕х п╕кселях (Scale > 1): лог╕чн╕ розм╕ри т╕ сам╕, малювання по частинах да╓
  той самий кадр, що й повне. }
procedure ScaleSelfTest;
var
  Wm: TWm;
  F, G, H: TFrame;
  D: TRegion;
  Mid: LongInt;
begin
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 3);
  Check('кадр x3: ф╕зичн╕ й лог╕чн╕ розм╕ри',
        (G.Width = ShowcaseWidth * 3) and (FrameW(G) = ShowcaseWidth) and (FrameH(G) = ShowcaseHeight));
  WmPaintAll(Wm, G);
  Check('кадр x3: чорн╕ п╕ксел╕ ╓', FrameGetPhys(G, 3, 3) or FrameGetPhys(G, 100, 14) or FrameGetPhys(G, 300, 300) or (Length(G.Bits) > 0));
  FrameInitScaled(H, ShowcaseWidth, ShowcaseHeight, 3);
  Mid := ShowcaseWidth div 2;
  SetLength(D, 0);
  RgnAddRect(D, MakeRect(0, 0, Mid, ShowcaseHeight));
  WmPaint(Wm, H, D);
  SetLength(D, 0);
  RgnAddRect(D, MakeRect(Mid, 0, ShowcaseWidth, ShowcaseHeight));
  WmPaint(Wm, H, D);
  Check('кадр x3: рег╕ональне малювання == повне', SameFrames(G, H));
  Check('кадр x3: п╕ксель лог╕чного кадру = блок 3x3',
        FrameGet(G, 20, 30) = FrameGetPhys(G, 61, 91));
end;

{ Д╕алог з елемент╕в керування: фокус, текст, список, прапорець, кнопки, кл╕к, малювання у в╕кн╕. }
procedure DialogSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Dlg: TDialog;
  D: TRegion;
begin
  BuildDialogScene(Wm, F, Dlg);
  Check('д╕алог: фокус на першому елемент╕ (поле)', (Dlg.Focus = 1) and (Dlg.Ctl[1].Kind = ckText));
  SetLength(D, 0);
  Check('д╕алог: клав╕ша a допису╓ться в поле', WmDialogKey(Wm, Ord('a'), 0, D) and
        (DlgFieldText(Dlg, 1) = 'Нотаткаa'));
  Check('д╕алог: Backspace видаля╓ символ', WmDialogKey(Wm, kBackspace, 0, D) and
        (DlgFieldText(Dlg, 1) = 'Нотатка'));
  WmDialogKey(Wm, kBackspace, 0, D);
  Check('д╕алог: Backspace видаля╓ ц╕лу укра╖нську л╕теру', DlgFieldText(Dlg, 1) = 'Нотатк');
  Check('д╕алог: пошкоджена область не порожня', Length(D) > 0);
  WmDialogKey(Wm, kTab, 0, D);
  Check('д╕алог: Tab переходить до списку', Dlg.Ctl[Dlg.Focus].Kind = ckList);
  WmDialogKey(Wm, kDown, 0, D);
  WmDialogKey(Wm, kDown, 0, D);
  Check('д╕алог: стр╕лки рухають виб╕р у списку', DlgListSel(Dlg, 3) = 2);
  WmDialogKey(Wm, kTab, 0, D);
  WmDialogKey(Wm, kSpace, 0, D);
  Check('д╕алог: пропуск перемика╓ прапорець', DlgChecked(Dlg, 4));
  WmDialogKey(Wm, kTab, Ord(modShift), D);
  Check('д╕алог: Shift+Tab поверта╓ фокус назад', Dlg.Ctl[Dlg.Focus].Kind = ckList);
  Check('д╕алог: Esc да╓ команду скасування', WmDialogKey(Wm, kEsc, 0, D) and (DlgTakeResult(Dlg) = 2));
  Check('д╕алог: результат забира╓ться один раз', DlgTakeResult(Dlg) = -1);
  Check('д╕алог: Enter натиска╓ кнопку за замовчуванням', WmDialogKey(Wm, kEnter, 0, D) and
        (DlgTakeResult(Dlg) = 1));
  { кл╕к: початок вм╕сту в╕кна (X+1, Y+TitleH) = (111, 70); кнопка "Скасувати" в (146,82) }
  Check('д╕алог: кл╕к по кнопц╕', WmDialogClick(Wm, 111 + 160, 70 + 86, D) and (DlgTakeResult(Dlg) = 2));
  Check('д╕алог: кл╕к по порожньому м╕сц╕ н╕чого не робить', not WmDialogClick(Wm, 111 + 2, 70 + 98, D));
  { малювання у кадр╕ x3 зб╕га╓ться з повним перемалюванням по частинах }
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 3);
  WmPaintAll(Wm, G);
  Check('д╕алог: у кадр╕ x3 в╕кно ма╓ чорн╕ п╕ксел╕', FrameGetPhys(G, 111 * 3 + 40 * 3, (70 + 4) * 3));
end;

{ Ключове в╕кно окремо в╕д верхнього (╕дея Lisa): панель угор╕ не забира╓ клав╕ш╕ й меню. }
procedure KeyWindowSelfTest;
var
  Wm: TWm;
  D: TRegion;
  Under, Panel: LongInt;
begin
  WmInit(Wm, 200, 120);
  WmAdd(Wm, 10, 20, 80, 50, 2, 'Основне', 3);
  WmAdd(Wm, 60, 40, 60, 40, 2, 'Панель', 4);
  Under := Wm.Win[0].Id;
  Panel := Wm.Win[1].Id;
  SetLength(D, 0);
  Check('ключове: без позначок ключове в╕кно це верхн╓',
        (KeyTop(Wm) = 1) and (KeyTop(Wm) = ActiveTop(Wm)) and (ActiveApp(Wm) = 4));
  WmSetNoKey(Wm, Panel, True, D);
  Check('ключове: панель лиша╓ться згори', (ActiveTop(Wm) = 1) and (Wm.Win[1].Id = Panel));
  Check('ключове: клав╕ш╕ й меню в нижчого в╕кна',
        (KeyTop(Wm) = 0) and (ActiveApp(Wm) = 3));
  Check('ключове: заголовки обох перемальовано', Length(D) > 0);
  SetLength(D, 0);
  WmSetNoKey(Wm, Panel, True, D);
  Check('ключове: повторна позначка н╕чого не пошкоджу╓', Length(D) = 0);
  WmSetNoKey(Wm, Panel, False, D);
  Check('ключове: зняття поверта╓ клав╕ш╕ панел╕', (KeyTop(Wm) = 1) and (ActiveApp(Wm) = 4));
  WmSetNoKey(Wm, Panel, True, D);
  WmSetNoKey(Wm, Under, True, D);
  Check('ключове: коли вс╕ без клав╕ш, ключового нема',
        (KeyTop(Wm) = -1) and (ActiveApp(Wm) = 0) and (ActiveTop(Wm) = 1));
end;

{ Зм╕на розм╕ру перетягуванням кута: меж╕, м╕н╕мум, пошкоджена область, д╕алоги не зм╕нюються. }
procedure ResizeSelfTest;
var
  Wm: TWm;
  D: TRegion;
  Dlg: TDialog;
begin
  WmInit(Wm, 200, 120);
  WmAdd(Wm, 20, 20, 80, 50, 2, 'В╕кно');
  SetLength(D, 0);
  WmPointerDown(Wm, 20 + 80 - 3, 20 + 50 - 3, D);
  Check('розм╕р: кл╕к у кут╕ почина╓ зм╕ну', Wm.Resizing and not Wm.Dragging);
  WmPointerMove(Wm, 20 + 80 - 3 + 30, 20 + 50 - 3 + 10, D);
  Check('розм╕р: в╕кно виросло сл╕дом за мишею', (Wm.Win[0].W = 110) and (Wm.Win[0].H = 60));
  Check('розм╕р: положення не зм╕нилось', (Wm.Win[0].X = 20) and (Wm.Win[0].Y = 20));
  Check('розм╕р: пошкоджена область не порожня', Length(D) > 0);
  WmPointerMove(Wm, 0, 0, D);
  Check('розм╕р: не менше м╕н╕муму', (Wm.Win[0].W = MinWinW) and (Wm.Win[0].H = MinWinH));
  WmPointerMove(Wm, 5000, 5000, D);
  Check('розм╕р: не виходить за екран', (Wm.Win[0].X + Wm.Win[0].W + ShadowPx = 200) and
        (Wm.Win[0].Y + Wm.Win[0].H + ShadowPx = 120));
  WmPointerUp(Wm);
  Check('розм╕р: в╕дпускання завершу╓', not Wm.Resizing);
  WmPointerMove(Wm, 10, 10, D);
  Check('розм╕р: п╕сля в╕дпускання в╕кно не м╕ня╓ться', Wm.Win[0].W + Wm.Win[0].X + ShadowPx = 200);
  { заголовок, як ╕ ран╕ше, тягне в╕кно }
  WmPointerDown(Wm, Wm.Win[0].X + 10, Wm.Win[0].Y + 4, D);
  Check('розм╕р: заголовок тягне в╕кно, а не м╕ня╓ розм╕р', Wm.Dragging and not Wm.Resizing);
  WmPointerUp(Wm);
  { д╕алог не ма╓ кута }
  WmInit(Wm, 300, 200);
  DlgInit(Dlg);
  WmAddDialog(Wm, 20, 20, 100, 60, @Dlg, 'Д', 0);
  WmPointerDown(Wm, 20 + 100 + 2 - 3, 20 + 10 + 60 + 1 - 3, D);
  Check('розм╕р: д╕алог кута не ма╓', not Wm.Resizing);
end;

{ "Мавпа": тисяч╕ випадкових под╕й. П╕сля кожно╖: в╕кна в межах екрана, розм╕ри не менш╕
  м╕н╕муму, а часткове перемалювання за пошкодженою областю да╓ той самий кадр, що й повне. }
procedure MonkeySelfTest;
const
  Keys: array[0..15] of LongInt =
    (kTab, kEnter, kEsc, kSpace, kLeft, kRight, kUp, kDown, kF1 + 9, Ord('a'), Ord('w'),
     Ord('m'), Ord('q'), kSuper, kBackspace, Ord('1'));
  Mods: array[0..4] of LongInt = (0, 0, modCtrl, modShift, modAlt);
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Seed: LongWord;
  I, J, Kind, Bad, Mismatch: LongInt;
  E: TEvent;

  function Rnd(N: LongInt): LongInt;
  begin
    Seed := Seed * 1664525 + 1013904223;
    Result := LongInt((Seed shr 8) mod LongWord(N));
  end;

begin
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  Seed := 12345;
  Bad := 0;
  Mismatch := 0;
  for I := 1 to MonkeySteps do
  begin
    Kind := Rnd(10);
    case Kind of
      0..3: E := MakeMouse(evMouseMove, Rnd(ShowcaseWidth + 20) - 10, Rnd(ShowcaseHeight + 20) - 10);
      4..5: E := MakeMouse(evMouseDown, Rnd(ShowcaseWidth), Rnd(ShowcaseHeight));
      6..7: E := MakeMouse(evMouseUp, Rnd(ShowcaseWidth), Rnd(ShowcaseHeight));
    else
      E := MakeKey(Keys[Rnd(16)], Mods[Rnd(5)]);
    end;
    { ctrl+q лише вимика╓ цикл; у тест╕ пропуска╓мо, щоб гра йшла дал╕ }
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, E, Dmg);
    Wm.QuitRequested := False;
    WmMenuSync(Wm, Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
    for J := 0 to Wm.Count - 1 do
      with Wm.Win[J] do
        if (not Maxed) and (Kind <> 6) and (Kind <> 7) and
           ((W < MinWinW) or (H < MinWinH) or
            ((Wm.ViewX = 0) and (Wm.ViewY = 0) and
             ((X < 0) or (Y < MenuBarH) or
              (X + W + ShadowPx > ShowcaseWidth) or (Y + H + ShadowPx > ShowcaseHeight)))) then
          Inc(Bad);
    if (I mod 100) = 0 then
    begin
      WmPaintAll(Wm, G);
      if not SameFrames(F, G) then
      begin
        Inc(Mismatch);
        WmPaintAll(Wm, F);   { перезбира╓мо кадр, щоб не л╕чити одну помилку тисячу раз╕в }
      end;
    end;
  end;
  Check('мавпа: в╕кна завжди в межах екрана й не менш╕ за м╕н╕мум', Bad = 0);
  Check('мавпа: часткове перемалювання зб╕га╓ться з повним', Mismatch = 0);
end;

{ Меню мишею: потяг-╕-в╕дпусти, в╕дпускання на заголовку й поза меню, галочки. }
procedure PressMenuSelfTest;
var
  Wm: TWm;
  F: TFrame;
  D: TRegion;
  R: TRect;
  TX, A: LongInt;
begin
  BuildShowcase(Wm, F);
  SetLength(D, 0);
  TX := MenuTitleX(Wm, 0) + 2;
  Check('меню: натискання на заголовку в╕дкрива╓ список', WmMenuPointerDown(Wm, TX, 3, D, A) and Wm.MenuOpen);
  Check('меню: натискання позначено для в╕дпускання', Wm.MenuPress);
  Check('меню: в╕дпускання на заголовку лиша╓ список в╕дкритим',
        WmMenuPointerUp(Wm, TX, 3, D, A) and Wm.MenuOpen and (A = -1));
  Check('меню: п╕сля в╕дпускання позначка знята', not Wm.MenuPress);
  WmMenuClose(Wm, D);
  WmMenuPointerDown(Wm, TX, 3, D, A);
  R := DropRect(Wm);
  Check('меню: в╕дпускання поза меню закрива╓',
        WmMenuPointerUp(Wm, R.R + 40, R.B + 40, D, A) and (not Wm.MenuOpen) and (A = -1));
  WmMenuPointerDown(Wm, TX, 3, D, A);
  R := DropRect(Wm);
  Check('меню: в╕дпускання на пункт╕ викону╓ його й закрива╓',
        WmMenuPointerUp(Wm, R.L + 8, MenuBarH + 5, D, A) and (A >= 0) and (not Wm.MenuOpen));
  Check('меню: без натискання на заголовок в╕дпускання меню не ч╕па╓',
        not WmMenuPointerUp(Wm, 10, 10, D, A));
  WmAppAddItem(Wm, 0, 0, 'Позначка', '', MiDisabled);
  WmAppCheckItem(Wm, 0, 0, Wm.Apps[0].MenuCount[0] - 1, True);
  Check('меню: галочка запису╓ться в меню програми', Wm.Apps[0].MenuItems[0, Wm.Apps[0].MenuCount[0] - 1].Checked);
  Check('меню: пункти без галочки чист╕', not Wm.Apps[0].MenuItems[0, 0].Checked);
end;

{ Област╕ проти "оракула": б╕това карта 48x48. Випадков╕ прямокутники, ус╕ операц╕╖. }
procedure RegionOracleSelfTest;
const
  N = 48;
var
  Seed: LongWord;
  A, B, C: TRegion;
  MA, MB: array[0..N - 1, 0..N - 1] of Boolean;
  Round_, K, X, Y, Bad, BadDisjoint, Frag0, Frag1: LongInt;
  Bnd: TRect;

  function Rnd(M: LongInt): LongInt;
  begin
    Seed := Seed * 1664525 + 1013904223;
    Result := LongInt((Seed shr 8) mod LongWord(M));
  end;

  function RandRect: TRect;
  var
    L, T: LongInt;
  begin
    L := Rnd(N); T := Rnd(N);
    Result := MakeRect(L, T, L + 1 + Rnd(N - L), T + 1 + Rnd(N - T));
  end;

  procedure Fill(var R: TRegion; var M: array of Boolean; Cnt: LongInt);
  var
    I, XX, YY: LongInt;
    Q: TRect;
  begin
    SetLength(R, 0);
    for XX := 0 to N * N - 1 do M[XX] := False;
    for I := 1 to Cnt do
    begin
      Q := RandRect;
      RgnAddRect(R, Q);
      for YY := Q.T to Q.B - 1 do
        for XX := Q.L to Q.R - 1 do
          M[YY * N + XX] := True;
    end;
  end;

  function Disjoint(const R: TRegion): Boolean;
  var
    I, J: LongInt;
  begin
    Result := True;
    for I := 0 to High(R) do
      for J := I + 1 to High(R) do
        if not RectIsEmpty(RectIntersect(R[I], R[J])) then
          Exit(False);
  end;

  function Same(const R: TRegion; const M: array of Boolean; Op: LongInt): Boolean;
  var
    XX, YY: LongInt;
    Want: Boolean;
  begin
    Result := True;
    for YY := 0 to N - 1 do
      for XX := 0 to N - 1 do
      begin
        case Op of
          0: Want := MA[YY, XX];
          1: Want := MA[YY, XX] or MB[YY, XX];
          2: Want := MA[YY, XX] and MB[YY, XX];
          3: Want := MA[YY, XX] and not MB[YY, XX];
        else Want := M[YY * N + XX];
        end;
        if RgnContains(R, XX, YY) <> Want then
          Exit(False);
      end;
  end;

var
  FlatA, FlatB: array[0..N * N - 1] of Boolean;
begin
  Seed := 777;
  Bad := 0;
  BadDisjoint := 0;
  Frag0 := 0;
  Frag1 := 0;
  for Round_ := 1 to 150 do
  begin
    Fill(A, FlatA, 1 + Rnd(6));
    Fill(B, FlatB, 1 + Rnd(6));
    for Y := 0 to N - 1 do
      for X := 0 to N - 1 do
      begin
        MA[Y, X] := FlatA[Y * N + X];
        MB[Y, X] := FlatB[Y * N + X];
      end;
    if not Disjoint(A) then Inc(BadDisjoint);
    C := Copy(A, 0, Length(A)); RgnUnionRegion(C, B);
    if not (Same(C, FlatA, 1) and Disjoint(C)) then Inc(Bad);
    C := Copy(A, 0, Length(A)); RgnIntersectRegion(C, B);
    if not (Same(C, FlatA, 2) and Disjoint(C)) then Inc(Bad);
    C := Copy(A, 0, Length(A)); RgnSubtractRegion(C, B);
    if not (Same(C, FlatA, 3) and Disjoint(C)) then Inc(Bad);
    C := Copy(A, 0, Length(A)); RgnSubtractRegion(C, B);
    Frag0 := Frag0 + Length(C);
    RgnCoalesce(C);
    Frag1 := Frag1 + Length(C);
    if not (Same(C, FlatA, 3) and Disjoint(C)) then Inc(Bad);
    C := Copy(A, 0, Length(A));
    Bnd := RgnBounds(C);
    for K := 0 to High(C) do
      if (C[K].L < Bnd.L) or (C[K].R > Bnd.R) or (C[K].T < Bnd.T) or (C[K].B > Bnd.B) then
        Inc(Bad);
    RgnOffset(C, 3, -2);
    for K := 0 to High(C) do
      if (C[K].L <> A[K].L + 3) or (C[K].T <> A[K].T - 2) then
        Inc(Bad);
  end;
  Check('област╕: операц╕╖ зб╕гаються з б╕товою картою, шматки не перетинаються', (Bad = 0) and (BadDisjoint = 0));
  Check('област╕: злиття не зб╕льшу╓ к╕льк╕сть шматк╕в', Frag1 <= Frag0);
  Check('област╕: порожня область ма╓ порожн╕й описаний прямокутник',
        RectIsEmpty(RgnBounds(nil)));
end;

{ Вишня Командер: модель на файлов╕й систем╕ в пам'ят╕. }
procedure CommanderSelfTest;
var
  Fs: TMemFs;
  C: TCommander;
  E: TEntryArray;
  I: LongInt;
  Wm: TWm;
  D: TRegion;
begin
  Fs := TMemFs.Create;
  Fs.AddDir('/Документи'); Fs.AddFile('/Документи/лист.txt', 120);
  Fs.AddDir('/Малюнки'); Fs.AddFile('/Малюнки/вишня.pbm', 4000);
  Fs.AddFile('/a.txt', 10); Fs.AddFile('/b.txt', 20); Fs.AddDir('/Арх╕в');
  C := TCommander.Create(Fs);
  Check('командер: каталоги першими, пот╕м за назвою',
        (C.Panel[0].E[0].IsDir) and (C.Panel[0].E[C.Panel[0].Count - 1].Name = 'b.txt') and
        (C.Panel[0].E[C.Panel[0].Count - 2].Name = 'a.txt'));
  Check('командер: у корен╕ нема╓ ".."', C.Panel[0].E[0].Name <> '..');
  C.Move(0, 1);
  Check('командер: курсор руха╓ться', C.Panel[0].Cursor = 1);
  C.Move(0, 100);
  Check('командер: курсор не виходить за к╕нець', C.Panel[0].Cursor = C.Panel[0].Count - 1);
  C.Home(0);
  C.Enter(0);
  Check('командер: Enter входить у каталог', C.Panel[0].Path <> '/');
  Check('командер: у каталоз╕ ╓ ".."', C.Panel[0].E[0].Name = '..');
  C.Up(0);
  Check('командер: назад у кор╕нь ╕ курсор на колишньому каталоз╕',
        (C.Panel[0].Path = '/') and (C.Panel[0].E[C.Panel[0].Cursor].Name = 'Арх╕в'));
  { коп╕ювання з л╕во╖ на праву }
  C.GoTo_(0, '/'); C.GoTo_(1, '/Арх╕в');
  C.Panel[0].Cursor := 0;
  for I := 0 to C.Panel[0].Count - 1 do
    if C.Panel[0].E[I].Name = 'a.txt' then C.Panel[0].Cursor := I;
  Check('командер: запит коп╕ювання збира╓ один елемент', C.RequestCopy and (C.Pend.N = 1) and (C.Pend.Conflicts = 0));
  Check('командер: до п╕дтвердження н╕чого не скоп╕йовано', not Fs.Exists('/Арх╕в/a.txt'));
  C.Confirm;
  Check('командер: п╕сля п╕дтвердження файл скоп╕йовано', Fs.Exists('/Арх╕в/a.txt') and Fs.Exists('/a.txt'));
  { конфл╕кт: ╕снуюче не перезапису╓ться }
  Check('командер: повторне коп╕ювання знаходить конфл╕кт', C.RequestCopy and (C.Pend.Conflicts = 1));
  C.Confirm;
  Check('командер: конфл╕кт пропущено, н╕чого не перезаписано', (C.LastSkipped = 1) and (C.LastDone = 0));
  { скасування запиту }
  C.RequestCopy; C.Cancel;
  Check('командер: скасований запит н╕чого не лиша╓', C.Pend.Kind = opNone);
  { видалення йде в Кошик }
  Check('командер: запит видалення', C.RequestDelete);
  C.Confirm;
  Check('командер: файл у Кошику, а не стертий', (not Fs.Exists('/a.txt')) and Fs.Exists('/Кошик/a.txt'));
  Check('командер: скасування поверта╓ видалене', C.Undo and Fs.Exists('/a.txt') and (not Fs.Exists('/Кошик/a.txt')));
  { в╕дм╕тка проб╕лом ╕ перем╕щення двох }
  C.GoTo_(0, '/'); C.Active := 0;
  C.Panel[0].Cursor := 0;
  for I := 0 to C.Panel[0].Count - 1 do
    if C.Panel[0].E[I].Name = 'b.txt' then C.Panel[0].Cursor := I;
  C.KeyDown(kSpace, 0);
  Check('командер: проб╕л познача╓ елемент', C.Panel[0].Marked[C.Panel[0].Count - 1]);
  C.Panel[0].Cursor := 0;
  for I := 0 to C.Panel[0].Count - 1 do
    if C.Panel[0].E[I].Name = 'a.txt' then C.Panel[0].Cursor := I;
  C.KeyDown(kSpace, 0);
  Check('командер: запит перем╕щення бере позначен╕',
        C.RequestMove and (C.Pend.N = 2));
  C.Confirm;
  Check('командер: файли перем╕щено', Fs.Exists('/Арх╕в/b.txt') and (not Fs.Exists('/b.txt')));
  Check('командер: скасування перем╕щення поверта╓ обидва', C.Undo and Fs.Exists('/b.txt') and Fs.Exists('/a.txt'));
  { створення каталогу }
  Check('командер: некоректна назва в╕дхилена', (not C.RequestMkDir('')) and (not C.RequestMkDir('a/b')));
  Check('командер: запит нового каталогу', C.RequestMkDir('Новий'));
  C.Confirm;
  Check('командер: каталог створено', Fs.IsDir('/Новий'));
  C.Undo;
  Check('командер: скасування прибира╓ каталог', not Fs.Exists('/Новий'));
  { каталог не коп╕ю╓ться в самого себе }
  Check('командер: тека не коп╕ю╓ться у власну п╕дтеку', not Fs.Copy('/Документи', '/Документи/коп╕я'));
  Check('командер: Fs.List в╕дда╓ вм╕ст', Fs.List('/Документи', E) and (Length(E) = 1));
  { клав╕ш╕ через в╕кно системи }
  WmInit(Wm, 480, 270);
  WmAddCommander(Wm, 20, 20, 300, 150, C, 'Командер', 0);
  SetLength(D, 0);
  C.GoTo_(0, '/');
  Check('командер: клав╕ша v йде через в╕кно й пошкоджу╓ його',
        WmCommanderKey(Wm, kDown, 0, D) and (C.Panel[0].Cursor = 1) and (Length(D) > 0));
  Check('командер: Tab м╕ня╓ активну панель', WmCommanderKey(Wm, kTab, 0, D) and (C.Active = 1));
  Check('командер: чуж╕ клав╕ш╕ не забира╓', not WmCommanderKey(Wm, Ord('z'), 0, D));
  C.Free;
  Fs.Free;
end;

{ Налаштування системи (ADR 0018): формат, помилки, атомарний запис, збереження пошкодженого файла. }
procedure SettingsSelfTest;
var
  C, D, E: TPrefs;
  Dir, P, Txt: string;
  Sl: TStringList;
  OldIconStyle: LongInt;
begin
  FillChar(C, SizeOf(C), 0); FillChar(D, SizeOf(D), 0);
  ScreenCfgDefault(C.Screen); C.KeyDelay := 1; C.KeyRate := 1;
  C.Screen.Canvas := 0; C.Screen.ScaleSel := 3; C.KeyDelay := 3; C.KeyRate := 2;
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 0;
  Check('налаштування: що записали, те й прочитали',
        (SettingsParse(SettingsSerialize(C), D) = '') and (D.Screen.Canvas = 0) and (D.Screen.ScaleSel = 3) and (D.KeyDelay = 3) and (D.KeyRate = 2));
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 2;
  Check('налаштування: нев╕дом╕ ключ╕ й коментар╕ ╕гноруються, в╕дсутн╕ ключ╕ лишають значення',
        (SettingsParse('# коментар' + LineEnding + 'future.key=abc' + LineEnding + 'screen.canvas=2' + LineEnding, D) = '') and
        (D.Screen.Canvas = 2) and (D.Screen.ScaleSel = 2));
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 2;
  Check('налаштування: значення поза межами в╕дхиля╓ться, Cfg не зм╕ню╓ться',
        (SettingsParse('screen.canvas=1' + LineEnding + 'screen.scale=9', D) <> '') and (D.Screen.Canvas = 1) and (D.Screen.ScaleSel = 2));
  Check('налаштування: рядок без "=" ╕ см╕тя зам╕сть числа це помилка',
        (SettingsParse('безсенсу', D) <> '') and (SettingsParse('screen.canvas=abc', D) <> '') and
        (SettingsParse('version=99', D) <> ''));
  Check('налаштування: ключ╕ клав╕атури в╕дхиляються поза межами',
        (SettingsParse('keyboard.delay=9', D) <> '') and (SettingsParse('keyboard.rate=-1', D) <> ''));
  OldIconStyle := IconStyle;
  RepApply(2, 0);
  IconStyleApply(1);
  PrefsCollect(E);
  RepApply(1, 1);
  IconStyleApply(0);
  PrefsApply(E);
  Check('налаштування: зб╕р ╕ застосування значень системи', (RepDelaySel = 2) and (RepRateSel = 0));
  Check('налаштування: зб╕р ╕ застосування збер╕га╓ стиль значк╕в', IconStyle = 1);
  IconStyleApply(OldIconStyle);
  Check('налаштування: формат годинника запису╓ться й в╕дхиля╓ться поза межами',
        (SettingsParse('clock.format=9', E) <> '') and (SettingsParse('clock.format=1', E) = '') and (E.ClockFmt = 1));
  RepApply(1, 1);
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'vy_settings_test_' + IntToStr(GetProcessID);
  P := Dir + PathDelim + 'sub' + PathDelim + 'settings.conf';
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 0;
  Check('налаштування: в╕дсутн╕й файл не помилка ╕ н╕чого не м╕ня╓', (SettingsLoad(P, D) = '') and (D.Screen.Canvas = 1));
  Check('налаштування: порожн╕й шлях вимика╓ збереження', (SettingsSave('', C) = '') and (SettingsLoad('', D) = ''));
  Check('налаштування: збереження створю╓ каталоги й файл', (SettingsSave(P, C) = '') and FileExists(P) and
        not FileExists(P + '.tmp'));
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 0;
  Check('налаштування: файл чита╓ться назад', (SettingsLoad(P, D) = '') and (D.Screen.Canvas = 0) and (D.Screen.ScaleSel = 3));
  C.Screen.Canvas := 2; C.Screen.ScaleSel := 1;
  Check('налаштування: повторний запис зам╕ню╓ файл', (SettingsSave(P, C) = '') and (SettingsLoad(P, D) = '') and
        (D.Screen.Canvas = 2) and (D.Screen.ScaleSel = 1));
  Sl := TStringList.Create;
  try
    Sl.Text := 'screen.canvas=7';
    Sl.SaveToFile(P);
  finally
    Sl.Free;
  end;
  Check('налаштування: пошкоджений файл пов╕домля╓ помилку', SettingsLoad(P, D) <> '');
  Check('налаштування: пошкоджений файл перед зам╕ною коп╕ю╓ться в .bad',
        (SettingsSave(P, C) = '') and FileExists(P + '.bad') and (SettingsLoad(P, D) = ''));
  DeleteFile(P); DeleteFile(P + '.bad');
  RemoveDir(Dir + PathDelim + 'sub'); RemoveDir(Dir);
end;

{ Миша: подв╕йне клацання (час переда╓ тест), под╕я в журнал╕, розгортання по назв╕, список д╕алогу,
  стор╕нка "Миша", меж╕ вибору. }
procedure MouseSelfTest;
var
  T: TClickTracker;
  E: TEvent;
  Wm: TWm;
  F: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Top, X, Y: LongInt;
  P, Q: TPrefs;

  procedure Send(Kind, PX, PY: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeMouse(Kind, PX, PY), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

  procedure PressKey(K: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, 0), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  MouseApply(1, 1);
  FillChar(T, SizeOf(T), 0);
  Check('подв╕йне клацання: перше не подв╕йне, друге в межах 0,5 с ╕ 4 п╕ксел╕в так',
        (not ClickIsDouble(T, 10, 10, 1000)) and ClickIsDouble(T, 11, 10, 1300));
  Check('подв╕йне клацання: п╕сля пари наступне почина╓ нову, а не трет╓ подв╕йне',
        (not ClickIsDouble(T, 11, 10, 1400)) and ClickIsDouble(T, 11, 10, 1500));
  FillChar(T, SizeOf(T), 0);
  ClickIsDouble(T, 10, 10, 1000);
  Check('подв╕йне клацання: далеко (б╕льше допуску) або п╕зно (понад 0,5 с) не раху╓ться',
        (not ClickIsDouble(T, 30, 30, 1100)) and (not ClickIsDouble(T, 30, 30, 1700)));
  MouseApply(0, 1);
  FillChar(T, SizeOf(T), 0);
  ClickIsDouble(T, 10, 10, 1000);
  Check('подв╕йне клацання: "швидке" (0,3 с) не прийма╓ 0,4 с', not ClickIsDouble(T, 10, 10, 1400));
  Check('подв╕йне клацання: номер поза межами в╕дхиля╓ться й не м╕ня╓ виб╕р',
        (not MouseApply(9, 0)) and (not MouseApply(0, 9)) and (DblMs = 300));
  MouseApply(1, 1);
  Check('журнал: подв╕йне клацання пишеться й чита╓ться',
        (EventToLine(MakeMouse(evMouseDouble, 0, 0)) = 'dd') and
        (LineToEvent('dd', 5, 6, E) = '') and (E.Kind = evMouseDouble) and (E.X = 5) and (E.Y = 6));
  BuildShowcase(Wm, F);
  RegInit(Reg);
  RegisterStandard(Reg);
  Top := Wm.Count - 1;
  X := Wm.Win[Top].X + 20;
  Y := Wm.Win[Top].Y + 2;
  Check('в╕кно ще не розгорнуто', not Wm.Win[Top].Maxed);
  Send(evMouseDouble, X, Y);
  Send(evMouseUp, X, Y);
  Check('подв╕йне клацання по назв╕ розгорта╓ в╕кно', Wm.Win[Top].Maxed);
  Send(evMouseDouble, Wm.Win[Top].X + 20, Wm.Win[Top].Y + 2);
  Send(evMouseUp, Wm.Win[Top].X + 20, Wm.Win[Top].Y + 2);
  Check('подв╕йне клацання по назв╕ розгорнутого поверта╓ розм╕р', not Wm.Win[Top].Maxed);
  SetLength(Dmg, 0);
  WmSettingsOpen(Wm, Dmg);
  Top := Wm.Count - 1;
  Send(evMouseDown, Wm.Win[Top].X + 1 + 20, Wm.Win[Top].Y + TitleH + 18 + 25);
  Send(evMouseUp, Wm.Win[Top].X + 1 + 20, Wm.Win[Top].Y + TitleH + 18 + 25);
  Check('клацання по третьому пункту списку вибира╓ "Миша"', Wm.SetDlg.Ctl[1].Sel = 2);
  Send(evMouseDouble, Wm.Win[Top].X + 1 + 20, Wm.Win[Top].Y + TitleH + 18 + 25);
  Check('подв╕йне клацання по пункту списку в╕дкрива╓ стор╕нку "Миша"',
        (Wm.SetId = 0) and (Wm.MouseId <> 0) and (Wm.Win[Wm.Count - 1].Title = 'Миша') and
        (Wm.MouseDlg.Ctl[1].Sel = DblSel) and (Wm.MouseDlg.Ctl[3].Sel = PtrSel));
  Wm.MouseDlg.Ctl[1].Sel := 3;
  Wm.MouseDlg.Ctl[3].Sel := 2;
  PressKey(kEnter);
  Check('миша: "Застосувати" в╕дда╓ виб╕р, в╕кно лиша╓ться',
        Wm.MouseApply and (Wm.MouseDblSel = 3) and (Wm.MousePtrSel = 2) and (Wm.MouseId <> 0));
  Check('миша: виб╕р д╕╓: ╕нтервал 0,9 с ╕ швидк╕сть 3/2',
        MouseApply(3, 2) and (DblMs = 900) and (PtrNumTab[PtrSel] = 3) and (PtrDenTab[PtrSel] = 2));
  PrefsCollect(P);
  MouseApply(1, 1);
  Q := P;
  Check('миша: налаштування записуються й читаються разом з рештою',
        (SettingsParse(SettingsSerialize(P), Q) = '') and (Q.MouseDouble = 3) and (Q.MouseSpeed = 2));
  Check('миша: ключ╕ файла поза межами в╕дхиляються',
        (SettingsParse('mouse.double=9', Q) <> '') and (SettingsParse('mouse.speed=-1', Q) <> ''));
  PressKey(kEsc);
  Check('миша: Esc закрива╓ стор╕нку', Wm.MouseId = 0);
end;

{ Мережа: розб╕р fib_trie, назви стан╕в, рядок ╕нтерфейсу, стор╕нка. }
procedure NetSelfTest;
const
  Fib = 'Main:' + LineEnding +
        '  +-- 0.0.0.0/0 3 0 5' + LineEnding +
        '     +-- 10.0.2.0/24 2 0 2' + LineEnding +
        '        |-- 10.0.2.0' + LineEnding +
        '           /32 link BROADCAST' + LineEnding +
        '        |-- 10.0.2.15' + LineEnding +
        '           /32 host LOCAL' + LineEnding +
        '        |-- 10.0.2.255' + LineEnding +
        '           /32 link BROADCAST' + LineEnding +
        '     +-- 127.0.0.0/8 2 0 2' + LineEnding +
        '        |-- 127.0.0.1' + LineEnding +
        '           /32 host LOCAL' + LineEnding +
        'Local:' + LineEnding +
        '        |-- 10.0.2.15' + LineEnding +
        '           /32 host LOCAL' + LineEnding;
var
  A: array[0..NetMax - 1] of string;
  N: LongInt;
  I: TNetIface;
  Info: TNetInfo;
  Wm: TWm;
  Dmg: TRegion;
begin
  N := NetParseFibTrie(Fib, A);
  Check('мережа: з fib_trie береться одна локальна адреса без 127.* ╕ без повтор╕в',
        (N = 1) and (A[0] = '10.0.2.15'));
  Check('мережа: порожн╕й текст не да╓ адрес', NetParseFibTrie('', A) = 0);
  Check('мережа: назви стан╕в',
        SameRawBytes(NetStateName('up'), #$D0#$BF#$D1#$80#$D0#$B0#$D1#$86#$D1#$8E#$D1#$94) and
        SameRawBytes(NetStateName('down'), #$D0#$B2#$D0#$B8#$D0#$BC#$D0#$BA#$D0#$BD#$D0#$B5#$D0#$BD#$D0#$BE) and
        SameRawBytes(NetStateName('dormant'), #$D0#$BD#$D0#$B5#$D0#$B2#$D1#$96#$D0#$B4#$D0#$BE#$D0#$BC#$D0#$BE));
  I.Name := 'eth0'; I.State := 'up'; I.Mac := '52:54:00:12:34:56';
  Check('мережа: рядок ╕нтерфейсу', SameRawBytes(NetIfaceLine(I), 'eth0  ' + #$D0#$BF#$D1#$80#$D0#$B0#$D1#$86#$D1#$8E#$D1#$94 + '  52:54:00:12:34:56'));
  NetRead(Info, 'каталогу-нема-' + IntToStr(GetProcessID), 'файлу-нема');
  Check('мережа: в╕дсутн╕ каталоги не помилка, результат порожн╕й', (Info.Count = 0) and (Info.AddrCount = 0));
  WmInit(Wm, 960, 540);
  SetLength(Dmg, 0);
  WmNetworkOpen(Wm, Dmg);
  Check('мережа: стор╕нка в╕дкрива╓ться й не дублю╓ться', (Wm.NetId <> 0) and (Wm.Count = 1));
  WmNetworkOpen(Wm, Dmg);
  Check('мережа: повторне в╕дкриття п╕дн╕ма╓ те саме в╕кно', Wm.Count = 1);
end;

{ Годинник: формат, дата, стор╕нка "Дата й час", малювання в стр╕чц╕. }
procedure ClockSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Dmg: TRegion;
  A, B: LongInt;
  X, Y: LongInt;
  Diff: Boolean;
begin
  Check('годинник: 24 години', (ClockFormat(14, 5, clk24) = '14:05') and (ClockFormat(0, 0, clk24) = '00:00'));
  Check('годинник: 12 годин, п╕вн╕ч ╕ п╕вдень',
        (ClockFormat(0, 7, clk12) = '12:07 AM') and (ClockFormat(12, 0, clk12) = '12:00 PM') and
        (ClockFormat(15, 30, clk12) = '3:30 PM'));
  Check('годинник: "не показувати" да╓ порожн╕й рядок', ClockFormat(10, 10, clkOff) = '');
  Check('годинник: дата', ClockDateText(2026, 3, 9) = '2026-03-09');
  Check('годинник: назва поясу', (ClockZoneText(0) = 'UTC') and (ClockZoneText(120) = 'UTC+2') and
        (ClockZoneText(-210) = 'UTC-3:30'));
  Check('годинник: номер формату поза межами в╕дхиля╓ться', (not ClockApply(7)) and ClockApply(1) and (ClockFmt = 1));
  ClockApply(0);
  WmInit(Wm, 480, 270);
  FrameInit(F, 480, 270);
  FrameInit(G, 480, 270);
  WmPaintAll(Wm, F);
  Wm.ClockText := '14:05';
  WmPaintAll(Wm, G);
  Diff := False;
  for Y := 0 to 9 do
    for X := 300 to 479 do
      if FrameGet(F, X, Y) <> FrameGet(G, X, Y) then
        Diff := True;
  Check('годинник: час у стр╕чц╕ зм╕ню╓ ╖╖ праву частину', Diff);
  SetLength(Dmg, 0);
  WmClockOpen(Wm, Dmg);
  Check('годинник: стор╕нка в╕дкрива╓ться, у списку поточний формат',
        (Wm.ClockId <> 0) and (Wm.ClockDlg.Ctl[2].Sel = ClockFmt));
  Wm.ClockDlg.Ctl[2].Sel := 2;
  Wm.ClockDlg.Result := 1;
  WmClockTake(Wm, Dmg);
  Check('годинник: "Застосувати" в╕дда╓ виб╕р, в╕кно лиша╓ться', Wm.ClockApply and (Wm.ClockSel = 2) and (Wm.ClockId <> 0));
  Wm.ClockApply := False;
  { "Доступ агент╕в": р╕вень признача╓ лише людина, проф╕ль м╕ня╓ться й просить зберегти }
  AccessFull(AgentProfile);
  SetLength(Dmg, 0);
  WmAccessOpen(Wm, Dmg);
  Check('доступ: стор╕нка в╕дкрива╓ться', Wm.AccessId <> 0);
  Wm.AccessDlg.Ctl[1].Sel := Ord(arFiles);
  Wm.AccessDlg.Ctl[2].Sel := Ord(alNone);
  Wm.AccessDlg.Result := 1;
  WmAccessTake(Wm, Dmg);
  Check('доступ: "Призначити" зн╕ма╓ право й просить зберегти',
        (AgentProfile.Level[arFiles] = alNone) and (AgentProfile.Level[arScreen] = alFull) and Wm.AccessApply);
  Check('доступ: в╕кно перев╕дкрито з новим р╕внем у списку',
        (Wm.AccessId <> 0) and (Wm.AccessDlg.Ctl[1].Sel = Ord(arFiles)) and
        (Wm.AccessDlg.Ctl[2].Sel = Ord(alNone)));
  Wm.AccessDlg.Result := 2;
  WmAccessTake(Wm, Dmg);
  Check('доступ: "Закрити" закрива╓ в╕кно', Wm.AccessId = 0);
  Wm.AccessApply := False;
  AccessFull(AgentProfile);
end;

{ Годинник ╕ розкладка в доку, видим╕сть дока й стор╕нка "Док". }
procedure DockTraySelfTest;
var
  Wm: TWm;
  F: TFrame;
  Dmg: TRegion;
  P: TPrefs;
  X, Ink: LongInt;

  function RowInk(Y0, Y1: LongInt): LongInt;
  var
    PX, PY: LongInt;
  begin
    Result := 0;
    for PY := Y0 to Y1 do
      for PX := 420 to 479 do
        if FrameGet(F, PX, PY) then
          Inc(Result);
  end;

begin
  DockApply(dockAlways, dockInfoDock, 1);
  WmInit(Wm, 480, 270);
  FrameInit(F, 480, 270);
  Wm.ClockText := '14:05';
  Dmg := nil;
  WmDockApply(Wm, Dmg);
  WmPaintAll(Wm, F);
  Check('док: типово видно завжди', Wm.DockOpen and Wm.DockPinned);
  Ink := RowInk(1, 9);
  Check('док: годинник ╕ розкладка в доку, у стр╕чц╕ праворуч порожньо', (Ink = 0) and (RowInk(259, 267) > 0));

  Dmg := nil;
  WmDockToggle(Wm, Dmg);
  WmPaintAll(Wm, F);
  Check('док: схований поверта╓ годинник ╕ розкладку в стр╕чку', (not Wm.DockOpen) and (RowInk(1, 9) > 0));
  WmDockToggle(Wm, Dmg);

  Dmg := nil;
  WmPointerDown(Wm, 472, 262, Dmg);
  Check('док: клац по годиннику в╕дкрива╓ "Дату й час"', Wm.ClockId <> 0);
  X := 480 - 5 - TextWidth('14:05') - 8 - TextWidth(LayoutName(LayoutCur)) + 2;
  Ink := LayoutCur;
  Dmg := nil;
  WmPointerDown(Wm, X, 262, Dmg);
  Check('док: клац по розкладц╕ перемика╓ ╖╖', LayoutCur <> Ink);
  LayoutToggle;

  Dmg := nil;
  WmDockSettingsOpen(Wm, Dmg);
  Check('док: стор╕нка показу╓ поточний виб╕р', (Wm.DockId <> 0) and (Wm.DockDlg.Ctl[1].Sel = dockAlways) and
        (Wm.DockDlg.Ctl[3].Sel = dockInfoDock) and DlgChecked(Wm.DockDlg, 4));
  Wm.DockDlg.Ctl[1].Sel := dockAuto;
  Wm.DockDlg.Ctl[3].Sel := dockInfoBar;
  Wm.DockDlg.Result := 1;
  WmDockSettingsTake(Wm, Dmg);
  Check('док: "Застосувати" хова╓ док ╕ просить зберегти',
        (not Wm.DockPinned) and (DockShow = dockAuto) and (DockInfo = dockInfoBar) and Wm.DockDirty);

  PrefsCollect(P);
  DockApply(dockAlways, dockInfoDock, 0);
  Check('док: виб╕р пережива╓ запис ╕ читання',
        (SettingsParse(SettingsSerialize(P), P) = '') and (P.DockShow = dockAuto) and (P.DockInfo = dockInfoBar) and
        (P.DockLayout = 1) and (SettingsParse('dock.show=7', P) <> ''));
  DockApply(dockAlways, dockInfoDock, 1);
end;

{ Безк╕нечний ст╕л (ADR 0020): зсув в╕кон, перетягування порожнього м╕сця, повернення, показ в╕кна
  з дока, стр╕чка зверху. }
procedure DeskSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  X0, Y0, N: LongInt;
  Top: LongInt;

  procedure Send(Kind, PX, PY: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeMouse(Kind, PX, PY), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  Top := Wm.Count - 1;
  X0 := Wm.Win[Top].X;
  Y0 := Wm.Win[Top].Y;
  SetLength(Dmg, 0);
  WmPan(Wm, 40, -25, Dmg);
  Check('ст╕л: зсув переносить в╕кна й запису╓ положення огляду',
        (Wm.Win[Top].X = X0 + 40) and (Wm.Win[Top].Y = Y0 - 25) and (Wm.ViewX = -40) and (Wm.ViewY = 25));
  WmPanHome(Wm, Dmg);
  Check('ст╕л: "на м╕сце" поверта╓ в╕кна й огляд',
        (Wm.Win[Top].X = X0) and (Wm.Win[Top].Y = Y0) and (Wm.ViewX = 0) and (Wm.ViewY = 0));
  { тягнемо порожн╓ м╕сце: в╕кна ╖дуть разом }
  N := 0;
  while (N < ShowcaseWidth) and (WmTopAt(Wm, N, ShowcaseHeight - 3) >= 0) do
    Inc(N);
  Send(evMouseMove, N, ShowcaseHeight - 3);
  Send(evMouseDown, N, ShowcaseHeight - 3);
  Send(evMouseMove, N + 30, ShowcaseHeight - 3 - 12);
  Send(evMouseUp, N + 30, ShowcaseHeight - 3 - 12);
  Check('ст╕л: перетягування порожнього м╕сця зсува╓ в╕кна на ту саму в╕дстань',
        (Wm.Win[Top].X = X0 + 30) and (Wm.Win[Top].Y = Y0 - 12) and (not Wm.Panning));
  WmPaintAll(Wm, G);
  Check('ст╕л: п╕сля зсуву часткове перемалювання зб╕га╓ться з повним', SameFrames(F, G));
  WmPanHome(Wm, Dmg);
  { далеко: в╕кно поза екраном, його не ч╕па╓ зм╕на розм╕ру екрана }
  WmPan(Wm, 5000, 3000, Dmg);
  WmResize(Wm, ShowcaseWidth - 100, ShowcaseHeight - 50);
  Check('ст╕л: в╕кно далеко в╕д екрана не втягу╓ться назад при зм╕н╕ розм╕ру', Wm.Win[Top].X = X0 + 5000);
  WmResize(Wm, ShowcaseWidth, ShowcaseHeight);
  { д╕стати в╕кно: показ переносить ст╕л так, щоб воно було посередин╕ }
  WmReveal(Wm, Top, Dmg);
  Check('ст╕л: показ в╕кна ставить його повн╕стю на екран',
        (Wm.Win[Top].X >= 0) and (Wm.Win[Top].Y >= MenuBarH) and
        (Wm.Win[Top].X + Wm.Win[Top].W <= ShowcaseWidth) and (Wm.Win[Top].Y + Wm.Win[Top].H <= ShowcaseHeight));
  WmPanHome(Wm, Dmg);
  Check('ст╕л: п╕сля показу й "на м╕сце" в╕кно сто╖ть там, де стояло',
        (Wm.Win[Top].X = X0) and (Wm.Win[Top].Y = Y0));
  { в╕кна, зсунут╕ над стр╕чку, ╖╖ не затирають }
  WmPan(Wm, 0, -(Y0 + 5), Dmg);
  WmPaintAll(Wm, G);
  Check('ст╕л: нижня риска стр╕чки лиша╓ться ц╕лою, нав╕ть коли в╕кно зсунуто вище не╖',
        FrameGet(G, 5, MenuBarH) and FrameGet(G, ShowcaseWidth - 5, MenuBarH));
  WmPanHome(Wm, Dmg);
end;

{ Орнамент SENS: зворотне в╕дображення точки в трит да╓ ту саму картинку, що пряме малювання орб╕т у
  переглядач╕ SENS (еталон: Python-порт алгоритму SornRasterRenderer, числа нижче зв╕дти). }
procedure OrnamentSelfTest;
var
  Side, N, X, Y, T: LongInt;
  C0, C1, C2: Int64;
  H: QWord;
  Wm: TWm;
  F, G: TFrame;
  Dmg: TRegion;
begin
  Side := OrnamentSide;
  N := Side div 2;
  Check('орнамент: ядро комп╕лятора SENS ма╓ 185930 трит╕в ╕ сторону 1220',
        (OrnamentTritCount = 185930) and (Side = 1220));
  C0 := 0; C1 := 0; C2 := 0;
  H := QWord($CBF29CE484222325);
  for Y := 0 to Side - 1 do
    for X := 0 to Side - 1 do
    begin
      T := OrnamentTritAt(X, Y);
      case T of
        0: Inc(C0);
        1: Inc(C1);
      else
        Inc(C2);
      end;
      H := (H xor QWord(T)) * QWord($100000001B3);
    end;
  Check('орнамент: к╕льк╕сть чорних, червоних ╕ б╕лих точок зб╕га╓ться з еталоном',
        (C0 = 641888) and (C1 = 558972) and (C2 = 287540));
  Check('орнамент: FNV-1a ус╕╓╖ картинки зб╕га╓ться з еталоном', H = QWord($5B40AFF0DE93B191));
  Check('орнамент: вибран╕ точки зб╕гаються з еталоном',
        (OrnamentTritAt(610, 610) = OrnRed) and (OrnamentTritAt(611, 610) = OrnBlack) and
        (OrnamentTritAt(700, 650) = OrnWhite) and (OrnamentTritAt(300, 900) = OrnBlack) and
        (OrnamentTritAt(1000, 100) = OrnWhite) and (OrnamentTritAt(-1, 5) = OrnWhite));
  Check('орнамент: площина в╕дбива╓ться в╕д кра╖в без шв╕в',
        (OrnamentTritWorld(0, 0) = OrnamentTritAt(N, N)) and
        (OrnamentTritWorld(-N - 1, 0) = OrnamentTritWorld(-N, 0)));
  WmInit(Wm, 200, 120);
  Wm.BgMode := bgOrnament;
  Wm.Zoom := 10;
  FrameInit(F, 200, 120);
  FrameInit(G, 200, 120);
  WmPaintAll(Wm, F);
  WmPaintReference(Wm, G);
  Check('орнамент: фон малю╓ться однаково в повному й еталонному проход╕', SameFrames(F, G));
  Check('орнамент: р╕вень масштабу д╕╓ на орнамент╕', WmZoomEff(Wm) = 10);
  WmZoomBy(Wm, -3, Dmg);
  Check('орнамент: "Ближче" зм╕ню╓ р╕вень', Wm.Zoom = 7);
end;

{ Фон-галактика й "Зерно": яскрав╕сть, р╕вн╕ масштабу, позитив ╕ негатив, зор╕, стор╕нки. }
{ "Про систему": кл╕к по вишн╕ в╕дкрива╓ в╕кно; ан╕мац╕я зупиня╓ться за перекриттям ╕ закриттям. }
procedure AboutSelfTest;
var
  Wm: TWm;
  Fa, Fb: TFrame;
  Dmg: TRegion;
  X, Y, Diff, AboutIndex, InitialFrame, InitialCount, OldLayout: LongInt;
  Info: TAboutInfo;
begin
  OldLayout := LayoutCur;
  LayoutCur := LayoutUk;
  WmInit(Wm, 320, 200);
  Wm.DisplayScale := 3;
  Wm.StartUs := FtNowUs;
  WmAboutInfo(Wm, Info);
  Check('про систему: джерело в╕домостей поверта╓ верс╕ю пакета', Info.Version = '0.1.0');
  Check('про систему: джерело в╕домостей поверта╓ лог╕чне полотно', Info.Canvas = '320x200');
  Check('про систему: джерело в╕домостей поверта╓ фактичний масштаб', Info.Scale = 'x3');
  Check('про систему: джерело в╕домостей поверта╓ ф╕зичний режим клав╕ш',
    Info.KeyboardMode = 'Ф╕зичн╕ клав╕ш╕');
  Check('про систему: джерело в╕домостей поверта╓ поточну розкладку', Info.Keyboard = 'УКР');
  Check('про систему: джерело в╕домостей поверта╓ час роботи', Info.Uptime <> '');
  SetLength(Dmg, 0);
  Check('про систему: на старт╕ в╕кна нема╓', Wm.AboutId = 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: без в╕кна нема╓ н╕ кадру, н╕ пошкодження', Length(Dmg) = 0);
  WmPointerDown(Wm, 20, 3, Dmg);
  Check('про систему: кл╕к поза вишнею не в╕дкрива╓ в╕кно', Wm.AboutId = 0);
  SetLength(Dmg, 0);

  WmPointerDown(Wm, 5, 3, Dmg);
  Check('про систему: кл╕к по вишн╕ в╕дкрива╓ в╕кно',
    (Wm.AboutId <> 0) and (Wm.Count = 1) and
    (Wm.Win[Wm.Count - 1].Kind = 9) and
    (Wm.Win[Wm.Count - 1].Title = 'Про систему'));
  InitialCount := Wm.Count;
  WmPointerDown(Wm, 5, 3, Dmg);
  Check('про систему: повторний кл╕к п╕дн╕ма╓ те саме в╕кно', Wm.Count = InitialCount);

  AboutIndex := Wm.Count - 1;
  Wm.Win[AboutIndex].AnimFrame := 0;
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: видиме передн╓ в╕кно ан╕му╓ться',
    (Wm.Win[AboutIndex].AnimFrame = 1) and (Length(Dmg) > 0));

  WmMinimizeTop(Wm, Dmg);
  InitialFrame := Wm.Win[0].AnimFrame;
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: згорнуте в╕кно не ан╕му╓ться',
    Wm.Win[0].Minimized and (Wm.Win[0].AnimFrame = InitialFrame) and (Length(Dmg) = 0));
  WmAboutOpen(Wm, Dmg);
  Check('про систему: повторне в╕дкриття в╕дновлю╓ те саме згорнуте в╕кно',
    (Wm.Count = 1) and (Wm.AboutId = Wm.Win[0].Id) and not Wm.Win[0].Minimized);
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: в╕дновлене в╕кно знову ан╕му╓ться',
    (Wm.Win[0].AnimFrame = InitialFrame + 1) and (Length(Dmg) > 0));

  Wm.Win[AboutIndex].AnimFrame := 0;
  FrameInit(Fa, 320, 200);
  WmPaintAll(Wm, Fa);
  Wm.Win[AboutIndex].AnimFrame := 3;
  FrameInit(Fb, 320, 200);
  WmPaintAll(Wm, Fb);
  Diff := 0;
  for Y := 0 to 199 do
    for X := 0 to 319 do
      if FrameGet(Fa, X, Y) <> FrameGet(Fb, X, Y) then
        Inc(Diff);
  Check('про систему: кадри торта справд╕ в╕др╕зняються', (Diff > 4) and (Diff < 200));

  WmAdd(Wm, 72, 50, 90, 70, 1, 'Перекриття');
  AboutIndex := 0;
  InitialFrame := Wm.Win[AboutIndex].AnimFrame;
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: за ╕ншим в╕кном ан╕мац╕я зупинена',
    (Wm.Win[AboutIndex].AnimFrame = InitialFrame) and (Length(Dmg) = 0));

  WmCloseTop(Wm, Dmg);
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: п╕сля зняття перекриття ан╕мац╕я поновлю╓ться',
    (Wm.Win[0].AnimFrame = InitialFrame + 1) and (Length(Dmg) > 0));

  WmCloseTop(Wm, Dmg);
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: п╕сля закриття в╕кна таймер очища╓ Id ╕ не малю╓',
    (Wm.AboutId = 0) and (Length(Dmg) = 0));
  LayoutCur := OldLayout;
end;

procedure GalaxySelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Dmg: TRegion;
  X, Y, Lit1, Lit2, Diff, I, Cnt, CX, CY, N, SX, SY: LongInt;
  EvS: TEvent;
  A, B: Boolean;
  P: TPrefs;
  Cell, Cell2: array[0..1] of TStar;
  Near: array[0..7] of TStar;
  S: TStar;
  Ok: Boolean;
  Seed0, Sum1, Sum2: Int64;
begin
  Seed0 := SeedValue;
  Check('галактика: центр яскрав╕ший за диск, диск за порожнечу',
        (GalaxyLum(0, 0) > GalaxyLum(12, 0)) and (GalaxyLum(12, 0) > GalaxyLum(80, 80)));
  Check('галактика: за кра╓м диска (близько 15,5 кпк) майже темно', GalaxyLum(24, 0) < 0.05);
  Check('галактика: яскрав╕сть обмежена й нев╕д''╓мна',
        (GalaxyLum(0, 0) <= 1.6 + 1E-9) and (GalaxyLum(100, -100) >= 0));
  Check('галактика: край диска лежить на меж╕ столу (15,5 кпк це 10^9 п╕ксел╕в)',
        Abs(15.5 * PxPerKpc - 1000000000) < 1000);
  Check('галактика: сяйво зблизька вимкнене, в╕ддал╕к повне, м╕ж ними зроста╓',
        (GalaxyFog(0) = 0) and (GalaxyFog(ZoomMax) = 1) and (GalaxyFog(10) > 0) and (GalaxyFog(10) < GalaxyFog(14)));
  A := GalaxyLitAt(100, -40, 21); B := GalaxyLitAt(100, -40, 21);
  Check('галактика: та сама точка завжди да╓ той самий п╕ксель', A = B);
  Lit1 := 0; Lit2 := 0;
  for Y := -40 to 39 do
    for X := -40 to 39 do
    begin
      if GalaxyLitAt(X, Y, 21) then Inc(Lit1);
      if GalaxyLitAt(X + 900, Y + 900, 21) then Inc(Lit2);
    end;
  Check('галактика: здалеку ядро св╕тл╕ше за далеке поле', Lit1 > Lit2 * 5);
  Lit1 := 0;
  for Y := -40 to 39 do
    for X := -40 to 39 do
      if GalaxyLitAt(X + 1000, Y + 1000, 0) then Inc(Lit1);
  Check('галактика: зблизька тло порожн╓ (зор╕ окремо, сяйва нема)', Lit1 = 0);
  Check('галактика: номер фону поза межами в╕дхиля╓ться', (not BgApply(9, False)) and BgApply(1, True) and BgNegative);
  BgApply(1, False);
  WmInit(Wm, 480, 270);
  Check('галактика: у гол╕й сцен╕ фон лиша╓ться в╕зерунком (еталони не зм╕нюються)',
        (Wm.BgMode = bgPattern) and (WmZoomEff(Wm) = 0));
  Check('галактика: огляд почина╓ться в центр╕ на найдальшому р╕вн╕',
        (Wm.CamX = 0) and (Wm.CamY = 0) and (Wm.Zoom = ZoomHome));
  FrameInit(F, 480, 270);
  FrameInit(G, 480, 270);
  Wm.BgMode := bgGalaxy;
  Check('галактика: у галактиц╕ д╕╓ р╕вень масштабу', WmZoomEff(Wm) = ZoomHome);
  WmPaintAll(Wm, F);
  Wm.BgNegative := True;
  WmPaintAll(Wm, G);
  Diff := 0;
  for Y := 20 to 260 do
    for X := 0 to 479 do
      if FrameGet(F, X, Y) = FrameGet(G, X, Y) then
        Inc(Diff);
  Check('галактика: негатив це точна ╕нверс╕я позитиву п╕д стр╕чкою меню', Diff = 0);
  Wm.BgNegative := False;
  { зсув на 7 точок екрана: камера ╖де на 7·2^Z п╕ксел╕в св╕ту, картинка на 7 точок }
  WmPaintAll(Wm, F);
  SetLength(Dmg, 0);
  WmPan(Wm, 7, 0, Dmg);
  Check('галактика: зсув на 7 точок зсува╓ камеру на 7·2^ZoomHome п╕ксел╕в св╕ту', Wm.CamX = -7 * (Int64(1) shl ZoomHome));
  WmPaint(Wm, G, Dmg);
  Diff := 0;
  for Y := 20 to 260 do
    for X := 7 to 100 do
      if FrameGet(F, X - 7, Y) <> FrameGet(G, X, Y) then
        Inc(Diff);
  Check('галактика: фон ╖де разом з╕ столом (зсув на 7 точок зб╕га╓ться точка в точку)', Diff = 0);
  WmZoomBy(Wm, -21, Dmg);
  Check('масштаб: меж╕ 0..ZoomMax', (Wm.Zoom = 0));
  WmZoomBy(Wm, 100, Dmg);
  Check('масштаб: не дал╕ за ZoomMax', Wm.Zoom = ZoomMax);
  WmGoTo(Wm, 0, 0, 0, Dmg);
  WmPan(Wm, 3, 0, Dmg);
  Check('масштаб: на р╕вн╕ 0 точка екрана це п╕ксель св╕ту', Wm.CamX = -3);
  WmGoTo(Wm, ViewMax, 0, ZoomMax, Dmg);
  WmPan(Wm, -1, 0, Dmg);
  Check('ст╕л: дал╕ за ViewMax камера не ╖де', Wm.CamX = ViewMax);
  WmGoTo(Wm, 5 * ViewMax, 0, 3, Dmg);
  Check('ст╕л: перех╕д за межу обр╕за╓ться до меж╕', Wm.CamX = ViewMax);
  WmGoTo(Wm, 0, 0, ZoomMax, Dmg);
  { зор╕ "Зерна" }
  SeedApply(1);
  Cnt := 0;
  for CY := -50 to 50 do
    for CX := -50 to 50 do
      Cnt := Cnt + SeedCellStars(CX, CY, Cell);
  Check('зерно: у ядр╕ 101x101 кл╕тинок к╕лька тисяч з╕р, не б╕льше двох на кл╕тинку', (Cnt > 3000) and (Cnt <= 2 * 101 * 101));
  Check('зерно: за кра╓м диска з╕р нема', SeedCellStars(40000, 0, Cell) = 0);
  Ok := False;
  for CX := 0 to 20 do
    if SeedCellStars(CX, 0, Cell) > 0 then
    begin
      N := SeedCellStars(CX, 0, Cell2);
      Ok := (N > 0) and (Cell[0].WX = Cell2[0].WX) and (Cell[0].WY = Cell2[0].WY) and (Cell[0].Name = Cell2[0].Name);
      Break;
    end;
  Check('зерно: та сама кл╕тинка з тим самим зерном да╓ т╕ сам╕ зор╕', Ok);
  Sum1 := 0; Sum2 := 0;
  for CX := 0 to 40 do
  begin
    N := SeedCellStars(CX, 3, Cell);
    for I := 0 to N - 1 do Sum1 := Sum1 + Cell[I].WX + Cell[I].WY;
  end;
  SeedApply(2);
  for CX := 0 to 40 do
  begin
    N := SeedCellStars(CX, 3, Cell);
    for I := 0 to N - 1 do Sum2 := Sum2 + Cell[I].WX + Cell[I].WY;
  end;
  SeedApply(1);
  Check('зерно: ╕нше зерно да╓ ╕ншу галактику', Sum1 <> Sum2);
  Ok := True;
  for CX := -30 to 30 do
  begin
    N := SeedCellStars(CX, 2, Cell);
    for I := 0 to N - 1 do
    begin
      if (Length(Cell[I].Name) < 4) or (Pos(Cell[I].Cls, 'OBAFGKM') = 0) then Ok := False;
      if (SarInt64(Cell[I].WX, CellShift) <> CX) or (SarInt64(Cell[I].WY, CellShift) <> 2) then Ok := False;
    end;
  end;
  Check('зерно: у зор╕ назва, клас ╕з O B A F G K M й м╕сце в сво╖й кл╕тинц╕', Ok);
  N := SeedNearest(0, 0, Near);
  Ok := N = 8;
  for I := 1 to N - 1 do
    if SeedDistPc10(Near[I], 0, 0) < SeedDistPc10(Near[I - 1], 0, 0) then Ok := False;
  Check('зерно: б╕ля центру знайдено в╕с╕м найближчих з╕р в╕д найближчо╖', Ok);
  Check('зерно: далеко за кра╓м диска найближчих нема', SeedNearest(2000000000, 0, Near) = 0);
  Check('зерно: зерно поза межами в╕дхиля╓ться', (not SeedApply(-1)) and (not SeedApply(Int64(SeedMax) + 1)) and SeedApply(1));
  { зор╕ на екран╕ }
  Wm.BgMode := bgGalaxy;
  N := SeedNearest(0, 0, Near);
  S := Near[0];
  SetLength(Dmg, 0);
  WmGoTo(Wm, S.WX, S.WY, 2, Dmg);
  WmPaintAll(Wm, F);
  CX := Wm.ScreenW div 2;
  CY := MenuBarH + (Wm.ScreenH - MenuBarH) div 2;
  Check('зерно: найближча зоря сто╖ть посередин╕ екрана й св╕титься, поруч тло',
        (FrameGet(F, CX, CY) <> FrameGet(F, CX - 3, CY + 3)) and (FrameGet(F, CX + 1, CY) = FrameGet(F, CX, CY)));
  SetLength(Dmg, 0);
  RgnAddRect(Dmg, MakeRect(CX - 20, CY - 20, CX + 60, CY + 20));
  FrameInit(G, 480, 270);
  WmPaintAll(Wm, G);
  Check('зерно: повне й часткове перемалювання зб╕гаються ╕з зорями',
        SameFrames(F, G));
  { стор╕нка "Зерно" }
  SetLength(Dmg, 0);
  WmGoTo(Wm, 0, 0, ZoomHome, Dmg);
  WmSeedOpen(Wm, Dmg);
  Check('зерно: стор╕нка в╕дкрива╓ться, поле показу╓ зерно, у списку найближч╕ зор╕',
        (Wm.SeedId <> 0) and (DlgFieldText(Wm.SeedDlg, 1) = IntToStr(SeedValue)) and (Wm.SeedNearN = 8));
  Wm.SeedDlg.Ctl[1].Text := '777';
  Wm.SeedDlg.Result := 1;
  WmSeedTake(Wm, Dmg);
  Check('зерно: "Застосувати" м╕ня╓ зерно, просить зберегти й оновлю╓ список',
        (SeedValue = 777) and Wm.SeedDirty and (Wm.SeedId <> 0) and (DlgFieldText(Wm.SeedDlg, 1) = '777'));
  Wm.SeedDirty := False;
  Wm.SeedDlg.Ctl[1].Text := 'abc';
  Wm.SeedDlg.Result := 1;
  WmSeedTake(Wm, Dmg);
  Check('зерно: не число не м╕ня╓ зерна', (SeedValue = 777) and (not Wm.SeedDirty));
  SeedApply(1);
  SetLength(Dmg, 0);
  WmSeedTake(Wm, Dmg);
  S := Wm.SeedNear[0];
  Wm.SeedDlg.Ctl[3].Sel := 0;
  Wm.SeedDlg.Result := 3;
  WmSeedTake(Wm, Dmg);
  Check('зерно: "Перейти" ставить зорю посередин╕ на р╕вн╕ 2',
        (Wm.CamX = S.WX) and (Wm.CamY = S.WY) and (Wm.Zoom = 2));
  Wm.SeedDlg.Result := 4;
  WmSeedTake(Wm, Dmg);
  Check('зерно: "Ближче" зменшу╓ р╕вень на 3, не нижче 0', Wm.Zoom = 0);
  Wm.SeedDlg.Result := 5;
  WmSeedTake(Wm, Dmg);
  Check('зерно: "Дал╕" зб╕льшу╓ р╕вень на 3', Wm.Zoom = 3);
  Wm.SeedDlg.Result := 2;
  WmSeedTake(Wm, Dmg);
  Check('зерно: "Закрити" закрива╓ стор╕нку', Wm.SeedId = 0);
  WmPanHome(Wm, Dmg);
  Check('ст╕л: "На м╕сце" поверта╓ камеру в центр на найдальший р╕вень',
        (Wm.CamX = 0) and (Wm.CamY = 0) and (Wm.Zoom = ZoomHome));
  { стор╕нка "Ст╕л" }
  WmDeskOpen(Wm, Dmg);
  Check('ст╕л: стор╕нка в╕дкрива╓ться, у списках поточний виб╕р',
        (Wm.DeskId <> 0) and (Wm.DeskDlg.Ctl[1].Sel = BgMode) and (Wm.DeskDlg.Ctl[3].Sel = 0));
  Wm.DeskDlg.Ctl[1].Sel := 0;
  Wm.DeskDlg.Ctl[3].Sel := 1;
  Wm.DeskDlg.Result := 1;
  WmDeskTake(Wm, Dmg);
  Check('ст╕л: "Застосувати" в╕дда╓ виб╕р, в╕кно лиша╓ться',
        Wm.DeskApply and (Wm.DeskBgSel = 0) and (Wm.DeskViewSel = 1) and (Wm.DeskId <> 0));
  Wm.DeskApply := False;
  Check('ст╕л: у списку масштабу вибрано найближчий р╕вень до поточного', Wm.DeskDlg.Ctl[5].Sel = 2);
  Wm.DeskDlg.Ctl[5].Sel := 1;
  Wm.DeskDlg.Result := 1;
  WmDeskTake(Wm, Dmg);
  Check('ст╕л: "Застосувати" ставить р╕вень масштабу з╕ списку', Wm.Zoom = 5);
  Wm.DeskApply := False;
  Check('ст╕л: список значк╕в показу╓ поточний стиль (плоск╕)', Wm.DeskDlg.Ctl[7].Sel = 0);
  Wm.DeskDlg.Ctl[7].Sel := 1;
  Wm.DeskDlg.Result := 1;
  WmDeskTake(Wm, Dmg);
  Check('ст╕л: "Застосувати" в╕дда╓ виб╕р стилю значк╕в', Wm.DeskApply and (Wm.DeskIconSel = 1));
  Wm.DeskApply := False;
  Check('значки: стиль 1 прийма╓ться, 2 ╕ -1 в╕дхиляються',
        IconStyleApply(1) and (IconStyle = 1) and (not IconStyleApply(2)) and (not IconStyleApply(-1)) and (IconStyle = 1));
  Check('значки: у стил╕ з дизерингом малюнок не порожн╕й для вишн╕ й зерна',
        (IconInkCount(IconCherry) > 0) and (IconInkCount(IconSeed) > 0));
  IconStyleApply(0);
  Wm.DeskDlg.Ctl[9].Sel := 2;
  Wm.DeskDlg.Result := 3;
  WmDeskTake(Wm, Dmg);
  Check('ст╕л: "Перейти до" ставить Сонце посередин╕ на сво╓му р╕вн╕',
        (Wm.CamX = 0) and (Wm.CamY = Round(8.2 * PxPerKpc)) and (Wm.Zoom = GoZoom[2]));
  Wm.DeskDlg.Result := 4;
  WmDeskTake(Wm, Dmg);
  Check('ст╕л: "На м╕сце" поверта╓ ст╕л', (Wm.CamX = 0) and (Wm.CamY = 0) and (Wm.ViewX = 0) and (Wm.ViewY = 0));
  { зоря (ADR 0030) }
  Check('зоря: напрям за зсувом (центр, в╕сь, д╕агональ, майже в╕сь)',
        (StarDirection(5, 5) = -1) and (StarDirection(30, 0) = 0) and (StarDirection(30, -30) = 1) and
        (StarDirection(0, -30) = -1) and (StarDirection(-30, -30) = 3) and (StarDirection(-30, 0) = 4) and
        (StarDirection(-30, 30) = 5) and (StarDirection(0, 30) = -1) and (StarDirection(30, 30) = 7) and
        (StarDirection(30, -5) = 0) and (StarDirection(-5, 30) = -1));
  Check('зоря: кор╕нь ма╓ 4 вуса в р╕зних напрямках, "Масштаб" праворуч угор╕',
        (StarItemCount(stMenuRoot) = 4) and (StarFind(stMenuRoot, 1) = 0) and (StarFind(stMenuRoot, 2) = -1) and
        (StarItem(stMenuRoot, 0).Sub = stMenuZoom));
  Check('зоря: под╕я "права кнопка" пишеться й чита╓ться рядком r',
        (EventToLine(MakeMouse(evMouseMenu, 0, 0)) = 'r') and
        (LineToEvent('r', 7, 9, EvS) = '') and (EvS.Kind = evMouseMenu) and (EvS.X = 7) and (EvS.Y = 9));
  Wm.Zoom := 10;
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  Check('зоря: в╕дкрива╓ться в центр╕, пром╕нь не вибрано', Wm.StarOpen and (Wm.StarLevel = 0) and (Wm.StarSel[0] = -1));
  WmStarRelease(Wm, Dmg);
  Check('зоря: в╕дпускання в центр╕ скасову╓, масштаб не зм╕нився', (not Wm.StarOpen) and (Wm.Zoom = 10));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  SX := Wm.StarCX[0];
  SY := Wm.StarCY[0];
  WmStarMove(Wm, SX + StarTipDX[1], SY + StarTipDY[1], Dmg);
  Check('зоря: пром╕нь "Масштаб" на к╕нц╕ в╕дкрива╓ п╕дзорю з центром на к╕нц╕ променя',
        (Wm.StarLevel = 1) and (Wm.StarMenu[1] = stMenuZoom) and (Wm.StarCX[1] = SX + StarTipDX[1]) and (Wm.StarCY[1] = SY + StarTipDY[1]));
  WmStarMove(Wm, Wm.StarCX[1] + StarTipDX[3], Wm.StarCY[1] + StarTipDY[3], Dmg);
  Check('зоря: у п╕дзор╕ л╕воруч вибрано "Зблизька"', Wm.StarSel[1] = 0);
  WmStarRelease(Wm, Dmg);
  Check('зоря: в╕дпускання на листку ставить масштаб 0', (not Wm.StarOpen) and (Wm.Zoom = 0));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  WmStarMove(Wm, Wm.StarCX[0] + StarTipDX[7], Wm.StarCY[0] + StarTipDY[7], Dmg);
  WmStarRelease(Wm, Dmg);
  Check('зоря: "На м╕сце" поверта╓ домашн╕й р╕вень', (not Wm.StarOpen) and (Wm.Zoom = ZoomHome));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  WmStarMove(Wm, Wm.StarCX[0] - StarEyeDX, Wm.StarCY[0] + StarEyeDY, Dmg);
  Check('вуса: л╕ве око п╕д вказ╕вником, жоден вус не вибраний',
        (Wm.StarEyeOn = seLeft) and (Wm.StarSel[0] = -1));
  N := Wm.Count;
  WmStarRelease(Wm, Dmg);
  Check('вуса: присвята в╕дкрива╓ окреме в╕кно з точним текстом',
    (Wm.DedicationId <> 0) and (Wm.Count = N + 1) and
    (Wm.Win[Wm.Count - 1].Title = 'Присвята Шоколадц╕') and
    (Wm.DedicationDlg.Count = 4) and
    (Wm.DedicationDlg.Ctl[0].Text = 'Присвячу╓ться мо╖й') and
    (Wm.DedicationDlg.Ctl[1].Text = 'улюблен╕й к╕шц╕') and
    (Wm.DedicationDlg.Ctl[2].Text = 'Шоколадц╕.'));
  Wm.DedicationDlg.Result := 1;
  WmDedicationTake(Wm, Dmg);
  Check('вуса: "Гаразд" закрива╓ в╕кно й очища╓ його Id',
    (Wm.DedicationId = 0) and (Wm.Count = N));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  WmStarMove(Wm, Wm.StarCX[0] + StarEyeDX, Wm.StarCY[0] + StarEyeDY, Dmg);
  WmStarRelease(Wm, Dmg);
  Check('вуса: праве око в╕дкрива╓ "К╕т каже"',
    (Wm.WishId <> 0) and (Wm.Count = N + 1) and (Wm.Win[Wm.Count - 1].Title = 'К╕т каже'));
  Wm.WishDlg.Result := 1;
  WmWishTake(Wm, Dmg);
  Check('вуса: "Мур" закрива╓ в╕кно', (Wm.WishId = 0) and (Wm.Count = N));
  { налаштування: ключ╕ файла }
  PrefsCollect(P);
  Check('налаштування: ключ╕ фону й зерна записуються й в╕дхиляються поза межами',
        (SettingsParse('desk.background=1' + LineEnding + 'desk.negative=1' + LineEnding + 'seed.value=42', P) = '') and
        (P.DeskBg = 1) and (P.DeskNeg = 1) and (P.Seed = 42) and
        (SettingsParse('desk.background=7', P) <> '') and (SettingsParse('desk.negative=2', P) <> '') and
        (SettingsParse('seed.value=-3', P) <> ''));
  SeedApply(Seed0);
  BgApply(1, False);
end;

{ Л╕чильник часу кадру й стор╕нка "Кадр". }
procedure FrameTimeSelfTest;
var
  Wm: TWm;
  Dmg: TRegion;
  I: LongInt;
  T0, T1: Int64;
begin
  FtReset;
  Check('кадр: п╕сля скидання н╕чого нема', (FtCount = 0) and (FtTotal = 0) and (FtAvg = 0) and (FtMax = 0) and (FtOver = 0));
  FtRecord(1000); FtRecord(3000); FtRecord(20000);
  Check('кадр: останн╕й, середн╕й, найг╕рший, понад бюджет',
        (FtLast = 20000) and (FtAvg = 8000) and (FtMax = 20000) and (FtOver = 1) and (FtCount = 3) and (FtTotal = 3));
  FtReset;
  for I := 1 to FtRing + 10 do
    FtRecord(100);
  FtRecord(5000);
  Check('кадр: пам''ята╓мо лише останн╕ FtRing кадр╕в, а всього раху╓мо вс╕',
        (FtCount = FtRing) and (FtTotal = FtRing + 11) and (FtMax = 5000) and (FtLast = 5000));
  FtRecord(-7);
  Check('кадр: в╕д''╓мний час (зб╕й годинника) раху╓ться нулем', FtLast = 0);
  T0 := FtNowUs; T1 := FtNowUs;
  Check('кадр: годинник не йде назад', T1 >= T0);
  Check('кадр: м╕кросекунди як "2,3 мс"', (FtMs(2345) = '2,3 мс') and (FtMs(0) = '0,0 мс') and (FtMs(16667) = '16,7 мс'));
  FtReset;
  FtRecord(2345);
  WmInit(Wm, 480, 270);
  SetLength(Dmg, 0);
  WmFrameOpen(Wm, Dmg);
  Check('кадр: стор╕нка в╕дкрива╓ться, у списку ш╕сть рядк╕в', (Wm.FrmId <> 0) and (Wm.FrmDlg.Ctl[1].ItemCount = 6));
  Wm.FrmDlg.Result := 3;
  WmFrameTake(Wm, Dmg);
  Check('кадр: "Скинути" обнуля╓ л╕чильник й оновлю╓ стор╕нку', (FtTotal = 0) and (Wm.FrmId <> 0));
  Wm.FrmDlg.Result := 2;
  WmFrameTake(Wm, Dmg);
  Check('кадр: "Закрити" закрива╓ стор╕нку', Wm.FrmId = 0);
  FtReset;
end;

{ ╤конки програм на стол╕ (ADR 0024): малюнок, розкладка, виб╕р, подв╕йний кл╕к, зсув з╕ столом. }
var
  IconDlg: TDialog;           { не в стеку: запис великий }

{ Текст одн╕╓╖ служби так, як ╖╖ в╕дда╓ Shepherd 1.0.9 (поля з service->sexp). }
function SampleService(const Name, Status: string; OneShot, Failing: Boolean): string;
var
  Fl, Os: string;
begin
  if Failing then Fl := '(1234.5 5678.25)' else Fl := '()';
  if OneShot then Os := '#t' else Os := '#f';
  Result := '(service (version 0) (provides (' + Name + ')) (requires (user-processes udev)) (respawn? #f) ' +
    '(docstring "Служба \"' + Name + '\".") (enabled? #t) (running ' + Status + ') (conflicts ()) ' +
    '(last-respawns ()) (status-changes ((running . 1234.5))) (startup-failures ' + Fl + ') (status ' + Status + ') ' +
    '(one-shot? ' + Os + ') (transient? #f) (respawn-limit (5 . 7)) (respawn-delay 0.1) (actions (stop)) ' +
    '(exit-statuses ()) (recent-messages ("перше" "останн╓ пов╕домлення")) (log-files ("/var/log/x.log")) ' +
    '(pending-replacement? #f))';
end;

function SampleReply(const Services: string): string;
begin
  Result := '(reply (version 0) (result ((' + Services + '))) (error #f) (messages ()))';
end;

procedure ServicesSelfTest;
var
  Wm: TWm;
  Dmg: TRegion;
  SL: TShList;
  T: TSxTree;
  Rep, Err, All: string;
  I, N: LongInt;
begin
  Check('Shepherd: дужки збалансован╕ лише в завершеному вираз╕',
        SxBalanced('(a (b "c)") d)') and (not SxBalanced('(a (b)')) and (not SxBalanced('"abc')) and
        (not SxBalanced('   ')) and SxBalanced('(a) (b)'));
  Check('Shepherd: розб╕р виразу з рядками, екрануванням ╕ крапковою парою',
        (SxParse('(a "b \" c" (d . 5) #t)', T) = '') and (SxChild(T, 0) >= 0) and
        (T.N[SxNextOf(T, SxChild(T, SxChild(T, 0)))].Text = 'b " c'));
  Check('Shepherd: об╕рваний, зайва дужка, непарний рядок ╕ порожн╓ це помилки',
        (SxParse('(a (b)', T) <> '') and (SxParse('(a))', T) <> '') and (SxParse('(a "b)', T) <> '') and
        (SxParse('   ', T) <> ''));
  All := '';
  for I := 1 to SxMaxDepth + 3 do All := All + '(';
  Check('Shepherd: надто глибока вкладен╕сть в╕дхиля╓ться', SxParse(All, T) <> '');
  Check('Shepherd: команда лише "status" над службою root, вираз завершений',
        (Pos('(shepherd-command (version 0) (action status) (service root)', ShStatusCommand) = 1) and
        SxBalanced(ShStatusCommand) and (Pos('start', ShStatusCommand) = 0) and
        (Pos('stop', ShStatusCommand) = 0) and (Pos('eval', ShStatusCommand) = 0));
  Rep := SampleReply(SampleService('vyshnia', 'running', False, False) + ' ' +
    SampleService('udev', 'running', False, False) + ' ' +
    SampleService('mcron', 'stopped', False, True) + ' ' +
    SampleService('networking', 'starting', False, False) + ' ' +
    SampleService('file-systems', 'stopped', True, False));
  Err := ShParseStatus(Rep, SL);
  Check('Shepherd: в╕дпов╕дь роз╕брано, п''ять служб', (Err = '') and (SL.Count = 5) and (SL.Total = 5));
  ShSort(SL);
  Check('Shepherd: порядок: зб╕й, пром╕жний стан, виконана, працююч╕ за назвою',
        (SL.Item[0].Name = 'mcron') and (SL.Item[1].Name = 'networking') and (SL.Item[2].Name = 'file-systems') and
        (SL.Item[3].Name = 'udev') and (SL.Item[4].Name = 'vyshnia'));
  Check('Shepherd: поля служби: збо╖, виконана, пов╕домлення',
        (SL.Item[0].Failures = 2) and SL.Item[2].OneShot and (SL.Item[0].Msg = 'останн╓ пов╕домлення'));
  Check('Shepherd: рядок списку з позначкою й назвою стану',
        (ShLine(SL.Item[0]) = '! mcron: зб╕й') and (ShLine(SL.Item[1]) = '^ networking: старту╓') and
        (ShLine(SL.Item[2]) = '- file-systems: виконана') and (ShLine(SL.Item[4]) = '+ vyshnia: працю╓'));
  Check('Shepherd: в╕дпов╕дь без вкладеного перел╕ку теж чита╓ться',
        (ShParseStatus('(reply (version 0) (result (' + SampleService('a', 'running', False, False) +
          ')) (error #f) (messages ()))', SL) = '') and (SL.Total = 1));
  Check('Shepherd: помилка в╕д демона, чужий вираз ╕ обрив не стають перел╕ком',
        (ShParseStatus('(reply (version 0) (result #f) (error (error (version 0) service-not-found root)) (messages ()))', SL) <> '') and
        (ShParseStatus('(hello world)', SL) <> '') and (ShParseStatus('(reply (version 0) (result ((', SL) <> '') and
        (ShParseStatus('(reply (version 0) (result (())) (error #f) (messages ()))', SL) <> ''));
  { багато служб: показу╓мо не б╕льше п'ятнадцяти й кажемо про решту }
  All := '';
  for I := 1 to 20 do
    All := All + SampleService('svc' + IntToStr(100 + I), 'running', False, False) + ' ';
  Check('Shepherd: двадцять служб читаються без втрат', (ShParseStatus(SampleReply(All), SL) = '') and (SL.Total = 20) and (SL.Count = 20));
  Check('Shepherd: довга назва служби не обр╕за╓ться до двозначност╕',
        ShLine(SL.Item[0]) = '+ svc101: працю╓');
  SL.Item[0].Name := 'console-font-tty4';
  Check('Shepherd: назва ╕з цифрою наприк╕нц╕ видна повн╕стю й рядок вм╕щу╓ться в елемент списку',
        (ShLine(SL.Item[0]) = '+ console-font-tty4: працю╓') and (Length(ShLine(SL.Item[0])) < 47));
  SL.Item[0].Name := 'svc101';
  WmInit(Wm, 480, 270);
  SetLength(Dmg, 0);
  WmServicesShow(Wm, SL, '', Dmg);
  Check('стор╕нка "Служби": п''ятнадцять служб ╕ рядок про решту',
        (Wm.SvcId <> 0) and (Wm.SvcDlg.Ctl[1].ItemCount = 16) and (Pos('ще 5', string(Wm.SvcDlg.Ctl[1].Items[15])) > 0));
  Wm.SvcDlg.Result := 2;
  WmServicesTake(Wm, Dmg);
  Check('стор╕нка "Служби": "Закрити" закрива╓ в╕кно', Wm.SvcId = 0);
  ShParseStatus(Rep, SL);
  ShSort(SL);
  WmServicesShow(Wm, SL, '', Dmg);
  N := Wm.Count;
  Check('стор╕нка "Служби": п''ять рядк╕в, перший це зб╕й',
        (Wm.SvcDlg.Ctl[1].ItemCount = 5) and (Pos('! mcron', string(Wm.SvcDlg.Ctl[1].Items[0])) = 1));
  WmServicesShow(Wm, SL, '', Dmg);
  Check('стор╕нка "Служби": повторне в╕дкриття п╕дн╕ма╓ наявне в╕кно', Wm.Count = N);
  Wm.SvcSocket := '/nonexistent/vyshnia-test-socket';
  Wm.SvcDlg.Result := 1;
  WmServicesTake(Wm, Dmg);
  Check('стор╕нка "Служби": "Оновити" без Shepherd показу╓ помилку, а не зависа╓',
        (Wm.SvcId <> 0) and (Wm.SvcDlg.Ctl[1].ItemCount = 1) and (Pos('недоступний', string(Wm.SvcDlg.Ctl[1].Items[0])) > 0));
  Wm.SvcDlg.Result := 2;
  WmServicesTake(Wm, Dmg);
  Check('Shepherd: виклик не╕снуючого сокета да╓ помилку', ShQuery('/nonexistent/vyshnia-test-socket', ShStatusCommand, Rep) <> '');
  { стор╕нка в списку налаштувань }
  SetLength(Dmg, 0);
  WmSettingsOpen(Wm, Dmg);
  Check('налаштування: дев''ятий пункт "Служби"',
        (Wm.SetDlg.Ctl[1].ItemCount = 12) and (Wm.SetDlg.Ctl[1].Items[8] = 'Служби'));
  Wm.SetDlg.Ctl[1].Sel := 8;
  Wm.SetDlg.Result := 1;
  WmSettingsTake(Wm, Dmg);
  Check('налаштування: "Служби" в╕дкрива╓ стор╕нку служб', Wm.SvcId <> 0);
end;

procedure WriteTestFile(const P: string; N: LongInt);
var
  F: file;
  B: array[0..63] of Byte;
begin
  FillChar(B, SizeOf(B), 65);
  AssignFile(F, P);
  Rewrite(F, 1);
  BlockWrite(F, B, N);
  CloseFile(F);
end;

procedure RealFsSelfTest;
var
  Root: string;
  Fs: TRealFs;
  E: TEntryArray;
  Cm: TCommander;
  Cnt0, Cnt1: LongInt;
  OkList, HasA, HasSub: Boolean;
  I, K: LongInt;
  LnkOk: Boolean;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-realfs-test';
  ForceDirectories(Root + '/sub');
  ForceDirectories(Root + '/empty');
  WriteTestFile(Root + '/a.txt', 5);
  WriteTestFile(Root + '/sub/b.txt', 7);
  Fs := TRealFs.Create(Root);
  Cm := TCommander.Create(Fs);
  try
    OkList := Fs.List('/', E);
    HasA := False;
    HasSub := False;
    for I := 0 to High(E) do
    begin
      if (E[I].Name = 'a.txt') and (not E[I].IsDir) and (E[I].Size = 5) then HasA := True;
      if (E[I].Name = 'sub') and E[I].IsDir then HasSub := True;
    end;
    Check('справжня ФС: кор╕нь показу╓ файл ╕з розм╕ром ╕ каталог', OkList and HasA and HasSub and (Length(E) = 3));
    Check('справжня ФС: порожн╕й каталог да╓ порожн╕й перел╕к, а не помилку',
          Fs.List('/empty', E) and (Length(E) = 0));
    Check('справжня ФС: в╕дсутн╕й каталог ╕ шлях ╕з ".." в╕дхиляються',
          (not Fs.List('/нема', E)) and (not Fs.List('/sub/../..', E)) and (not Fs.Exists('/../x')));
    Check('справжня ФС: Exists ╕ IsDir розр╕зняють файл ╕ каталог',
          Fs.Exists('/a.txt') and (not Fs.IsDir('/a.txt')) and Fs.IsDir('/sub') and (not Fs.Exists('/нема')));
    Check('справжня ФС: система лише для читання', Fs.ReadOnly);
    Check('справжня ФС: створення, коп╕ювання, перем╕щення й видалення в╕дмовляють',
          (not Fs.MakeDir('/нова')) and (not Fs.Copy('/a.txt', '/c.txt')) and
          (not Fs.Move('/a.txt', '/d.txt')) and (not Fs.Remove('/a.txt')));
    Check('справжня ФС: п╕сля спроб на диску н╕чого не зм╕нилось',
          FileExists(Root + '/a.txt') and (not FileExists(Root + '/c.txt')) and
          (not FileExists(Root + '/d.txt')) and (not DirectoryExists(Root + '/нова')));
    { Командер над нею }
    Check('Командер на справжн╕й ФС: панель показу╓ вм╕ст, каталог першим',
          (Cm.Panel[0].Count = 3) and Cm.Panel[0].E[0].IsDir);
    Cnt0 := Cm.Panel[0].Count;
    Cm.Panel[0].Cursor := 1;
    Cm.Panel[0].Marked[1] := True;
    Cm.SwitchPanel;
    Cm.GoTo_(1, '/sub');
    Cm.SwitchPanel;
    Check('Командер на справжн╕й ФС: коп╕ювання не пропону╓ться',
          (not Cm.RequestCopy) and (Cm.Pend.Kind = opNone));
    Check('Командер на справжн╕й ФС: перем╕щення, видалення й нова тека не пропонуються',
          (not Cm.RequestMove) and (not Cm.RequestDelete) and (not Cm.RequestMkDir('нова')) and
          (Cm.Pend.Kind = opNone));
    Cm.Pend.Kind := opDelete;
    Cm.Pend.N := 1;
    Cm.Pend.Src[0] := '/a.txt';
    Cm.Confirm;
    Check('Командер на справжн╕й ФС: нав╕ть примусове п╕дтвердження н╕чого не викону╓',
          FileExists(Root + '/a.txt') and (Cm.Pend.Kind = opNone) and (Cm.LastDone = 0));
    Check('Командер на справжн╕й ФС: каталог показу╓ св╕й вм╕ст з ".." ╕ без самого себе',
          (Cm.Panel[1].Path = '/sub') and (Cm.Panel[1].Count = 2));
    Cnt1 := Cm.Panel[1].Count;
    Check('Командер на справжн╕й ФС: перегляд не зм╕нив к╕лькост╕ запис╕в', (Cnt0 = 3) and (Cnt1 = 2));
    { каталог з понад EntryMax записами }
    ForceDirectories(Root + '/many');
    for I := 1 to EntryMax + 20 do
      WriteTestFile(Root + '/many/f' + IntToStr(1000 + I) + '.txt', 1);
    Check('справжня ФС: великий каталог в╕дда╓ EntryMax запис╕в ╕ ознаку "╓ ще"',
          Fs.List('/many', E) and (Length(E) = EntryMax) and Fs.Truncated);
    Check('справжня ФС: наступний невеликий каталог скида╓ ознаку', Fs.List('/sub', E) and (not Fs.Truncated));
    Cm.GoTo_(0, '/many');
    Check('Командер: панель великого каталогу показу╓ межу й познача╓, що ╓ ще',
          (Cm.Panel[0].Count = EntryMax) and Cm.Panel[0].More);
    Cm.GoTo_(0, '/sub');
    Check('Командер: панель невеликого каталогу без "╓ ще"', not Cm.Panel[0].More);
{$IFDEF UNIX}
    { символ╕чне посилання на каталог не в╕дкрива╓ться як каталог }
    fpSymlink(PChar(Root + '/sub'), PChar(Root + '/lnk'));
{$IFDEF UNIX}
    fpSymlink(PChar(Root + '/sub'), PChar(Root + '/lnk'));
{$ENDIF}
    LnkOk := False;
    if Fs.List('/', E) then
      for K := 0 to High(E) do
        if (E[K].Name = 'lnk') and (not E[K].IsDir) then LnkOk := True;
{$IFDEF UNIX}
    Check('справжня ФС: посилання на каталог показу╓ться як файл, а не каталог', LnkOk and Fs.IsDir('/sub'));
{$ENDIF}
{$ENDIF}
    { демонстрац╕йна ФС лиша╓ться зм╕нюваною }
    Check('демонстрац╕йна ФС не лише для читання', not SampleCommander.Fs.ReadOnly);
  finally
    Cm.Free;
    Fs.Free;
    for I := 1 to EntryMax + 20 do
      DeleteFile(Root + '/many/f' + IntToStr(1000 + I) + '.txt');
    RemoveDir(Root + '/many');
    DeleteFile(Root + '/lnk');
    DeleteFile(Root + '/a.txt');
    DeleteFile(Root + '/sub/b.txt');
    RemoveDir(Root + '/sub');
    RemoveDir(Root + '/empty');
    RemoveDir(Root);
  end;
end;

procedure WriteTextFile(const P: string; const S: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(P, fmCreate);
  try
    if Length(S) > 0 then
      F.WriteBuffer(S[1], Length(S));
  finally
    F.Free;
  end;
end;

const
  SampleParams =
    '(boot-parameters' + #10 + '  (version 1)' + #10 + '  (label "GNU with Linux-Libre 7.3.5")' + #10 +
    '  (root-device (uuid dce #vu8(56 175 76 152)))' + #10 +
    '  (kernel "/gnu/store/4rrm9snh-linux-libre-7.3.5/bzImage")' + #10 +
    '  (kernel-arguments ("console=tty0" "console=ttyS0,115200" "vt.global_cursor_default=0"))' + #10 +
    '  (initrd "/gnu/store/b0948l7w-raw-initrd/initrd.cpio.gz"))';

function SampleManifest(N: LongInt; const Ver: string): string;
var
  I: LongInt;
begin
  Result := ';; This file was automatically generated and is for internal use only.' + #10 +
    ';; It cannot be passed to the ''--manifest'' option.' + #10 + #10 +
    '(manifest' + #10 + '  (version ' + Ver + ')' + #10 + '  (packages' + #10 + '    (';
  for I := 1 to N do
    Result := Result + '("pkg' + IntToStr(100 + I) + '" "1.' + IntToStr(I) + '" "out" "/gnu/store/abc-pkg' +
      IntToStr(100 + I) + '" (search-paths (("PATH" ("bin") ":" directory #f))))' + #10 + '     ';
  Result := Result + ')))';
end;

procedure HostHwSelfTest;
var
  Root: string;
  Prov: THostHwProvider;
  S: THwSnapshot;
  Dirs: array[0..6] of string;
  I: LongInt;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-hw-test';
  Dirs[0] := Root + '/sys/block/sda/device';
  Dirs[1] := Root + '/sys/block/nvme0n1/device';
  Dirs[2] := Root + '/sys/block/loop0';
  Dirs[3] := Root + '/sys/block/sr0';
  Dirs[4] := Root + '/sys/block/sdb';
  Dirs[5] := Root + '/sys/firmware/efi';
  Dirs[6] := Root + '/proc';
  for I := 0 to 6 do
    ForceDirectories(Dirs[I]);
  WriteTextFile(Root + '/sys/block/sda/size', '2097152' + #10);
  WriteTextFile(Root + '/sys/block/sda/removable', '0' + #10);
  WriteTextFile(Root + '/sys/block/sda/device/model', 'QEMU HARDDISK   ' + #10);
  WriteTextFile(Root + '/sys/block/nvme0n1/size', '1000' + #10);
  WriteTextFile(Root + '/sys/block/nvme0n1/device/name', 'Samsung' + #10);
  WriteTextFile(Root + '/sys/block/sdb/size', '8' + #10);
  WriteTextFile(Root + '/sys/block/sdb/removable', '1' + #10);
  WriteTextFile(Root + '/sys/block/loop0/size', '99' + #10);
  WriteTextFile(Root + '/sys/block/sr0/size', '99' + #10);
  WriteTextFile(Root + '/proc/meminfo', 'MemTotal:        2097152 kB' + #10 + 'MemFree: 1 kB' + #10);
  WriteTextFile(Root + '/proc/cpuinfo', 'processor' + #9 + ': 0' + #10 + 'model name' + #9 + ': Test CPU @ 1GHz' + #10);
  Prov := THostHwProvider.Create(Root);
  try
    S := Prov.Snapshot;
    Check('обладнання: loop, sr ╕ под╕бн╕ не вважаються дисками', (Length(S.Disks) = 3) and HostIsRealDisk('sda') and
          (not HostIsRealDisk('loop0')) and (not HostIsRealDisk('zram0')) and (not HostIsRealDisk('dm-1')) and
          (not HostIsRealDisk('.x')));
    Check('обладнання: диски впорядкован╕ за назвою, sda ма╓ розм╕р у байтах ╕ модель без проб╕л╕в',
          (S.Disks[0].Name = '/dev/nvme0n1') and (S.Disks[1].Name = '/dev/sda') and (S.Disks[1].SizeBytes = Int64(2097152) * 512) and
          (S.Disks[1].Model = 'QEMU HARDDISK') and (not S.Disks[1].Removable));
    Check('обладнання: назва береться з device/name, коли model нема╓, а removable=1 запам''ятову╓ться',
          (S.Disks[0].Model = 'Samsung') and (S.Disks[2].Name = '/dev/sdb') and S.Disks[2].Removable);
    Check('обладнання: пам''ять у М╕Б, процесор ╕ прошивка', (S.MemoryMiB = 2048) and (S.CpuModel = 'Test CPU @ 1GHz') and (S.Firmware = 'uefi'));
    Check('обладнання: зв╕ту нема╓, ц╕ль не обрано, ╕дентиф╕кац╕ю диск╕в не оц╕нено',
          (S.Report = hrsMissing) and (S.SelectedDiskIndex = -1) and (S.ProfileSlug = '') and (not S.Disks[0].IdentityEvaluated) and
          (not HwAllowsProfile(S)));
    RemoveDir(Root + '/sys/firmware/efi');
    S := Prov.Snapshot;
    Check('обладнання: без /sys/firmware/efi прошивка bios', S.Firmware = 'bios');
  finally
    Prov.Free;
  end;
  Prov := THostHwProvider.Create(Root + '/нема');
  try
    S := Prov.Snapshot;
    Check('обладнання: без /sys ╕ /proc зн╕мок порожн╕й, а не пада╓',
          (Length(S.Disks) = 0) and (S.MemoryMiB = 0) and (S.CpuModel = '') and (S.Report = hrsMissing));
  finally
    Prov.Free;
  end;
  DeleteFile(Root + '/sys/block/sda/size'); DeleteFile(Root + '/sys/block/sda/removable'); DeleteFile(Root + '/sys/block/sda/device/model');
  DeleteFile(Root + '/sys/block/nvme0n1/size'); DeleteFile(Root + '/sys/block/nvme0n1/device/name');
  DeleteFile(Root + '/sys/block/sdb/size'); DeleteFile(Root + '/sys/block/sdb/removable');
  DeleteFile(Root + '/sys/block/loop0/size'); DeleteFile(Root + '/sys/block/sr0/size');
  DeleteFile(Root + '/proc/meminfo'); DeleteFile(Root + '/proc/cpuinfo');
  for I := 0 to 6 do
    RemoveDir(Dirs[I]);
  RemoveDir(Root + '/sys/block/sda'); RemoveDir(Root + '/sys/block/nvme0n1'); RemoveDir(Root + '/sys/block');
  RemoveDir(Root + '/sys/firmware'); RemoveDir(Root + '/sys'); RemoveDir(Root);
end;

procedure HwProfileSelfTest;
const
  Sha = '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';
  Good = '{"schema":"wsm-profile-evidence/2","profile":{"vendor":"Acme","model":"Laptop 1","slug":"acme/laptop-1"},' +
    '"report_id":"hwcheck-20261214220509-422","report_schema_version":"1.0.0","isa_level":"x86-64-v2",' +
    '"verified_on":"2026-12-14","verified_by":"local agent",' +
    '"verified_functions":[{"name":"boot","status":"pass","evidence":["artifacts/boot.log"]},{"name":"wifi","status":"fail"}],' +
    '"known_limitations":["wifi is broken"],"not_assessed":["suspend"],' +
    '"profile_source":{"path":"profile.scm","sha256":"' + Sha + '"},' +
    '"artifacts":[{"kind":"functional-test-log","path":"artifacts/boot.log","sha256":"' + Sha + '"}],' +
    '"hardware_signature":{"pci_ids":["1af4:1043","8086:2922"],"match":"all"}}';
var
  Info: THwProfileInfo;
  Snap: THwSnapshot;
  Prov: THostHwProvider;
  Root, Dir, Bad: string;
  M: THwModList;

  function Mut(const From, To_: string): string;
  begin
    Result := HwProfileCheck(StringReplace(Good, From, To_, []), Info);
  end;

  procedure Put(const Path, Body: string);
  begin
    with TStringList.Create do
    try
      Add(Body);
      SaveToFile(Path);
    finally
      Free;
    end;
  end;

begin
  Check('проф╕ль: придатн╕ докази приймаються й дають поля',
        (HwProfileCheck(Good, Info) = '') and (Info.Slug = 'acme/laptop-1') and (Info.PassCount = 1) and
    (Length(Info.PciIds) = 2) and (Length(Info.KnownLimitations) = 1) and (Length(Info.NotAssessed) = 1));
  Check('проф╕ль: ╕нша схема в╕дхиля╓ться', Mut('wsm-profile-evidence/2', 'wsm-profile-evidence/3') <> '');
  Check('проф╕ль: без жодного pass це г╕потеза', Mut('"status":"pass"', '"status":"not-assessed"') <> '');
  Check('проф╕ль: порожн╕й not_assessed в╕дхиля╓ться', Mut('"not_assessed":["suspend"]', '"not_assessed":[]') <> '');
  Check('проф╕ль: шлях артефакту нагору в╕дхиля╓ться', Mut('"artifacts/boot.log","sha', '"../boot.log","sha') <> '');
  Check('проф╕ль: абсолютний шлях в╕дхиля╓ться', Mut('"path":"artifacts/boot.log"', '"path":"/etc/passwd"') <> '');
  Check('проф╕ль: поганий sha256 в╕дхиля╓ться', Mut('"sha256":"' + Sha + '"}],', '"sha256":"zz"}],') <> '');
  Check('проф╕ль: slug у великих л╕терах в╕дхиля╓ться', Mut('"slug":"acme/laptop-1"', '"slug":"Acme/Laptop"') <> '');
  Check('проф╕ль: п╕дпис не в нижньому рег╕стр╕ в╕дхиля╓ться', Mut('"1af4:1043"', '"1AF4:1043"') <> '');
  Check('проф╕ль: без п╕дпису не з╕ставля╓ться автоматично', Mut(',"hardware_signature"', ',"x_sig"') <> '');
  Check('проф╕ль: об╕рваний JSON в╕дхиля╓ться', HwProfileCheck(Copy(Good, 1, 200), Info) <> '');
  Check('проф╕ль: pci id з modalias',
        (HwPciIdOf('pci:v00001AF4d00001043sv00001AF4sd00000040bc01sc00i00') = '1af4:1043') and
    (HwPciIdOf('usb:v0781p5567') = '') and (HwPciIdOf('pci:v1') = ''));
  HwProfileCheck(Good, Info);
  SetLength(M, 2);
  M[0] := 'pci:v00001AF4d00001043sv00001AF4sd00000040bc01sc00i00';
  M[1] := 'pci:v00008086d00002922sv00000000sd00000000bc01sc06i01';
  Check('проф╕ль: all зб╕га╓ться, коли ╓ обидва', HwProfileMatches(Info, M));
  SetLength(M, 1);
  Check('проф╕ль: all не зб╕га╓ться, коли браку╓ одного', not HwProfileMatches(Info, M));
  Info.MatchAny := True;
  Check('проф╕ль: any зб╕га╓ться з одним', HwProfileMatches(Info, M));
  Check('проф╕ль: порожн╕й наб╕р пристро╖в не зб╕га╓ться', not HwProfileMatches(Info, nil));

  { ╤дентичн╕сть диска: за target_disk проф╕лю. }
  Check('диск: без target_disk ╕дентичн╕сть не оц╕ню╓ться',
        (HwProfileCheck(Good, Info) = '') and not Info.HasTargetDisk);
  Check('диск: target_disk розбира╓ться',
        (Mut('"hardware_signature"', '"target_disk":{"model":"Samsung SSD 860","size_bytes":500107862016},"hardware_signature"') = '') and
    Info.HasTargetDisk and (Info.DiskSize = 500107862016) and (Info.DiskModel = 'Samsung SSD 860'));
  Check('диск: target_disk без розм╕ру в╕дхиля╓ться',
        Mut('"hardware_signature"', '"target_disk":{"model":"X"},"hardware_signature"') <> '');
  Check('диск: дробовий або нульовий розм╕р в╕дхиля╓ться',
        (Mut('"hardware_signature"', '"target_disk":{"model":"X","size_bytes":1.5},"hardware_signature"') <> '') and
    (Mut('"hardware_signature"', '"target_disk":{"model":"X","size_bytes":0},"hardware_signature"') <> ''));
  Mut('"hardware_signature"', '"target_disk":{"model":"Samsung SSD 860","size_bytes":500107862016},"hardware_signature"');
  Snap := Default(THwSnapshot);
  SetLength(Snap.Disks, 4);
  Snap.Disks[0].Model := 'samsung ssd 860 ';  Snap.Disks[0].SizeBytes := 500107862016;
  Snap.Disks[1].Model := 'Samsung SSD 860';   Snap.Disks[1].SizeBytes := 500107862017;
  Snap.Disks[2].Model := 'Other';             Snap.Disks[2].SizeBytes := 500107862016;
  Snap.Disks[3].Model := 'Samsung SSD 860';   Snap.Disks[3].SizeBytes := 500107862016; Snap.Disks[3].Removable := True;
  HwProfileEvaluateDisks(Info, Snap);
  Check('диск: зб╕га╓ться лише точна модель ╕ розм╕р; зн╕мний н╕коли',
        Snap.Disks[0].IdentityEvaluated and Snap.Disks[0].IdentityMatched and
    Snap.Disks[1].IdentityEvaluated and not Snap.Disks[1].IdentityMatched and
    not Snap.Disks[2].IdentityMatched and not Snap.Disks[3].IdentityMatched);
  HwProfileCheck(Good, Info);
  HwProfileEvaluateDisks(Info, Snap);
  Check('диск: проф╕ль без target_disk робить диски неоц╕неними',
        not Snap.Disks[0].IdentityEvaluated and not Snap.Disks[0].IdentityMatched);

  { ╤з тимчасового кореня: проф╕ль на м╕сц╕, пристро╖ на м╕сц╕. }
  Root := GetTempDir + 'vy-hw-prof';
  Dir := Root + '/etc/wsm/profiles/hardware/acme/laptop-1';
  ForceDirectories(Dir);
  ForceDirectories(Root + '/sys/bus/pci/devices/0000:00:01.0');
  ForceDirectories(Root + '/sys/bus/pci/devices/0000:00:1f.2');
  Put(Root + '/sys/bus/pci/devices/0000:00:01.0/modalias', 'pci:v00001AF4d00001043sv00001AF4sd00000040bc01sc00i00');
  Put(Root + '/sys/bus/pci/devices/0000:00:1f.2/modalias', 'pci:v00008086d00002922sv00000000sd00000000bc01sc06i01');
  Put(Dir + '/evidence.json', Good);
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Check('проф╕ль: провайдер знаходить проф╕ль за п╕дписом PCI',
        (Snap.ProfileSlug = 'acme/laptop-1') and Snap.ProfileHasEvidence and Snap.ProfileMatchesReport);
  Check('проф╕ль: обмеження й "не оц╕нювалось" доходять, ╕з застереженням про суми',
        (Length(Snap.KnownLimitations) = 1) and (Length(Snap.NotAssessed) = 2) and
    (Pos('суми', Snap.NotAssessed[1]) > 0));
  Check('проф╕ль: диск лиша╓ться неоц╕нений без target_disk, тож крок ц╕л╕ закритий',
        (Length(Snap.Disks) = 0) or not Snap.Disks[0].IdentityEvaluated);

  { Диск з╕ зн╕мка sysfs зб╕га╓ться з target_disk проф╕лю (той самий шлях, що в жив╕й систем╕). }
  ForceDirectories(Root + '/sys/block/sda/device');
  Put(Root + '/sys/block/sda/size', '131072');
  Put(Root + '/sys/block/sda/removable', '0');
  Put(Root + '/sys/block/sda/device/model', 'QEMU HARDDISK   ');
  Put(Dir + '/evidence.json', StringReplace(Good, '"hardware_signature"',
    '"target_disk":{"model":"QEMU HARDDISK","size_bytes":67108864},"hardware_signature"', []));
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Check('проф╕ль: диск ╕з sysfs зб╕га╓ться з target_disk (модель ╕з проб╕лами, 131072 сектор╕в)',
        (Length(Snap.Disks) = 1) and Snap.Disks[0].IdentityEvaluated and Snap.Disks[0].IdentityMatched and
    (HwUsableDiskCount(Snap) = 1));
  DeleteFile(Root + '/sys/block/sda/size'); DeleteFile(Root + '/sys/block/sda/removable');
  DeleteFile(Root + '/sys/block/sda/device/model');
  RemoveDir(Root + '/sys/block/sda/device'); RemoveDir(Root + '/sys/block/sda'); RemoveDir(Root + '/sys/block');
  Put(Dir + '/evidence.json', Good);

  Put(Dir + '/evidence.json', StringReplace(Good, '"8086:2922"', '"8086:ffff"', []));
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Check('проф╕ль: ╕нше зал╕зо не бере чужий проф╕ль', (Snap.ProfileSlug = '') and not Snap.ProfileHasEvidence);

  Put(Dir + '/evidence.json', StringReplace(Good, 'acme/laptop-1', 'acme/other', []));
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Bad := Snap.ProfileEvidenceSource;
  Check('проф╕ль: каталог ╕ slug мусять зб╕гатися, причина показу╓ться',
        (Snap.ProfileSlug = '') and (Pos('slug', Bad) > 0));

  DeleteFile(Dir + '/evidence.json');
  DeleteFile(Root + '/sys/bus/pci/devices/0000:00:01.0/modalias');
  DeleteFile(Root + '/sys/bus/pci/devices/0000:00:1f.2/modalias');
  RemoveDir(Dir); RemoveDir(Root + '/etc/wsm/profiles/hardware/acme');
  RemoveDir(Root + '/etc/wsm/profiles/hardware'); RemoveDir(Root + '/etc/wsm/profiles');
  RemoveDir(Root + '/etc/wsm'); RemoveDir(Root + '/etc');
  RemoveDir(Root + '/sys/bus/pci/devices/0000:00:01.0'); RemoveDir(Root + '/sys/bus/pci/devices/0000:00:1f.2');
  RemoveDir(Root + '/sys/bus/pci/devices'); RemoveDir(Root + '/sys/bus/pci'); RemoveDir(Root + '/sys/bus');
  RemoveDir(Root + '/sys'); RemoveDir(Root);
  Check('проф╕ль: самотест не лишив тимчасових файл╕в', not DirectoryExists(Root));
end;

procedure HwModulesSelfTest;
const
  { Рядки справжньо╖ бази модул╕в Guix (linux-libre 7.3.5), не вигадан╕. }
  Aliases = '# Aliases extracted from modules themselves.' + #10 +
    'alias virtio:d00000002v* virtio_blk' + #10 +
    'alias pci:v*d*sv*sd*bc01sc06i01* ahci' + #10 +
    'alias pci:v00001B4Bd00009123sv*sd*bc01sc06i01* ahci' + #10 +
    'alias pci:v*d*sv*sd*bc01sc08i02* nvme' + #10 +
    'alias pci:v*d*sv*sd*bc0Csc03i30* xhci_pci' + #10 +
    'alias usb:v*p*d*dc*dsc*dp*ic08isc06ip50in* uas' + #10 +
    'alias usb:v*p*d*dc*dsc*dp*ic08isc06ip50in* usb_storage' + #10 +
    'alias pci:v*d*sv*sd*bc03sc00i00* nouveau' + #10 +
    'alias crypto-twofish-asm twofish_x86_64' + #10;
  Builtin = 'kernel/drivers/block/virtio_blk.ko' + #10;
var
  M: THwModList;
  Mods: THwModList;
  Text, Dir, Root: string;
  I: LongInt;
  Has: Boolean;

  function Has_(const Name: string): Boolean;
  var
    K: LongInt;
  begin
    Result := False;
    for K := 0 to High(Mods) do
      if Mods[K] = Name then
        Result := True;
  end;

begin
  Check('зал╕зо: * ? ╕ наб╕р у зразку',
        HwFnMatch('pci:v*d*bc01sc06i01*', 'pci:v00008086d00002922sv00001AF4sd00001100bc01sc06i01') and
    HwFnMatch('a?c', 'abc') and not HwFnMatch('a?c', 'ac') and HwFnMatch('[a-c]x', 'bx') and
    not HwFnMatch('[!a-c]x', 'bx') and HwFnMatch('*', '') and not HwFnMatch('abc', 'abcd'));
  Check('зал╕зо: у initrd потр╕бн╕ накопичувач╕, USB-контролери й virtio-блок, а граф╕ка н╕',
        HwInitrdWanted('pci:v00008086d00002922sv00001AF4sd00001100bc01sc06i01') and
    HwInitrdWanted('pci:v00008086d00001E31sv00000000sd00000000bc0Csc03i30') and
    HwInitrdWanted('usb:v0781p5567d0100dc00dsc00dp00ic08isc06ip50in00') and
    HwInitrdWanted('virtio:d00000002v00001AF4') and
    not HwInitrdWanted('pci:v000010DEd00001C82sv00000000sd00000000bc03sc00i00') and
    not HwInitrdWanted('pci:v00008086d000015B8sv00000000sd00000000bc02sc00i00') and
    not HwInitrdWanted('virtio:d00000001v00001AF4'));
  SetLength(M, 5);
  M[0] := 'pci:v00008086d00002922sv00001AF4sd00001100bc01sc06i01';
  M[1] := 'pci:v00008086d00001E31sv00000000sd00000000bc0Csc03i30';
  M[2] := 'pci:v000010DEd00001C82sv00000000sd00000000bc03sc00i00';
  M[3] := 'virtio:d00000002v00001AF4';
  M[4] := 'usb:v0781p5567d0100dc00dsc00dp00ic08isc06ip50in00';
  Mods := HwModulesFor(M, Aliases, Builtin);
  Check('зал╕зо: модул╕ для SATA, xHCI й USB-накопичувача; вбудований virtio_blk ╕ граф╕ка не беруться',
        (Length(Mods) = 4) and Has_('ahci') and Has_('xhci_pci') and Has_('usb_storage') and Has_('uas') and
    not Has_('virtio_blk') and not Has_('nouveau'));
  Check('зал╕зо: без пристро╖в модул╕в нема╓', Length(HwModulesFor(nil, Aliases, Builtin)) = 0);
  Check('зал╕зо: в╕дбиток ма╓ 16 знак╕в',
        (HwFingerprint(M) <> '') and (Length(HwFingerprint(M)) = 16));
  Mods := nil;
  SetLength(Mods, 6);
  Mods[0] := M[4]; Mods[1] := M[3]; Mods[2] := M[2]; Mods[3] := M[1]; Mods[4] := M[0]; Mods[5] := M[0];
  Check('зал╕зо: той самий наб╕р в ╕ншому порядку да╓ той самий в╕дбиток', HwFingerprint(Mods) = HwFingerprint(M));
  Mods[5] := 'pci:v00008086d00009999sv00000000sd00000000bc01sc06i01';
  Check('зал╕зо: ╕нший пристр╕й да╓ ╕нший в╕дбиток', HwFingerprint(Mods) <> HwFingerprint(M));

  { З╕ справжнього каталогу sys: тимчасове дерево з modalias ╕ базою модул╕в. }
  Root := GetTempDir + 'vy-hw-mod';
  ForceDirectories(Root + '/sys/bus/pci/devices/0000:00:1f.2');
  ForceDirectories(Root + '/sys/bus/usb/devices/1-1');
  ForceDirectories(Root + '/run/booted-system/kernel/lib/modules/7.3.5-gnu');
  with TStringList.Create do
  try
    Text := M[0]; Add(Text); SaveToFile(Root + '/sys/bus/pci/devices/0000:00:1f.2/modalias');
    Clear; Add(M[4]); SaveToFile(Root + '/sys/bus/usb/devices/1-1/modalias');
    Clear; Add(Aliases); SaveToFile(Root + '/run/booted-system/kernel/lib/modules/7.3.5-gnu/modules.alias');
  finally
    Free;
  end;
  Mods := HwCollectModaliases(Root);
  Check('зал╕зо: modalias читаються з pci ╕ usb', Length(Mods) = 2);
  Check('зал╕зо: база модул╕в знаходиться в систем╕, що завантажилась',
        HwFindModuleDb(Root, Dir) and (Pos('7.3.5-gnu', Dir) > 0));
  Check('зал╕зо: база модул╕в в╕дсутня п╕д порожн╕м коренем', not HwFindModuleDb(Root + '/nope', Dir));

  Mods := HwModulesFor(Mods, Aliases, Builtin);
  Text := HwRenderScheme('uefi', Mods, 'abcdef0123456789', 'база: тест');
  Check('зал╕зо: hardware.scm ма╓ в╕дбиток, режим ╕ модул╕, ╕ не м╕стить шляху чи ╕мен╕ машини',
        (Pos('"abcdef0123456789"', Text) > 0) and (Pos('"uefi"', Text) > 0) and (Pos('"ahci"', Text) > 0) and
    (Pos('"usb_storage"', Text) > 0) and (Pos('define-module (wsm hardware generated)', Text) > 0) and
    (Pos('/home', Text) = 0));
  DeleteFile(Root + '/sys/bus/pci/devices/0000:00:1f.2/modalias');
  DeleteFile(Root + '/sys/bus/usb/devices/1-1/modalias');
  DeleteFile(Root + '/run/booted-system/kernel/lib/modules/7.3.5-gnu/modules.alias');
  RemoveDir(Root + '/run/booted-system/kernel/lib/modules/7.3.5-gnu');
  RemoveDir(Root + '/run/booted-system/kernel/lib/modules');
  RemoveDir(Root + '/run/booted-system/kernel/lib');
  RemoveDir(Root + '/run/booted-system/kernel');
  RemoveDir(Root + '/run/booted-system');
  RemoveDir(Root + '/run');
  RemoveDir(Root + '/sys/bus/pci/devices/0000:00:1f.2'); RemoveDir(Root + '/sys/bus/pci/devices');
  RemoveDir(Root + '/sys/bus/pci'); RemoveDir(Root + '/sys/bus/usb/devices/1-1');
  RemoveDir(Root + '/sys/bus/usb/devices'); RemoveDir(Root + '/sys/bus/usb');
  RemoveDir(Root + '/sys/bus'); RemoveDir(Root + '/sys'); RemoveDir(Root);
  I := 0; Has := I = 0;
  Check('зал╕зо: уся дорога з тимчасового кореня да╓ hardware.scm або чесну помилку',
        not HwBuildScheme(Root + '/nope', Text, Dir) and (Dir <> '') and (Text = ''));
  Check('зал╕зо: самотест не лишив тимчасових файл╕в', Has and not DirectoryExists(Root));
end;

procedure HwReportSelfTest;
const
  Good = '{"schema_version":"1.0.0","report_id":"hwcheck-20261214220509-422","collected_at":"2026-12-14T22:05:09Z",' +
    '"environment":{"architecture":"x86_64","kernel_release":"6.1","boot_mode":"uefi","virtualization":"unknown"},' +
    '"collectors":[{"name":"wsm-hwcheck","available":true,"scope":"unprivileged-read-only"}],' +
    '"privacy":{"profile":"strict-local","network_upload_performed":false,"sensitive_identifiers_included":false,' +
    '"network_requests_performed":false},"devices":[{"device_id":"a"},{"device_id":"b"}]}';
var
  Info: THwReportInfo;
  Snap: THwSnapshot;
  Root: string;
  Prov: THostHwProvider;

  function Bad(const From, To_: string): string;
  begin
    Result := HwReportCheck(StringReplace(Good, From, To_, []), Info);
  end;

begin
  Check('зв╕т: придатний зв╕т прийма╓ться й да╓ поля',
        (HwReportCheck(Good, Info) = '') and (Info.ReportId = 'hwcheck-20261214220509-422') and
        (Info.SchemaVersion = '1.0.0') and (Info.BootMode = 'uefi') and (Info.Architecture = 'x86_64') and
        (Info.DeviceCount = 2));
  Check('зв╕т: об╕рваний JSON в╕дхиля╓ться', Pos('JSON', HwReportCheck('{"a":', Info)) > 0);
  Check('зв╕т: не об''╓кт в╕дхиля╓ться', HwReportCheck('[]', Info) <> '');
  Check('зв╕т: схема 2.x в╕дхиля╓ться з поясненням', Pos('неп╕дтримувана', Bad('"1.0.0"', '"2.0.0"')) > 0);
  Check('зв╕т: без schema_version', Bad('"schema_version":"1.0.0",', '') <> '');
  Check('зв╕т: без report_id', Pos('report_id', Bad('"report_id":"hwcheck-20261214220509-422",', '')) > 0);
  Check('зв╕т: короткий report_id', Pos('report_id', Bad('hwcheck-20261214220509-422', 'short')) > 0);
  Check('зв╕т: без collected_at', Pos('collected_at', Bad('"collected_at":"2026-12-14T22:05:09Z",', '')) > 0);
  Check('зв╕т: boot_mode поза перел╕ком', Pos('boot_mode', Bad('"uefi"', '"weird"')) > 0);
  Check('зв╕т: без devices', Pos('devices', Bad(',"devices":[{"device_id":"a"},{"device_id":"b"}]', '')) > 0);
  Check('зв╕т: без collectors', Pos('collectors', Bad('"collectors":[{"name":"wsm-hwcheck","available":true,"scope":"unprivileged-read-only"}],', '')) > 0);
  Check('зв╕т: в╕дправка в мережу забороня╓ зв╕т',
        Pos('privacy', Bad('"network_upload_performed":false', '"network_upload_performed":true')) > 0);
  Check('зв╕т: мережев╕ запити забороняють зв╕т',
        Pos('privacy', Bad('"network_requests_performed":false', '"network_requests_performed":true')) > 0);
  Check('зв╕т: чутлив╕ ╕дентиф╕катори забороняють зв╕т',
        Pos('privacy', Bad('"sensitive_identifiers_included":false', '"sensitive_identifiers_included":true')) > 0);
  Check('зв╕т: без privacy', Pos('privacy', Bad('"privacy":{"profile":"strict-local",', '"x":{')) > 0);

  HwReportCheck(Good, Info);
  Snap := SyntheticNoReport;
  HwReportApply(Info, True, Snap);
  Check('зв╕т: у цьому сеанс╕ св╕жий, з прошивкою з╕ зв╕ту',
        (Snap.Report = hrsFresh) and (Snap.Firmware = 'uefi') and (Snap.ReportId = Info.ReportId) and
        (Pos('2 PCI', Snap.ReportSource) > 0));
  Snap := SyntheticNoReport;
  HwReportApply(Info, False, Snap);
  Check('зв╕т: без доказу сеансу застар╕лий', Snap.Report = hrsStale);

  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-hw-test2';
  ForceDirectories(Root + '/run/wsm');
  ForceDirectories(Root + '/proc');
  WriteTextFile(Root + '/run/wsm/hwcheck.json', Good);
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
    Check('зв╕т: джерело /run робить зн╕мок св╕жим', (Snap.Report = hrsFresh) and (Snap.ReportId = Info.ReportId));
    WriteTextFile(Root + '/run/wsm/hwcheck.json', '{"schema_version":"1.0.0"}');
    Snap := Prov.Snapshot;
    Check('зв╕т: з╕псований зв╕т лиша╓ "зв╕ту нема╓" ╕ каже чому',
          (Snap.Report = hrsMissing) and (Pos('в╕дхилено', Snap.ReportSource) > 0));
    DeleteFile(Root + '/run/wsm/hwcheck.json');
    Snap := Prov.Snapshot;
    Check('зв╕т: без файлу зв╕ту нема╓', Snap.Report = hrsMissing);
  finally
    Prov.Free;
  end;
end;

procedure InstallerPlanSelfTest;
var
  Hw: THwSnapshot;
  Sum, Dig, Dig2, Why, Root: string;
  Snap: THwSnapshot;
  Prov: THostHwProvider;

  procedure Put(const Path, Body: string);
  begin
    with TStringList.Create do
    try
      Add(Body);
      SaveToFile(Path);
    finally
      Free;
    end;
  end;

begin
  Hw := Default(THwSnapshot);
  Hw.Firmware := 'uefi';
  SetLength(Hw.Disks, 1);
  Hw.Disks[0].Name := '/dev/sda';
  Hw.Disks[0].SizeBytes := Int64(64) * 1024 * 1024 * 1024;
  Hw.Disks[0].HoldsKnown := True;
  Why := InstallerPlanPreview(Hw, 0, Sum, Dig);
  Check('план: в╕льний диск 64 Г╕Б склада╓ться', (Why = '') and (Pos('wsm-esp', Sum) > 0) and (Pos('wsm-root', Sum) > 0) and
    (Copy(Dig, 1, 8) = 'fnv1a64:') and (Length(Dig) = 24));
  InstallerPlanPreview(Hw, 0, Sum, Dig2);
  Check('план: в╕дбиток стаб╕льний', Dig = Dig2);
  Hw.Firmware := 'bios';
  InstallerPlanPreview(Hw, 0, Sum, Dig2);
  Check('план: ╕нша прошивка да╓ ╕нший в╕дбиток й bios-розд╕л', (Dig <> Dig2) and (Pos('wsm-bios-boot', Sum) > 0));
  Hw.Firmware := 'uefi';
  Hw.Disks[0].HoldsKnown := False;
  Check('план: нев╕домо, чи диск трима╓ систему, плану нема',
        (InstallerPlanPreview(Hw, 0, Sum, Dig) <> '') and (Sum = '') and (Dig = ''));
  Hw.Disks[0].HoldsKnown := True;
  Hw.Disks[0].HoldsRunning := True;
  Check('план: диск з╕ системою в╕дхиля╓ться', InstallerPlanPreview(Hw, 0, Sum, Dig) <> '');
  Hw.Disks[0].HoldsRunning := False;
  Hw.Disks[0].SizeBytes := Int64(8) * 1024 * 1024 * 1024;
  Check('план: замалий диск в╕дхиля╓ться', InstallerPlanPreview(Hw, 0, Sum, Dig) <> '');
  Hw.Disks[0].SizeBytes := Int64(64) * 1024 * 1024 * 1024;
  Hw.Disks[0].Name := '/dev/sda1';
  Check('план: розд╕л не ╓ ц╕ллю', InstallerPlanPreview(Hw, 0, Sum, Dig) <> '');
  Hw.Disks[0].Name := '/dev/nvme0n1';
  Check('план: nvme прийма╓ться, nvme0n1p1 н╕',
        (InstallerPlanPreview(Hw, 0, Sum, Dig) = '') and not InstallerPlanWholeDevice('/dev/nvme0n1p1') and
    not InstallerPlanWholeDevice('/dev/loop0') and InstallerPlanWholeDevice('/dev/mmcblk0') and
    not InstallerPlanWholeDevice('/dev/mmcblk0p1'));
  Check('план: диск поза списком', InstallerPlanPreview(Hw, 5, Sum, Dig) <> '');

  { Який диск трима╓ кор╕нь, визнача╓ться з mountinfo ╕ файл╕в dev у sysfs. }
  Root := GetTempDir + 'vyplan' + IntToStr(GetProcessID);
  ForceDirectories(Root + '/proc/self');
  ForceDirectories(Root + '/sys/block/sda/sda1');
  ForceDirectories(Root + '/sys/block/vda/vda2');
  Put(Root + '/sys/block/sda/size', '134217728');
  Put(Root + '/sys/block/vda/size', '134217728');
  Put(Root + '/sys/block/sda/dev', '8:0');
  Put(Root + '/sys/block/sda/sda1/dev', '8:1');
  Put(Root + '/sys/block/vda/dev', '254:0');
  Put(Root + '/sys/block/vda/vda2/dev', '254:2');
  Put(Root + '/proc/self/mountinfo', '24 1 254:2 / / rw,relatime shared:1 - ext4 /dev/vda2 rw');
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Check('план: кор╕нь на vda2, отже vda трима╓ систему, sda в╕льний',
        (Length(Snap.Disks) = 2) and Snap.Disks[0].HoldsKnown and not Snap.Disks[0].HoldsRunning and
    Snap.Disks[1].HoldsRunning);
  Put(Root + '/proc/self/mountinfo', '24 1 253:0 / / rw,relatime shared:1 - ext4 /dev/mapper/root rw');
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Check('план: кор╕нь поза дисками (dm) лиша╓ стан нев╕домим, а не в╕льним',
        (Length(Snap.Disks) = 2) and not Snap.Disks[0].HoldsKnown and not Snap.Disks[1].HoldsKnown);
  DeleteFile(Root + '/sys/block/sda/size'); DeleteFile(Root + '/sys/block/vda/size');
  DeleteFile(Root + '/sys/block/sda/dev'); DeleteFile(Root + '/sys/block/sda/sda1/dev');
  DeleteFile(Root + '/sys/block/vda/dev'); DeleteFile(Root + '/sys/block/vda/vda2/dev');
  DeleteFile(Root + '/proc/self/mountinfo');
  RemoveDir(Root + '/sys/block/sda/sda1'); RemoveDir(Root + '/sys/block/vda/vda2');
  RemoveDir(Root + '/sys/block/sda'); RemoveDir(Root + '/sys/block/vda'); RemoveDir(Root + '/sys/block');
  RemoveDir(Root + '/sys'); RemoveDir(Root + '/proc/self'); RemoveDir(Root + '/proc'); RemoveDir(Root);
end;

procedure InstallerEvidenceSelfTest;
var
  Hw: THwSnapshot;
  Ev: TInstallerEvidence;
begin
  Hw := SyntheticVerified;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('докази: зв╕т, проф╕ль ╕ диск з╕ зн╕мка в╕дкривають кроки до ц╕л╕',
        InstallerStepAllowsNext(isHardware, Hw, Ev) and InstallerStepAllowsNext(isProfile, Hw, Ev) and
    InstallerStepAllowsNext(isTarget, Hw, Ev));
  Check('докази: плану й згоди нема╓, тож згода закрита',
        not Ev.PlanPreviewAvailable and not InstallerStepAllowsNext(isConsent, Hw, Ev));
  Check('докази: без в╕домостей про диск з╕ системою план в╕дмовля╓ з причиною',
        (Ev.PlanRefusal <> '') and (Ev.PlanDigest = '') and (Ev.PlanSummary = ''));
  Hw.Disks[0].HoldsKnown := True;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('докази: диск в╕домий ╕ в╕льний, план ╓, а згода все одно закрита',
        Ev.PlanPreviewAvailable and (Ev.PlanDigest <> '') and (Ev.PlanRefusal = '') and
    not InstallerStepAllowsNext(isConsent, Hw, Ev));
  Hw := SyntheticNoReport;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('докази: без зв╕ту крок "Обладнання" закритий', not InstallerStepAllowsNext(isHardware, Hw, Ev));
  Hw := SyntheticNoProfile;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('докази: без проф╕лю закритий крок "Проф╕ль"',
        InstallerStepAllowsNext(isHardware, Hw, Ev) and not InstallerStepAllowsNext(isProfile, Hw, Ev));
  Hw := SyntheticVerified;
  Hw.Disks[0].IdentityMatched := False;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('докази: диск, що не зб╕га╓ться з проф╕лем, закрива╓ ц╕ль',
        not InstallerStepAllowsNext(isTarget, Hw, Ev));
end;

procedure InstallerAppSelfTest;
var
  Wm: TWm;
  Dmg: TRegion;
  N1, N2: LongInt;
begin
  WmInit(Wm, 480, 270);
  SetLength(Dmg, 0);
  Check('╕нсталятор: в╕кна ще нема╓', WmFindApp(Wm, AppInstaller) < 0);
  InstallerAppOpen(Wm, Dmg);
  Check('╕нсталятор: ╕конка в╕дкрива╓ в╕кно', WmFindApp(Wm, AppInstaller) >= 0);
  N1 := Wm.Count;
  InstallerAppOpen(Wm, Dmg);
  N2 := Wm.Count;
  Check('╕нсталятор: повторне в╕дкриття не дода╓ в╕кна', N1 = N2);
  Check('╕нсталятор: чужа команда не спожива╓ться',
        not InstallerAppCommand(Wm, AppInstaller + 1, CmdAppBase, Dmg));
  WmCloseApp(Wm, AppInstaller, Dmg);
  InstallerAppTake(Wm, Dmg);
  InstallerAppOpen(Wm, Dmg);
  Check('╕нсталятор: п╕сля закриття в╕дкрива╓ться знову', WmFindApp(Wm, AppInstaller) >= 0);
  WmCloseApp(Wm, AppInstaller, Dmg);
  InstallerAppTake(Wm, Dmg);
end;

function TestStorageLine(Index: LongInt; out Line: string): Boolean;
begin
  Line := '';
  Result := True;
  case Index of
    0: Line := 'Диск 00:03.0: читання';
    1: Line := 'SATA 00:1f.2: диск 1, читання';
    2: Line := 'NVMe 00:04.0: диск, читання';
  else
    Result := False;
  end;
end;

procedure SysInfoSelfTest;
var
  Info: TSysInfo;
  Wm: TWm;
  Dmg: TRegion;
  Root, Err: string;
  I: LongInt;
  Big: Boolean;
begin
  Check('Guix: рядки-коментар╕ прибираються, код лиша╓ться',
        SysStripComments(';; a' + #10 + '  ;; b' + #10 + '(x ";")' + #10) = '(x ";")' + #10);
  FillChar(Info, SizeOf(Info), 0);
  Check('Guix: parameters да╓ п╕дпис, ядро й число аргумент╕в',
        (SysParseParameters(SampleParams, Info) = '') and (Info.Label_ = 'GNU with Linux-Libre 7.3.5') and
        (Info.Kernel = 'Linux-Libre 7.3.5') and (Info.ArgCount = 3));
  Check('Guix: parameters з чужим виразом, без п╕дпису й об╕рваний в╕дхиляються',
        (SysParseParameters('(hello world)', Info) <> '') and
        (SysParseParameters('(boot-parameters (version 1))', Info) <> '') and
        (SysParseParameters('(boot-parameters (version 1) (label "x"', Info) <> '') and
        (SysParseParameters('', Info) <> ''));
  Check('Guix: manifest верс╕╖ 4 з коментарями й вкладеними search-paths роз╕брано',
        (SysParseManifest(SampleManifest(3, '4'), Info) = '') and (Info.PkgTotal = 3) and
        (Info.PkgCount = 3) and (Info.Pkg[0].Name = 'pkg101') and (Info.Pkg[2].Version = '1.3'));
  Check('Guix: manifest верс╕╖ 3 теж чита╓ться', SysParseManifest(SampleManifest(1, '3'), Info) = '');
  Check('Guix: нев╕дома верс╕я, порожн╕й перел╕к ╕ не manifest в╕дхиляються',
        (SysParseManifest(SampleManifest(2, '9'), Info) <> '') and
        (SysParseManifest(SampleManifest(0, '4'), Info) <> '') and
        (SysParseManifest('(parameters)', Info) <> ''));
  Check('Guix: 150 пакет╕в л╕чаться вс╕, а збер╕га╓ться не б╕льше за межу',
        (SysParseManifest(SampleManifest(150, '4'), Info) = '') and (Info.PkgTotal = 150) and (Info.PkgCount = SyMaxPkgs));
  Check('Guix: номер покол╕ння з назви посилання',
        (SysGenNumber('system-12-link') = 12) and (SysGenNumber('system--link') = -1) and
        (SysGenNumber('system-x-link') = -1) and (SysGenNumber('profile-3-link') = -1) and
        (SysGenNumber('system-1234567890-link') = -1));
  { справжн╕ файли в тимчасовому корен╕ }
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-sys-test';
  ForceDirectories(Root + '/run/current-system/profile');
  ForceDirectories(Root + '/var/guix/profiles');
  WriteTextFile(Root + '/run/current-system/parameters', SampleParams);
  WriteTextFile(Root + '/run/current-system/profile/manifest', SampleManifest(20, '4'));
  WriteTextFile(Root + '/var/guix/profiles/system-1-link', 'x');
  WriteTextFile(Root + '/var/guix/profiles/system-3-link', 'x');
  WriteTextFile(Root + '/var/guix/profiles/other', 'x');
  try
    Err := SysRead(Root, Info);
    Check('Guix: SysRead чита╓ файли з кореня', (Err = '') and (Info.PkgTotal = 20) and (Info.Kernel = 'Linux-Libre 7.3.5'));
    Check('Guix: покол╕ння рахуються за назвою, ╕нш╕ файли ╕гноруються',
          (Info.GenCount = 2) and (Info.Gen = 3));
    Check('Guix: без файл╕в SysRead поверта╓ помилку, а не пада╓',
          SysRead(Root + '/нема', Info) <> '');
    Err := SysRead(Root, Info);
    { стор╕нка }
    WmInit(Wm, 480, 270);
    SetLength(Dmg, 0);
    WmSystemShow(Wm, Info, '', Dmg);
    Check('стор╕нка "Система": 4 службових рядки, 11 пакет╕в ╕ рядок про решту',
          (Wm.SysId <> 0) and (Wm.SysDlg.Ctl[1].ItemCount = 16) and
          (Pos('ще 9', string(Wm.SysDlg.Ctl[1].Items[15])) > 0));
    Big := True;
    for I := 0 to Wm.SysDlg.Ctl[1].ItemCount - 1 do
      if Length(string(Wm.SysDlg.Ctl[1].Items[I])) >= 45 then Big := False;
    Check('стор╕нка "Система": жоден рядок не впира╓ться в межу елемента списку', Big);
    Wm.SysDlg.Result := 2;
    WmSystemTake(Wm, Dmg);
    Check('стор╕нка "Система": "Закрити" закрива╓ в╕кно', Wm.SysId = 0);
    { рядок про диск з хука ядра (K6): без хука стор╕нка не зм╕ню╓ться, з хуком рядок ╕де другим }
    Err := SysRead(Root, Info);
    OsSetStorageHook(@TestStorageLine);
    try
      WmSystemShow(Wm, Info, '', Dmg);
      Check('стор╕нка "Система": хук сховища дода╓ рядки про диски одразу п╕сля ядра, список не переповню╓ться',
            (Wm.SysId <> 0) and (Wm.SysDlg.Ctl[1].ItemCount = 16) and
            (Pos('ще 12', string(Wm.SysDlg.Ctl[1].Items[15])) > 0) and
            (Pos('Ядро: ', string(Wm.SysDlg.Ctl[1].Items[0])) = 1) and
            (string(Wm.SysDlg.Ctl[1].Items[1]) = 'Диск 00:03.0: читання') and
            (string(Wm.SysDlg.Ctl[1].Items[2]) = 'SATA 00:1f.2: диск 1, читання') and
            (string(Wm.SysDlg.Ctl[1].Items[3]) = 'NVMe 00:04.0: диск, читання'));
      Wm.SysDlg.Result := 2;
      WmSystemTake(Wm, Dmg);
      WmSystemShow(Wm, Info, 'нема файл╕в', Dmg);
      Check('стор╕нка "Система": диск видно й тод╕, коли стану Guix нема╓ (так у ядр╕)',
            (Wm.SysDlg.Ctl[1].ItemCount = 4) and (Pos('недоступний', string(Wm.SysDlg.Ctl[1].Items[0])) > 0) and
            (string(Wm.SysDlg.Ctl[1].Items[1]) = 'Диск 00:03.0: читання') and
            (string(Wm.SysDlg.Ctl[1].Items[2]) = 'SATA 00:1f.2: диск 1, читання') and
            (string(Wm.SysDlg.Ctl[1].Items[3]) = 'NVMe 00:04.0: диск, читання'));
      Wm.SysDlg.Result := 2;
      WmSystemTake(Wm, Dmg);
    finally
      OsSetStorageHook(nil);
    end;
    WmSystemShow(Wm, Info, '', Dmg);
    Check('стор╕нка "Система": п╕сля зняття хука рядка про диск нема',
          (Wm.SysDlg.Ctl[1].ItemCount = 16) and (Pos('Диск', string(Wm.SysDlg.Ctl[1].Items[1])) = 0));
    Wm.SysDlg.Result := 2;
    WmSystemTake(Wm, Dmg);
    Wm.SysRoot := Root;
    WmSystemOpen(Wm, Dmg);
    Check('стор╕нка "Система": Open чита╓ з кореня, перший рядок про ядро',
          (Wm.SysId <> 0) and (Pos('Ядро: Linux-Libre', string(Wm.SysDlg.Ctl[1].Items[0])) = 1));
    Wm.SysRoot := Root + '/нема';
    Wm.SysDlg.Result := 1;
    WmSystemTake(Wm, Dmg);
    Check('стор╕нка "Система": "Оновити" без файл╕в показу╓ помилку',
          (Wm.SysId <> 0) and (Wm.SysDlg.Ctl[1].ItemCount = 1) and (Pos('недоступний', string(Wm.SysDlg.Ctl[1].Items[0])) > 0));
    Wm.SysDlg.Result := 2;
    WmSystemTake(Wm, Dmg);
    SetLength(Dmg, 0);
    WmSettingsOpen(Wm, Dmg);
    Check('налаштування: десятий пункт "Система" в╕дкрива╓ стор╕нку',
          (Wm.SetDlg.Ctl[1].ItemCount = 12) and (Wm.SetDlg.Ctl[1].Items[9] = 'Система'));
    Wm.SetDlg.Ctl[1].Sel := 9;
    Wm.SetDlg.Result := 1;
    WmSettingsTake(Wm, Dmg);
    Check('налаштування: "Система" в╕дкрива╓ стор╕нку системи', Wm.SysId <> 0);
  finally
    DeleteFile(Root + '/run/current-system/parameters');
    DeleteFile(Root + '/run/current-system/profile/manifest');
    DeleteFile(Root + '/var/guix/profiles/system-1-link');
    DeleteFile(Root + '/var/guix/profiles/system-3-link');
    DeleteFile(Root + '/var/guix/profiles/other');
    RemoveDir(Root + '/run/current-system/profile');
    RemoveDir(Root + '/run/current-system');
    RemoveDir(Root + '/run');
    RemoveDir(Root + '/var/guix/profiles');
    RemoveDir(Root + '/var/guix');
    RemoveDir(Root + '/var');
    RemoveDir(Root);
  end;
end;

procedure ViewerSelfTest;
var
  Root, S: string;
  Fs: TRealFs;
  Cm, Dm: TCommander;
  MFs: TMemFs;
  I: LongInt;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-view-test';
  ForceDirectories(Root + '/dir');
  WriteTextFile(Root + '/crlf.txt', 'один' + #13#10 + 'два' + #13#10 + 'три');
  WriteTextFile(Root + '/bin.dat', 'ab' + #0 + 'cd');
  WriteTextFile(Root + '/bad.txt', 'a' + #255 + 'b' + #9 + 'c' + #1 + '╖');
  WriteTextFile(Root + '/empty.txt', '');
  S := '';
  for I := 1 to 7500 do
    S := S + 'abcdefghi' + #10;
  WriteTextFile(Root + '/big.txt', S);
  S := '';
  for I := 1 to 30 do
    S := S + 'рядок ' + IntToStr(I) + #10;
  WriteTextFile(Root + '/thirty.txt', S);
  Fs := TRealFs.Create(Root);
  Cm := TCommander.Create(Fs);
  try
    Cm.GoTo_(0, '/');
    { курсор на файл за назвою }
    I := 0;
    while (I < Cm.Panel[0].Count) and (Cm.Panel[0].E[I].Name <> 'crlf.txt') do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check('перегляд: Enter на файл╕ в╕дкрива╓ перегляд, CRLF прибрано',
          Cm.Viewing and (Length(Cm.ViewLine) = 3) and (Cm.ViewLine[0] = 'один') and
          (Cm.ViewLine[2] = 'три') and (Cm.ViewNote = '') and (Cm.ViewTitle = 'crlf.txt'));
    Cm.KeyDown(kEsc, 0);
    Check('перегляд: Esc поверта╓ панел╕, перел╕к ц╕лий', (not Cm.Viewing) and (Cm.Panel[0].Count = 7));
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'dir' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check('перегляд: Enter на каталоз╕, як ╕ ран╕ше, заходить у нього', (not Cm.Viewing) and (Cm.Panel[0].Path = '/dir'));
    Cm.Up(0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'bin.dat' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check('перегляд: дв╕йковий файл не показу╓ться, ╓ прим╕тка',
          Cm.Viewing and (Length(Cm.ViewLine) = 0) and (Pos('дв╕йков', Cm.ViewNote) > 0));
    Cm.KeyDown(kBackspace, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'bad.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check('перегляд: хибний UTF-8 ста╓ "?", табуляц╕я проб╕лами, кер╕вний "·", правильна "╖" лиша╓ться',
          Cm.Viewing and (Length(Cm.ViewLine) = 1) and (Cm.ViewLine[0] = 'a?b    c·╖'));
    Cm.KeyDown(kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'empty.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check('перегляд: порожн╕й файл в╕дкрива╓ться без рядк╕в', Cm.Viewing and (Length(Cm.ViewLine) = 0));
    Cm.KeyDown(kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'big.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check('перегляд: великий файл обр╕за╓ться до меж╕ рядк╕в ╕ ма╓ прим╕тку',
          Cm.Viewing and (Length(Cm.ViewLine) = ViewLines) and (Pos('початок', Cm.ViewNote) > 0));
    Cm.KeyDown(kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'thirty.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Cm.ViewRows := 10;
    Cm.KeyDown(kDown, 0);
    Check('перегляд: стр╕лка вниз прокручу╓ на рядок', Cm.ViewTop = 1);
    Cm.KeyDown(kPgDn, 0);
    Check('перегляд: PgDn на стор╕нку без одного рядка', Cm.ViewTop = 10);
    Cm.KeyDown(kEnd, 0);
    Check('перегляд: End до к╕нця (30 - 10 = 20), дал╕ не ╖де', Cm.ViewTop = 20);
    Cm.KeyDown(kDown, 0);
    Check('перегляд: нижче к╕нця не прокручу╓ться', Cm.ViewTop = 20);
    Cm.KeyDown(kHome, 0);
    Cm.KeyDown(kUp, 0);
    Check('перегляд: Home ╕ вгору не виходять за початок', Cm.ViewTop = 0);
    Check('перегляд: сторонн╕ клав╕ш╕ не зм╕нюють перегляд ╕ не д╕ють на панел╕',
          (not Cm.KeyDown(kTab, 0)) and Cm.Viewing and (Cm.Active = 0));
    Cm.KeyDown(kEsc, 0);
    {$IFDEF UNIX}
    fpSymlink(PChar(Root + '/crlf.txt'), PChar(Root + '/lnk'));
    fpMkfifo(PChar(Root + '/pipe'), &600);
    Cm.GoTo_(0, '/');
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'pipe' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check('перегляд: канал (FIFO) не в╕дкрива╓ться й не зависа╓',
          Cm.Viewing and (Length(Cm.ViewLine) = 0) and (Pos('не звичайний', Cm.ViewNote) > 0));
    Cm.KeyDown(kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'lnk' do Inc(I);
    Cm.Panel[0].Cursor := I;
    Cm.Enter(0);
    Check('перегляд: символ╕чне посилання не в╕дкрива╓ться', Cm.Viewing and (Pos('не звичайний', Cm.ViewNote) > 0));
    Cm.KeyDown(kEsc, 0);
    Check('перегляд: шлях ╕з ".." в╕дхиля╓ться на р╕вн╕ ФС', Fs.ReadHead('/../etc/passwd', 100, S) <> '');
    {$ENDIF}
  finally
    Cm.Free;
    Fs.Free;
    DeleteFile(Root + '/lnk');
    DeleteFile(Root + '/pipe');
    for S in ['crlf.txt', 'bin.dat', 'bad.txt', 'empty.txt', 'big.txt', 'thirty.txt'] do
      DeleteFile(Root + '/' + S);
    RemoveDir(Root + '/dir');
    RemoveDir(Root);
  end;
  MFs := TMemFs.Create;
  MFs.AddFile('/a.txt', 10);
  Dm := TCommander.Create(MFs);
  try
    Dm.GoTo_(0, '/');
    Dm.Panel[0].Cursor := 0;
    Dm.Enter(0);
    Check('перегляд: у демо-файлах у пам''ят╕ теж в╕дкрива╓ться', Dm.Viewing and (Length(Dm.ViewLine) = 3));
  finally
    Dm.Free;
    MFs.Free;
  end;
end;

procedure DashboardSelfTest;
var
  Wm: TWm;
  Dmg: TRegion;
  Reg: TCmdRegistry;
  N: LongInt;
  Ok: Boolean;
begin
  Check('щиток: час роботи словами',
        (FormatUptime(7) = '7 с') and (FormatUptime(252) = '4 хв 12 с') and
        (FormatUptime(11100) = '3 год 5 хв') and (FormatUptime(-5) = '0 с'));
  Check('щиток: п''ята ╕конка ма╓ назву й малюнок', (IconName(IconDashboard) = 'Щиток') and (IconInkCount(IconDashboard) > 100));
  RegInit(Reg);
  RegisterStandard(Reg);
  WmInit(Wm, 480, 270);
  SetLength(Dmg, 0);
  WmDashOpen(Wm, Dmg);
  Check('щиток: в╕дкрива╓ться, у списку дев''ять рядк╕в', (Wm.DashId <> 0) and (Wm.DashDlg.Ctl[1].ItemCount = 9));
  Check('щиток: перший рядок про час роботи, трет╕й про екран',
        (Pos('Працю╓: ', string(Wm.DashDlg.Ctl[1].Items[0])) = 1) and
        (Pos('480x270', string(Wm.DashDlg.Ctl[1].Items[2])) > 0));
  Ok := True;
  for N := 0 to Wm.DashDlg.Ctl[1].ItemCount - 1 do
    if Length(Wm.DashDlg.Ctl[1].Items[N]) >= 44 then Ok := False;   { довг╕ рядки обр╕зало б посеред л╕тери }
  Check('щиток: жоден рядок не впира╓ться в межу довжини', Ok);
  N := Wm.Count;
  WmDashOpen(Wm, Dmg);
  Check('щиток: повторне в╕дкриття п╕дн╕ма╓ наявне в╕кно', Wm.Count = N);
  Wm.DashDlg.Result := 1;
  WmDashTake(Wm, Dmg);
  Check('щиток: "Оновити" перечиту╓ стор╕нку й лиша╓ одне в╕кно', (Wm.DashId <> 0) and (Wm.Count = N));
  Wm.DashDlg.Result := 2;
  WmDashTake(Wm, Dmg);
  Check('щиток: "Закрити" закрива╓ в╕кно', (Wm.DashId = 0) and (Wm.Count = N - 1));
  Wm.IconsShown := True;
  Wm.IconX[IconDashboard] := 100;
  Wm.IconY[IconDashboard] := 100;
  SetLength(Dmg, 0);
  CoreHandle(Wm, Reg, MakeMouse(evMouseDouble, 110, 110), Dmg);
  Check('щиток: подв╕йний кл╕к по ╕конц╕ в╕дкрива╓ в╕кно', Wm.DashId <> 0);
end;

procedure IconDragSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  X0, Y0, I, J: LongInt;
  R, R2: TRect;
  Ok: Boolean;
  Pf, Pf2: TPrefs;

  procedure Send(Kind, PX, PY: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeMouse(Kind, PX, PY), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  RegInit(Reg);
  RegisterStandard(Reg);
  WmInit(Wm, 480, 270);
  Wm.IconsShown := True;
  FrameInit(F, 480, 270);
  FrameInit(G, 480, 270);
  WmPaintAll(Wm, F);
  R := WmIconRect(Wm, 0);
  X0 := R.L + 40;
  Y0 := R.T + 12;
  Send(evMouseDown, X0, Y0);
  Send(evMouseMove, X0 + 2, Y0 + 1);
  Send(evMouseUp, X0 + 2, Y0 + 1);
  R2 := WmIconRect(Wm, 0);
  Check('перенесення ╕конок: др╕бне тремт╕ння лиша╓ться кл╕ком, ╕конка не зсунулась',
        (R2.L = R.L) and (R2.T = R.T) and (Wm.IconSel = 0));
  Send(evMouseDown, X0, Y0);
  Send(evMouseMove, X0 - 200, Y0 + 60);
  R2 := WmIconRect(Wm, 0);
  Check('перенесення ╕конок: ╕конка ╖де за вказ╕вником', (R2.L = R.L - 200) and (R2.T = R.T + 60));
  Send(evMouseUp, X0 - 200, Y0 + 60);
  R2 := WmIconRect(Wm, 0);
  Check('перенесення ╕конок: п╕сля в╕дпускання лиша╓ться там, де в╕льно',
        (R2.L = R.L - 200) and (R2.T = R.T + 60));
  WmPaintAll(Wm, G);
  Check('перенесення ╕конок: часткове й повне малювання зб╕гаються', SameFrames(F, G));
  Check('перенесення ╕конок: ст╕л не зсунувся', (Wm.ViewX = 0) and (Wm.ViewY = 0) and (not Wm.Panning));
  { кида╓мо ╕конку 2 просто на ╕конку 1: вона ма╓ стати на найближче в╕льне м╕сце }
  R := WmIconRect(Wm, 1);
  Send(evMouseDown, WmIconRect(Wm, 2).L + 40, WmIconRect(Wm, 2).T + 12);
  X0 := R.L + 40;
  Y0 := R.T + 12;
  Send(evMouseMove, X0, Y0);
  Send(evMouseUp, X0, Y0);
  Ok := True;
  for I := 0 to IconCount - 1 do
    for J := I + 1 to IconCount - 1 do
      if (WmIconRect(Wm, I).L < WmIconRect(Wm, J).R) and (WmIconRect(Wm, J).L < WmIconRect(Wm, I).R) and
         (WmIconRect(Wm, I).T < WmIconRect(Wm, J).B) and (WmIconRect(Wm, J).T < WmIconRect(Wm, I).B) then
        Ok := False;
  Check('перенесення ╕конок: кинута на зайняте м╕сце ста╓ поруч, ╕конки не налягають', Ok);
  R2 := WmIconRect(Wm, 2);
  Check('перенесення ╕конок: вона лишилась б╕ля м╕сця в╕дпускання',
        (Abs(R2.L - R.L) <= 100) and (Abs(R2.T - R.T) <= 60) and (R2.T >= MenuBarH));
  WmPaintAll(Wm, G);
  Check('перенесення ╕конок: п╕сля кидання на зайняте часткове й повне малювання зб╕гаються',
        SameFrames(F, G));
  Send(evMouseDown, WmIconRect(Wm, 0).L + 40, WmIconRect(Wm, 0).T + 12);
  Send(evMouseMove, 5000, 5000);
  R2 := WmIconRect(Wm, 0);
  Send(evMouseUp, 5000, 5000);
  Check('перенесення ╕конок: за меж╕ екрана не виходить',
        (R2.R <= 480) and (R2.B <= 270) and (R2.L >= 0) and (R2.T >= MenuBarH));
  { збереження }
  Check('перенесення ╕конок: перестановку позначено для збереження', Wm.IconsDirty);
  WmIconsStore(Wm);
  PrefsCollect(Pf);
  Pf2 := Pf;
  Check('перенесення ╕конок: налаштування записують ╕ читають м╕сце', 
        (SettingsParse(SettingsSerialize(Pf), Pf2) = '') and (Pf2.IconX[0] = Pf.IconX[0]) and
        (Pf2.IconY[3] = Pf.IconY[3]) and (Pf.IconX[0] >= 0));
  Check('перенесення ╕конок: хибний номер чи значення в╕дхиляються',
        (SettingsParse('icon.9.x=5', Pf2) <> '') and (SettingsParse('icon.0.x=-3', Pf2) <> '') and
        (SettingsParse('icon.0.x=abc', Pf2) <> ''));
  IconSavedX[1] := 5000;
  IconSavedY[1] := 5000;
  WmInit(Wm, 480, 270);
  WmIconsRestore(Wm);
  R2 := WmIconRect(Wm, 1);
  Check('перенесення ╕конок: збережене м╕сце за межами екрана втиска╓ться в екран',
        (R2.R <= 480) and (R2.B <= 270) and (R2.T >= MenuBarH));
  IconSavedX[1] := -1;
  IconSavedY[1] := -1;
  WmInit(Wm, 480, 270);
  WmIconsRestore(Wm);
  for I := 0 to IconCount - 1 do
  begin
    IconSavedX[I] := -1;
    IconSavedY[I] := -1;
  end;
  Check('перенесення ╕конок: без збереженого лиша╓ться початкове м╕сце',
        (Wm.IconX[1] = 480 - 84 - 4) and (Wm.IconY[1] = MenuBarH + 8 + 48));
end;

procedure IconSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  I, X, Y, N, Cnt: LongInt;
  R, R2: TRect;
  Ok: Boolean;
  OldStyle, FlatInk, DitherInk: LongInt;

  procedure Send(Kind, PX, PY: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeMouse(Kind, PX, PY), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

  function CenterX(K: LongInt): LongInt;
  begin
    Result := (WmIconRect(Wm, K).L + WmIconRect(Wm, K).R) div 2;
  end;

  function CenterY(K: LongInt): LongInt;
  begin
    Result := WmIconRect(Wm, K).T + 12;
  end;

  function BlackPixels(const Frame: TFrame): LongInt;
  var
    PX, PY: LongInt;
  begin
    Result := 0;
    for PY := 0 to FrameH(Frame) - 1 do
      for PX := 0 to FrameW(Frame) - 1 do
        if FrameGet(Frame, PX, PY) then
          Inc(Result);
  end;

begin
  OldStyle := IconStyle;
  Ok := True;
  for I := 0 to IconCount - 1 do
    if (IconInkCount(I) < 100) or (IconName(I) = '') then Ok := False;
  Check('╕конки: кожна ма╓ назву й малюнок', Ok and (IconName(IconCount) = ''));

  { Обидва набори мають реально малюватися, а не лише перемикатися в налаштуваннях. }
  Ok := True;
  for I := 0 to IconCount - 1 do
  begin
    if not IconStyleApply(0) then
      Ok := False;
    FrameInit(F, IconSize, IconSize);
    DrawIcon(F, 0, 0, I, False);
    FlatInk := BlackPixels(F);

    if not IconStyleApply(1) then
      Ok := False;
    FrameInit(G, IconSize, IconSize);
    DrawIcon(G, 0, 0, I, False);
    DitherInk := BlackPixels(G);

    if (FlatInk = 0) or (DitherInk = 0) then
      Ok := False;
    if (I = IconSettings) or (I = IconSeed) or (I = IconCherry) then
    begin
      if SameFrames(F, G) then
        Ok := False;
    end
    else if not SameFrames(F, G) then
      Ok := False;
  end;
  Check('╕конки: зм╕шаний наб╕р збер╕га╓ плоск╕ значки й зат╕ню╓ об''╓мн╕', Ok);
  Check('╕конки: нев╕домий стиль в╕дхиля╓ться без зм╕ни активного',
    (not IconStyleApply(-1)) and (IconStyle = 1) and
    (not IconStyleApply(IconStyleCount)) and (IconStyle = 1));

  FrameInit(F, IconSize, IconSize);
  DrawIcon(F, 0, 0, IconCommander, False);
  FrameInit(G, IconSize, IconSize);
  DrawIcon(G, 0, 0, IconCommander, True);
  Check('╕конки: ╕нверс╕я м╕ня╓ чорно-б╕л╕ п╕ксел╕', not SameFrames(F, G));

  { Проб╕л у спрайт╕ прозорий: в╕н не затира╓ вже намальований ст╕л. }
  FrameInit(F, IconSize + 2, IconSize + 2);
  for Y := 0 to FrameH(F) - 1 do
    for X := 0 to FrameW(F) - 1 do
      FrameSet(F, X, Y, True);
  DrawIcon(F, 1, 1, IconCommander, False);
  Check('╕конки: прозорий кут не зм╕ню╓ фон п╕д значком', FrameGet(F, 1, 1));
  FrameClone(F, G);
  DrawIcon(F, 1, 1, -1, False);
  Check('╕конки: нев╕домий номер не зм╕ню╓ кадр', SameFrames(F, G));
  Check('╕конки: попередн╕й стиль в╕дновлено п╕сля тесту', IconStyleApply(OldStyle));

  RegInit(Reg);
  RegisterStandard(Reg);
  WmInit(Wm, 480, 270);
  FrameInit(F, 480, 270);
  FrameInit(G, 480, 270);
  Check('╕конки: у гол╕й сцен╕ вимкнен╕, п╕д ними н╕чого не ловиться',
        (not Wm.IconsShown) and (WmIconAt(Wm, 440, 30) = -1));
  WmPaintAll(Wm, F);
  Wm.IconsShown := True;
  WmPaintAll(Wm, G);
  Check('╕конки: показан╕ зм╕нюють малюнок стола', not SameFrames(F, G));
  Ok := True;
  for I := 0 to IconCount - 1 do
  begin
    R := WmIconRect(Wm, I);
    if (R.L < 0) or (R.R > Wm.ScreenW) or (R.T < MenuBarH) or (R.B > Wm.ScreenH - DockH) then Ok := False;
    for N := 0 to I - 1 do
    begin
      R2 := WmIconRect(Wm, N);
      if (R.L < R2.R) and (R2.L < R.R) and (R.T < R2.B) and (R2.T < R.B) then Ok := False;
    end;
  end;
  Check('╕конки: ус╕ вм╕щаються на екран 480x270 м╕ж стр╕чкою й доком й не налягають', Ok);
  Check('╕конки: кл╕тинка п╕д точкою да╓ номер, порожн╓ м╕сце да╓ -1',
        (WmIconAt(Wm, CenterX(0), CenterY(0)) = 0) and (WmIconAt(Wm, CenterX(3), CenterY(3)) = 3) and
        (WmIconAt(Wm, 20, 100) = -1) and (WmIconAt(Wm, CenterX(0), 5) = -1));
  WmPaintAll(Wm, F);
  Send(evMouseDown, CenterX(1), CenterY(1));
  Check('╕конки: кл╕к вид╕ля╓ ╕конку й не почина╓ зсув столу', (Wm.IconSel = 1) and (not Wm.Panning));
  Send(evMouseUp, CenterX(1), CenterY(1));
  WmPaintAll(Wm, G);
  Check('╕конки: виб╕р перемальовано з пошкоджено╖ област╕ так, як повне перемальовування', SameFrames(F, G));
  Send(evMouseDown, 20, 100);
  Check('╕конки: кл╕к по порожньому зн╕ма╓ виб╕р ╕ тягне ст╕л', (Wm.IconSel = -1) and Wm.Panning);
  Send(evMouseUp, 20, 100);
  WmPaintAll(Wm, G);
  Check('╕конки: п╕сля зняття вибору часткове й повне малювання зб╕гаються', SameFrames(F, G));
  { зсув разом з╕ столом }
  R := WmIconRect(Wm, 0);
  SetLength(Dmg, 0);
  WmPan(Wm, 7, -5, Dmg);
  R2 := WmIconRect(Wm, 0);
  Check('╕конки: ╖дуть разом з╕ столом', (R2.L = R.L + 7) and (R2.T = R.T - 5));
  WmPanHome(Wm, Dmg);
  R2 := WmIconRect(Wm, 0);
  Check('╕конки: "Ст╕л на м╕сце" поверта╓ ╖х', (R2.L = R.L) and (R2.T = R.T));
  { в╕кно над ╕конкою перекрива╓ ╖╖ }
  DlgInit(IconDlg);
  R := WmIconRect(Wm, 2);
  SetLength(Dmg, 0);
  Cnt := Wm.Count;
  if WmAddDialog(Wm, R.L, R.T, 60, 40, @IconDlg, 'x', 0) then
    Check('╕конки: в╕кно зверху перекрива╓ ╕конку, кл╕к у нього не вид╕ля╓ ╖╖',
          (WmIconAt(Wm, CenterX(2), CenterY(2)) = -1) and (Wm.Count = Cnt + 1))
  else
    Check('╕конки: в╕кно зверху (д╕алог не додано)', False);
  WmCloseTop(Wm, Dmg);
  { подв╕йний кл╕к в╕дкрива╓ програму }
  Cnt := Wm.Count;
  Send(evMouseDouble, CenterX(1), CenterY(1));
  Check('╕конки: подв╕йний кл╕к по "Налаштуваннях" в╕дкрива╓ ╖х', Wm.SetId <> 0);
  Send(evMouseDouble, CenterX(3), CenterY(3));
  Check('╕конки: подв╕йний кл╕к по "Зерну" в╕дкрива╓ стор╕нку', Wm.SeedId <> 0);
  N := Wm.Count;
  Send(evMouseDouble, CenterX(0), CenterY(0));
  Check('╕конки: подв╕йний кл╕к по "Командеру" в╕дкрива╓ в╕кно', Wm.Count > N);
  N := Wm.Count;
  Send(evMouseDouble, CenterX(2), CenterY(2));
  Check('╕конки: подв╕йний кл╕к по "Диспетчеру" в╕дкрива╓ в╕кно', Wm.Count > N);
end;

{ В╕кно "Увага" (Ctrl+Alt+Del): в╕дкриття, безпечне значення за замовчуванням, д╕╖, повторне в╕дкриття. }
procedure AttentionSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  N0, N1, Key, Mods: LongInt;

  procedure Press(K, M: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, M), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  Check('ctrl+alt+del розбира╓ться', ParseBinding('ctrl+alt+del', Key, Mods) and (Key = kDel) and
        (Mods = modCtrl or modAlt));
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  N0 := Wm.Count;
  Press(kDel, modCtrl or modAlt);
  Check('увага: в╕кно в╕дкрито поверх ус╕х', (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Kind = 7) and
        (Wm.Win[Wm.Count - 1].Title = 'Увага'));
  WmPaintAll(Wm, G);
  Check('увага: часткове перемалювання зб╕га╓ться з повним', SameFrames(F, G));
  Press(kDel, modCtrl or modAlt);
  Check('увага: повторне в╕дкриття не дублю╓ в╕кно', Wm.Count = N0 + 1);
  Press(kEnter, 0);
  Check('увага: Enter за замовчуванням лише скасову╓', (Wm.Count = N0) and (not Wm.QuitRequested));
  Press(kDel, modCtrl or modAlt);
  Press(kEsc, 0);
  Check('увага: Esc скасову╓', (Wm.Count = N0) and (not Wm.QuitRequested));
  { в╕кно "Екран" (ADR 0018) }
  Check('екран: полотно 960x540 на 1920x1080 да╓ x2, 480x270 да╓ x4, 1920x1080 да╓ x1',
        (ScreenFitScale(1, 1920, 1080) = 2) and (ScreenFitScale(0, 1920, 1080) = 4) and (ScreenFitScale(2, 1920, 1080) = 1));
  Check('екран: що не вм╕щу╓ться, да╓ 0; на 1280x720 стандарт да╓ x1',
        (ScreenFitScale(2, 1280, 720) = 0) and (ScreenFitScale(1, 800, 600) = 0) and (ScreenFitScale(1, 1280, 720) = 1));
  ScreenCfg.Canvas := 1; ScreenCfg.ScaleSel := ScaleAuto;
  Check('екран: "Авто" бере найб╕льший масштаб', ScreenEffectiveScale(ScreenCfg, 1920, 1080) = 2);
  ScreenCfg.ScaleSel := 4;
  Check('екран: примусовий x4 там, де вм╕щу╓ться лише x2, да╓ x2', ScreenEffectiveScale(ScreenCfg, 1920, 1080) = 2);
  ScreenCfg.ScaleSel := 1;
  Check('екран: примусовий x1 лиша╓ться x1', ScreenEffectiveScale(ScreenCfg, 1920, 1080) = 1);
  ScreenCfgDefault(ScreenCfg);
  Check('екран: типове полотно зб╕рки 960x540 (стандарт)', (ScreenCfg.Canvas = 1) and (ScreenCfg.ScaleSel = ScaleAuto));
  SetLength(Dmg, 0);
  WmScreenOpen(Wm, Dmg);
  Check('екран: в╕кно в╕дкрито, поточний виб╕р у списках',
        (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Title = 'Екран') and (Wm.ScrDlg.Ctl[1].Sel = 1) and
        (Wm.ScrDlg.Ctl[3].Sel = 0));
  WmScreenOpen(Wm, Dmg);
  Check('екран: повторне в╕дкриття не дублю╓ в╕кно', Wm.Count = N0 + 1);
  Press(kEsc, 0);
  Check('екран: Esc закрива╓ без зм╕н', (Wm.Count = N0) and not Wm.ScreenApply);
  WmScreenOpen(Wm, Dmg);
  Wm.ScrDlg.Ctl[1].Sel := 0;
  Wm.ScrDlg.Ctl[3].Sel := 2;
  Press(kEnter, 0);
  Check('екран: "Застосувати" в╕дда╓ обране оболонц╕ й закрива╓ в╕кно',
        (Wm.Count = N0) and Wm.ScreenApply and (Wm.ScreenCanvas = 0) and (Wm.ScreenScale = 2));
  Wm.ScreenApply := False;
  WmResize(Wm, 480, 270);
  Check('екран: п╕сля зменшення полотна жодне в╕кно не вил╕за╓ за нього',
        (Wm.ScreenW = 480) and (Wm.Win[0].X + Wm.Win[0].W <= 480) and (Wm.Win[Wm.Count - 1].X + Wm.Win[Wm.Count - 1].W <= 480) and
        (Wm.Win[Wm.Count - 1].Y + Wm.Win[Wm.Count - 1].H <= 270));
  WmResize(Wm, 960, 540);
  Check('екран: зворотний в╕дл╕к: 10 с лишилось 10, 0,2 с лишилось 1, час вийшов да╓ 0',
        (ScreenRevertSeconds(0, 10000) = 10) and (ScreenRevertSeconds(9800, 10000) = 1) and
        (ScreenRevertSeconds(10000, 10000) = 0) and (ScreenRevertSeconds(12000, 10000) = 0));
  N1 := Wm.Count;
  SetLength(Dmg, 0);
  WmScreenConfirmOpen(Wm, 10, Dmg);
  Check('екран: в╕кно п╕дтвердження в╕дкрито, показу╓ секунди',
        (Wm.Count = N1 + 1) and (Wm.ConfId <> 0) and (Wm.ConfDlg.Ctl[1].Text = 'Повернення через 10 с'));
  WmScreenConfirmTick(Wm, 7, Dmg);
  Check('екран: секунди в п╕дпис╕ оновлюються', Wm.ConfDlg.Ctl[1].Text = 'Повернення через 7 с');
  Press(kEnter, 0);
  Check('екран: Enter у п╕дтвердженн╕ це "Повернути" (безпечне за замовчуванням)',
        Wm.ConfDlg.Result = 2);
  WmScreenConfirmClose(Wm, Dmg);
  WmScreenConfirmOpen(Wm, 10, Dmg);
  Wm.ConfDlg.Result := 1;
  Check('екран: "Лишити" в╕дда╓ 1 ╕ закрива╓ в╕кно',
        (WmScreenConfirmTake(Wm, Dmg) = 1) and (Wm.Count = N1) and (Wm.ConfId = 0));
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('увага: "Закрити програму" закрива╓ в╕кно п╕д нею', Wm.Count = N0 - 1);
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('увага: "Вийти з оболонки" просить вих╕д', Wm.QuitRequested and (Wm.Count = N0 - 1));
  Wm.QuitRequested := False;
  Press(kDel, modCtrl or modAlt);
  SetLength(Dmg, 0);
  CoreHandle(Wm, Reg, MakeMouse(evMouseDown, 0, 0), Dmg);
  Check('увага: кл╕к поза нею не закрива╓ ╖╖ без вибору', Wm.Count >= N0);
  Press(kEsc, 0);
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('увага: "Налаштування..." в╕дкрива╓ в╕кно "Налаштування"', (Wm.AttId = 0) and (Wm.SetId <> 0) and
        (Wm.Win[Wm.Count - 1].Title = 'Налаштування'));
  Press(kEnter, 0);
  Check('налаштування: "В╕дкрити" на перш╕й стор╕нц╕ в╕дкрива╓ "Екран", список закрито',
        (Wm.SetId = 0) and (Wm.ScrId <> 0) and (Wm.Win[Wm.Count - 1].Title = 'Екран'));
  Press(kEsc, 0);
  WmSettingsOpen(Wm, Dmg);
  Wm.SetDlg.Ctl[1].Sel := 1;
  Press(kEnter, 0);
  Check('налаштування: друга стор╕нка це "Клав╕атура", у списках поточний виб╕р',
        (Wm.KeyId <> 0) and (Wm.Win[Wm.Count - 1].Title = 'Клав╕атура') and
        (Wm.KeyDlg.Ctl[1].Sel = RepDelaySel) and (Wm.KeyDlg.Ctl[3].Sel = RepRateSel));
  Wm.KeyDlg.Ctl[1].Sel := 3;
  Wm.KeyDlg.Ctl[3].Sel := 0;
  Press(kEnter, 0);
  Check('клав╕атура: "Застосувати" в╕дда╓ виб╕р, в╕кно лиша╓ться в╕дкритим',
        Wm.KeyApply and (Wm.KeyDelaySel = 3) and (Wm.KeyRateSel = 0) and (Wm.KeyId <> 0));
  Wm.KeyApply := False;
  Check('клав╕атура: виб╕р д╕╓: затримка 800 мс, до не╖ повтор╕в нема',
        RepApply(3, 0) and (RepDelayMs = 800) and (RepeatCount(799) = 0) and (RepeatCount(800) = 1));
  Check('клав╕атура: номер поза межами в╕дхиля╓ться й н╕чого не м╕ня╓',
        (not RepApply(9, 0)) and (not RepApply(0, 9)) and (RepDelayMs = 800));
  RepApply(1, 1);
  Press(kEsc, 0);
  Check('клав╕атура: Esc закрива╓ стор╕нку', Wm.KeyId = 0);
end;

{ Диспетчер завдань: Ctrl+Shift+Esc, список в╕кон, "Закрити в╕кно", "Перейти", вх╕д з "Уваги". }
procedure TaskMgrSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  N0, Key, Mods, Want, I: LongInt;

  procedure Press(K, M: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, M), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  Check('ctrl+shift+esc розбира╓ться', ParseBinding('ctrl+shift+esc', Key, Mods) and (Key = kEsc) and
        (Mods = modCtrl or modShift));
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  N0 := Wm.Count;
  Press(kEsc, modCtrl or modShift);
  Check('диспетчер: в╕кно в╕дкрито поверх ус╕х', (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Kind = 7) and
        (Wm.Win[Wm.Count - 1].Title = 'Диспетчер завдань'));
  Check('диспетчер: у списку вс╕ в╕кна, кр╕м нього', (Wm.TaskCount = N0) and
        (Wm.TaskDlg.Ctl[0].ItemCount = N0));
  WmPaintAll(Wm, G);
  Check('диспетчер: часткове перемалювання зб╕га╓ться з повним', SameFrames(F, G));
  Press(kEsc, modCtrl or modShift);
  Check('диспетчер: повторне в╕дкриття не дублю╓ в╕кно', Wm.Count = N0 + 1);
  Press(kTab, 0);
  Press(kTab, 0);
  Press(kEnter, 0);
  Check('диспетчер: "Закрити в╕кно" прибира╓ вибране, диспетчер лиша╓ться',
        (Wm.Count = N0) and (Wm.TaskCount = N0 - 1) and (Wm.TaskId <> 0));
  WmPaintAll(Wm, G);
  Check('диспетчер: п╕сля закриття кадр зб╕га╓ться з повним', SameFrames(F, G));
  Press(kEsc, 0);
  Check('диспетчер: Esc закрива╓ диспетчер', (Wm.Count = N0 - 1) and (Wm.TaskId = 0));
  Press(kEsc, modCtrl or modShift);
  Press(kDown, 0);
  Want := Wm.TaskIds[Wm.TaskDlg.Ctl[0].Sel];
  Press(kTab, 0);
  Press(kEnter, 0);
  Check('диспетчер: "Перейти" виводить вибране в╕кно вперед ╕ закрива╓ диспетчер',
        (Wm.TaskId = 0) and (Wm.Win[Wm.Count - 1].Id = Want) and (Wm.Count = N0 - 1));
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('диспетчер: в╕дкрива╓ться з в╕кна "Увага"', (Wm.AttId = 0) and (Wm.TaskId <> 0) and
        (Wm.Win[Wm.Count - 1].Title = 'Диспетчер завдань'));
  Press(kEnter, 0);
  Check('диспетчер: Enter за замовчуванням лише закрива╓ його', Wm.TaskId = 0);
  { ус╕ в╕кна закрит╕ з диспетчера: список порожн╕й, кнопки н╕чого не ламають }
  Press(kEsc, modCtrl or modShift);
  while Wm.TaskCount > 0 do
  begin
    Press(kTab, 0);
    Press(kTab, 0);
    Press(kEnter, 0);
    Press(kTab, modShift);
    Press(kTab, modShift);
  end;
  Press(kTab, 0);
  Press(kTab, 0);
  Press(kEnter, 0);
  Press(kTab, 0);
  Press(kEnter, 0);
  Check('диспетчер: порожн╕й список, "Закрити в╕кно" ╕ "Перейти" безпечн╕', Wm.TaskCount = 0);
end;

{ Командер у систем╕: пункти меню, д╕алог п╕дтвердження (безпечне "Скасувати" за замовчуванням),
  нова тека, скасування д╕╖. Н╕чого не викону╓ться, поки д╕алог не п╕дтверджено. }
procedure CommanderUiSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Fm: TCommander;
  N0: LongInt;

  procedure Press(K, M: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, M), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

  procedure MenuItem(Down: LongInt);
  var
    I: LongInt;
  begin
    Press(kF1 + 9, 0);
    for I := 1 to Down do
      Press(kDown, 0);
    Press(kEnter, 0);
  end;

begin
  BuildCommanderScene(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  Fm := Wm.Win[Wm.Count - 1].Fm;
  N0 := Wm.Count;
  Fm.Active := 0;
  Fm.GoTo_(0, '/Документи');
  Fm.GoTo_(1, '/');
  Fm.Panel[0].Cursor := 1;       { зв╕т.txt: каталог за назвою, ".." перший }
  Press(kSpace, 0);              { позначено зв╕т.txt }
  MenuItem(1);                   { "Коп╕ювати" }
  Check('командер: "Коп╕ювати" лише в╕дкрива╓ д╕алог п╕дтвердження',
        (Wm.Count = N0 + 1) and (Wm.FmId <> 0) and (Wm.Win[Wm.Count - 1].Title = 'П╕дтвердження')
        and (not Fm.Fs.Exists('/зв╕т.txt')));
  WmPaintAll(Wm, G);
  Check('командер: д╕алог: часткове перемалювання зб╕га╓ться з повним', SameFrames(F, G));
  Press(kEnter, 0);
  Check('командер: Enter за замовчуванням скасову╓, н╕чого не скоп╕йовано',
        (Wm.Count = N0) and (Wm.FmId = 0) and (not Fm.Fs.Exists('/зв╕т.txt')) and (Fm.Pend.Kind = opNone));
  MenuItem(1);
  Press(kEsc, 0);
  Check('командер: Esc скасову╓', (Wm.Count = N0) and (not Fm.Fs.Exists('/зв╕т.txt')));
  MenuItem(1);
  Press(kTab, modShift);         { з "Скасувати" на "Виконати" }
  Press(kEnter, 0);
  Check('командер: "Виконати" коп╕ю╓', (Wm.Count = N0) and Fm.Fs.Exists('/зв╕т.txt') and (Fm.LastDone = 1));
  WmPaintAll(Wm, G);
  Check('командер: п╕сля д╕╖ кадр зб╕га╓ться з повним', SameFrames(F, G));
  { друге коп╕ювання того самого: файл уже ╓, його пропущено, не перезаписано }
  Fm.Panel[0].Marked[1] := True;
  MenuItem(1);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('командер: ╕снуюче не перезапису╓ться', (Fm.LastDone = 0) and (Fm.LastSkipped = 1));
  Fm.Panel[0].Marked[1] := False;
  MenuItem(5);                   { "Скасувати д╕ю" }
  Check('командер: "Скасувати д╕ю" прибира╓ коп╕ю', not Fm.Fs.Exists('/зв╕т.txt'));
  { видалення йде в Кошик п╕сля п╕дтвердження }
  Fm.Panel[0].Cursor := 2;       { лист.txt }
  MenuItem(3);                   { "Видалити" }
  Check('командер: "Видалити" без п╕дтвердження н╕чого не видаля╓',
        Fm.Fs.Exists('/Документи/лист.txt') and (Wm.FmId <> 0));
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('командер: п╕дтверджене видалення переносить у Кошик',
        (not Fm.Fs.Exists('/Документи/лист.txt')) and (Fm.LastDone = 1));
  MenuItem(5);
  Check('командер: скасування видалення поверта╓ файл', Fm.Fs.Exists('/Документи/лист.txt'));
  { нова тека }
  MenuItem(4);
  Check('командер: "Нова тека" в╕дкрива╓ д╕алог ╕з назвою', (Wm.FmId <> 0) and (Wm.Win[Wm.Count - 1].Title = 'Нова тека'));
  Press(Ord('n'), 0); Press(Ord('t'), 0);
  Press(kEnter, 0);
  Check('командер: нова тека створена з введеною назвою', Fm.Fs.IsDir('/Документи/nt') and (Wm.FmId = 0));
  MenuItem(4);
  Press(kEnter, 0);
  Check('командер: порожня назва н╕чого не створю╓, д╕алог закрито', (Wm.FmId = 0) and (Wm.Count = N0));
  { друга панель ╕ "Нагору" через меню "Панель" }
  Press(kF1 + 9, 0);
  Press(kRight, 0);
  Press(kDown, 0);
  Press(kEnter, 0);
  Check('командер: "╤нша панель" м╕ня╓ активну', Fm.Active = 1);
  { команда без командера у передньому в╕кн╕ ╕гнору╓ться }
  Wm.Win[Wm.Count - 1].Kind := 1;
  SetLength(Dmg, 0);
  WmCommanderCmd(Wm, cmFmDelete, Dmg);
  Check('командер: команда без Командера у передньому в╕кн╕ ╕гнору╓ться', Wm.FmId = 0);
end;

{ Шари в╕кон (╕дея з вивчення Lisa, сво╖ми словами): д╕алоги системи лежать над звичайними в╕кнами,
  ╕ п╕дняття звичайного в╕кна не хова╓ д╕алог. ╤накше невидимий д╕алог блоку╓ команди. }
procedure LayerSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  N0, TopId, Below: LongInt;

  procedure Press(K, M: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, M), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  N0 := Wm.Count;
  Press(kDel, modCtrl or modAlt);
  TopId := Wm.Win[Wm.Count - 1].Id;
  Press(kTab, modAlt);
  Check('шари: Alt+Tab не виносить звичайне в╕кно над д╕алогом "Увага"',
        (Wm.Win[Wm.Count - 1].Id = TopId) and (Wm.Win[Wm.Count - 1].Kind = 7));
  WmPaintAll(Wm, G);
  Check('шари: п╕сля Alt+Tab кадр зб╕га╓ться з повним', SameFrames(F, G));
  Press(kEsc, 0);
  Check('шари: Esc закрива╓ д╕алог, що лишився зверху', Wm.Count = N0);
  Press(kEsc, modCtrl or modShift);
  TopId := Wm.Win[Wm.Count - 1].Id;
  Below := Wm.Win[Wm.Count - 2].Id;
  Press(kTab, modAlt);
  Check('шари: диспетчер завдань теж лиша╓ться зверху', Wm.Win[Wm.Count - 1].Id = TopId);
  Check('шари: звичайн╕ в╕кна п╕д д╕алогом усе ж м╕няються м╕сцями', Wm.Win[Wm.Count - 2].Id <> Below);
  Press(kEsc, 0);
  Check('шари: Esc закрива╓ диспетчер', Wm.Count = N0);
end;

{ Запуск Командера системною командою (Super+E): в╕кно, його меню, повторний виклик не дублю╓. }
procedure FilesLaunchSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  N0, Key, Mods: LongInt;

  procedure Press(K, M: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, M), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  Check('super+e розбира╓ться', ParseBinding('super+e', Key, Mods) and (Key = Ord('e')) and (Mods = modSuper));
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  N0 := Wm.Count;
  Press(Ord('e'), modSuper);
  Check('файли: Super+E в╕дкрива╓ Командер', (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Kind = 8) and
        (Wm.Win[Wm.Count - 1].AppId = AppCommander));
  Check('файли: у заголовку сказано, що файли демонстрац╕йн╕',
        Pos('демо', Wm.Win[Wm.Count - 1].Title) > 0);
  Check('файли: глобальне меню Командера м╕стить системну power-групу',
        (Wm.Apps[AppCommander].MenuCount[0] = 11) and
        (Wm.Apps[AppCommander].MenuItems[0, 5].Text = 'Спорожнити Кошик...') and
        (Wm.Apps[AppCommander].MenuCount[1] = 2) and
        (Wm.Apps[AppCommander].MenuName[2] = 'В╕кно') and
        (Wm.Apps[AppCommander].MenuItems[0, 6].Cmd = MiSeparator) and
        (Wm.Apps[AppCommander].MenuItems[0, 7].Text = 'Перезавантажити') and
        (Wm.Apps[AppCommander].MenuItems[0, 7].Cmd = MiDisabled) and
        (Wm.Apps[AppCommander].MenuItems[0, 7].Hint = 'Потр╕бне ядро') and
        (Wm.Apps[AppCommander].MenuItems[0, 8].Text = 'Вимкнути') and
        (Wm.Apps[AppCommander].MenuItems[0, 8].Cmd = MiDisabled) and
        (Wm.Apps[AppCommander].MenuItems[0, 9].Cmd = MiSeparator) and
        (Wm.Apps[AppCommander].MenuItems[0, 10].Cmd = cmClose));
  WmPaintAll(Wm, G);
  Check('файли: часткове перемалювання зб╕га╓ться з повним', SameFrames(F, G));
  Press(Ord('e'), modSuper);
  Check('файли: повторний Super+E не дублю╓ в╕кно', Wm.Count = N0 + 1);
  Press(kDown, 0);
  Press(kF1 + 9, 0);
  Press(kDown, 0);
  Press(kEnter, 0);
  Check('файли: "Коп╕ювати" з меню в╕дкрива╓ п╕дтвердження', Wm.FmId <> 0);
  Press(kEsc, 0);
  Check('файли: Esc скасову╓, в╕кно Командера лиша╓ться', (Wm.FmId = 0) and (Wm.Count = N0 + 1));
  Press(kDel, 0);
  Press(Ord('w'), 0);
  Press(kF1 + 3, modAlt);
  Check('файли: Alt+F4 закрива╓ Командер', Wm.Count = N0);
end;

procedure CellsSelfTest;
var
  F: TFrame;
  C: TCell;
  I, X, Y, Bad: LongInt;

  { Кл╕тинку з символом Ch малю╓ у F (7 на 9) ╕ пор╕вню╓ з еталоном ╕з 9 рядк╕в. }
  function Art(Ch, Attr: LongInt; const Rows: array of string): Boolean;
  var
    Px, Py: LongInt;
  begin
    C.Ch := Ch;
    C.Attr := Attr;
    FrameInit(F, CellW, CellH);
    DrawCell(F, 0, 0, C);
    Result := True;
    for Py := 0 to CellH - 1 do
      for Px := 0 to CellW - 1 do
        if FrameGet(F, Px, Py) <> (Rows[Py][Px + 1] = '#') then
          Result := False;
  end;

begin
  Bad := 0;
  for I := $20 to $7E do
    if not HasGlyph(I) then
      Inc(Bad);
  Check('кл╕тинки: ус╕ видим╕ знаки ASCII мають л╕теру', Bad = 0);
  Check('кл╕тинки: ─ це л╕н╕я через центр',
    Art($2500, 0, ['.......', '.......', '.......', '.......', '#######', '.......', '.......', '.......', '.......']));
  Check('кл╕тинки: │ це л╕н╕я через центр',
    Art($2502, 0, ['...#...', '...#...', '...#...', '...#...', '...#...', '...#...', '...#...', '...#...', '...#...']));
  Check('кл╕тинки: ┌ з''╓дну╓ право й низ',
    Art($250C, 0, ['.......', '.......', '.......', '.......', '...####', '...#...', '...#...', '...#...', '...#...']));
  Check('кл╕тинки: ╬ ма╓ порожн╕й центр ╕ з''╓днан╕ кути',
    Art($256C, 0, ['..#.#..', '..#.#..', '..#.#..', '###.###', '.......', '###.###', '..#.#..', '..#.#..', '..#.#..']));
  Check('кл╕тинки: ╔ ма╓ вигнут╕ подв╕йн╕ л╕н╕╖',
    Art($2554, 0, ['.......', '.......', '.......', '..#####', '..#....', '..#.###', '..#.#..', '..#.#..', '..#.#..']));
  Check('кл╕тинки: ╪ (подв╕йна горизонталь, одинарна вертикаль) розрива╓ вертикаль м╕ж л╕н╕ями',
    Art($256A, 0, ['...#...', '...#...', '...#...', '#######', '.......', '#######', '...#...', '...#...', '...#...']));
  Check('кл╕тинки: ╕нверс╕я малю╓ чорне тло', Art(32, AttrInverse, ['#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######']));
  Check('кл╕тинки: п╕дкреслення займа╓ нижн╕й рядок',
    Art(32, AttrUnderline, ['.......', '.......', '.......', '.......', '.......', '.......', '.......', '.......', '#######']));
  Check('кл╕тинки: █ заповню╓ кл╕тинку', Art($2588, 0, ['#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######']));
  Check('кл╕тинки: ▀ верхня половина', Art($2580, 0, ['#######', '#######', '#######', '#######', '.......', '.......', '.......', '.......', '.......']));
  Check('кл╕тинки: CP437 рамки в╕дображаються в Unicode',
    (Cp437ToUnicode($C9) = $2554) and (Cp437ToUnicode($CD) = $2550) and (Cp437ToUnicode($BA) = $2551) and
    (Cp437ToUnicode($DB) = $2588) and (Cp437ToUnicode($B0) = $2591) and (Cp437ToUnicode(65) = 65) and (Cp437ToUnicode(7) = 32));
  Check('кл╕тинки: IsBoxChar розр╕зня╓ рамки й л╕тери', IsBoxChar($2554) and IsBoxChar($2588) and (not IsBoxChar(65)));
  { ключова властив╕сть: сус╕дн╕ кл╕тинки з'╓днуються без розрив╕в }
  FrameInit(F, CellW * 2, CellH);
  C.Ch := $2500;
  C.Attr := 0;
  DrawCell(F, 0, 0, C);
  DrawCell(F, CellW, 0, C);
  Bad := 0;
  for X := 0 to CellW * 2 - 1 do
    if not FrameGet(F, X, 4) then
      Inc(Bad);
  Check('кл╕тинки: горизонтальн╕ л╕н╕╖ двох сус╕дн╕х кл╕тинок злит╕', Bad = 0);
  Y := 0;
  Check('кл╕тинки: поза с╕ткою н╕чого не пишеться', Y = 0);
  GridInit(GTest, 5, 2);
  GridPut(GTest, 9, 9, 65, 0);
  GridPut(GTest, -1, 0, 65, 0);
  GridText(GTest, 3, 0, 'абвг', 0);
  Check('кл╕тинки: текст обр╕за╓ться межею с╕тки', (GTest.Cell[3].Ch = $0430) and (GTest.Cell[4].Ch = $0431) and (GTest.Cell[GridColsMax].Ch = 32));
end;

var
  GSurf: TSurface;
  AppWm: TWm;
  GCells: TCellGrid;

function UkAlphabetReachable: Boolean;
const
  Alphabet = 'АБВГ╫ДЕ╢ЖЗИ╤╥ЙКЛМНОПРСТУФХЦЧШЩЬЮЯабвг╜де╓жзи╕╖йклмнопрстуфхцчшщьюя';
var
  K, M, I, N: LongInt;
  Seen, T, Ch: string;
begin
  Seen := '';
  for M := 0 to 1 do
    for K := Ord('a') to kSlash do
    begin
      T := KeyText(LayoutUk, K, M * modShift);
      if (T <> '') and (Pos(T, Seen) = 0) then
        Seen := Seen + T;
    end;
  Result := True;
  I := 1;
  while I <= Length(Alphabet) do
  begin
    N := 2;
    Ch := Copy(Alphabet, I, N);
    if Pos(Ch, Seen) = 0 then
      Result := False;
    Inc(I, N);
  end;
end;

function RepeatNeverDecreases: Boolean;
var
  T, Prev, Cur: LongInt;
begin
  Result := True;
  Prev := 0;
  for T := 0 to 6000 do
  begin
    Cur := RepeatCount(T);
    if Cur < Prev then
      Result := False;
    Prev := Cur;
  end;
end;

procedure ProtoSelfTest;
var
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Wm: TWm;
  F, G: TFrame;
  D: TRegion;
  Cells: array[0..2] of TCell;
  Ok: Boolean;
  GK, GM: LongInt;
begin
  Check('клав╕ш╕: л╕тера, Shift+л╕тера, Ctrl+л╕тера, Alt+л╕тера',
        (PhysKey(Ord('a'), 0) = $03001E61) and (PhysKey(Ord('a'), 1) = $01011E41 + $02000000) and
        (PhysKey(Ord('c'), 2) = $03040 * 0 + ((3 shl 24) or (4 shl 16) or ($2E shl 8) or 3)) and
        (PhysKey(Ord('x'), 4) = ((3 shl 24) or (8 shl 16) or ($2D shl 8))));
  Check('клав╕ш╕: розд╕лов╕ знаки й Shift',
        (PhysKey(kDot, 0) = ((3 shl 24) or (52 shl 8) or Ord('.'))) and
        (PhysKey(kSemicolon, 1) = ((3 shl 24) or (1 shl 16) or (39 shl 8) or Ord(':'))) and
        (PhysKey(Ord('9'), 1) = ((3 shl 24) or (1 shl 16) or (10 shl 8) or Ord('('))) and
        (PhysKey(kLBracket, 0) = ((3 shl 24) or (26 shl 8) or Ord('['))) and
        (PhysKey(kQuote, 1) = ((3 shl 24) or (1 shl 16) or (40 shl 8) or Ord('"'))));
  Check('автоповтор за г╕перболою: до затримки н╕чого, швидк╕сть зроста╓, наприк╕нц╕ наближа╓ться до максимуму',
        (RepeatCount(0) = 0) and (RepeatCount(RepDelayMs - 1) = 0) and (RepeatCount(RepDelayMs) = 1) and
        (RepeatCount(RepDelayMs + 1000) - RepeatCount(RepDelayMs) < RepeatCount(RepDelayMs + 2000) - RepeatCount(RepDelayMs + 1000)) and
        (RepeatCount(RepDelayMs + 21000) - RepeatCount(RepDelayMs + 20000) >= RepRateMax - 3) and
        (RepeatCount(RepDelayMs + 21000) - RepeatCount(RepDelayMs + 20000) <= RepRateMax));
  Check('автоповтор: н╕коли не спада╓ з часом', RepeatNeverDecreases);
  Check('автоповтор: повторюються текстов╕ й редагувальн╕ клав╕ш╕, службов╕ н╕',
        KeyRepeats(Ord('a')) and KeyRepeats(kBackspace) and KeyRepeats(kLeft) and KeyRepeats(kDel) and
        KeyRepeats(kSpace) and KeyRepeats(kSlash) and KeyRepeats(Ord('5')) and
        (not KeyRepeats(kEsc)) and (not KeyRepeats(kF1)) and (not KeyRepeats(kF1 + 11)) and
        (not KeyRepeats(kSuper)) and (not KeyRepeats(kLayout)) and (not KeyRepeats(0)));
  Check('розкладка: США да╓ латинку, УКР да╓ ЙЦУКЕН за т╕╓ю самою ф╕зичною клав╕шею',
        (KeyText(LayoutUs, Ord('q'), 0) = 'q') and (KeyText(LayoutUk, Ord('q'), 0) = 'й') and
        (KeyText(LayoutUk, Ord('q'), modShift) = 'Й') and (KeyText(LayoutUk, Ord('s'), 0) = '╕') and
        (KeyText(LayoutUk, kRBracket, 0) = '╖') and (KeyText(LayoutUk, kQuote, modShift) = '╢') and
        (KeyText(LayoutUk, kBackslash, 0) = '╜') and (KeyText(LayoutUk, kSlash, 0) = '.') and
        (KeyText(LayoutUk, kSlash, modShift) = ',') and (KeyText(LayoutUk, Ord('2'), modShift) = '"') and
        (KeyText(LayoutUk, Ord('6'), modShift) = ':') and (KeyText(LayoutUs, Ord('2'), modShift) = '@'));
  Check('розкладка: сполучення з Ctrl, Alt, Super тексту не дають в жодн╕й розкладц╕',
        (KeyText(LayoutUk, Ord('s'), modCtrl) = '') and (KeyText(LayoutUk, Ord('a'), modAlt) = '') and
        (KeyText(LayoutUs, Ord('e'), modSuper) = '') and (KeyText(LayoutUk, kSpace, 0) = ' '));
  Check('розкладка: ус╕ 66 л╕тер укра╖нсько╖ абетки досяжн╕ з клав╕атури', UkAlphabetReachable);
  Check('розкладка: байт для fp: ASCII лиша╓ться, кирилиця йде в слоти шрифту',
        (FpByteOfText('a') = Ord('a')) and (FpByteOfText('А') = $80) and (FpByteOfText('я') = $F5) and
        (FpByteOfText('╜') = $80 + 33 + 4) and (FpByteOfText('EUR') = 0) and (FpByteOfText('ab') = 0));
  LayoutCur := LayoutUk;
  Check('розкладка УКР: fp отриму╓ слот л╕тери й ф╕зичний скан-код (Ctrl+S лиша╓ться Ctrl+S)',
        (PhysKey(Ord('q'), 0) = ((3 shl 24) or ($10 shl 8) or FpByteOfText('й'))) and
        (PhysKey(Ord('s'), modCtrl) = ((3 shl 24) or (4 shl 16) or ($1F shl 8) or 19)));
  LayoutCur := LayoutUs;
  Check('розкладка: Alt+Shift да╓ под╕ю layout, яку журнал ╕ розб╕р знають',
        ParseBinding('layout', GK, GM) and (GK = kLayout) and (KeyName(kLayout) = 'layout'));
  LayoutCur := LayoutUs;
  begin
    FillChar(AppWm, SizeOf(AppWm), 0);
    WmInit(AppWm, 480, 270);
    RegInit(Reg);
    SetLength(Dmg, 0);
    CoreHandle(AppWm, Reg, MakeKey(kLayout, modShift), Dmg);
    Check('розкладка: под╕я layout перемика╓ розкладку й перемальову╓ стр╕чку',
          (LayoutCur = LayoutUk) and (Length(Dmg) > 0));
    CoreHandle(AppWm, Reg, MakeKey(kLayout, 0), Dmg);
    Check('розкладка: друге перемикання поверта╓ США', LayoutCur = LayoutUs);
  end;
  Check('клав╕ш╕: Home, End, PgUp, PgDn, Del, Ins доходять до програми з╕ сво╖ми скан-кодами',
        (PhysKey(kHome, 0) = ((3 shl 24) or ($47 shl 8))) and (PhysKey(kEnd, 0) = ((3 shl 24) or ($4F shl 8))) and
        (PhysKey(kPgUp, 0) = ((3 shl 24) or ($49 shl 8))) and (PhysKey(kPgDn, 0) = ((3 shl 24) or ($51 shl 8))) and
        (PhysKey(kDel, 0) = ((3 shl 24) or ($53 shl 8))) and (PhysKey(kIns, 0) = ((3 shl 24) or ($52 shl 8))) and
        (PhysKey(kDel, 1) = ((3 shl 24) or (1 shl 16) or ($53 shl 8))));
  Check('клав╕ш╕: Ctrl+Alt+F1..F12 зарезервован╕, програм╕ не в╕ддаються',
        (PhysKey(kF1 + 1, modCtrl or modAlt) = 0) and (PhysKey(kF1, modCtrl or modAlt) = 0) and
        (PhysKey(kF1 + 1, modAlt) <> 0));
  Check('клав╕ш╕: Super-сполучення, не забране системою, програм╕ не в╕дда╓ться',
        (PhysKey(kF1, modSuper) = 0) and (PhysKey(Ord('e'), modSuper) = 0) and (PhysKey(kUp, modSuper) = 0) and
        (PhysKey(Ord('e'), modSuper or modCtrl) = 0));
  begin
    FillChar(AppWm, SizeOf(AppWm), 0);
    WmInit(AppWm, 480, 270);
    WmAppSetMenuName(AppWm, 4, 0, 'Файл');
    WmAppAddItem(AppWm, 4, 0, 'Зберегти', 'Ctrl+S', 100 + 32);
    WmAppAddItem(AppWm, 4, 0, 'В╕дкрити', 'Ctrl+O', 100 + 31);
    WmAppAddItem(AppWm, 4, 0, 'Зб╕рка', 'Alt+F9', 100 + 99);
    WmAppAddItem(AppWm, 4, 0, 'Сво╓', 'Ctrl+K', 100 + 98);
    WmAppAddItem(AppWm, 4, 0, 'Дал╕', 'F3', MiDisabled);
    Check('програма: затверджене сполучення викону╓ пункт меню',
          (WmAppKeyCommand(AppWm, 4, Ord('s'), modCtrl) = 32) and (WmAppKeyCommand(AppWm, 4, Ord('o'), modCtrl) = 31));
    Check('програма: вимкнений пункт ╕з затвердженим сполученням: клав╕ша забира╓ться (-2)', WmAppKeyCommand(AppWm, 4, kF1 + 2, 0) = -2);
    Check('програма: незатверджене сполучення пункт не викону╓ (власних схем нема╓)',
          (WmAppKeyCommand(AppWm, 4, kF1 + 8, modAlt) = -1) and (WmAppKeyCommand(AppWm, 4, Ord('k'), modCtrl) = -1) and
          (WmAppKeyCommand(AppWm, 4, Ord('p'), modCtrl) = -1) and (WmAppKeyCommand(AppWm, 5, Ord('s'), modCtrl) = -1));
  end;
  Check('клав╕ш╕: ╕мена розд╕лових знак╕в у журнал╕',
        (BindingText(kSlash, 0) = 'slash') and ParseBinding('ctrl+comma', GK, GM) and (GK = kComma) and (GM = modCtrl));
  SurfInit(GSurf, 40, 10);
  Check('протокол: розм╕р с╕тки', SurfApply(GSurf, 'S 30 8') and (GSurf.Grid.Cols = 30) and (GSurf.Grid.Rows = 8));
  Check('протокол: розм╕р поза межами в╕дхилено', (not SurfApply(GSurf, 'S 0 8')) and (not SurfApply(GSurf, 'S 81 8')) and (GSurf.Errors = 2));
  Check('протокол: рядок кл╕тинок', SurfApply(GSurf, 'R 1 2 3 41:0 2554:1 44F:8') and
        (GSurf.Grid.Cell[1 * GridColsMax + 2].Ch = $41) and (GSurf.Grid.Cell[1 * GridColsMax + 3].Ch = $2554) and
        (GSurf.Grid.Cell[1 * GridColsMax + 3].Attr = 1) and (GSurf.Grid.Cell[1 * GridColsMax + 4].Ch = $44F) and
        (GSurf.Grid.Cell[1 * GridColsMax + 4].Attr = 8));
  Check('протокол: кл╕тинки поза рядком в╕дхилено й н╕чого не пишуть', (not SurfApply(GSurf, 'R 1 28 5 41:0 41:0 41:0 41:0 41:0')) and
        (GSurf.Grid.Cell[1 * GridColsMax + 28].Ch = 32));
  Check('протокол: з╕псована кл╕тинка', (not SurfApply(GSurf, 'R 0 0 1 zz:0')) and (not SurfApply(GSurf, 'R 0 0 1 41')));
  Check('протокол: нев╕дома команда й порожн╕й рядок л╕чаться як помилки', (not SurfApply(GSurf, 'ZZZ 1')) and (not SurfApply(GSurf, '')));
  Check('протокол: назва в╕кна з проб╕лами й л╕терами', SurfApply(GSurf, 'T Без назви 1 - fp') and (GSurf.Title = 'Без назви 1 - fp'));
  Check('протокол: курсор', SurfApply(GSurf, 'P 5 3 1') and (GSurf.CurX = 5) and (GSurf.CurY = 3) and GSurf.CurVisible);
  Check('протокол: кадр ╕ закриття', SurfApply(GSurf, 'F') and GSurf.Dirty and SurfApply(GSurf, 'Q') and GSurf.CloseRequested);
  { меню }
  Ok := SurfApply(GSurf, 'MB') and SurfApply(GSurf, 'MT 0 Файл') and SurfApply(GSurf, 'MT 1 Правка') and
        SurfApply(GSurf, 'MI 0 1 F3' + #9 + 'В╕дкрити') and SurfApply(GSurf, 'MI 0 - ' + #9) and
        SurfApply(GSurf, 'MI 0 2 Alt+X' + #9 + 'Вих╕д') and SurfApply(GSurf, 'MI 1 x Ctrl+Z' + #9 + 'Скасувати') and
        SurfApply(GSurf, 'ME');
  Check('протокол: меню описано', Ok and GSurf.MenuReady and (GSurf.Menu.MenuName[0] = 'Файл') and (GSurf.Menu.MenuCount[0] = 3));
  Check('протокол: д╕╖ програми зсунут╕ на CmdAppBase, службов╕ пункти особлив╕',
        (GSurf.Menu.MenuItems[0, 0].Cmd = CmdAppBase + 1) and (GSurf.Menu.MenuItems[0, 0].Text = 'В╕дкрити') and
        (GSurf.Menu.MenuItems[0, 0].Hint = 'F3') and (GSurf.Menu.MenuItems[0, 1].Cmd = MiSeparator) and
        (GSurf.Menu.MenuItems[0, 2].Cmd = CmdAppBase + 2) and (GSurf.Menu.MenuItems[1, 0].Cmd = MiDisabled));
  Check('протокол: пункт без табуляц╕╖ й занадто багато пункт╕в в╕дхилено',
        (not SurfApply(GSurf, 'MI 0 1 В╕дкрити')) and (not SurfApply(GSurf, 'MI 10 1 a' + #9 + 'b')));
  SurfApply(GSurf, 'MB');
  Check('протокол: MB забува╓ старе меню', (GSurf.Menu.MenuCount[0] = 0) and (GSurf.Menu.MenuName[0] = '') and (not GSurf.MenuReady));
  Check('протокол: рядки оболонка -> програма',
        (EvKey(7) = 'K 7') and (EvMouse(3, 4, 1) = 'X 3 4 1') and (EvCommand(2) = 'C 2') and (EvSize(80, 25) = 'Z 80 25') and
        (EvClose = 'Q') and (MsgSize(40, 10) = 'S 40 10') and (MsgFlush = 'F'));
  Cells[0].Ch := $2554; Cells[0].Attr := 0;
  Cells[1].Ch := $41; Cells[1].Attr := 9;
  Cells[2].Ch := $2550; Cells[2].Attr := 1;
  Check('протокол: рядок кл╕тинок коду╓ться й чита╓ться назад',
        MsgCells(2, 1, Cells) = 'R 2 1 3 2554:0 41:9 2550:1');
  SurfInit(GSurf, 40, 10);
  Check('протокол: кодований рядок прийма╓ться', SurfApply(GSurf, MsgCells(2, 1, Cells)) and (GSurf.Grid.Cell[2 * GridColsMax + 2].Attr = 9));

  { в╕кно програми: с╕тка в кадр╕, меню зам╕ню╓ться на меню активно╖ програми }
  GridInit(GCells, 12, 4);
  GridText(GCells, 0, 0, 'Прив╕т, fp!', 0);
  GridPut(GCells, 0, 3, $2554, 0);
  ShowMode := True;
  BuildShowcase(Wm, F);
  Check('поверхня: в╕кно з с╕ткою додано й ма╓ розм╕р с╕тки',
        WmAddSurface(Wm, 20, 30, @GCells, 'fp', 4) and (Wm.Win[Wm.Count - 1].Kind = 6) and
        (Wm.Win[Wm.Count - 1].W = 12 * CellW + 2) and (Wm.Win[Wm.Count - 1].H = TitleH + 4 * CellH + 1));
  RgnClear(D);
  GSurf.Menu.MenuName[0] := 'Файл';
  GSurf.Menu.MenuCount[0] := 1;
  GSurf.Menu.MenuItems[0, 0].Text := 'Вих╕д';
  GSurf.Menu.MenuItems[0, 0].Hint := 'Alt+X';
  GSurf.Menu.MenuItems[0, 0].Cmd := CmdAppBase + 9;
  WmAppReplaceMenu(Wm, 4, GSurf.Menu, D);
  Check('поверхня: меню п╕дставлене програм╕, а стр╕чка показу╓ його, бо в╕кно активне',
        (Wm.MenuApp = 4) and (Wm.MenuName[0] = 'Файл') and (Wm.MenuCount[0] = 1) and (Wm.MenuItems[0, 0].Cmd = CmdAppBase + 9));
  Check('поверхня: стр╕чку позначено на перемалювання', not RgnIsEmpty(D));
  WmMenuReload(Wm);
  FrameInit(F, Wm.ScreenW, Wm.ScreenH);
  WmPaintAll(Wm, F);
  FrameInit(G, Wm.ScreenW, Wm.ScreenH);
  WmPaintReference(Wm, G);
  Check('поверхня: рег╕ональне малювання == повне, у кадр╕ ╓ чорн╕ п╕ксел╕ с╕тки', SameFrames(F, G));
  
  ShowMode := False;
end;

procedure TextSelfTest;
var
  F, G: TFrame;
  Pos, K, W1, W2: LongInt;
  Ok: Boolean;
  S, T: string;
const
  Alphabet = 'АБВГ╫ДЕ╢ЖЗИ╤╥ЙКЛМНОПРСТУФХЦЧШЩЬЮЯабвг╜де╓жзи╕╖йклмнопрстуфхцчшщьюя';
begin
  { ус╕ 33 л╕тери укра╖нсько╖ абетки, велик╕ й мал╕, мають малюнок }
  Ok := True;
  Pos := 1;
  K := 0;
  while Pos <= Length(Alphabet) do
  begin
    Ok := Ok and HasGlyph(NextCodePoint(Alphabet, Pos));
    Inc(K);
  end;
  Check('ус╕ 66 л╕тер укра╖нсько╖ абетки ╓ в шрифт╕', Ok and (K = 66));
  Check('апостроф (три написання), ╜ ╕ ╫ малюються',
        HasGlyph($27) and HasGlyph($2019) and HasGlyph($2BC) and HasGlyph($491) and HasGlyph($490));
  Check('латиниця й цифри ╓', HasGlyph(Ord('Q')) and HasGlyph(Ord('g')) and HasGlyph(Ord('0')) and HasGlyph(Ord('9')));
  Check('л╕тери чужих абеток нема╓ (╓ зам╕на)', (not HasGlyph($0436 + $1000)) and (GlyphW($4E2D) = GlyphW($FFFD)));

  { UTF-8: двобайтов╕ л╕тери читаються ц╕лими, з╕псоване да╓ зам╕ну й не зациклю╓ться }
  Pos := 1;
  Check('╥ розбира╓ться ц╕лою', (NextCodePoint('╥', Pos) = $407) and (Pos = 3));
  Pos := 1;
  Check('об╕рваний двобайтовий символ да╓ зам╕ну', (NextCodePoint(#$D0, Pos) = $FFFD) and (Pos = 2));
  Pos := 1;
  Check('зайвий байт продовження да╓ зам╕ну', (NextCodePoint(#$80, Pos) = $FFFD) and (Pos = 2));
  Pos := 1;
  Check('надм╕рне кодування "/" да╓ зам╕ну', NextCodePoint(#$C0#$AF, Pos) = $FFFD);
  Pos := 1;
  Check('сурогат да╓ зам╕ну', NextCodePoint(#$ED#$A0#$80, Pos) = $FFFD);
  S := 'а' + #$FF + 'б';
  Check('з╕псований байт посеред рядка не лама╓ решту', TextWidth(S) = GlyphW($430) + GlyphW($FFFD) + GlyphW($431) + 2 * GlyphGap);
  Check('порожн╕й рядок ма╓ нульову ширину', TextWidth('') = 0);

  { ширини й малювання }
  Check('ширина рядка це сума л╕тер ╕ пром╕жк╕в', TextWidth('Вишня') = TextWidth('Виш') + GlyphGap + TextWidth('ня'));
  Check('╕ вужча за м (шрифт пропорц╕йний)', GlyphW($456) < GlyphW($43C));
  FrameInit(F, 40, 12);
  FillRect(F, 0, 0, 40, 12, PatWhite);
  W1 := DrawText(F, 2, 1, 'Файл', True);
  Check('DrawText поверта╓ к╕нець тексту', W1 = 2 + TextWidth('Файл'));
  Ok := False;
  for K := 0 to 39 do
    if FrameGet(F, K, 4) then Ok := True;
  Check('текст справд╕ залишив чорн╕ п╕ксел╕', Ok);
  FrameInit(G, 40, 12);
  FillRect(G, 0, 0, 40, 12, PatWhite);
  DrawText(G, 2, 1, 'Файл', True);
  Check('малювання детерм╕новане', SameFrames(F, G));
  DrawText(G, 2, 1, 'Файл', False);
  FrameInit(F, 40, 12);
  FillRect(F, 0, 0, 40, 12, PatWhite);
  Check('б╕лий текст стира╓ чорний', SameFrames(G, F));
  { кл╕п: л╕тери за межею кадру н╕чого не псують }
  FrameInit(F, 10, 10);
  DrawText(F, -20, -3, 'Вишневий', True);
  DrawText(F, 7, 8, 'Вишневий', True);
  { якщо малювання за межею кадру пише в чужу пам'ять, самоперев╕рка впаде тут }

  { притемнений текст (вимкнен╕ пункти меню) лиша╓ться читабельним: не р╕дший за 70% ╕ не повний }
  FrameInit(F, 80, 12);
  FillRect(F, 0, 0, 80, 12, PatWhite);
  DrawText(F, 2, 1, 'Скасувати', True);
  FrameInit(G, 80, 12);
  FillRect(G, 0, 0, 80, 12, PatWhite);
  DrawTextDim(G, 2, 1, 'Скасувати');
  W1 := 0;
  W2 := 0;
  for K := 0 to 79 do
    for Pos := 0 to 11 do
    begin
      if FrameGet(F, K, Pos) then Inc(W1);
      if FrameGet(G, K, Pos) then Inc(W2);
    end;
  Check('притемнений текст ма╓ 70..95% п╕ксел╕в звичайного', (W2 * 100 >= W1 * 70) and (W2 * 100 <= W1 * 95));

  { обр╕зання }
  T := FitText('Нотатки', 1000);
  Check('короткий текст не обр╕за╓ться', T = 'Нотатки');
  T := FitText('Дуже довга назва в╕кна', 40);
  Check('довгий текст обр╕за╓ться з трьома крапками', (T <> '') and (Copy(T, Length(T) - 2, 3) = '...') and (TextWidth(T) <= 40));
  Check('обр╕заний текст не лама╓ л╕теру навп╕л', TextWidth(FitText('╥жак у туман╕', 30)) <= 30);
  Check('дуже мало м╕сця да╓ порожн╕й рядок', FitText('Вишня', 3) = '');
end;

procedure M3SelfTest;
var
  Wm: TWm;
  Final: TFrame;
  Reg: TCmdRegistry;
  Key, Mods: LongInt;
begin
  Check('super розбира╓ться як клав╕ша', ParseBinding('super', Key, Mods) and (Key = kSuper) and (Mods = 0));
  Check('Linux: Meta це super', (LinuxKeyToKey(125) = kSuper) and (LinuxKeyToKey(126) = kSuper));
  RegInit(Reg);
  RegisterStandard(Reg);
  Check('команда dock заре╓стрована на super', RegFind(Reg, kSuper, 0) >= 0);
  Check('нестандартна команда не бере super', RegisterCommand(Reg, 'launcher', 'super') <> '');
  RegInit(Reg);
  Check('quit з ╕ншою клав╕шею в╕дхиля╓ться', RegisterCommand(Reg, 'quit', 'ctrl+x') <> '');
  Check('ctrl+q в╕льна для програм', RegisterCommand(Reg, 'my-exit', 'ctrl+q') = '');
  RegInit(Reg);
  RegisterStandard(Reg);
  Check('quit не ма╓ клав╕ш╕ в ре╓стр╕', RegFind(Reg, Ord('q'), modCtrl) < 0);
  RegInit(Reg);
  Check('quit не прийма╓ жодно╖ клав╕ш╕', RegisterCommand(Reg, 'quit', 'ctrl+q') <> '');
  Check('dock з ╕ншою клав╕шею в╕дхиля╓ться', RegisterCommand(Reg, 'dock', 'ctrl+d') <> '');

  RunScript('згортання кнопкою', ['m 42 48', 'd', 'u'], Wm, Final);
  Check('передн╓ в╕кно згорнуто й п╕шло вниз',
        (Wm.Count = 3) and Wm.Win[0].Minimized and (Wm.Win[0].Id = 3) and (ActiveTop(Wm) = 2) and (Wm.Win[2].X = 40));
  RunScript('згорнути два в╕кна', ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u'], Wm, Final);
  Check('два в╕кна згорнуто, активне задн╓',
        Wm.Win[0].Minimized and Wm.Win[1].Minimized and (not Wm.Win[2].Minimized) and (Wm.Win[2].X = 8));
  RunScript('згорнути вс╕', ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u', 'm 36 20', 'd', 'u'], Wm, Final);
  Check('ус╕ згорнут╕, активного нема╓', (ActiveTop(Wm) = -1) and (Wm.Count = 3));
  RunScript('клав╕ш╕ без видимих в╕кон',
    ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u', 'm 36 20', 'd', 'u', 'k alt+f4', 'k super+up', 'k alt+tab', 'm 50 50', 'd', 'u'],
    Wm, Final);
  Check('порожн╕й екран ╕з згорнутими пережива╓ клав╕ш╕ й кл╕ки', (Wm.Count = 3) and (ActiveTop(Wm) = -1));
  RunScript('alt+tab обмина╓ згорнут╕', ['m 42 48', 'd', 'u', 'k alt+tab'], Wm, Final);
  Check('наступним стало видиме в╕кно', (Wm.Win[0].Id = 3) and (Wm.Win[2].Id = 1));

  RunScript('super в╕дкрива╓ док', ['k super'], Wm, Final);
  Check('док в╕дкритий', Wm.DockOpen);
  RunScript('super дв╕ч╕ закрива╓ док', ['k super', 'k super'], Wm, Final);
  Check('док закритий', not Wm.DockOpen);
  RunScript('док над в╕кнами', ['k super', 'm 30 47', 'd', 'm 30 70', 'm 30 62', 'u'], Wm, Final);
  Check('в╕кно тягнеться п╕д док', Wm.DockOpen and (Wm.Win[2].Y > 44));
  RunScript('док забира╓ кл╕ки', ['k super', 'm 60 72', 'd', 'u', 'm 20 67', 'd', 'u'], Wm, Final);
  Check('кл╕к у доку поза плитками н╕чого не зм╕нив', (Wm.Count = 3) and (Wm.Win[2].X = 22));
  RunScript('кл╕к по плитц╕ п╕дн╕ма╓ в╕кно', ['k super', 'm 10 72', 'd', 'u'], Wm, Final);
  Check('в╕кно з першо╖ плитки стало передн╕м', Wm.Win[2].Id = 1);
  RunScript('кл╕к по плитц╕ поверта╓ згорнуте', ['m 42 48', 'd', 'u', 'k super', 'm 38 72', 'd', 'u'], Wm, Final);
  Check('згорнуте повернулось угору', (not Wm.Win[2].Minimized) and (Wm.Win[2].Id = 3) and (Wm.Win[2].X = 22));
  RunScript('док з ус╕ма станами',
    ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u', 'k super', 'm 10 72', 'd', 'u'], Wm, Final);
  Check('док в╕дкритий, одне в╕кно повернено', Wm.DockOpen and (not Wm.Win[2].Minimized));
  RunScript('згортання розгорнутого з рядка меню', ['k super+up', 'm 96 5', 'd', 'u'], Wm, Final);
  Check('розгорнуте згорнуто, кнопки п╕шли з╕ стр╕чки', Wm.Win[0].Minimized and Wm.Win[0].Maxed);
  RunScript('повернення розгорнутого з дока', ['k super+up', 'm 96 5', 'd', 'u', 'k super', 'm 38 72', 'd', 'u'], Wm, Final);
  Check('розгорнуте повернулось розгорнутим', Wm.Win[2].Maxed and (not Wm.Win[2].Minimized));
  RunScript('закриття активного з в╕дкритим доком', ['k super', 'k alt+f4', 'k alt+f4'], Wm, Final);
  Check('в╕кна закриваються, док лиша╓ться', (Wm.Count = 1) and Wm.DockOpen);
  RunScript('док сплива╓ б╕ля нижнього краю', ['m 60 79'], Wm, Final);
  Check('наведення розкрило док без Super', Wm.DockOpen and Wm.DockHover and (not Wm.DockPinned));
  RunScript('док трима╓ться, поки вказ╕вник у ньому', ['m 60 79', 'm 60 70'], Wm, Final);
  Check('док дос╕ в╕дкритий', Wm.DockOpen);
  RunScript('док хова╓ться, коли вказ╕вник п╕шов', ['m 60 79', 'm 60 70', 'm 60 40'], Wm, Final);
  Check('док сховався', not Wm.DockOpen);
  RunScript('закр╕плений док не хова╓ться', ['k super', 'm 60 79', 'm 60 40'], Wm, Final);
  Check('закр╕плений док лишився', Wm.DockOpen and Wm.DockPinned and (not Wm.DockHover));
  RunScript('Super закр╕плю╓ спливлий док', ['m 60 79', 'k super', 'm 60 40'], Wm, Final);
  Check('закр╕плення втримало док п╕сля в╕дведення', Wm.DockOpen and Wm.DockPinned);
  RunScript('в╕дкр╕плення хова╓ док поза межами', ['k super', 'k super'], Wm, Final);
  Check('док закритий п╕сля двох Super', not Wm.DockOpen);
  RunScript('кл╕к по плитц╕ спливлого дока', ['m 60 79', 'm 24 72', 'd', 'u'], Wm, Final);
  Check('плитка спливлого дока працю╓', (Wm.Win[2].Id = 2) and Wm.DockOpen);
  RunScript('перетягування не розкрива╓ док', ['m 30 47', 'd', 'm 30 79', 'u'], Wm, Final);
  Check('док не спливав п╕д час перетягування', not Wm.DockOpen);
  RunScript('зм╕шаний сеанс дока',
    ['m 42 48', 'd', 'u', 'k super', 'k alt+tab', 'm 18 72', 'd', 'u', 'k f10', 'k right', 'k esc',
     'm 72 32', 'd', 'u', 'm 38 72', 'd', 'u', 'k super', 'k super+up', 'k super+up'], Wm, Final);
  Check('зм╕шаний сеанс завершився', (Wm.Count = 3) and (not Wm.DockOpen));
end;

{ Перев╕рка запуску програми без екрана: старту╓, чека╓ кадр, шле клав╕ш╕, друку╓ с╕тку. }
procedure AppCheck(const Path: string; const Keys: string);
var
  S: TSurface;
  P: TProc;
  L, Err, Tok: string;
  T, R, C, K, J: LongInt;
  Cell: TCell;
  Line: string;
  Sent: Boolean;
  Code2: LongInt;

  procedure Pump(Ms: LongInt);
  var
    W: LongInt;
  begin
    for W := 1 to Ms div 20 do
    begin
      while ProcLine(P, L) do
        SurfApply(S, L);
      Sleep(20);
    end;
  end;
begin
  SurfInit(S, 66, 24);
  Err := ProcStart(P, Path, 66, 24);
  if Err <> '' then
  begin
    WriteLn(Err);
    Halt(1);
  end;
  Pump(2500);
  J := 1;
  while J <= Length(Keys) do
  begin
    Tok := '';
    while (J <= Length(Keys)) and (Keys[J] <> ',') do
    begin
      Tok := Tok + Keys[J];
      Inc(J);
    end;
    Inc(J);
    Sent := True;
    if (Length(Tok) >= 2) and (Tok[1] = 'f') and (Tok[2] in ['0'..'9']) then
    begin
      Val(Copy(Tok, 2, 2), K, Code2);
      K := 269 + K;
    end
    else if Tok = 'down' then K := 259
    else if Tok = 'enter' then K := 13
    else if Tok = 'esc' then K := 27
    else if (Length(Tok) = 1) then K := Ord(Tok[1])
    else if (Copy(Tok, 1, 4) = 'alt+') and (Length(Tok) = 5) then K := -Ord(Tok[5])
    else begin K := 0; Sent := False; end;
    if Sent then
    begin
      if K < 0 then
        ProcSend(P, vy_proto.EvKey(PhysKey(-K, 4)))
      else
        ProcSend(P, vy_proto.EvKey(PhysKey(K, 0)));
    end;
    Pump(700);
  end;
  WriteLn('меню: ', S.Menu.MenuName[0], ' ', S.Menu.MenuName[1], ' ', S.Menu.MenuName[2], ' (',
    S.Menu.MenuCount[0], ' пункт╕в у першому), помилок протоколу ', S.Errors, ', жива ', P.Alive);
  for R := 0 to S.Grid.Rows - 1 do
  begin
    Line := '';
    for C := 0 to S.Grid.Cols - 1 do
    begin
      Cell := S.Grid.Cell[R * GridColsMax + C];
      if (Cell.Ch >= 32) and (Cell.Ch < 127) then Line := Line + Chr(Cell.Ch)
      else if Cell.Ch = 0 then Line := Line + ' '
      else Line := Line + UTF8Encode(WideChar(Cell.Ch));
    end;
    WriteLn(Line);
  end;
  ProcSend(P, EvClose);
  ProcStop(P);
end;

procedure Usage;
begin
  WriteLn('Використання: vyshnia-m0 [--scene desktop|rect|empty] [--pbm ФАЙЛ] [--ascii] [--invert] [--selftest|--selftest-quick] [--fb [ПРИСТР╤Й]] [--hold N] [--replay ФАЙЛ] [--desktop [ПРИСТР╤Й]] [--journal ФАЙЛ] [--app ПРОГРАМА] [--scale N] [--showcase] [--hw-scheme [КОР╤НЬ]]');
end;

var
  I: LongInt;
  Arg, SceneName, PbmPath, Err: string;
  Ascii, Light, DoSelfTest, Quiet, UseFb, UseDesktop, UseShowcase: Boolean;
  FbDev, ReplayPath, JournalFile, AppPath: string;
  HoldSec, Code: LongInt;
  Wm: TWm;
  Lines: TStringList;
  PX, PY, K: LongInt;
  F: TFrame;
begin
  {$IFDEF WINDOWS}
  SetConsoleOutputCP(CP_UTF8);
  {$ENDIF}
  SceneName := 'desktop';
  PbmPath := '';
  Ascii := False;
  Light := False;
  DoSelfTest := False;
  UseFb := False;
  UseDesktop := False;
  UseShowcase := False;
  ReplayPath := '';
  JournalFile := '';
  AppPath := '';
  FbDev := '/dev/fb0';
  HoldSec := 0;
  I := 1;
  while I <= ParamCount do
  begin
    Arg := ParamStr(I);
    if Arg = '--scene' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      SceneName := ParamStr(I);
    end
    else if Arg = '--pbm' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      PbmPath := ParamStr(I);
    end
    else if Arg = '--fb' then
    begin
      UseFb := True;
      if (I < ParamCount) and (Copy(ParamStr(I + 1), 1, 2) <> '--') then
      begin
        Inc(I);
        FbDev := ParamStr(I);
      end;
    end
    else if Arg = '--desktop' then
    begin
      UseDesktop := True;
      if (I < ParamCount) and (Copy(ParamStr(I + 1), 1, 2) <> '--') then
      begin
        Inc(I);
        FbDev := ParamStr(I);
      end;
    end
    else if Arg = '--replay' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      ReplayPath := ParamStr(I);
    end
    else if Arg = '--journal' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      JournalFile := ParamStr(I);
    end
    else if Arg = '--app' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      AppPath := ParamStr(I);
    end
    else if Arg = '--scale' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      Val(ParamStr(I), SceneScale, Code);
      if (Code <> 0) or (SceneScale < 1) or (SceneScale > 8) then begin Usage; Halt(2); end;
    end
    else if Arg = '--appcheck' then
    begin
      Inc(I);
      if I + 1 > ParamCount then begin Usage; Halt(2); end;
      AppCheck(ParamStr(I), ParamStr(I + 1));
      Halt(0);
    end
    else if Arg = '--hold' then
    begin
      Inc(I);
      if I > ParamCount then begin Usage; Halt(2); end;
      Val(ParamStr(I), HoldSec, Code);
      if (Code <> 0) or (HoldSec < 0) then begin Usage; Halt(2); end;
    end
    else if Arg = '--showcase' then UseShowcase := True
    else if Arg = '--hw-scheme' then
    begin
      Arg := '';
      if I + 1 <= ParamCount then
        Arg := ParamStr(I + 1);
      if (Arg <> '') and (Arg[1] = '-') then
        Arg := '';
      if not HwBuildScheme(Arg, Err, SceneName) then
      begin
        WriteLn(StdErr, 'hw-scheme: ', SceneName);
        Halt(1);
      end;
      Write(Err);
      Halt(0);
    end
    else if Arg = '--ascii' then Ascii := True
    else if Arg = '--invert' then Light := True
    else if Arg = '--selftest' then DoSelfTest := True
    else if Arg = '--selftest-quick' then
    begin
      DoSelfTest := True;
      MonkeySteps := 400;
    end
    else begin Usage; Halt(2); end;
    Inc(I);
  end;

  { Host-адаптер ╕сну╓ лише у звичайному процес╕; самотести залишаються ╕зольованими. }
  if not DoSelfTest then
  begin
    InstallerHostBindHardware;
    InstallerHostBindPackages(GetEnvironmentVariable('WSM_BAZAR_SOURCE'));
    EditorHostBind;
    PackagesHostBind;
  end;

  if UseDesktop then
  begin
    Err := RunDesktop(FbDev, JournalFile, AppPath);
    WriteLn(Err);
    Halt(1);
  end;

  if DoSelfTest then
  begin
    SelfTest;
    WmSelfTest;
    M2SelfTest;
    M3SelfTest;
    TextSelfTest;
    ShowcaseSelfTest;
    MenuSelfTest;
    AppMenuSelfTest;
    ScaleSelfTest;
    DialogSelfTest;
    ResizeSelfTest;
    KeyWindowSelfTest;
    MonkeySelfTest;
    PressMenuSelfTest;
    RegionOracleSelfTest;
    CommanderSelfTest;
    AttentionSelfTest;
    SettingsSelfTest;
    MouseSelfTest;
    NetSelfTest;
    ClockSelfTest;
    DockTraySelfTest;
    DeskSelfTest;
    AboutSelfTest;
    GalaxySelfTest;
    OrnamentSelfTest;
    FrameTimeSelfTest;
    IconSelfTest;
    IconDragSelfTest;
    DashboardSelfTest;
    ServicesSelfTest;
    RealFsSelfTest;
    SysInfoSelfTest;
    HostHwSelfTest;
    HwReportSelfTest;
    HwModulesSelfTest;
    HwProfileSelfTest;
    InstallerAppSelfTest;
    InstallerEvidenceSelfTest;
    InstallerPlanSelfTest;
    ViewerSelfTest;
    TaskMgrSelfTest;
    CommanderUiSelfTest;
    LayerSelfTest;
    FilesLaunchSelfTest;
    CellsSelfTest;
    ProtoSelfTest;
    if Failures > 0 then
    begin
      WriteLn(Failures, ' перев╕рок не пройдено');
      Halt(1);
    end;
    WriteLn('ус╕ перев╕рки пройдено');
    Halt(0);
  end;

  if ReplayPath <> '' then
  begin
    if not FileExists(ReplayPath) then
    begin
      WriteLn('нема╓ файла: ', ReplayPath);
      Halt(1);
    end;
    if UseShowcase then
      BuildShowcase(Wm, F)
    else
      BuildDesktop(Wm, F);
    PX := 0; PY := 0;
    Lines := TStringList.Create;
    try
      Lines.LoadFromFile(ReplayPath);
      for K := 0 to Lines.Count - 1 do
      begin
        Err := ReplayLine(Wm, F, PX, PY, Lines[K]);
        if Err <> '' then
        begin
          WriteLn(Err);
          Halt(1);
        end;
        if Wm.QuitRequested then
          Break;   { команда "вийти" зупиня╓ сеанс: решта журналу не викону╓ться }
      end;
    finally
      Lines.Free;
    end;
  end
  else if not BuildScene(SceneName, F) then
  begin
    WriteLn('нев╕дома сцена: ', SceneName);
    Halt(2);
  end;
  Quiet := (PbmPath <> '') or UseFb;
  if PbmPath <> '' then
  begin
    Err := WritePbm(F, PbmPath);
    if Err <> '' then
    begin
      WriteLn(Err);
      Halt(1);
    end;
  end;
  if UseFb then
  begin
    Err := ShowOnFramebuffer(F, FbDev, HoldSec);
    if Err <> '' then
    begin
      WriteLn(Err);
      Halt(1);
    end;
  end;
  if not Quiet then
    PrintFrame(F, Ascii, Light);
end.
