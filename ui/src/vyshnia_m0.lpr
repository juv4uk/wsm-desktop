{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  vyshnia-m0: демонстрація і перевірка ядра UI (віха M0, #948).

    vyshnia-m0                         сцена desktop у терміналі
    vyshnia-m0 --scene rect|empty      інша сцена
    vyshnia-m0 --pbm FILE              записати кадр у PBM (існуючий файл не чіпає)
    vyshnia-m0 --ascii                 без Unicode-блоків (для старих терміналів)
    vyshnia-m0 --invert                для світлого фону термінала
    vyshnia-m0 --selftest              перевірки відсікання й формату
    vyshnia-m0 --selftest-quick        ті самі, але коротша "мавпа" (швидка перевірка на хості)
    vyshnia-m0 --fb [ПРИСТРІЙ]         показати у фреймбуфері Linux (типово /dev/fb0)
    vyshnia-m0 --desktop [ПРИСТРІЙ]    інтерактивно: вікна й миша на фреймбуфері Linux
    vyshnia-m0 --x11                   той самий живий стіл у вікні X11 (WSL, Linux)
    vyshnia-m0 --x11 --agent           стіл, яким може керувати агент (локальний MCP)
    vyshnia-m0 --mcp                   міст MCP-клієнта до такого столу (stdio)
    vyshnia-m0 --journal ФАЙЛ          з --desktop: дописувати події (миша, клавіатура) у журнал
    vyshnia-m0 --replay ФАЙЛ           виконати записаний журнал і показати підсумковий кадр
    vyshnia-m0 --showcase              з --replay: на кадрі показу 480x270 із текстом (як у --desktop)
    vyshnia-m0 --hold N                тримати кадр N секунд (типово без кінця)

  Коди виходу: 0 успіх, 1 помилка перевірки чи запису, 2 помилка використання.
}
program vyshnia_m0;

{$mode objfpc}{$H+}{$X+}{$CODEPAGE UTF8}
{ Модулі поза текою програми. Редактор передає цей шлях компілятору для всіх
  модулів, тож Вишню можна зібрати з її ж редактора клавішею F9. }
{$UNITPATH ../../tools/pascal}
{$UNITPATH ../../tools/pascal/kistochka}

uses
  vy_wm_about, vy_wm_pages, vy_wm_panels, vy_wm_types,
  {$IFDEF WINDOWS}Windows,{$ENDIF}
  {$IFDEF UNIX}BaseUnix, cwstring,{$ENDIF}
  SysUtils, Classes, vy_os_types, vy_os, vy_region, vy_frame, vy_out, vy_scene, vy_fb, vy_wm, vy_wm_settings, vy_bootlist, vy_idle, vy_tail, vy_editor, vy_replay, vy_agent_host, vy_run,
  vy_events, vy_access, vy_cmd, vy_input, vy_text, vy_cells, vy_proto, vy_proc, vy_ctrl, vy_core, vy_fm, vy_layout, vy_screen, vy_settings, vy_net, vy_clock, vy_galaxy, vy_star, vy_ornament, vy_seed, vy_frametime, vy_icons, vy_shepherd, vy_realfs, vy_sysinfo, vy_install_app, vy_install_host, vy_install_pkgs_host, vy_install_image_host, vy_editor_host, vy_editor_syntax, vy_packages_host, vy_install_hw, vy_hw_sysfs, vy_hw_report, vy_hw_modules, vy_hw_profile, vy_install_dlg, vy_install, vy_install_plan, vy_dock, vy_wm_menu, vy_wm_dock, vy_wm_star;

var
  Failures: LongInt = 0;
  MonkeySteps: LongInt = 3000;     { --selftest-quick робить їх менше: швидка перевірка на хості }

{ Порівнюємо байти, а не локальні кодові сторінки: ці очікувані UTF-8
  послідовності мають бути однаковими на Linux і Windows. }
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
  Check('stride 10 пікселів = 2 байти', F.Stride = 2);
  Check('новий кадр білий', CountBlack(F) = 0);
  FrameSet(F, 0, 0, True);
  Check('піксель (0,0) = старший біт першого байта', F.Bits[0] = $80);
  FrameSet(F, 9, 0, True);
  Check('піксель (9,0) = біт 6 другого байта', F.Bits[1] = $40);
  FrameSet(F, -1, 0, True);
  FrameSet(F, 10, 0, True);
  FrameSet(F, 0, -1, True);
  FrameSet(F, 0, 4, True);
  Check('піксель поза кадром ігнорується', CountBlack(F) = 2);
  Check('читання поза кадром = білий', not FrameGet(F, 99, 99));
  FillRect(F, -5, -5, 100, 100, PatBlack);
  Check('заливка більша за кадр відсікається', CountBlack(F) = 40);
  Padding := True;
  for Y := 0 to 3 do
    if (F.Bits[Y * 2 + 1] and $3F) <> 0 then
      Padding := False;
  Check('біти-заповнювачі рядка лишаються нулями', Padding);
  FillRect(F, 5, 5, 5, 5, PatBlack);
  FillRect(F, 3, 3, 2, 2, PatBlack);
  Check('порожній і від''ємний прямокутник нічого не міняють', CountBlack(F) = 40);
  FrameInit(F, 0, 0);
  FillRect(F, 0, 0, 10, 10, PatBlack);
  Check('кадр 0x0 не падає', Length(F.Bits) = 0);
  FrameInit(F, 16, 16);
  FillRect(F, 0, 0, 16, 16, PatGray50);
  Check('сіре 50% = рівно половина пікселів', CountBlack(F) = 128);
  FrameInit(F, 16, 16);
  FillRect(F, 3, 0, 11, 8, PatGray50);
  Check('візерунок прив''язаний до глобальних координат', FrameGet(F, 3, 0) = FrameGet(F, 11, 8));
  { фреймбуфер: 32 біти XRGB }
  Info.Width := 240; Info.Height := 170; Info.Bpp := 32; Info.Stride := 240 * 4;
  Info.RedOff := 16; Info.RedLen := 8; Info.GreenOff := 8; Info.GreenLen := 8;
  Info.BlueOff := 0; Info.BlueLen := 8;
  Check('упаковка білого в XRGB8888', PackRgb(Info, 255, 255, 255) = $00FFFFFF);
  Check('упаковка R у XRGB8888', PackRgb(Info, 255, 0, 0) = $00FF0000);
  Info.Bpp := 16; Info.RedOff := 11; Info.RedLen := 5; Info.GreenOff := 5; Info.GreenLen := 6;
  Info.BlueOff := 0; Info.BlueLen := 5;
  Check('упаковка білого в RGB565', PackRgb(Info, 255, 255, 255) = $FFFF);
  FrameInit(F, 120, 80);
  Info.Width := 359; Info.Height := 250;
  Check('екран менший за 3x масштаб лишає 2x', FbScale(Info, F, Sc, Ox, Oy) and (Sc = 2));
  Info.Width := 100;
  Check('екран менший за кадр відхиляється', not FbScale(Info, F, Sc, Ox, Oy));
  Info.Width := 480; Info.Height := 320; Info.Bpp := 32; Info.Stride := 480 * 4;
  Info.RedOff := 16; Info.RedLen := 8; Info.GreenOff := 8; Info.GreenLen := 8;
  Info.BlueOff := 0; Info.BlueLen := 8;
  FbScale(Info, F, Sc, Ox, Oy);
  Check('масштаб 4x центрується без зсуву', (Sc = 4) and (Ox = 0) and (Oy = 0));
  FrameSet(F, 0, 0, True);
  SetLength(Buf, Info.Stride * Info.Height);
  Check('малювання в пам''ять', RenderToBuffer(Info, F, @Buf[0]));
  Check('чорний піксель кадру = колір інку в усіх 4x4', (Buf[0] = InkB) and (Buf[3 * Info.Stride + 12] = InkB));
  Check('наступний піксель = колір паперу', Buf[16] = PaperB);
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

{ Виконує сценарій і перевіряє: малювання по областях == повне малювання. }
var
  ShowMode: Boolean = False;   { RunScript на кадрі показу 480x270 замість малого }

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
  Check('регіональне малювання == повне: ' + Name, Result);
end;

procedure WmSelfTest;
var
  Wm: TWm;
  Final, Whole: TFrame;
  R: TRegion;
begin
  { області }
  SetLength(R, 0);
  RgnAddRect(R, MakeRect(0, 0, 10, 10));
  RgnAddRect(R, MakeRect(5, 5, 15, 15));
  Check('об''єднання не дублює пікселі', RgnArea(R) = 100 + 100 - 25);
  RgnSubtractRect(R, MakeRect(0, 0, 100, 7));
  Check('віднімання зменшує площу', RgnArea(R) = 95);
  RgnIntersectRect(R, MakeRect(0, 0, 8, 8));
  Check('перетин обрізає область', RgnArea(R) = 8 * 1);
  Check('точка в області', RgnContains(R, 3, 7) and (not RgnContains(R, 3, 6)));

  { сцена M0 по областях збігається з еталоном }
  BuildDesktop(Wm, Final);
  FrameInit(Whole, SceneWidth, SceneHeight);
  WmPaintReference(Wm, Whole);
  Check('сцена за областями == повне малювання', SameFrames(Final, Whole));

  { перетягування переднього вікна за заголовок }
  RunScript('перетягування', ['m 30 47', 'd', 'm 50 30', 'm 60 40', 'u'], Wm, Final);
  Check('вікно зсунулося на (+30,-7)', (Wm.Win[2].X = 52) and (Wm.Win[2].Y = 37));
  { піднімання заднього вікна кліком по тілу }
  RunScript('піднімання', ['m 15 40', 'd', 'u'], Wm, Final);
  Check('заднє вікно стало переднім', (Wm.Win[2].X = 8) and (Wm.Win[2].Y = 16) and (Wm.Count = 3));
  { закриття }
  RunScript('закриття', ['m 57 48', 'd', 'u'], Wm, Final);
  Check('вікно закрито', Wm.Count = 2);
  { межі екрана }
  RunScript('межі', ['m 30 47', 'd', 'm 400 400', 'u'], Wm, Final);
  Check('вікно не виходить за екран', (Wm.Win[2].X = 120 - 44 - 2) and (Wm.Win[2].Y = 80 - 30 - 2));
  RunScript('над стрічкою меню', ['m 30 47', 'd', 'm 30 -50', 'u'], Wm, Final);
  Check('вікно не заходить на стрічку меню', Wm.Win[2].Y = MenuBarH);
  { складний сеанс }
  RunScript('складний сеанс',
    ['m 70 50', 'd', 'u', 'm 50 32', 'd', 'm 20 25', 'm 10 60', 'u',
     'm 15 20', 'd', 'm 90 50', 'u', 'm 5 5', 'd', 'u'], Wm, Final);
  { розгортання переднього вікна кнопкою у заголовку }
  RunScript('розгортання', ['m 50 48', 'd', 'u'], Wm, Final);
  Check('вікно розгорнуто під стрічкою меню',
        Wm.Win[2].Maxed and (Wm.Win[2].X = 0) and (Wm.Win[2].Y = MenuBarH) and
        (Wm.Win[2].W = 120) and (Wm.Win[2].H = 80 - MenuBarH));
  { розгорнуте вікно не тягнеться }
  RunScript('розгорнуте не тягнеться', ['m 50 48', 'd', 'u', 'm 30 15', 'd', 'm 60 40', 'u'], Wm, Final);
  Check('розгорнуте вікно лишилось на місці', Wm.Win[2].Maxed and (Wm.Win[2].X = 0) and (Wm.Win[2].Y = MenuBarH));
  { відновлення кнопкою зі стрічки меню }
  RunScript('відновлення', ['m 50 48', 'd', 'u', 'm 104 5', 'd', 'u'], Wm, Final);
  Check('вікно відновлено на старе місце',
        (not Wm.Win[2].Maxed) and (Wm.Win[2].X = 22) and (Wm.Win[2].Y = 44) and
        (Wm.Win[2].W = 44) and (Wm.Win[2].H = 30));
  { закриття розгорнутого вікна кнопкою зі стрічки меню }
  RunScript('закриття розгорнутого', ['m 50 48', 'd', 'u', 'm 112 5', 'd', 'u'], Wm, Final);
  Check('розгорнуте вікно закрито', Wm.Count = 2);
  { розгортання заднього вікна піднімає його }
  RunScript('розгортання заднього', ['m 80 32', 'd', 'u'], Wm, Final);
  Check('заднє вікно розгорнуто й стало переднім', Wm.Win[2].Maxed and (Wm.Win[2].SX = 40) and (Wm.Win[2].SW = 56));
  { клік у стрічку меню без розгорнутого вікна нічого не робить }
  BuildDesktop(Wm, Final);
  RunScript('стрічка меню без розгорнутого', ['m 104 5', 'd', 'u'], Wm, Final);
  Check('стрічка меню не чіпає вікон', (Wm.Count = 3) and (Wm.Win[2].X = 22));
  { послідовність розгортань і відновлень }
  RunScript('розгортання й відновлення по черзі',
    ['m 50 48', 'd', 'u', 'm 104 5', 'd', 'u', 'm 80 32', 'd', 'u', 'm 104 5', 'd', 'u',
     'm 15 40', 'd', 'u', 'm 12 18', 'd', 'u'], Wm, Final);
  { клік повз вікна не змінює порядок }
  BuildDesktop(Wm, Final);
  RunScript('клік повз вікна', ['m 110 70', 'd', 'u'], Wm, Final);
  Check('порядок вікон не змінився', (Wm.Count = 3) and (Wm.Win[2].X = 22));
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
  { клавіші й записи журналу }
  Check('alt+f4 розбирається', ParseBinding('alt+f4', Key, Mods) and (Key = kF1 + 3) and (Mods = modAlt));
  Check('super+up розбирається', ParseBinding('super+up', Key, Mods) and (Key = kUp) and (Mods = modSuper));
  Check('порядок модифікаторів довільний', ParseBinding('Shift+Ctrl+F10', Key, Mods) and (Key = kF1 + 9) and (Mods = modCtrl or modShift));
  Check('текст прив''язки канонічний', BindingText(Key, Mods) = 'ctrl+shift+f10');
  Check('порожня й хибна клавіша відхиляються',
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
  Check('запис події й назад без втрат', Ok);
  Ok := True;
  for J := 0 to High(AllKeys) do
  begin
    K := AllKeys[J];
    Ok := Ok and ParseBinding(BindingText(K, modCtrl or modAlt), Key, Mods) and (Key = K) and (Mods = modCtrl or modAlt);
  end;
  Check('кожна клавіша переживає запис і розбір (зокрема коди понад 255)', Ok);
  Check('рядок k без клавіші відхиляється', LineToEvent('k', 0, 0, E) <> '');
  Check('невідома клавіша відхиляється', LineToEvent('k ctrl+щ', 0, 0, E) <> '');
  Check('Linux: Ctrl і Alt це модифікатори, W це клавіша',
        (LinuxModifier(29) = modCtrl) and (LinuxModifier(56) = modAlt) and (LinuxKeyToKey(17) = Ord('w')) and
        (LinuxKeyToKey(68) = kF1 + 9) and (LinuxKeyToKey(15) = kTab) and (LinuxKeyToKey(999) = 0));

  { черга: переповнення це відмова, а не падіння }
  QueueInit(Q);
  Ok := True;
  for K := 1 to QueueCap do
    Ok := Ok and QueuePush(Q, MakeKey(kEsc, 0));
  Check('черга приймає стільки, скільки вміщує', Ok and (Q.Count = QueueCap));
  Check('переповнена черга відмовляє й рахує втрати', (not QueuePush(Q, MakeKey(kEsc, 0))) and (Q.Dropped = 1));
  Ok := True;
  for K := 1 to QueueCap do
    Ok := Ok and QueuePop(Q, E);
  Check('черга віддає все у порядку надходження', Ok and (not QueuePop(Q, E)));

  { реєстр команд: однаковий стандарт у всіх }
  RegInit(Reg);
  RegisterStandard(Reg);
  Check('стандартний набір зареєстровано (quit без клавіші)', Reg.Count = cmCount - 5);
  Check('нестандартна клавіша для "закрити" відхиляється', RegisterCommand(Reg, 'close', 'ctrl+q') <> '');
  RegInit(Reg);
  Check('"закрити" зі стандартною клавішею приймається', RegisterCommand(Reg, 'close', 'alt+f4') = '');
  Check('"закрити" двічі відхиляється', RegisterCommand(Reg, 'close', 'alt+f4') <> '');
  Check('"закрити" з ctrl+q відхиляється', RegisterCommand(Reg, 'close', 'ctrl+q') <> '');
  RegInit(Reg);
  Check('"закрити" з ctrl+q відхиляється й у чистому реєстрі', RegisterCommand(Reg, 'close', 'ctrl+q') <> '');
  Check('нестандартна команда не бере клавішу стандартної', RegisterCommand(Reg, 'save', 'alt+f4') <> '');
  Check('нестандартна команда з вільною клавішею приймається', RegisterCommand(Reg, 'save', 'ctrl+s') = '');
  Check('зайнята клавіша відхиляється', RegisterCommand(Reg, 'save-as', 'ctrl+s') <> '');
  Check('некоректна клавіша відхиляється', RegisterCommand(Reg, 'open', 'ctrl+') <> '');
  Check('порожня назва відхиляється', RegisterCommand(Reg, '', 'ctrl+o') <> '');

  { клавіатура в сцені: кожен сценарій має збігатися з повним малюванням }
  RunScript('alt+f4 закриває переднє вікно', ['k alt+f4'], Wm, Final);
  Check('переднє вікно закрито клавішею', (Wm.Count = 2) and (Wm.Win[1].X = 40));
  RunScript('super+up розгортає, повторно відновлює', ['k super+up'], Wm, Final);
  Check('розгорнуто клавішею', Wm.Win[2].Maxed);
  RunScript('super+up двічі', ['k super+up', 'k super+up'], Wm, Final);
  Check('відновлено клавішею', (not Wm.Win[2].Maxed) and (Wm.Win[2].X = 22) and (Wm.Win[2].W = 44));
  RunScript('alt+tab обходить вікна', ['k alt+tab'], Wm, Final);
  Check('найдальше вікно стало переднім', (Wm.Win[2].X = 8) and (Wm.Win[2].Y = 16));
  RunScript('alt+tab тричі повертає порядок', ['k alt+tab', 'k alt+tab', 'k alt+tab'], Wm, Final);
  Check('порядок після кола той самий', (Wm.Win[0].X = 8) and (Wm.Win[2].X = 22));
  RunScript('f10 відкриває меню', ['k f10'], Wm, Final);
  Check('меню відкрите на першому заголовку', Wm.MenuSel = 0);
  RunScript('стрілки ходять по меню', ['k f10', 'k right', 'k right', 'k right', 'k left'], Wm, Final);
  Check('вибір обернувся по колу й повернувся', Wm.MenuSel = 2);
  RunScript('esc закриває меню', ['k f10', 'k right', 'k esc'], Wm, Final);
  Check('меню закрите', Wm.MenuSel = -1);
  RunScript('f10 двічі', ['k f10', 'k f10'], Wm, Final);
  Check('f10 двічі закриває меню', Wm.MenuSel = -1);
  RunScript('клік закриває меню', ['k f10', 'm 110 70', 'd', 'u'], Wm, Final);
  Check('клік поза меню закрив його', Wm.MenuSel = -1);
  RunScript('стрілки без меню нічого не роблять', ['k left', 'k right', 'k esc'], Wm, Final);
  Check('стан не змінився', (Wm.Count = 3) and (Wm.MenuSel = -1) and (Wm.Win[2].X = 22));
  RunScript('меню над розгорнутим вікном', ['k super+up', 'k f10', 'k right', 'k esc', 'k super+up'], Wm, Final);
  Check('вікно відновлено після меню', not Wm.Win[2].Maxed);
  RunScript('закрити все клавішею', ['k alt+f4', 'k alt+f4', 'k alt+f4', 'k alt+f4', 'k alt+tab', 'k super+up'], Wm, Final);
  Check('порожній екран переживає клавіші', Wm.Count = 0);
  RunScript('змішаний сеанс',
    ['m 30 47', 'd', 'm 50 30', 'u', 'k alt+tab', 'k super+up', 'k f10', 'k right', 'm 104 5', 'd', 'u',
     'k alt+f4', 'k alt+tab'], Wm, Final);
  Check('змішаний сеанс дав очікуваний стан', (Wm.Count = 2) and (Wm.MenuSel = -1));
  Err := ReplayLine(Wm, Final, K, Key, 'k ctrl+щ');
  Check('хибна клавіша в журналі відхиляється', Err <> '');
end;

procedure ShowcaseSelfTest;
var
  Wm: TWm;
  Final: TFrame;
begin
  ShowMode := True;
  RunScript('показ: початковий кадр', [], Wm, Final);
  Check('показ: три вікна з назвами', (Wm.Count = 3) and (Wm.Win[2].Title = 'Про систему') and (Wm.MenuName[0] = 'Файл'));
  RunScript('показ: перетягування за назву', ['m 200 26', 'd', 'm 240 60', 'u'], Wm, Final);
  Check('показ: вікно зсунулось на (+40,+34)', (Wm.Win[2].X = 200) and (Wm.Win[2].Y = 56));
  RunScript('показ: розгортання, назва у стрічці', ['m 284 26', 'd', 'u'], Wm, Final);
  Check('показ: вікно розгорнуто', Wm.Win[2].Maxed);
  RunScript('показ: згортання й спливання дока',
    ['m 276 26', 'd', 'u', 'm 160 539', 'm 38 532', 'd', 'u'], Wm, Final);
  Check('показ: згорнуте вікно повернуто з плитки', (not Wm.Win[2].Minimized) and (Wm.Win[2].Id = 3) and Wm.DockOpen);
  RunScript('показ: меню з текстом', ['k f10', 'k right'], Wm, Final);
  Check('показ: вибрано другий заголовок', Wm.MenuSel = 1);
  RunScript('показ: усе разом',
    ['m 284 26', 'd', 'u', 'k f10', 'k right', 'k super', 'm 100 532', 'd', 'u', 'k super', 'k esc'], Wm, Final);
  Check('показ: змішаний сеанс завершився', Wm.MenuSel = -1);
  RunScript('показ: alt+tab і наведення на док',
    ['k alt+tab', 'k alt+tab', 'm 60 532', 'm 60 539'], Wm, Final);
  Check('показ: порядок вікон змінився й док відкрито', (Wm.Win[2].Id = 2) and Wm.DockOpen);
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
  { Text - ShortString[63], тож ліміт байтовий: 13 літер кирилиці й
    пробіл - це 27 байтів UTF-8. Перевіряємо і цілісність рядка, і бюджет. }
  Check('меню: довгі кириличні рядки не обрізаються (байтовий ліміт ShortString)',
        (W0.MenuItems[2, 1].Text = 'Наступне вікно') and (Length(W0.MenuItems[2, 1].Text) = 27));
  W0.Win[0].Title := 'Дуже довга назва вікна для перевірки меж';
  Check('меню: назва вікна на 40 літер ціла', W0.Win[0].Title = 'Дуже довга назва вікна для перевірки меж');
  Check('меню: закритий список має порожній прямокутник', (R.R = R.L) or (R.B = R.T));

  RunScript('меню: F10 і v відкривають список', ['k f10', 'k down'], Wm, Final);
  Check('меню: список відкрито на першому пункті', Wm.MenuOpen and (Wm.MenuSel = 0) and (Wm.MenuItem = 0));
  R := DropRect(Wm);
  Check('меню: список під заголовком, тінь виходить на 2 пікселі', (R.T = MenuBarH) and (R.R - R.L > 40));
  RunScript('меню: Enter виконує "Закрити вікно"', ['k f10', 'k down', 'k enter'], Wm, Final);
  Check('меню: вікно закрито, меню закрите', (Wm.Count = 2) and (Wm.MenuSel = -1) and (not Wm.MenuOpen));
  RunScript('меню: v пропускає розділювач і вимкнений пункт', ['k f10', 'k down', 'k down', 'k down'], Wm, Final);
  Check('меню: лишився єдиний придатний пункт', Wm.MenuItem = 0);
  RunScript('меню: у "Правці" усі пункти вимкнені', ['k f10', 'k right', 'k down', 'k enter'], Wm, Final);
  Check('меню: нічого не вибрано, нічого не виконано, список лишився', Wm.MenuOpen and (Wm.MenuItem = -1) and (Wm.Count = 3));
  RunScript('меню: vv Enter у "Вікні" дає наступне вікно',
    ['k f10', 'k right', 'k right', 'k down', 'k down', 'k enter'], Wm, Final);
  Check('меню: переднє вікно змінилось', (Wm.Win[2].Id <> 3) and (Wm.MenuSel = -1));
  RunScript('меню: ^ з першого йде на останній придатний, Enter його виконує',
    ['k f10', 'k right', 'k right', 'k down', 'k up', 'k enter'], Wm, Final);
  Check('меню: док закріплено пунктом "Док"', Wm.DockPinned);
  RunScript('меню: Esc спершу закриває список', ['k f10', 'k down', 'k esc'], Wm, Final);
  Check('меню: список закрито, заголовок лишився', (not Wm.MenuOpen) and (Wm.MenuSel = 0));
  RunScript('меню: другий Esc закриває меню', ['k f10', 'k down', 'k esc', 'k esc'], Wm, Final);
  Check('меню: усе закрито', (Wm.MenuSel = -1) and (not Wm.MenuOpen));
  RunScript('меню: -> при відкритому списку відкриває сусідній', ['k f10', 'k down', 'k right'], Wm, Final);
  Check('меню: відкрито "Правка"', Wm.MenuOpen and (Wm.MenuSel = 1) and (Wm.MenuItem = -1));
  RunScript('меню: Enter на заголовку відкриває список', ['k f10', 'k enter'], Wm, Final);
  Check('меню: список відкрито Enter-ом', Wm.MenuOpen and (Wm.MenuItem = 0));

  RunScript('меню: клік по заголовку "Вікно"', ['m ' + P(XV) + ' 4', 'd', 'u'], Wm, Final);
  Check('меню: список "Вікна" відкрито мишею', Wm.MenuOpen and (Wm.MenuSel = 2));
  RunScript('меню: наведення виділяє пункт', ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XV + 6) + ' ' + P(YI + 11)], Wm, Final);
  Check('меню: виділено другий пункт', Wm.MenuItem = 1);
  RunScript('меню: наведення на розділювач знімає виділення',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XV + 6) + ' ' + P(YI + 11), 'm ' + P(XV + 6) + ' ' + P(YI + 22)], Wm, Final);
  Check('меню: на розділювачі нічого не виділено', Wm.MenuItem = -1);
  RunScript('меню: клік по пункту виконує команду',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XV + 6) + ' ' + P(YI + 11), 'd', 'u'], Wm, Final);
  Check('меню: "Наступне вікно" виконано й меню закрито', (Wm.Win[2].Id <> 3) and (Wm.MenuSel = -1));
  RunScript('меню: клік по вимкненому пункту нічого не робить',
    ['m ' + P(XP) + ' 4', 'd', 'u', 'm ' + P(XP + 6) + ' ' + P(YI), 'd', 'u'], Wm, Final);
  Check('меню: список лишився відкритим, нічого не змінилось', Wm.MenuOpen and (Wm.MenuSel = 1) and (Wm.Count = 3));
  RunScript('меню: повторний клік по заголовку закриває',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'd', 'u'], Wm, Final);
  Check('меню: закрито повторним кліком', (Wm.MenuSel = -1) and (not Wm.MenuOpen));
  RunScript('меню: клік по вікну поза списком закриває і доходить до вікна',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm 40 50', 'd', 'u'], Wm, Final);
  Check('меню: закрито, "Нотатки" піднято', (Wm.MenuSel = -1) and (Wm.Win[2].Id = 1));
  RunScript('меню: наведення на сусідній заголовок перемикає список',
    ['m ' + P(XV) + ' 4', 'd', 'u', 'm ' + P(XF) + ' 4'], Wm, Final);
  Check('меню: тепер "Файл"', Wm.MenuOpen and (Wm.MenuSel = 0));
  RunScript('меню: "Закрити вікно" мишею',
    ['m ' + P(XF) + ' 4', 'd', 'u', 'm ' + P(XF + 6) + ' ' + P(YI), 'd', 'u'], Wm, Final);
  Check('меню: вікно закрито мишею', (Wm.Count = 2) and (Wm.MenuSel = -1));
  RunScript('меню: список поверх згорнутого дока',
    ['k super', 'm ' + P(XV) + ' 4', 'd', 'u', 'k down'], Wm, Final);
  RunScript('меню: список над розгорнутим вікном',
    ['k super+up', 'k f10', 'k right', 'k right', 'k down'], Wm, Final);
  Check('меню: розгорнуте вікно під списком', Wm.Win[2].Maxed and Wm.MenuOpen);
  RunScript('меню: список під час перетягування вікна не ламає перемальовування',
    ['m 40 24', 'd', 'k f10', 'k down', 'm 80 70', 'u'], Wm, Final);
  RunScript('вихід: ctrl+q більше не виходить', ['k ctrl+q'], Wm, Final);
  Check('вихід: ctrl+q нічого не робить, вікна на місці', (not Wm.QuitRequested) and (Wm.Count = 3));
  RunScript('вихід: з вікна "Увага"', ['k ctrl+alt+del', 'k shift+tab', 'k enter'], Wm, Final);
  Check('вихід: прапор виставлено, вікна на місці', Wm.QuitRequested and (Wm.Count = 3));
  RunScript('вихід: Файл -> Вийти з клавіатури', ['k f10', 'k down', 'k down'], Wm, Final);
  Check('вихід: пункт "Вийти" вибирається (більше не вимкнений)', Wm.MenuItem = 2);
  RunScript('вихід: Enter на "Вийти"', ['k f10', 'k down', 'k down', 'k enter'], Wm, Final);
  Check('вихід: меню виконало команду, меню закрите', Wm.QuitRequested and (Wm.MenuSel = -1));
  RunScript('вихід: мишею', ['m ' + P(XF) + ' 4', 'd', 'u', 'm ' + P(XF + 6) + ' ' + P(YI + 22), 'd', 'u'], Wm, Final);
  Check('вихід: клік по "Вийти"', Wm.QuitRequested);
  RunScript('без команди вихід не просить', ['k f10', 'k down', 'k esc'], Wm, Final);
  Check('вихід: за замовчуванням прапора немає', not Wm.QuitRequested);
  ShowMode := False;
end;

procedure AppMenuSelfTest;
var
  Wm: TWm;
  Final: TFrame;
  App, Cmd: LongInt;
begin
  ShowMode := True;
  RunScript('програми: на старті активна "Про систему", її меню з "Правкою"', [], Wm, Final);
  Check('програми: активна програма 3 і її меню', (ActiveApp(Wm) = 3) and (Wm.MenuApp = 3) and (Wm.MenuName[1] = 'Правка'));
  RunScript('програми: клік по "Журналу" міняє меню на його', ['m 110 120', 'd', 'u'], Wm, Final);
  Check('програми: меню Журналу без "Правки", "Вікно" зсунулось на друге місце', (Wm.MenuApp = 2) and (Wm.MenuName[1] = 'Вікно') and (Wm.MenuName[2] = '') and (MenuTitleCount(Wm) = 2));
  Check('програми: у "Файлі" Журналу пункт програми', (Wm.MenuItems[0, 0].Text = 'Очистити журнал') and (Wm.MenuItems[0, 0].Cmd = CmdAppBase + 1));
  RunScript('програми: пункт програми іде їй у чергу, а не системі', ['m 110 120', 'd', 'u', 'k f10', 'k down', 'k enter'], Wm, Final);
  Check('програми: команда в черзі від програми 2',
        WmTakeAppCmd(Wm, App, Cmd) and (App = 2) and (Cmd = CmdAppBase + 1) and (Wm.AppCmdN = 0) and (not Wm.QuitRequested));
  Check('програми: порожня черга нічого не дає', not WmTakeAppCmd(Wm, App, Cmd));
  RunScript('програми: відкритий список закривається при зміні активної програми',
    ['k f10', 'k down', 'k right', 'k down', 'k enter'], Wm, Final);
  RunScript('програми: alt+tab, коли список відкрито, лишає меню цілим',
    ['k f10', 'k down', 'k alt+tab'], Wm, Final);
  Check('програми: після alt+tab меню відповідає активній програмі', Wm.MenuApp = ActiveApp(Wm));
  RunScript('програми: без вікон меню стола', ['k alt+f4', 'k alt+f4', 'k alt+f4'], Wm, Final);
  Check('програми: стіл має лише "Файл" і "Вікно"',
        (Wm.Count = 0) and (Wm.MenuApp = 0) and (Wm.MenuName[0] = 'Файл') and (Wm.MenuName[1] = 'Вікно') and (Wm.MenuName[2] = '') and (Wm.MenuCount[0] = 4));
  RunScript('програми: клік по "Нотатках" міняє меню на їхнє', ['m 30 60', 'd', 'u'], Wm, Final);
  Check('програми: після кліку по "Нотатках" меню Нотаток', Wm.MenuApp = 1);
  ShowMode := False;
end;

var
  GTest: TCellGrid;

{ Кадр у справжніх пікселях (Scale > 1): логічні розміри ті самі, малювання по частинах дає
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
  Check('кадр x3: фізичні й логічні розміри',
        (G.Width = ShowcaseWidth * 3) and (FrameW(G) = ShowcaseWidth) and (FrameH(G) = ShowcaseHeight));
  WmPaintAll(Wm, G);
  Check('кадр x3: чорні пікселі є', FrameGetPhys(G, 3, 3) or FrameGetPhys(G, 100, 14) or FrameGetPhys(G, 300, 300) or (Length(G.Bits) > 0));
  FrameInitScaled(H, ShowcaseWidth, ShowcaseHeight, 3);
  Mid := ShowcaseWidth div 2;
  SetLength(D, 0);
  RgnAddRect(D, MakeRect(0, 0, Mid, ShowcaseHeight));
  WmPaint(Wm, H, D);
  SetLength(D, 0);
  RgnAddRect(D, MakeRect(Mid, 0, ShowcaseWidth, ShowcaseHeight));
  WmPaint(Wm, H, D);
  Check('кадр x3: регіональне малювання == повне', SameFrames(G, H));
  Check('кадр x3: піксель логічного кадру = блок 3x3',
        FrameGet(G, 20, 30) = FrameGetPhys(G, 61, 91));
end;

{ Діалог з елементів керування: фокус, текст, список, прапорець, кнопки, клік, малювання у вікні. }
procedure DialogSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Dlg: TDialog;
  D: TRegion;
begin
  BuildDialogScene(Wm, F, Dlg);
  Check('діалог: фокус на першому елементі (поле)', (Dlg.Focus = 1) and (Dlg.Ctl[1].Kind = ckText));
  SetLength(D, 0);
  Check('діалог: клавіша a дописується в поле', WmDialogKey(Wm, Ord('a'), 0, D) and
        (DlgFieldText(Dlg, 1) = 'Нотаткаa'));
  Check('діалог: Backspace видаляє символ', WmDialogKey(Wm, kBackspace, 0, D) and
        (DlgFieldText(Dlg, 1) = 'Нотатка'));
  WmDialogKey(Wm, kBackspace, 0, D);
  Check('діалог: Backspace видаляє цілу українську літеру', DlgFieldText(Dlg, 1) = 'Нотатк');
  Check('діалог: пошкоджена область не порожня', Length(D) > 0);
  WmDialogKey(Wm, kTab, 0, D);
  Check('діалог: Tab переходить до списку', Dlg.Ctl[Dlg.Focus].Kind = ckList);
  WmDialogKey(Wm, kDown, 0, D);
  WmDialogKey(Wm, kDown, 0, D);
  Check('діалог: стрілки рухають вибір у списку', DlgListSel(Dlg, 3) = 2);
  WmDialogKey(Wm, kTab, 0, D);
  WmDialogKey(Wm, kSpace, 0, D);
  Check('діалог: пропуск перемикає прапорець', DlgChecked(Dlg, 4));
  WmDialogKey(Wm, kTab, Ord(modShift), D);
  Check('діалог: Shift+Tab повертає фокус назад', Dlg.Ctl[Dlg.Focus].Kind = ckList);
  Check('діалог: Esc дає команду скасування', WmDialogKey(Wm, kEsc, 0, D) and (DlgTakeResult(Dlg) = 2));
  Check('діалог: результат забирається один раз', DlgTakeResult(Dlg) = -1);
  Check('діалог: Enter натискає кнопку за замовчуванням', WmDialogKey(Wm, kEnter, 0, D) and
        (DlgTakeResult(Dlg) = 1));
  { клік: початок вмісту вікна (X+1, Y+TitleH) = (111, 70); кнопка "Скасувати" в (146,82) }
  Check('діалог: клік по кнопці', WmDialogClick(Wm, 111 + 160, 70 + 86, D) and (DlgTakeResult(Dlg) = 2));
  Check('діалог: клік по порожньому місці нічого не робить', not WmDialogClick(Wm, 111 + 2, 70 + 98, D));
  { малювання у кадрі x3 збігається з повним перемалюванням по частинах }
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 3);
  WmPaintAll(Wm, G);
  Check('діалог: у кадрі x3 вікно має чорні пікселі', FrameGetPhys(G, 111 * 3 + 40 * 3, (70 + 4) * 3));
end;

{ Ключове вікно окремо від верхнього (ідея Lisa): панель угорі не забирає клавіші й меню. }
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
  Check('ключове: без позначок ключове вікно це верхнє',
        (KeyTop(Wm) = 1) and (KeyTop(Wm) = ActiveTop(Wm)) and (ActiveApp(Wm) = 4));
  WmSetNoKey(Wm, Panel, True, D);
  Check('ключове: панель лишається згори', (ActiveTop(Wm) = 1) and (Wm.Win[1].Id = Panel));
  Check('ключове: клавіші й меню в нижчого вікна',
        (KeyTop(Wm) = 0) and (ActiveApp(Wm) = 3));
  Check('ключове: заголовки обох перемальовано', Length(D) > 0);
  SetLength(D, 0);
  WmSetNoKey(Wm, Panel, True, D);
  Check('ключове: повторна позначка нічого не пошкоджує', Length(D) = 0);
  WmSetNoKey(Wm, Panel, False, D);
  Check('ключове: зняття повертає клавіші панелі', (KeyTop(Wm) = 1) and (ActiveApp(Wm) = 4));
  WmSetNoKey(Wm, Panel, True, D);
  WmSetNoKey(Wm, Under, True, D);
  Check('ключове: коли всі без клавіш, ключового нема',
        (KeyTop(Wm) = -1) and (ActiveApp(Wm) = 0) and (ActiveTop(Wm) = 1));
end;

{ Зміна розміру перетягуванням кута: межі, мінімум, пошкоджена область, діалоги не змінюються. }
procedure ResizeSelfTest;
var
  Wm: TWm;
  D: TRegion;
  Dlg: TDialog;
begin
  WmInit(Wm, 200, 120);
  WmAdd(Wm, 20, 20, 80, 50, 2, 'Вікно', 0);
  SetLength(D, 0);
  WmPointerDown(Wm, 20 + 80 - 3, 20 + 50 - 3, D);
  Check('розмір: клік у куті починає зміну', Wm.Resizing and not Wm.Dragging);
  WmPointerMove(Wm, 20 + 80 - 3 + 30, 20 + 50 - 3 + 10, D);
  Check('розмір: вікно виросло слідом за мишею', (Wm.Win[0].W = 110) and (Wm.Win[0].H = 60));
  Check('розмір: положення не змінилось', (Wm.Win[0].X = 20) and (Wm.Win[0].Y = 20));
  Check('розмір: пошкоджена область не порожня', Length(D) > 0);
  WmPointerMove(Wm, 0, 0, D);
  Check('розмір: не менше мінімуму', (Wm.Win[0].W = MinWinW) and (Wm.Win[0].H = MinWinH));
  WmPointerMove(Wm, 5000, 5000, D);
  Check('розмір: не виходить за екран', (Wm.Win[0].X + Wm.Win[0].W + ShadowPx = 200) and
        (Wm.Win[0].Y + Wm.Win[0].H + ShadowPx = 120));
  WmPointerUp(Wm);
  Check('розмір: відпускання завершує', not Wm.Resizing);
  WmPointerMove(Wm, 10, 10, D);
  Check('розмір: після відпускання вікно не міняється', Wm.Win[0].W + Wm.Win[0].X + ShadowPx = 200);
  { заголовок, як і раніше, тягне вікно }
  WmPointerDown(Wm, Wm.Win[0].X + 10, Wm.Win[0].Y + 4, D);
  Check('розмір: заголовок тягне вікно, а не міняє розмір', Wm.Dragging and not Wm.Resizing);
  WmPointerUp(Wm);
  { діалог не має кута }
  WmInit(Wm, 300, 200);
  DlgInit(Dlg);
  WmAddDialog(Wm, 20, 20, 100, 60, @Dlg, 'Д', 0);
  WmPointerDown(Wm, 20 + 100 + 2 - 3, 20 + 10 + 60 + 1 - 3, D);
  Check('розмір: діалог кута не має', not Wm.Resizing);
end;

{ "Мавпа": тисячі випадкових подій. Після кожної: вікна в межах екрана, розміри не менші
  мінімуму, а часткове перемалювання за пошкодженою областю дає той самий кадр, що й повне. }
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
    { ctrl+q лише вимикає цикл; у тесті пропускаємо, щоб гра йшла далі }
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
        WmPaintAll(Wm, F);   { перезбираємо кадр, щоб не лічити одну помилку тисячу разів }
      end;
    end;
  end;
  Check('мавпа: вікна завжди в межах екрана й не менші за мінімум', Bad = 0);
  Check('мавпа: часткове перемалювання збігається з повним', Mismatch = 0);
end;

{ Меню мишею: потяг-і-відпусти, відпускання на заголовку й поза меню, галочки. }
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
  Check('меню: натискання на заголовку відкриває список', WmMenuPointerDown(Wm, TX, 3, D, A) and Wm.MenuOpen);
  Check('меню: натискання позначено для відпускання', Wm.MenuPress);
  Check('меню: відпускання на заголовку лишає список відкритим',
        WmMenuPointerUp(Wm, TX, 3, D, A) and Wm.MenuOpen and (A = -1));
  Check('меню: після відпускання позначка знята', not Wm.MenuPress);
  WmMenuClose(Wm, D);
  WmMenuPointerDown(Wm, TX, 3, D, A);
  R := DropRect(Wm);
  Check('меню: відпускання поза меню закриває',
        WmMenuPointerUp(Wm, R.R + 40, R.B + 40, D, A) and (not Wm.MenuOpen) and (A = -1));
  WmMenuPointerDown(Wm, TX, 3, D, A);
  R := DropRect(Wm);
  Check('меню: відпускання на пункті виконує його й закриває',
        WmMenuPointerUp(Wm, R.L + 8, MenuBarH + 5, D, A) and (A >= 0) and (not Wm.MenuOpen));
  Check('меню: без натискання на заголовок відпускання меню не чіпає',
        not WmMenuPointerUp(Wm, 10, 10, D, A));
  WmAppAddItem(Wm, 0, 0, 'Позначка', '', MiDisabled);
  WmAppCheckItem(Wm, 0, 0, Wm.Apps[0].MenuCount[0] - 1, True);
  Check('меню: галочка записується в меню програми', Wm.Apps[0].MenuItems[0, Wm.Apps[0].MenuCount[0] - 1].Checked);
  Check('меню: пункти без галочки чисті', not Wm.Apps[0].MenuItems[0, 0].Checked);
end;

{ Області проти "оракула": бітова карта 48x48. Випадкові прямокутники, усі операції. }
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
  Check('області: операції збігаються з бітовою картою, шматки не перетинаються', (Bad = 0) and (BadDisjoint = 0));
  Check('області: злиття не збільшує кількість шматків', Frag1 <= Frag0);
  Check('області: порожня область має порожній описаний прямокутник',
        RectIsEmpty(RgnBounds(nil)));
end;

{ Вишня Командер: модель на файловій системі в пам'яті. }
procedure CommanderSelfTest;
var
  Fs: TMemFs;
  FF: TFs;
  C: TCommander;
  E: TEntryArray;
  I: LongInt;
  Wm: TWm;
  D: TRegion;
begin
  MemFsInit(Fs);
  FF := MemFsAsFs(Fs);
  MemFsAddDir(Fs, '/Документи'); MemFsAddFile(Fs, '/Документи/лист.txt', 120);
  MemFsAddDir(Fs, '/Малюнки'); MemFsAddFile(Fs, '/Малюнки/вишня.pbm', 4000);
  MemFsAddFile(Fs, '/a.txt', 10); MemFsAddFile(Fs, '/b.txt', 20); MemFsAddDir(Fs, '/Архів');
  CommanderInit(C, FF);
  Check('командер: каталоги першими, потім за назвою',
        (C.Panel[0].E[0].IsDir) and (C.Panel[0].E[C.Panel[0].Count - 1].Name = 'b.txt') and
        (C.Panel[0].E[C.Panel[0].Count - 2].Name = 'a.txt'));
  Check('командер: у корені немає ".."', C.Panel[0].E[0].Name <> '..');
  CommanderMove(C, 0, 1);
  Check('командер: курсор рухається', C.Panel[0].Cursor = 1);
  CommanderMove(C, 0, 100);
  Check('командер: курсор не виходить за кінець', C.Panel[0].Cursor = C.Panel[0].Count - 1);
  CommanderHome(C, 0);
  CommanderEnter(C, 0);
  Check('командер: Enter входить у каталог', C.Panel[0].Path <> '/');
  Check('командер: у каталозі є ".."', C.Panel[0].E[0].Name = '..');
  CommanderUp(C, 0);
  Check('командер: назад у корінь і курсор на колишньому каталозі',
        (C.Panel[0].Path = '/') and (C.Panel[0].E[C.Panel[0].Cursor].Name = 'Архів'));
  { копіювання з лівої на праву }
  CommanderGoTo(C, 0, '/'); CommanderGoTo(C, 1, '/Архів');
  C.Panel[0].Cursor := 0;
  for I := 0 to C.Panel[0].Count - 1 do
    if C.Panel[0].E[I].Name = 'a.txt' then C.Panel[0].Cursor := I;
  Check('командер: запит копіювання збирає один елемент', CommanderRequestCopy(C) and (C.Pend.N = 1) and (C.Pend.Conflicts = 0));
  Check('командер: до підтвердження нічого не скопійовано', not FsExists(FF, '/Архів/a.txt'));
  CommanderConfirm(C);
  Check('командер: після підтвердження файл скопійовано', FsExists(FF, '/Архів/a.txt') and FsExists(FF, '/a.txt'));
  { конфлікт: існуюче не перезаписується }
  Check('командер: повторне копіювання знаходить конфлікт', CommanderRequestCopy(C) and (C.Pend.Conflicts = 1));
  CommanderConfirm(C);
  Check('командер: конфлікт пропущено, нічого не перезаписано', (C.LastSkipped = 1) and (C.LastDone = 0));
  { скасування запиту }
  CommanderRequestCopy(C); CommanderCancel(C);
  Check('командер: скасований запит нічого не лишає', C.Pend.Kind = opNone);
  { видалення йде в Кошик }
  Check('командер: запит видалення', CommanderRequestDelete(C));
  CommanderConfirm(C);
  Check('командер: файл у Кошику, а не стертий', (not FsExists(FF, '/a.txt')) and FsExists(FF, '/Кошик/a.txt'));
  Check('командер: скасування повертає видалене', CommanderUndo(C) and FsExists(FF, '/a.txt') and (not FsExists(FF, '/Кошик/a.txt')));
  { відмітка пробілом і переміщення двох }
  CommanderGoTo(C, 0, '/'); C.Active := 0;
  C.Panel[0].Cursor := 0;
  for I := 0 to C.Panel[0].Count - 1 do
    if C.Panel[0].E[I].Name = 'b.txt' then C.Panel[0].Cursor := I;
  CommanderKeyDown(C, kSpace, 0);
  Check('командер: пробіл позначає елемент', C.Panel[0].Marked[C.Panel[0].Count - 1]);
  C.Panel[0].Cursor := 0;
  for I := 0 to C.Panel[0].Count - 1 do
    if C.Panel[0].E[I].Name = 'a.txt' then C.Panel[0].Cursor := I;
  CommanderKeyDown(C, kSpace, 0);
  Check('командер: запит переміщення бере позначені',
        CommanderRequestMove(C) and (C.Pend.N = 2));
  CommanderConfirm(C);
  Check('командер: файли переміщено', FsExists(FF, '/Архів/b.txt') and (not FsExists(FF, '/b.txt')));
  Check('командер: скасування переміщення повертає обидва', CommanderUndo(C) and FsExists(FF, '/b.txt') and FsExists(FF, '/a.txt'));
  { створення каталогу }
  Check('командер: некоректна назва відхилена', (not CommanderRequestMkDir(C, '')) and (not CommanderRequestMkDir(C, 'a/b')));
  Check('командер: запит нового каталогу', CommanderRequestMkDir(C, 'Новий'));
  CommanderConfirm(C);
  Check('командер: каталог створено', FsIsDir(FF, '/Новий'));
  CommanderUndo(C);
  Check('командер: скасування прибирає каталог', not FsExists(FF, '/Новий'));
  { каталог не копіюється в самого себе }
  Check('командер: тека не копіюється у власну підтеку', not FsCopy(FF, '/Документи', '/Документи/копія'));
  Check('командер: Fs.List віддає вміст', FsList(FF, '/Документи', E) and (Length(E) = 1));
  { клавіші через вікно системи }
  WmInit(Wm, 480, 270);
  WmAddCommander(Wm, 20, 20, 300, 150, @C, 'Командер', 0);
  SetLength(D, 0);
  CommanderGoTo(C, 0, '/');
  Check('командер: клавіша v йде через вікно й пошкоджує його',
        WmCommanderKey(Wm, kDown, 0, D) and (C.Panel[0].Cursor = 1) and (Length(D) > 0));
  Check('командер: Tab міняє активну панель', WmCommanderKey(Wm, kTab, 0, D) and (C.Active = 1));
  Check('командер: чужі клавіші не забирає', not WmCommanderKey(Wm, Ord('z'), 0, D));
end;

{ Налаштування системи (ADR 0018): формат, помилки, атомарний запис, збереження пошкодженого файла. }
procedure SettingsSelfTest;
var
  C, D, E: TPrefs;
  Dir, P: string;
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
  Check('налаштування: невідомі ключі й коментарі ігноруються, відсутні ключі лишають значення',
        (SettingsParse('# коментар' + LineEnding + 'future.key=abc' + LineEnding + 'screen.canvas=2' + LineEnding, D) = '') and
        (D.Screen.Canvas = 2) and (D.Screen.ScaleSel = 2));
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 2;
  Check('налаштування: значення поза межами відхиляється, Cfg не змінюється',
        (SettingsParse('screen.canvas=1' + LineEnding + 'screen.scale=9', D) <> '') and (D.Screen.Canvas = 1) and (D.Screen.ScaleSel = 2));
  Check('налаштування: рядок без "=" і смітя замість числа це помилка',
        (SettingsParse('безсенсу', D) <> '') and (SettingsParse('screen.canvas=abc', D) <> '') and
        (SettingsParse('version=99', D) <> ''));
  Check('налаштування: ключі клавіатури відхиляються поза межами',
        (SettingsParse('keyboard.delay=9', D) <> '') and (SettingsParse('keyboard.rate=-1', D) <> ''));
  OldIconStyle := IconStyle;
  RepApply(2, 0);
  IconStyleApply(1);
  PrefsCollect(E);
  RepApply(1, 1);
  IconStyleApply(0);
  PrefsApply(E);
  Check('налаштування: збір і застосування значень системи', (RepDelaySel = 2) and (RepRateSel = 0));
  Check('налаштування: збір і застосування зберігає стиль значків', IconStyle = 1);
  IconStyleApply(OldIconStyle);
  Check('налаштування: формат годинника записується й відхиляється поза межами',
        (SettingsParse('clock.format=9', E) <> '') and (SettingsParse('clock.format=1', E) = '') and (E.ClockFmt = 1));
  RepApply(1, 1);
  Dir := IncludeTrailingPathDelimiter(GetTempDir) + 'vy_settings_test_' + IntToStr(GetProcessID);
  P := Dir + PathDelim + 'sub' + PathDelim + 'settings.conf';
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 0;
  Check('налаштування: відсутній файл не помилка і нічого не міняє', (SettingsLoad(P, D) = '') and (D.Screen.Canvas = 1));
  Check('налаштування: порожній шлях вимикає збереження', (SettingsSave('', C) = '') and (SettingsLoad('', D) = ''));
  Check('налаштування: збереження створює каталоги й файл', (SettingsSave(P, C) = '') and FileExists(P) and
        not FileExists(P + '.tmp'));
  D.Screen.Canvas := 1; D.Screen.ScaleSel := 0;
  Check('налаштування: файл читається назад', (SettingsLoad(P, D) = '') and (D.Screen.Canvas = 0) and (D.Screen.ScaleSel = 3));
  C.Screen.Canvas := 2; C.Screen.ScaleSel := 1;
  Check('налаштування: повторний запис замінює файл', (SettingsSave(P, C) = '') and (SettingsLoad(P, D) = '') and
        (D.Screen.Canvas = 2) and (D.Screen.ScaleSel = 1));
  Sl := TStringList.Create;
  try
    Sl.Text := 'screen.canvas=7';
    Sl.SaveToFile(P);
  finally
    Sl.Free;
  end;
  Check('налаштування: пошкоджений файл повідомляє помилку', SettingsLoad(P, D) <> '');
  Check('налаштування: пошкоджений файл перед заміною копіюється в .bad',
        (SettingsSave(P, C) = '') and FileExists(P + '.bad') and (SettingsLoad(P, D) = ''));
  DeleteFile(P); DeleteFile(P + '.bad');
  RemoveDir(Dir + PathDelim + 'sub'); RemoveDir(Dir);
end;

{ Миша: подвійне клацання (час передає тест), подія в журналі, розгортання по назві, список діалогу,
  сторінка "Миша", межі вибору. }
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
  Check('подвійне клацання: перше не подвійне, друге в межах 0,5 с і 4 пікселів так',
        (not ClickIsDouble(T, 10, 10, 1000)) and ClickIsDouble(T, 11, 10, 1300));
  Check('подвійне клацання: після пари наступне починає нову, а не третє подвійне',
        (not ClickIsDouble(T, 11, 10, 1400)) and ClickIsDouble(T, 11, 10, 1500));
  FillChar(T, SizeOf(T), 0);
  ClickIsDouble(T, 10, 10, 1000);
  Check('подвійне клацання: далеко (більше допуску) або пізно (понад 0,5 с) не рахується',
        (not ClickIsDouble(T, 30, 30, 1100)) and (not ClickIsDouble(T, 30, 30, 1700)));
  MouseApply(0, 1);
  FillChar(T, SizeOf(T), 0);
  ClickIsDouble(T, 10, 10, 1000);
  Check('подвійне клацання: "швидке" (0,3 с) не приймає 0,4 с', not ClickIsDouble(T, 10, 10, 1400));
  Check('подвійне клацання: номер поза межами відхиляється й не міняє вибір',
        (not MouseApply(9, 0)) and (not MouseApply(0, 9)) and (DblMs = 300));
  MouseApply(1, 1);
  Check('журнал: подвійне клацання пишеться й читається',
        (EventToLine(MakeMouse(evMouseDouble, 0, 0)) = 'dd') and
        (LineToEvent('dd', 5, 6, E) = '') and (E.Kind = evMouseDouble) and (E.X = 5) and (E.Y = 6));
  BuildShowcase(Wm, F);
  RegInit(Reg);
  RegisterStandard(Reg);
  Top := Wm.Count - 1;
  X := Wm.Win[Top].X + 20;
  Y := Wm.Win[Top].Y + 2;
  Check('вікно ще не розгорнуто', not Wm.Win[Top].Maxed);
  Send(evMouseDouble, X, Y);
  Send(evMouseUp, X, Y);
  Check('подвійне клацання по назві розгортає вікно', Wm.Win[Top].Maxed);
  Send(evMouseDouble, Wm.Win[Top].X + 20, Wm.Win[Top].Y + 2);
  Send(evMouseUp, Wm.Win[Top].X + 20, Wm.Win[Top].Y + 2);
  Check('подвійне клацання по назві розгорнутого повертає розмір', not Wm.Win[Top].Maxed);
  SetLength(Dmg, 0);
  WmSettingsOpen(Wm, Dmg);
  Top := Wm.Count - 1;
  Send(evMouseDown, Wm.Win[Top].X + 1 + 20, Wm.Win[Top].Y + TitleH + 18 + 25);
  Send(evMouseUp, Wm.Win[Top].X + 1 + 20, Wm.Win[Top].Y + TitleH + 18 + 25);
  Check('клацання по третьому пункту списку вибирає "Миша"', Wm.SetDlg.Ctl[1].Sel = 2);
  Send(evMouseDouble, Wm.Win[Top].X + 1 + 20, Wm.Win[Top].Y + TitleH + 18 + 25);
  Check('подвійне клацання по пункту списку відкриває сторінку "Миша"',
        (Wm.SetId = 0) and (Wm.MouseId <> 0) and (Wm.Win[Wm.Count - 1].Title = 'Миша') and
        (Wm.MouseDlg.Ctl[1].Sel = DblSel) and (Wm.MouseDlg.Ctl[3].Sel = PtrSel));
  Wm.MouseDlg.Ctl[1].Sel := 3;
  Wm.MouseDlg.Ctl[3].Sel := 2;
  PressKey(kEnter);
  Check('миша: "Застосувати" віддає вибір, вікно лишається',
        Wm.MouseApply and (Wm.MouseDblSel = 3) and (Wm.MousePtrSel = 2) and (Wm.MouseId <> 0));
  Check('миша: вибір діє: інтервал 0,9 с і швидкість 3/2',
        MouseApply(3, 2) and (DblMs = 900) and (PtrNumTab[PtrSel] = 3) and (PtrDenTab[PtrSel] = 2));
  PrefsCollect(P);
  MouseApply(1, 1);
  Q := P;
  Check('миша: налаштування записуються й читаються разом з рештою',
        (SettingsParse(SettingsSerialize(P), Q) = '') and (Q.MouseDouble = 3) and (Q.MouseSpeed = 2));
  Check('миша: ключі файла поза межами відхиляються',
        (SettingsParse('mouse.double=9', Q) <> '') and (SettingsParse('mouse.speed=-1', Q) <> ''));
  PressKey(kEsc);
  Check('миша: Esc закриває сторінку', Wm.MouseId = 0);
end;

{ Мережа: розбір fib_trie, назви станів, рядок інтерфейсу, сторінка. }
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
  Check('мережа: з fib_trie береться одна локальна адреса без 127.* і без повторів',
        (N = 1) and (A[0] = '10.0.2.15'));
  Check('мережа: порожній текст не дає адрес', NetParseFibTrie('', A) = 0);
  Check('мережа: назви станів',
        SameRawBytes(NetStateName('up'), 'працює') and
        SameRawBytes(NetStateName('down'), 'вимкнено') and
        SameRawBytes(NetStateName('dormant'), 'невідомо'));
  I.Name := 'eth0'; I.State := 'up'; I.Mac := '52:54:00:12:34:56';
  Check('мережа: рядок інтерфейсу', SameRawBytes(NetIfaceLine(I), 'eth0  працює  52:54:00:12:34:56'));
  NetRead(Info, 'каталогу-нема-' + IntToStr(GetProcessID), 'файлу-нема');
  Check('мережа: відсутні каталоги не помилка, результат порожній', (Info.Count = 0) and (Info.AddrCount = 0));
  WmInit(Wm, 960, 540);
  SetLength(Dmg, 0);
  WmNetworkOpen(Wm, Dmg);
  Check('мережа: сторінка відкривається й не дублюється', (Wm.NetId <> 0) and (Wm.Count = 1));
  WmNetworkOpen(Wm, Dmg);
  Check('мережа: повторне відкриття піднімає те саме вікно', Wm.Count = 1);
end;

{ Годинник: формат, дата, сторінка "Дата й час", малювання в стрічці. }
procedure ClockSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Dmg: TRegion;
  X, Y: LongInt;
  Diff: Boolean;
begin
  Check('годинник: 24 години', (ClockFormat(14, 5, clk24) = '14:05') and (ClockFormat(0, 0, clk24) = '00:00'));
  Check('годинник: 12 годин, північ і південь',
        (ClockFormat(0, 7, clk12) = '12:07 AM') and (ClockFormat(12, 0, clk12) = '12:00 PM') and
        (ClockFormat(15, 30, clk12) = '3:30 PM'));
  Check('годинник: "не показувати" дає порожній рядок', ClockFormat(10, 10, clkOff) = '');
  Check('годинник: дата', ClockDateText(2026, 3, 9) = '2026-03-09');
  Check('годинник: назва поясу', (ClockZoneText(0) = 'UTC') and (ClockZoneText(120) = 'UTC+2') and
        (ClockZoneText(-210) = 'UTC-3:30'));
  Check('годинник: номер формату поза межами відхиляється', (not ClockApply(7)) and ClockApply(1) and (ClockFmt = 1));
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
  Check('годинник: час у стрічці змінює її праву частину', Diff);
  SetLength(Dmg, 0);
  WmClockOpen(Wm, Dmg);
  Check('годинник: сторінка відкривається, у списку поточний формат',
        (Wm.ClockId <> 0) and (Wm.ClockDlg.Ctl[3].Sel = ClockFmt));
  Wm.ClockDlg.Ctl[3].Sel := 2;
  Wm.ClockDlg.Result := 1;
  WmClockTake(Wm, Dmg);
  Check('годинник: "Застосувати" віддає вибір, вікно лишається', Wm.ClockApply and (Wm.ClockSel = 2) and (Wm.ClockId <> 0));
  Wm.ClockApply := False;
  { "Доступ агентів": рівень призначає лише людина, профіль міняється й просить зберегти }
  AccessFull(AgentProfile);
  SetLength(Dmg, 0);
  WmAccessOpen(Wm, Dmg);
  Check('доступ: сторінка відкривається', Wm.AccessId <> 0);
  Wm.AccessDlg.Ctl[1].Sel := Ord(arFiles);
  Wm.AccessDlg.Ctl[2].Sel := Ord(alNone);
  Wm.AccessDlg.Result := 1;
  WmAccessTake(Wm, Dmg);
  Check('доступ: "Призначити" знімає право й просить зберегти',
        (AgentProfile.Level[arFiles] = alNone) and (AgentProfile.Level[arScreen] = alFull) and Wm.AccessApply);
  Check('доступ: вікно перевідкрито з новим рівнем у списку',
        (Wm.AccessId <> 0) and (Wm.AccessDlg.Ctl[1].Sel = Ord(arFiles)) and
        (Wm.AccessDlg.Ctl[2].Sel = Ord(alNone)));
  Wm.AccessDlg.Result := 2;
  WmAccessTake(Wm, Dmg);
  Check('доступ: "Закрити" закриває вікно', Wm.AccessId = 0);
  Wm.AccessApply := False;
  WmAccessOpen(Wm, Dmg);
  Wm.AccessDlg.Result := 3;
  WmAccessTake(Wm, Dmg);
  Check('доступ: "Зупинити" зупиняє агента й просить зберегти',
        AgentProfile.Stopped and Wm.AccessApply and (Wm.AccessId <> 0));
  Wm.AccessDlg.Result := 3;
  WmAccessTake(Wm, Dmg);
  Check('доступ: "Пустити" знімає зупинку', not AgentProfile.Stopped);
  Wm.AccessDlg.Result := 2;
  WmAccessTake(Wm, Dmg);
  Wm.AccessApply := False;
  AccessFull(AgentProfile);
end;

{ Годинник і розкладка в доку, видимість дока й сторінка "Док". }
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
  Check('док: годинник і розкладка в доку, у стрічці праворуч порожньо', (Ink = 0) and (RowInk(259, 267) > 0));

  Dmg := nil;
  WmDockToggle(Wm, Dmg);
  WmPaintAll(Wm, F);
  Check('док: схований повертає годинник і розкладку в стрічку', (not Wm.DockOpen) and (RowInk(1, 9) > 0));
  WmDockToggle(Wm, Dmg);

  Dmg := nil;
  WmPointerDown(Wm, 472, 262, Dmg);
  Check('док: клац по годиннику відкриває "Дату й час"', Wm.ClockId <> 0);
  X := 480 - 5 - TextWidthUtf8('14:05') - 8 - TextWidthUtf8(LayoutName(LayoutCur)) + 2;
  Ink := LayoutCur;
  Dmg := nil;
  WmPointerDown(Wm, X, 262, Dmg);
  Check('док: клац по розкладці перемикає її', LayoutCur <> Ink);
  LayoutToggle;

  Dmg := nil;
  WmDockSettingsOpen(Wm, Dmg);
  Check('док: сторінка показує поточний вибір', (Wm.DockId <> 0) and (Wm.DockDlg.Ctl[1].Sel = dockAlways) and
        (Wm.DockDlg.Ctl[3].Sel = dockInfoDock) and DlgChecked(Wm.DockDlg, 4));
  Wm.DockDlg.Ctl[1].Sel := dockAuto;
  Wm.DockDlg.Ctl[3].Sel := dockInfoBar;
  Wm.DockDlg.Result := 1;
  WmDockSettingsTake(Wm, Dmg);
  Check('док: "Застосувати" ховає док і просить зберегти',
        (not Wm.DockPinned) and (DockShow = dockAuto) and (DockInfo = dockInfoBar) and Wm.DockDirty);

  PrefsCollect(P);
  DockApply(dockAlways, dockInfoDock, 0);
  Check('док: вибір переживає запис і читання',
        (SettingsParse(SettingsSerialize(P), P) = '') and (P.DockShow = dockAuto) and (P.DockInfo = dockInfoBar) and
        (P.DockLayout = 1) and (SettingsParse('dock.show=7', P) <> ''));
  DockApply(dockAlways, dockInfoDock, 1);
end;

{ Безкінечний стіл (ADR 0020): зсув вікон, перетягування порожнього місця, повернення, показ вікна
  з дока, стрічка зверху. }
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
  Check('стіл: зсув переносить вікна й записує положення огляду',
        (Wm.Win[Top].X = X0 + 40) and (Wm.Win[Top].Y = Y0 - 25) and (Wm.ViewX = -40) and (Wm.ViewY = 25));
  WmPanHome(Wm, Dmg);
  Check('стіл: "на місце" повертає вікна й огляд',
        (Wm.Win[Top].X = X0) and (Wm.Win[Top].Y = Y0) and (Wm.ViewX = 0) and (Wm.ViewY = 0));
  { тягнемо порожнє місце: вікна їдуть разом }
  N := 0;
  while (N < ShowcaseWidth) and (WmTopAt(Wm, N, ShowcaseHeight - 3) >= 0) do
    Inc(N);
  Send(evMouseMove, N, ShowcaseHeight - 3);
  Send(evMouseDown, N, ShowcaseHeight - 3);
  Send(evMouseMove, N + 30, ShowcaseHeight - 3 - 12);
  Send(evMouseUp, N + 30, ShowcaseHeight - 3 - 12);
  Check('стіл: перетягування порожнього місця зсуває вікна на ту саму відстань',
        (Wm.Win[Top].X = X0 + 30) and (Wm.Win[Top].Y = Y0 - 12) and (not Wm.Panning));
  WmPaintAll(Wm, G);
  Check('стіл: після зсуву часткове перемалювання збігається з повним', SameFrames(F, G));
  WmPanHome(Wm, Dmg);
  { далеко: вікно поза екраном, його не чіпає зміна розміру екрана }
  WmPan(Wm, 5000, 3000, Dmg);
  WmResize(Wm, ShowcaseWidth - 100, ShowcaseHeight - 50);
  Check('стіл: вікно далеко від екрана не втягується назад при зміні розміру', Wm.Win[Top].X = X0 + 5000);
  WmResize(Wm, ShowcaseWidth, ShowcaseHeight);
  { дістати вікно: показ переносить стіл так, щоб воно було посередині }
  WmReveal(Wm, Top, Dmg);
  Check('стіл: показ вікна ставить його повністю на екран',
        (Wm.Win[Top].X >= 0) and (Wm.Win[Top].Y >= MenuBarH) and
        (Wm.Win[Top].X + Wm.Win[Top].W <= ShowcaseWidth) and (Wm.Win[Top].Y + Wm.Win[Top].H <= ShowcaseHeight));
  WmPanHome(Wm, Dmg);
  Check('стіл: після показу й "на місце" вікно стоїть там, де стояло',
        (Wm.Win[Top].X = X0) and (Wm.Win[Top].Y = Y0));
  { вікна, зсунуті над стрічку, її не затирають }
  WmPan(Wm, 0, -(Y0 + 5), Dmg);
  WmPaintAll(Wm, G);
  Check('стіл: нижня риска стрічки лишається цілою, навіть коли вікно зсунуто вище неї',
        FrameGet(G, 5, MenuBarH) and FrameGet(G, ShowcaseWidth - 5, MenuBarH));
  WmPanHome(Wm, Dmg);
end;

{ Орнамент SENS: зворотне відображення точки в трит дає ту саму картинку, що пряме малювання орбіт у
  переглядачі SENS (еталон: Python-порт алгоритму SornRasterRenderer, числа нижче звідти). }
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
  Check('орнамент: ядро компілятора SENS має 185930 тритів і сторону 1220',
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
  Check('орнамент: кількість чорних, червоних і білих точок збігається з еталоном',
        (C0 = 641888) and (C1 = 558972) and (C2 = 287540));
  Check('орнамент: FNV-1a усієї картинки збігається з еталоном', H = QWord($5B40AFF0DE93B191));
  Check('орнамент: вибрані точки збігаються з еталоном',
        (OrnamentTritAt(610, 610) = OrnRed) and (OrnamentTritAt(611, 610) = OrnBlack) and
        (OrnamentTritAt(700, 650) = OrnWhite) and (OrnamentTritAt(300, 900) = OrnBlack) and
        (OrnamentTritAt(1000, 100) = OrnWhite) and (OrnamentTritAt(-1, 5) = OrnWhite));
  Check('орнамент: площина відбивається від країв без швів',
        (OrnamentTritWorld(0, 0) = OrnamentTritAt(N, N)) and
        (OrnamentTritWorld(-N - 1, 0) = OrnamentTritWorld(-N, 0)));
  WmInit(Wm, 200, 120);
  Wm.BgMode := bgOrnament;
  Wm.Zoom := 10;
  FrameInit(F, 200, 120);
  FrameInit(G, 200, 120);
  WmPaintAll(Wm, F);
  WmPaintReference(Wm, G);
  Check('орнамент: фон малюється однаково в повному й еталонному проході', SameFrames(F, G));
  Check('орнамент: рівень масштабу діє на орнаменті', WmZoomEff(Wm) = 10);
  WmZoomBy(Wm, -3, Dmg);
  Check('орнамент: "Ближче" змінює рівень', Wm.Zoom = 7);
end;

{ Фон-галактика й "Зерно": яскравість, рівні масштабу, позитив і негатив, зорі, сторінки. }
{ "Про систему": клік по вишні відкриває вікно; анімація зупиняється за перекриттям і закриттям. }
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
  Check('про систему: джерело відомостей повертає версію пакета', Info.Version = '0.1.0');
  Check('про систему: джерело відомостей повертає логічне полотно', Info.Canvas = '320x200');
  Check('про систему: джерело відомостей повертає фактичний масштаб', Info.Scale = 'x3');
  Check('про систему: джерело відомостей повертає фізичний режим клавіш',
    Info.KeyboardMode = 'Фізичні клавіші');
  Check('про систему: джерело відомостей повертає поточну розкладку', Info.Keyboard = 'УКР');
  Check('про систему: джерело відомостей повертає час роботи', Info.Uptime <> '');
  SetLength(Dmg, 0);
  Check('про систему: на старті вікна немає', Wm.AboutId = 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: без вікна немає ні кадру, ні пошкодження', Length(Dmg) = 0);
  WmPointerDown(Wm, 20, 3, Dmg);
  Check('про систему: клік поза вишнею не відкриває вікно', Wm.AboutId = 0);
  SetLength(Dmg, 0);

  WmPointerDown(Wm, 5, 3, Dmg);
  Check('про систему: клік по вишні відкриває вікно',
    (Wm.AboutId <> 0) and (Wm.Count = 1) and
    (Wm.Win[Wm.Count - 1].Kind = 9) and
    (Wm.Win[Wm.Count - 1].Title = 'Про систему'));
  InitialCount := Wm.Count;
  WmPointerDown(Wm, 5, 3, Dmg);
  Check('про систему: повторний клік піднімає те саме вікно', Wm.Count = InitialCount);

  AboutIndex := Wm.Count - 1;
  Wm.Win[AboutIndex].AnimFrame := 0;
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: видиме переднє вікно анімується',
    (Wm.Win[AboutIndex].AnimFrame = 1) and (Length(Dmg) > 0));

  WmMinimizeTop(Wm, Dmg);
  InitialFrame := Wm.Win[0].AnimFrame;
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: згорнуте вікно не анімується',
    Wm.Win[0].Minimized and (Wm.Win[0].AnimFrame = InitialFrame) and (Length(Dmg) = 0));
  WmAboutOpen(Wm, Dmg);
  Check('про систему: повторне відкриття відновлює те саме згорнуте вікно',
    (Wm.Count = 1) and (Wm.AboutId = Wm.Win[0].Id) and not Wm.Win[0].Minimized);
  Check('про систему: повторний поклик зриває вишеньку',
    (Wm.AboutPicked > 0) and (Wm.Win[0].AboutInfo.Cherry <> ''));
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: відновлене вікно знову анімується',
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
  Check('про систему: кадри торта справді відрізняються', (Diff > 4) and (Diff < 200));

  WmAdd(Wm, 72, 50, 90, 70, 1, 'Перекриття', 0);
  AboutIndex := 0;
  InitialFrame := Wm.Win[AboutIndex].AnimFrame;
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: за іншим вікном анімація зупинена',
    (Wm.Win[AboutIndex].AnimFrame = InitialFrame) and (Length(Dmg) = 0));

  WmCloseTop(Wm, Dmg);
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: після зняття перекриття анімація поновлюється',
    (Wm.Win[0].AnimFrame = InitialFrame + 1) and (Length(Dmg) > 0));

  WmCloseTop(Wm, Dmg);
  SetLength(Dmg, 0);
  WmAboutTick(Wm, Dmg);
  Check('про систему: після закриття вікна таймер очищає Id і не малює',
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
  Check('галактика: центр яскравіший за диск, диск за порожнечу',
        (GalaxyLum(0, 0) > GalaxyLum(12, 0)) and (GalaxyLum(12, 0) > GalaxyLum(80, 80)));
  Check('галактика: за краєм диска (близько 15,5 кпк) майже темно', GalaxyLum(24, 0) < 0.05);
  Check('галактика: яскравість обмежена й невід''ємна',
        (GalaxyLum(0, 0) <= 1.6 + 1E-9) and (GalaxyLum(100, -100) >= 0));
  Check('галактика: край диска лежить на межі столу (15,5 кпк це 10^9 пікселів)',
        Abs(15.5 * PxPerKpc - 1000000000) < 1000);
  Check('галактика: сяйво зблизька вимкнене, віддалік повне, між ними зростає',
        (GalaxyFog(0) = 0) and (GalaxyFog(ZoomMax) = 1) and (GalaxyFog(10) > 0) and (GalaxyFog(10) < GalaxyFog(14)));
  A := GalaxyLitAt(100, -40, 21); B := GalaxyLitAt(100, -40, 21);
  Check('галактика: та сама точка завжди дає той самий піксель', A = B);
  Lit1 := 0; Lit2 := 0;
  for Y := -40 to 39 do
    for X := -40 to 39 do
    begin
      if GalaxyLitAt(X, Y, 21) then Inc(Lit1);
      if GalaxyLitAt(X + 900, Y + 900, 21) then Inc(Lit2);
    end;
  Check('галактика: здалеку ядро світліше за далеке поле', Lit1 > Lit2 * 5);
  Lit1 := 0;
  for Y := -40 to 39 do
    for X := -40 to 39 do
      if GalaxyLitAt(X + 1000, Y + 1000, 0) then Inc(Lit1);
  Check('галактика: зблизька тло порожнє (зорі окремо, сяйва нема)', Lit1 = 0);
  Check('галактика: номер фону поза межами відхиляється', (not BgApply(9, False)) and BgApply(1, True) and BgNegative);
  BgApply(1, False);
  WmInit(Wm, 480, 270);
  Check('галактика: у голій сцені фон лишається візерунком (еталони не змінюються)',
        (Wm.BgMode = bgPattern) and (WmZoomEff(Wm) = 0));
  Check('галактика: огляд починається в центрі на найдальшому рівні',
        (Wm.CamX = 0) and (Wm.CamY = 0) and (Wm.Zoom = ZoomHome));
  FrameInit(F, 480, 270);
  FrameInit(G, 480, 270);
  Wm.BgMode := bgGalaxy;
  Check('галактика: у галактиці діє рівень масштабу', WmZoomEff(Wm) = ZoomHome);
  WmPaintAll(Wm, F);
  Wm.BgNegative := True;
  WmPaintAll(Wm, G);
  Diff := 0;
  for Y := 20 to 260 do
    for X := 0 to 479 do
      if FrameGet(F, X, Y) = FrameGet(G, X, Y) then
        Inc(Diff);
  Check('галактика: негатив це точна інверсія позитиву під стрічкою меню', Diff = 0);
  Wm.BgNegative := False;
  { зсув на 7 точок екрана: камера їде на 7*2^Z пікселів світу, картинка на 7 точок }
  WmPaintAll(Wm, F);
  SetLength(Dmg, 0);
  WmPan(Wm, 7, 0, Dmg);
  Check('галактика: зсув на 7 точок зсуває камеру на 7*2^ZoomHome пікселів світу', Wm.CamX = -7 * (Int64(1) shl ZoomHome));
  WmPaint(Wm, G, Dmg);
  Diff := 0;
  for Y := 20 to 260 do
    for X := 7 to 100 do
      if FrameGet(F, X - 7, Y) <> FrameGet(G, X, Y) then
        Inc(Diff);
  Check('галактика: фон їде разом зі столом (зсув на 7 точок збігається точка в точку)', Diff = 0);
  WmZoomBy(Wm, -21, Dmg);
  Check('масштаб: межі 0..ZoomMax', (Wm.Zoom = 0));
  WmZoomBy(Wm, 100, Dmg);
  Check('масштаб: не далі за ZoomMax', Wm.Zoom = ZoomMax);
  WmGoTo(Wm, 0, 0, 0, Dmg);
  WmPan(Wm, 3, 0, Dmg);
  Check('масштаб: на рівні 0 точка екрана це піксель світу', Wm.CamX = -3);
  WmGoTo(Wm, ViewMax, 0, ZoomMax, Dmg);
  WmPan(Wm, -1, 0, Dmg);
  Check('стіл: далі за ViewMax камера не їде', Wm.CamX = ViewMax);
  WmGoTo(Wm, 5 * ViewMax, 0, 3, Dmg);
  Check('стіл: перехід за межу обрізається до межі', Wm.CamX = ViewMax);
  WmGoTo(Wm, 0, 0, ZoomMax, Dmg);
  { зорі "Зерна" }
  SeedApply(1);
  Cnt := 0;
  for CY := -50 to 50 do
    for CX := -50 to 50 do
      Cnt := Cnt + SeedCellStars(CX, CY, Cell);
  Check('зерно: у ядрі 101x101 клітинок кілька тисяч зір, не більше двох на клітинку', (Cnt > 3000) and (Cnt <= 2 * 101 * 101));
  Check('зерно: за краєм диска зір нема', SeedCellStars(40000, 0, Cell) = 0);
  Ok := False;
  for CX := 0 to 20 do
    if SeedCellStars(CX, 0, Cell) > 0 then
    begin
      N := SeedCellStars(CX, 0, Cell2);
      Ok := (N > 0) and (Cell[0].WX = Cell2[0].WX) and (Cell[0].WY = Cell2[0].WY) and (Cell[0].Name = Cell2[0].Name);
      Break;
    end;
  Check('зерно: та сама клітинка з тим самим зерном дає ті самі зорі', Ok);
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
  Check('зерно: інше зерно дає іншу галактику', Sum1 <> Sum2);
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
  Check('зерно: у зорі назва, клас із O B A F G K M й місце в своїй клітинці', Ok);
  N := SeedNearest(0, 0, Near);
  Ok := N = 8;
  for I := 1 to N - 1 do
    if SeedDistPc10(Near[I], 0, 0) < SeedDistPc10(Near[I - 1], 0, 0) then Ok := False;
  Check('зерно: біля центру знайдено вісім найближчих зір від найближчої', Ok);
  Check('зерно: далеко за краєм диска найближчих нема', SeedNearest(2000000000, 0, Near) = 0);
  Check('зерно: зерно поза межами відхиляється', (not SeedApply(-1)) and (not SeedApply(Int64(SeedMax) + 1)) and SeedApply(1));
  { зорі на екрані }
  Wm.BgMode := bgGalaxy;
  N := SeedNearest(0, 0, Near);
  S := Near[0];
  SetLength(Dmg, 0);
  WmGoTo(Wm, S.WX, S.WY, 2, Dmg);
  WmPaintAll(Wm, F);
  CX := Wm.ScreenW div 2;
  CY := MenuBarH + (Wm.ScreenH - MenuBarH) div 2;
  Check('зерно: найближча зоря стоїть посередині екрана й світиться, поруч тло',
        (FrameGet(F, CX, CY) <> FrameGet(F, CX - 3, CY + 3)) and (FrameGet(F, CX + 1, CY) = FrameGet(F, CX, CY)));
  SetLength(Dmg, 0);
  RgnAddRect(Dmg, MakeRect(CX - 20, CY - 20, CX + 60, CY + 20));
  FrameInit(G, 480, 270);
  WmPaintAll(Wm, G);
  Check('зерно: повне й часткове перемалювання збігаються із зорями',
        SameFrames(F, G));
  { сторінка "Зерно" }
  SetLength(Dmg, 0);
  WmGoTo(Wm, 0, 0, ZoomHome, Dmg);
  WmSeedOpen(Wm, Dmg);
  Check('зерно: сторінка відкривається, поле показує зерно, у списку найближчі зорі',
        (Wm.SeedId <> 0) and (DlgFieldText(Wm.SeedDlg, 1) = IntToStr(SeedValue)) and (Wm.SeedNearN = 8));
  Wm.SeedDlg.Ctl[1].Text := '777';
  Wm.SeedDlg.Result := 1;
  WmSeedTake(Wm, Dmg);
  Check('зерно: "Застосувати" міняє зерно, просить зберегти й оновлює список',
        (SeedValue = 777) and Wm.SeedDirty and (Wm.SeedId <> 0) and (DlgFieldText(Wm.SeedDlg, 1) = '777'));
  Wm.SeedDirty := False;
  Wm.SeedDlg.Ctl[1].Text := 'abc';
  Wm.SeedDlg.Result := 1;
  WmSeedTake(Wm, Dmg);
  Check('зерно: не число не міняє зерна', (SeedValue = 777) and (not Wm.SeedDirty));
  SeedApply(1);
  SetLength(Dmg, 0);
  WmSeedTake(Wm, Dmg);
  S := Wm.SeedNear[0];
  Wm.SeedDlg.Ctl[3].Sel := 0;
  Wm.SeedDlg.Result := 3;
  WmSeedTake(Wm, Dmg);
  Check('зерно: "Перейти" ставить зорю посередині на рівні 2',
        (Wm.CamX = S.WX) and (Wm.CamY = S.WY) and (Wm.Zoom = 2));
  Wm.SeedDlg.Result := 4;
  WmSeedTake(Wm, Dmg);
  Check('зерно: "Ближче" зменшує рівень на 3, не нижче 0', Wm.Zoom = 0);
  Wm.SeedDlg.Result := 5;
  WmSeedTake(Wm, Dmg);
  Check('зерно: "Далі" збільшує рівень на 3', Wm.Zoom = 3);
  Wm.SeedDlg.Result := 2;
  WmSeedTake(Wm, Dmg);
  Check('зерно: "Закрити" закриває сторінку', Wm.SeedId = 0);
  WmPanHome(Wm, Dmg);
  Check('стіл: "На місце" повертає камеру в центр на найдальший рівень',
        (Wm.CamX = 0) and (Wm.CamY = 0) and (Wm.Zoom = ZoomHome));
  { сторінка "Стіл" }
  WmDeskOpen(Wm, Dmg);
  Check('стіл: сторінка відкривається, у списках поточний вибір',
        (Wm.DeskId <> 0) and (Wm.DeskDlg.Ctl[1].Sel = BgMode) and (Wm.DeskDlg.Ctl[3].Sel = 0));
  Wm.DeskDlg.Ctl[1].Sel := 0;
  Wm.DeskDlg.Ctl[3].Sel := 1;
  Wm.DeskDlg.Result := 1;
  WmDeskTake(Wm, Dmg);
  Check('стіл: "Застосувати" віддає вибір, вікно лишається',
        Wm.DeskApply and (Wm.DeskBgSel = 0) and (Wm.DeskViewSel = 1) and (Wm.DeskId <> 0));
  Wm.DeskApply := False;
  Check('стіл: у списку масштабу вибрано найближчий рівень до поточного', Wm.DeskDlg.Ctl[5].Sel = 2);
  Wm.DeskDlg.Ctl[5].Sel := 1;
  Wm.DeskDlg.Result := 1;
  WmDeskTake(Wm, Dmg);
  Check('стіл: "Застосувати" ставить рівень масштабу зі списку', Wm.Zoom = 5);
  Wm.DeskApply := False;
  Check('стіл: список значків показує поточний стиль (плоскі)', Wm.DeskDlg.Ctl[7].Sel = 0);
  Wm.DeskDlg.Ctl[7].Sel := 1;
  Wm.DeskDlg.Result := 1;
  WmDeskTake(Wm, Dmg);
  Check('стіл: "Застосувати" віддає вибір стилю значків', Wm.DeskApply and (Wm.DeskIconSel = 1));
  Wm.DeskApply := False;
  Check('значки: стиль 1 приймається, 2 і -1 відхиляються',
        IconStyleApply(1) and (IconStyle = 1) and (not IconStyleApply(2)) and (not IconStyleApply(-1)) and (IconStyle = 1));
  Check('значки: у стилі з дизерингом малюнок не порожній для вишні й зерна',
        (IconInkCount(IconCherry) > 0) and (IconInkCount(IconSeed) > 0));
  IconStyleApply(0);
  Wm.DeskDlg.Ctl[9].Sel := 2;
  Wm.DeskDlg.Result := 3;
  WmDeskTake(Wm, Dmg);
  Check('стіл: "Перейти до" ставить Сонце посередині на своєму рівні',
        (Wm.CamX = 0) and (Wm.CamY = Round(8.2 * PxPerKpc)) and (Wm.Zoom = GoZoom[2]));
  Wm.DeskDlg.Result := 4;
  WmDeskTake(Wm, Dmg);
  Check('стіл: "На місце" повертає стіл', (Wm.CamX = 0) and (Wm.CamY = 0) and (Wm.ViewX = 0) and (Wm.ViewY = 0));
  { зоря (ADR 0030) }
  Check('зоря: напрям за зсувом (центр, вісь, діагональ, майже вісь)',
        (StarDirection(5, 5) = -1) and (StarDirection(30, 0) = 0) and (StarDirection(30, -30) = 1) and
        (StarDirection(0, -30) = -1) and (StarDirection(-30, -30) = 3) and (StarDirection(-30, 0) = 4) and
        (StarDirection(-30, 30) = 5) and (StarDirection(0, 30) = -1) and (StarDirection(30, 30) = 7) and
        (StarDirection(30, -5) = 0) and (StarDirection(-5, 30) = -1));
  Check('зоря: корінь має 4 вуса в різних напрямках, "Масштаб" праворуч угорі',
        (StarItemCount(stMenuRoot) = 4) and (StarFind(stMenuRoot, 1) = 0) and (StarFind(stMenuRoot, 2) = -1) and
        (StarItem(stMenuRoot, 0).Sub = stMenuZoom));
  Check('зоря: подія "права кнопка" пишеться й читається рядком r',
        (EventToLine(MakeMouse(evMouseMenu, 0, 0)) = 'r') and
        (LineToEvent('r', 7, 9, EvS) = '') and (EvS.Kind = evMouseMenu) and (EvS.X = 7) and (EvS.Y = 9));
  Wm.Zoom := 10;
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  Check('зоря: відкривається в центрі, промінь не вибрано', Wm.StarOpen and (Wm.StarLevel = 0) and (Wm.StarSel[0] = -1));
  WmStarRelease(Wm, Dmg);
  Check('зоря: відпускання в центрі скасовує, масштаб не змінився', (not Wm.StarOpen) and (Wm.Zoom = 10));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  SX := Wm.StarCX[0];
  SY := Wm.StarCY[0];
  WmStarMove(Wm, SX + StarTipDX[1], SY + StarTipDY[1], Dmg);
  Check('зоря: промінь "Масштаб" на кінці відкриває підзорю з центром на кінці променя',
        (Wm.StarLevel = 1) and (Wm.StarMenu[1] = stMenuZoom) and (Wm.StarCX[1] = SX + StarTipDX[1]) and (Wm.StarCY[1] = SY + StarTipDY[1]));
  WmStarMove(Wm, Wm.StarCX[1] + StarTipDX[3], Wm.StarCY[1] + StarTipDY[3], Dmg);
  Check('зоря: у підзорі ліворуч вибрано "Зблизька"', Wm.StarSel[1] = 0);
  WmStarRelease(Wm, Dmg);
  Check('зоря: відпускання на листку ставить масштаб 0', (not Wm.StarOpen) and (Wm.Zoom = 0));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  WmStarMove(Wm, Wm.StarCX[0] + StarTipDX[7], Wm.StarCY[0] + StarTipDY[7], Dmg);
  WmStarRelease(Wm, Dmg);
  Check('зоря: "На місце" повертає домашній рівень', (not Wm.StarOpen) and (Wm.Zoom = ZoomHome));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  WmStarMove(Wm, Wm.StarCX[0] - StarEyeDX, Wm.StarCY[0] + StarEyeDY, Dmg);
  Check('вуса: ліве око під вказівником, жоден вус не вибраний',
        (Wm.StarEyeOn = seLeft) and (Wm.StarSel[0] = -1));
  N := Wm.Count;
  WmStarRelease(Wm, Dmg);
  Check('вуса: присвята відкриває окреме вікно з точним текстом',
    (Wm.DedicationId <> 0) and (Wm.Count = N + 1) and
    (Wm.Win[Wm.Count - 1].Title = 'Присвята Шоколадці') and
    (Wm.DedicationDlg.Count = 4) and
    (Wm.DedicationDlg.Ctl[0].Text = 'Присвячується моїй') and
    (Wm.DedicationDlg.Ctl[1].Text = 'улюбленій кішці') and
    (Wm.DedicationDlg.Ctl[2].Text = 'Шоколадці.'));
  Wm.DedicationDlg.Result := 1;
  WmDedicationTake(Wm, Dmg);
  Check('вуса: "Гаразд" закриває вікно й очищає його Id',
    (Wm.DedicationId = 0) and (Wm.Count = N));
  WmStarOpen(Wm, Wm.ScreenW div 2, Wm.ScreenH div 2, Dmg);
  WmStarMove(Wm, Wm.StarCX[0] + StarEyeDX, Wm.StarCY[0] + StarEyeDY, Dmg);
  WmStarRelease(Wm, Dmg);
  Check('вуса: праве око відкриває "Кіт каже"',
    (Wm.WishId <> 0) and (Wm.Count = N + 1) and (Wm.Win[Wm.Count - 1].Title = 'Кіт каже'));
  Wm.WishDlg.Result := 1;
  WmWishTake(Wm, Dmg);
  Check('вуса: "Мур" закриває вікно', (Wm.WishId = 0) and (Wm.Count = N));
  { налаштування: ключі файла }
  PrefsCollect(P);
  Check('налаштування: ключі фону й зерна записуються й відхиляються поза межами',
        (SettingsParse('desk.background=1' + LineEnding + 'desk.negative=1' + LineEnding + 'seed.value=42', P) = '') and
        (P.DeskBg = 1) and (P.DeskNeg = 1) and (P.Seed = 42) and
        (SettingsParse('desk.background=7', P) <> '') and (SettingsParse('desk.negative=2', P) <> '') and
        (SettingsParse('seed.value=-3', P) <> ''));
  SeedApply(Seed0);
  BgApply(1, False);
end;

{ Лічильник часу кадру й сторінка "Кадр". }
procedure FrameTimeSelfTest;
var
  Wm: TWm;
  Dmg: TRegion;
  I: LongInt;
  T0, T1: Int64;
begin
  FtReset;
  Check('кадр: після скидання нічого нема', (FtCount = 0) and (FtTotal = 0) and (FtAvg = 0) and (FtMax = 0) and (FtOver = 0));
  FtRecord(1000); FtRecord(3000); FtRecord(20000);
  Check('кадр: останній, середній, найгірший, понад бюджет',
        (FtLast = 20000) and (FtAvg = 8000) and (FtMax = 20000) and (FtOver = 1) and (FtCount = 3) and (FtTotal = 3));
  FtReset;
  for I := 1 to FtRing + 10 do
    FtRecord(100);
  FtRecord(5000);
  Check('кадр: пам''ятаємо лише останні FtRing кадрів, а всього рахуємо всі',
        (FtCount = FtRing) and (FtTotal = FtRing + 11) and (FtMax = 5000) and (FtLast = 5000));
  FtRecord(-7);
  Check('кадр: від''ємний час (збій годинника) рахується нулем', FtLast = 0);
  T0 := FtNowUs; T1 := FtNowUs;
  Check('кадр: годинник не йде назад', T1 >= T0);
  Check('кадр: мікросекунди як "2,3 мс"', (FtMs(2345) = '2,3 мс') and (FtMs(0) = '0,0 мс') and (FtMs(16667) = '16,7 мс'));
  FtReset;
  FtRecord(2345);
  WmInit(Wm, 480, 270);
  SetLength(Dmg, 0);
  WmFrameOpen(Wm, Dmg);
  Check('кадр: сторінка відкривається, у списку шість рядків', (Wm.FrmId <> 0) and (Wm.FrmDlg.Ctl[1].ItemCount = 6));
  Wm.FrmDlg.Result := 3;
  WmFrameTake(Wm, Dmg);
  Check('кадр: "Скинути" обнуляє лічильник й оновлює сторінку', (FtTotal = 0) and (Wm.FrmId <> 0));
  Wm.FrmDlg.Result := 2;
  WmFrameTake(Wm, Dmg);
  Check('кадр: "Закрити" закриває сторінку', Wm.FrmId = 0);
  FtReset;
end;

{ Іконки програм на столі (ADR 0024): малюнок, розкладка, вибір, подвійний клік, зсув зі столом. }
var
  IconDlg: TDialog;           { не в стеку: запис великий }

{ Текст однієї служби так, як її віддає Shepherd 1.0.9 (поля з service->sexp). }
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
    '(exit-statuses ()) (recent-messages ("перше" "останнє повідомлення")) (log-files ("/var/log/x.log")) ' +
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
  Check('Shepherd: дужки збалансовані лише в завершеному виразі',
        SxBalanced('(a (b "c)") d)') and (not SxBalanced('(a (b)')) and (not SxBalanced('"abc')) and
        (not SxBalanced('   ')) and SxBalanced('(a) (b)'));
  Check('Shepherd: розбір виразу з рядками, екрануванням і крапковою парою',
        (SxParse('(a "b \" c" (d . 5) #t)', T) = '') and (SxChild(T, 0) >= 0) and
        (T.N[SxNextOf(T, SxChild(T, SxChild(T, 0)))].Text = 'b " c'));
  Check('Shepherd: обірваний, зайва дужка, непарний рядок і порожнє це помилки',
        (SxParse('(a (b)', T) <> '') and (SxParse('(a))', T) <> '') and (SxParse('(a "b)', T) <> '') and
        (SxParse('   ', T) <> ''));
  All := '';
  for I := 1 to SxMaxDepth + 3 do All := All + '(';
  Check('Shepherd: надто глибока вкладеність відхиляється', SxParse(All, T) <> '');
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
  Check('Shepherd: відповідь розібрано, п''ять служб', (Err = '') and (SL.Count = 5) and (SL.Total = 5));
  ShSort(SL);
  Check('Shepherd: порядок: збій, проміжний стан, виконана, працюючі за назвою',
        (SL.Item[0].Name = 'mcron') and (SL.Item[1].Name = 'networking') and (SL.Item[2].Name = 'file-systems') and
        (SL.Item[3].Name = 'udev') and (SL.Item[4].Name = 'vyshnia'));
  Check('Shepherd: поля служби: збої, виконана, повідомлення',
        (SL.Item[0].Failures = 2) and SL.Item[2].OneShot and (SL.Item[0].Msg = 'останнє повідомлення'));
  Check('Shepherd: рядок списку з позначкою й назвою стану',
        (ShLine(SL.Item[0]) = '! mcron: збій') and (ShLine(SL.Item[1]) = '^ networking: стартує') and
        (ShLine(SL.Item[2]) = '- file-systems: виконана') and (ShLine(SL.Item[4]) = '+ vyshnia: працює'));
  Check('Shepherd: відповідь без вкладеного переліку теж читається',
        (ShParseStatus('(reply (version 0) (result (' + SampleService('a', 'running', False, False) +
          ')) (error #f) (messages ()))', SL) = '') and (SL.Total = 1));
  Check('Shepherd: помилка від демона, чужий вираз і обрив не стають переліком',
        (ShParseStatus('(reply (version 0) (result #f) (error (error (version 0) service-not-found root)) (messages ()))', SL) <> '') and
        (ShParseStatus('(hello world)', SL) <> '') and (ShParseStatus('(reply (version 0) (result ((', SL) <> '') and
        (ShParseStatus('(reply (version 0) (result (())) (error #f) (messages ()))', SL) <> ''));
  { багато служб: показуємо не більше п'ятнадцяти й кажемо про решту }
  All := '';
  for I := 1 to 20 do
    All := All + SampleService('svc' + IntToStr(100 + I), 'running', False, False) + ' ';
  Check('Shepherd: двадцять служб читаються без втрат', (ShParseStatus(SampleReply(All), SL) = '') and (SL.Total = 20) and (SL.Count = 20));
  Check('Shepherd: довга назва служби не обрізається до двозначності',
        ShLine(SL.Item[0]) = '+ svc101: працює');
  SL.Item[0].Name := 'console-font-tty4';
  Check('Shepherd: назва із цифрою наприкінці видна повністю й рядок вміщується в елемент списку',
        (ShLine(SL.Item[0]) = '+ console-font-tty4: працює') and (Length(ShLine(SL.Item[0])) < 47));
  SL.Item[0].Name := 'svc101';
  WmInit(Wm, 480, 270);
  SetLength(Dmg, 0);
  WmServicesShow(Wm, SL, '', Dmg);
  Check('сторінка "Служби": п''ятнадцять служб і рядок про решту',
        (Wm.SvcId <> 0) and (Wm.SvcDlg.Ctl[1].ItemCount = 16) and (Pos('ще 5', string(Wm.SvcDlg.Ctl[1].Items[15])) > 0));
  Wm.SvcDlg.Result := 2;
  WmServicesTake(Wm, Dmg);
  Check('сторінка "Служби": "Закрити" закриває вікно', Wm.SvcId = 0);
  ShParseStatus(Rep, SL);
  ShSort(SL);
  WmServicesShow(Wm, SL, '', Dmg);
  N := Wm.Count;
  Check('сторінка "Служби": п''ять рядків, перший це збій',
        (Wm.SvcDlg.Ctl[1].ItemCount = 5) and (Pos('! mcron', string(Wm.SvcDlg.Ctl[1].Items[0])) = 1));
  WmServicesShow(Wm, SL, '', Dmg);
  Check('сторінка "Служби": повторне відкриття піднімає наявне вікно', Wm.Count = N);
  Wm.SvcSocket := '/nonexistent/vyshnia-test-socket';
  Wm.SvcDlg.Result := 1;
  WmServicesTake(Wm, Dmg);
  Check('сторінка "Служби": "Оновити" без Shepherd показує помилку, а не зависає',
        (Wm.SvcId <> 0) and (Wm.SvcDlg.Ctl[1].ItemCount = 1) and (Pos('недоступний', string(Wm.SvcDlg.Ctl[1].Items[0])) > 0));
  Wm.SvcDlg.Result := 2;
  WmServicesTake(Wm, Dmg);
  Check('Shepherd: виклик неіснуючого сокета дає помилку', ShQuery('/nonexistent/vyshnia-test-socket', ShStatusCommand, Rep) <> '');
  { сторінка в списку налаштувань }
  SetLength(Dmg, 0);
  WmSettingsOpen(Wm, Dmg);
  Check('налаштування: дев''ятий пункт "Служби"',
        (Wm.SetDlg.Ctl[1].ItemCount = 12) and (Wm.SetDlg.Ctl[1].Items[8] = 'Служби'));
  Wm.SetDlg.Ctl[1].Sel := 8;
  Wm.SetDlg.Result := 1;
  WmSettingsTake(Wm, Dmg);
  Check('налаштування: "Служби" відкриває сторінку служб', Wm.SvcId <> 0);
end;

procedure WriteTestFile(const P: string; N: LongInt);
var
  F: file;
  B: array[0..63] of Byte;
begin
  FillChar(B, SizeOf(B), 65);
  Assign(F, P);
  Rewrite(F, 1);
  BlockWrite(F, B, N);
  Close(F);
end;

procedure RealFsSelfTest;
var
  Root: string;
  Fs: TRealFs;
  FF: TFs;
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
  RealFsInit(Fs, Root);
  FF := RealFsAsFs(Fs);
  CommanderInit(Cm, FF);
  try
    OkList := FsList(FF, '/', E);
    HasA := False;
    HasSub := False;
    for I := 0 to High(E) do
    begin
      if (E[I].Name = 'a.txt') and (not E[I].IsDir) and (E[I].Size = 5) then HasA := True;
      if (E[I].Name = 'sub') and E[I].IsDir then HasSub := True;
    end;
    Check('справжня ФС: корінь показує файл із розміром і каталог', OkList and HasA and HasSub and (Length(E) = 3));
    Check('справжня ФС: порожній каталог дає порожній перелік, а не помилку',
          FsList(FF, '/empty', E) and (Length(E) = 0));
    Check('справжня ФС: відсутній каталог і шлях із ".." відхиляються',
          (not FsList(FF, '/нема', E)) and (not FsList(FF, '/sub/../..', E)) and (not FsExists(FF, '/../x')));
    Check('справжня ФС: Exists і IsDir розрізняють файл і каталог',
          FsExists(FF, '/a.txt') and (not FsIsDir(FF, '/a.txt')) and FsIsDir(FF, '/sub') and (not FsExists(FF, '/нема')));
    Check('справжня ФС: система лише для читання', FsReadOnly(FF));
    Check('справжня ФС: створення, копіювання, переміщення й видалення відмовляють',
          (not FsMakeDir(FF, '/нова')) and (not FsCopy(FF, '/a.txt', '/c.txt')) and
          (not FsMove(FF, '/a.txt', '/d.txt')) and (not FsRemove(FF, '/a.txt')));
    Check('справжня ФС: після спроб на диску нічого не змінилось',
          FileExists(Root + '/a.txt') and (not FileExists(Root + '/c.txt')) and
          (not FileExists(Root + '/d.txt')) and (not DirectoryExists(Root + '/нова')));
    { Командер над нею }
    Check('Командер на справжній ФС: панель показує вміст, каталог першим',
          (Cm.Panel[0].Count = 3) and Cm.Panel[0].E[0].IsDir);
    Cnt0 := Cm.Panel[0].Count;
    Cm.Panel[0].Cursor := 1;
    Cm.Panel[0].Marked[1] := True;
    CommanderSwitchPanel(Cm);
    CommanderGoTo(Cm, 1, '/sub');
    CommanderSwitchPanel(Cm);
    Check('Командер на справжній ФС: копіювання не пропонується',
          (not CommanderRequestCopy(Cm)) and (Cm.Pend.Kind = opNone));
    Check('Командер на справжній ФС: переміщення, видалення й нова тека не пропонуються',
          (not CommanderRequestMove(Cm)) and (not CommanderRequestDelete(Cm)) and (not CommanderRequestMkDir(Cm, 'нова')) and
          (Cm.Pend.Kind = opNone));
    Cm.Pend.Kind := opDelete;
    Cm.Pend.N := 1;
    Cm.Pend.Src[0] := '/a.txt';
    CommanderConfirm(Cm);
    Check('Командер на справжній ФС: навіть примусове підтвердження нічого не виконує',
          FileExists(Root + '/a.txt') and (Cm.Pend.Kind = opNone) and (Cm.LastDone = 0));
    Check('Командер на справжній ФС: каталог показує свій вміст з ".." і без самого себе',
          (Cm.Panel[1].Path = '/sub') and (Cm.Panel[1].Count = 2));
    Cnt1 := Cm.Panel[1].Count;
    Check('Командер на справжній ФС: перегляд не змінив кількості записів', (Cnt0 = 3) and (Cnt1 = 2));
    { каталог з понад EntryMax записами }
    ForceDirectories(Root + '/many');
    for I := 1 to EntryMax + 20 do
      WriteTestFile(Root + '/many/f' + IntToStr(1000 + I) + '.txt', 1);
    Check('справжня ФС: великий каталог віддає EntryMax записів і ознаку "є ще"',
          FsList(FF, '/many', E) and (Length(E) = EntryMax) and FsTruncated(FF));
    Check('справжня ФС: наступний невеликий каталог скидає ознаку', FsList(FF, '/sub', E) and (not FsTruncated(FF)));
    CommanderGoTo(Cm, 0, '/many');
    Check('Командер: панель великого каталогу показує межу й позначає, що є ще',
          (Cm.Panel[0].Count = EntryMax) and Cm.Panel[0].More);
    CommanderGoTo(Cm, 0, '/sub');
    Check('Командер: панель невеликого каталогу без "є ще"', not Cm.Panel[0].More);
{$IFDEF UNIX}
    { символічне посилання на каталог не відкривається як каталог }
    fpSymlink(PChar(Root + '/sub'), PChar(Root + '/lnk'));
{$IFDEF UNIX}
    fpSymlink(PChar(Root + '/sub'), PChar(Root + '/lnk'));
{$ENDIF}
    LnkOk := False;
    if FsList(FF, '/', E) then
      for K := 0 to High(E) do
        if (E[K].Name = 'lnk') and (not E[K].IsDir) then LnkOk := True;
{$IFDEF UNIX}
    Check('справжня ФС: посилання на каталог показується як файл, а не каталог', LnkOk and FsIsDir(FF, '/sub'));
{$ENDIF}
{$ENDIF}
    { демонстраційна ФС лишається змінюваною }
    Check('демонстраційна ФС не лише для читання', not FsReadOnly(SampleCommander^.Fs));
  finally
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
    Check('обладнання: loop, sr і подібні не вважаються дисками', (Length(S.Disks) = 3) and HostIsRealDisk('sda') and
          (not HostIsRealDisk('loop0')) and (not HostIsRealDisk('zram0')) and (not HostIsRealDisk('dm-1')) and
          (not HostIsRealDisk('.x')));
    Check('обладнання: диски впорядковані за назвою, sda має розмір у байтах і модель без пробілів',
          (S.Disks[0].Name = '/dev/nvme0n1') and (S.Disks[1].Name = '/dev/sda') and (S.Disks[1].SizeBytes = Int64(2097152) * 512) and
          (S.Disks[1].Model = 'QEMU HARDDISK') and (not S.Disks[1].Removable));
    Check('обладнання: назва береться з device/name, коли model немає, а removable=1 запам''ятовується',
          (S.Disks[0].Model = 'Samsung') and (S.Disks[2].Name = '/dev/sdb') and S.Disks[2].Removable);
    Check('обладнання: пам''ять у МіБ, процесор і прошивка', (S.MemoryMiB = 2048) and (S.CpuModel = 'Test CPU @ 1GHz') and (S.Firmware = 'uefi'));
    Check('обладнання: звіту немає, ціль не обрано, ідентифікацію дисків не оцінено',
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
    Check('обладнання: без /sys і /proc знімок порожній, а не падає',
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
  Check('профіль: придатні докази приймаються й дають поля',
        (HwProfileCheck(Good, Info) = '') and (Info.Slug = 'acme/laptop-1') and (Info.PassCount = 1) and
    (Length(Info.PciIds) = 2) and (Length(Info.KnownLimitations) = 1) and (Length(Info.NotAssessed) = 1));
  Check('профіль: інша схема відхиляється', Mut('wsm-profile-evidence/2', 'wsm-profile-evidence/3') <> '');
  Check('профіль: без жодного pass це гіпотеза', Mut('"status":"pass"', '"status":"not-assessed"') <> '');
  Check('профіль: порожній not_assessed відхиляється', Mut('"not_assessed":["suspend"]', '"not_assessed":[]') <> '');
  Check('профіль: шлях артефакту нагору відхиляється', Mut('"artifacts/boot.log","sha', '"../boot.log","sha') <> '');
  Check('профіль: абсолютний шлях відхиляється', Mut('"path":"artifacts/boot.log"', '"path":"/etc/passwd"') <> '');
  Check('профіль: поганий sha256 відхиляється', Mut('"sha256":"' + Sha + '"}],', '"sha256":"zz"}],') <> '');
  Check('профіль: slug у великих літерах відхиляється', Mut('"slug":"acme/laptop-1"', '"slug":"Acme/Laptop"') <> '');
  Check('профіль: підпис не в нижньому регістрі відхиляється', Mut('"1af4:1043"', '"1AF4:1043"') <> '');
  Check('профіль: без підпису не зіставляється автоматично', Mut(',"hardware_signature"', ',"x_sig"') <> '');
  Check('профіль: обірваний JSON відхиляється', HwProfileCheck(Copy(Good, 1, 200), Info) <> '');
  Check('профіль: pci id з modalias',
        (HwPciIdOf('pci:v00001AF4d00001043sv00001AF4sd00000040bc01sc00i00') = '1af4:1043') and
    (HwPciIdOf('usb:v0781p5567') = '') and (HwPciIdOf('pci:v1') = ''));
  HwProfileCheck(Good, Info);
  SetLength(M, 2);
  M[0] := 'pci:v00001AF4d00001043sv00001AF4sd00000040bc01sc00i00';
  M[1] := 'pci:v00008086d00002922sv00000000sd00000000bc01sc06i01';
  Check('профіль: all збігається, коли є обидва', HwProfileMatches(Info, M));
  SetLength(M, 1);
  Check('профіль: all не збігається, коли бракує одного', not HwProfileMatches(Info, M));
  Info.MatchAny := True;
  Check('профіль: any збігається з одним', HwProfileMatches(Info, M));
  Check('профіль: порожній набір пристроїв не збігається', not HwProfileMatches(Info, nil));

  { Ідентичність диска: за target_disk профілю. }
  Check('диск: без target_disk ідентичність не оцінюється',
        (HwProfileCheck(Good, Info) = '') and not Info.HasTargetDisk);
  Check('диск: target_disk розбирається',
        (Mut('"hardware_signature"', '"target_disk":{"model":"Samsung SSD 860","size_bytes":500107862016},"hardware_signature"') = '') and
    Info.HasTargetDisk and (Info.DiskSize = 500107862016) and (Info.DiskModel = 'Samsung SSD 860'));
  Check('диск: target_disk без розміру відхиляється',
        Mut('"hardware_signature"', '"target_disk":{"model":"X"},"hardware_signature"') <> '');
  Check('диск: дробовий або нульовий розмір відхиляється',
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
  Check('диск: збігається лише точна модель і розмір; знімний ніколи',
        Snap.Disks[0].IdentityEvaluated and Snap.Disks[0].IdentityMatched and
    Snap.Disks[1].IdentityEvaluated and not Snap.Disks[1].IdentityMatched and
    not Snap.Disks[2].IdentityMatched and not Snap.Disks[3].IdentityMatched);
  HwProfileCheck(Good, Info);
  HwProfileEvaluateDisks(Info, Snap);
  Check('диск: профіль без target_disk робить диски неоціненими',
        not Snap.Disks[0].IdentityEvaluated and not Snap.Disks[0].IdentityMatched);

  { Із тимчасового кореня: профіль на місці, пристрої на місці. }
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
  Check('профіль: провайдер знаходить профіль за підписом PCI',
        (Snap.ProfileSlug = 'acme/laptop-1') and Snap.ProfileHasEvidence and Snap.ProfileMatchesReport);
  Check('профіль: обмеження й "не оцінювалось" доходять, із застереженням про суми',
        (Length(Snap.KnownLimitations) = 1) and (Length(Snap.NotAssessed) = 2) and
    (Pos('суми', Snap.NotAssessed[1]) > 0));
  Check('профіль: диск лишається неоцінений без target_disk, тож крок цілі закритий',
        (Length(Snap.Disks) = 0) or not Snap.Disks[0].IdentityEvaluated);

  { Диск зі знімка sysfs збігається з target_disk профілю (той самий шлях, що в живій системі). }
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
  Check('профіль: диск із sysfs збігається з target_disk (модель із пробілами, 131072 секторів)',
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
  Check('профіль: інше залізо не бере чужий профіль', (Snap.ProfileSlug = '') and not Snap.ProfileHasEvidence);

  Put(Dir + '/evidence.json', StringReplace(Good, 'acme/laptop-1', 'acme/other', []));
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Bad := Snap.ProfileEvidenceSource;
  Check('профіль: каталог і slug мусять збігатися, причина показується',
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
  Check('профіль: самотест не лишив тимчасових файлів', not DirectoryExists(Root));
end;

procedure HwModulesSelfTest;
const
  { Рядки справжньої бази модулів Guix (linux-libre 7.3.5), не вигадані. }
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
  Check('залізо: * ? і набір у зразку',
        HwFnMatch('pci:v*d*bc01sc06i01*', 'pci:v00008086d00002922sv00001AF4sd00001100bc01sc06i01') and
    HwFnMatch('a?c', 'abc') and not HwFnMatch('a?c', 'ac') and HwFnMatch('[a-c]x', 'bx') and
    not HwFnMatch('[!a-c]x', 'bx') and HwFnMatch('*', '') and not HwFnMatch('abc', 'abcd'));
  Check('залізо: у initrd потрібні накопичувачі, USB-контролери й virtio-блок, а графіка ні',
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
  Check('залізо: модулі для SATA, xHCI й USB-накопичувача; вбудований virtio_blk і графіка не беруться',
        (Length(Mods) = 4) and Has_('ahci') and Has_('xhci_pci') and Has_('usb_storage') and Has_('uas') and
    not Has_('virtio_blk') and not Has_('nouveau'));
  Check('залізо: без пристроїв модулів немає', Length(HwModulesFor(nil, Aliases, Builtin)) = 0);
  Check('залізо: відбиток має 16 знаків',
        (HwFingerprint(M) <> '') and (Length(HwFingerprint(M)) = 16));
  Mods := nil;
  SetLength(Mods, 6);
  Mods[0] := M[4]; Mods[1] := M[3]; Mods[2] := M[2]; Mods[3] := M[1]; Mods[4] := M[0]; Mods[5] := M[0];
  Check('залізо: той самий набір в іншому порядку дає той самий відбиток', HwFingerprint(Mods) = HwFingerprint(M));
  Mods[5] := 'pci:v00008086d00009999sv00000000sd00000000bc01sc06i01';
  Check('залізо: інший пристрій дає інший відбиток', HwFingerprint(Mods) <> HwFingerprint(M));

  { Зі справжнього каталогу sys: тимчасове дерево з modalias і базою модулів. }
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
  Check('залізо: modalias читаються з pci і usb', Length(Mods) = 2);
  Check('залізо: база модулів знаходиться в системі, що завантажилась',
        HwFindModuleDb(Root, Dir) and (Pos('7.3.5-gnu', Dir) > 0));
  Check('залізо: база модулів відсутня під порожнім коренем', not HwFindModuleDb(Root + '/nope', Dir));

  Mods := HwModulesFor(Mods, Aliases, Builtin);
  Text := HwRenderScheme('uefi', Mods, 'abcdef0123456789', 'база: тест');
  Check('залізо: hardware.scm має відбиток, режим і модулі, і не містить шляху чи імені машини',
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
  Check('залізо: уся дорога з тимчасового кореня дає hardware.scm або чесну помилку',
        not HwBuildScheme(Root + '/nope', Text, Dir) and (Dir <> '') and (Text = ''));
  Check('залізо: самотест не лишив тимчасових файлів', Has and not DirectoryExists(Root));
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
  Check('звіт: придатний звіт приймається й дає поля',
        (HwReportCheck(Good, Info) = '') and (Info.ReportId = 'hwcheck-20261214220509-422') and
        (Info.SchemaVersion = '1.0.0') and (Info.BootMode = 'uefi') and (Info.Architecture = 'x86_64') and
        (Info.DeviceCount = 2));
  Check('звіт: обірваний JSON відхиляється', Pos('JSON', HwReportCheck('{"a":', Info)) > 0);
  Check('звіт: не об''єкт відхиляється', HwReportCheck('[]', Info) <> '');
  Check('звіт: схема 2.x відхиляється з поясненням', Pos('непідтримувана', Bad('"1.0.0"', '"2.0.0"')) > 0);
  Check('звіт: без schema_version', Bad('"schema_version":"1.0.0",', '') <> '');
  Check('звіт: без report_id', Pos('report_id', Bad('"report_id":"hwcheck-20261214220509-422",', '')) > 0);
  Check('звіт: короткий report_id', Pos('report_id', Bad('hwcheck-20261214220509-422', 'short')) > 0);
  Check('звіт: без collected_at', Pos('collected_at', Bad('"collected_at":"2026-12-14T22:05:09Z",', '')) > 0);
  Check('звіт: boot_mode поза переліком', Pos('boot_mode', Bad('"uefi"', '"weird"')) > 0);
  Check('звіт: без devices', Pos('devices', Bad(',"devices":[{"device_id":"a"},{"device_id":"b"}]', '')) > 0);
  Check('звіт: без collectors', Pos('collectors', Bad('"collectors":[{"name":"wsm-hwcheck","available":true,"scope":"unprivileged-read-only"}],', '')) > 0);
  Check('звіт: відправка в мережу забороняє звіт',
        Pos('privacy', Bad('"network_upload_performed":false', '"network_upload_performed":true')) > 0);
  Check('звіт: мережеві запити забороняють звіт',
        Pos('privacy', Bad('"network_requests_performed":false', '"network_requests_performed":true')) > 0);
  Check('звіт: чутливі ідентифікатори забороняють звіт',
        Pos('privacy', Bad('"sensitive_identifiers_included":false', '"sensitive_identifiers_included":true')) > 0);
  Check('звіт: без privacy', Pos('privacy', Bad('"privacy":{"profile":"strict-local",', '"x":{')) > 0);

  HwReportCheck(Good, Info);
  Snap := SyntheticNoReport;
  HwReportApply(Info, True, Snap);
  Check('звіт: у цьому сеансі свіжий, з прошивкою зі звіту',
        (Snap.Report = hrsFresh) and (Snap.Firmware = 'uefi') and (Snap.ReportId = Info.ReportId) and
        (Pos('2 device records', Snap.ReportSource) > 0));
  Snap := SyntheticNoReport;
  HwReportApply(Info, False, Snap);
  Check('звіт: без доказу сеансу застарілий', Snap.Report = hrsStale);

  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-hw-test2';
  ForceDirectories(Root + '/run/wsm');
  ForceDirectories(Root + '/proc');
  WriteTextFile(Root + '/run/wsm/hwcheck.json', Good);
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
    Check('звіт: джерело /run робить знімок свіжим', (Snap.Report = hrsFresh) and (Snap.ReportId = Info.ReportId));
    WriteTextFile(Root + '/run/wsm/hwcheck.json', '{"schema_version":"1.0.0"}');
    Snap := Prov.Snapshot;
    Check('звіт: зіпсований звіт лишає "звіту немає" і каже чому',
          (Snap.Report = hrsMissing) and (Pos('відхилено', Snap.ReportSource) > 0));
    DeleteFile(Root + '/run/wsm/hwcheck.json');
    Snap := Prov.Snapshot;
    Check('звіт: без файлу звіту немає', Snap.Report = hrsMissing);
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
  Check('план: вільний диск 64 ГіБ складається', (Why = '') and (Pos('wsm-esp', Sum) > 0) and (Pos('wsm-root', Sum) > 0) and
    (Copy(Dig, 1, 8) = 'fnv1a64:') and (Length(Dig) = 24));
  InstallerPlanPreview(Hw, 0, Sum, Dig2);
  Check('план: відбиток стабільний', Dig = Dig2);
  Hw.Firmware := 'bios';
  InstallerPlanPreview(Hw, 0, Sum, Dig2);
  Check('план: інша прошивка дає інший відбиток й bios-розділ', (Dig <> Dig2) and (Pos('wsm-bios-boot', Sum) > 0));
  Hw.Firmware := 'uefi';
  Hw.Disks[0].HoldsKnown := False;
  Check('план: невідомо, чи диск тримає систему, плану нема',
        (InstallerPlanPreview(Hw, 0, Sum, Dig) <> '') and (Sum = '') and (Dig = ''));
  Hw.Disks[0].HoldsKnown := True;
  Hw.Disks[0].HoldsRunning := True;
  Check('план: диск зі системою відхиляється', InstallerPlanPreview(Hw, 0, Sum, Dig) <> '');
  Hw.Disks[0].HoldsRunning := False;
  Hw.Disks[0].SizeBytes := Int64(8) * 1024 * 1024 * 1024;
  Check('план: замалий диск відхиляється', InstallerPlanPreview(Hw, 0, Sum, Dig) <> '');
  Hw.Disks[0].SizeBytes := Int64(64) * 1024 * 1024 * 1024;
  Hw.Disks[0].Name := '/dev/sda1';
  Check('план: розділ не є ціллю', InstallerPlanPreview(Hw, 0, Sum, Dig) <> '');
  Hw.Disks[0].Name := '/dev/nvme0n1';
  Check('план: nvme приймається, nvme0n1p1 ні',
        (InstallerPlanPreview(Hw, 0, Sum, Dig) = '') and not InstallerPlanWholeDevice('/dev/nvme0n1p1') and
    not InstallerPlanWholeDevice('/dev/loop0') and InstallerPlanWholeDevice('/dev/mmcblk0') and
    not InstallerPlanWholeDevice('/dev/mmcblk0p1'));
  Check('план: диск поза списком', InstallerPlanPreview(Hw, 5, Sum, Dig) <> '');

  { Який диск тримає корінь, визначається з mountinfo і файлів dev у sysfs. }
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
  Check('план: корінь на vda2, отже vda тримає систему, sda вільний',
        (Length(Snap.Disks) = 2) and Snap.Disks[0].HoldsKnown and not Snap.Disks[0].HoldsRunning and
    Snap.Disks[1].HoldsRunning);
  Put(Root + '/proc/self/mountinfo', '24 1 253:0 / / rw,relatime shared:1 - ext4 /dev/mapper/root rw');
  Prov := THostHwProvider.Create(Root);
  try
    Snap := Prov.Snapshot;
  finally
    Prov.Free;
  end;
  Check('план: корінь поза дисками (dm) лишає стан невідомим, а не вільним',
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
  Check('докази: звіт, профіль і диск зі знімка відкривають кроки до цілі',
        InstallerStepAllowsNext(isHardware, Hw, Ev) and InstallerStepAllowsNext(isProfile, Hw, Ev) and
    InstallerStepAllowsNext(isTarget, Hw, Ev));
  Check('докази: плану й згоди немає, тож згода закрита',
        not Ev.PlanPreviewAvailable and not InstallerStepAllowsNext(isConsent, Hw, Ev));
  Check('докази: без відомостей про диск зі системою план відмовляє з причиною',
        (Ev.PlanRefusal <> '') and (Ev.PlanDigest = '') and (Ev.PlanSummary = ''));
  Hw.Disks[0].HoldsKnown := True;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('докази: диск відомий і вільний, план є, а згода все одно закрита',
        Ev.PlanPreviewAvailable and (Ev.PlanDigest <> '') and (Ev.PlanRefusal = '') and
    not InstallerStepAllowsNext(isConsent, Hw, Ev));
  Hw := SyntheticNoReport;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('докази: без звіту крок "Обладнання" закритий', not InstallerStepAllowsNext(isHardware, Hw, Ev));
  Hw := SyntheticNoProfile;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('докази: без профілю закритий крок "Профіль"',
        InstallerStepAllowsNext(isHardware, Hw, Ev) and not InstallerStepAllowsNext(isProfile, Hw, Ev));
  Hw := SyntheticVerified;
  Hw.Disks[0].IdentityMatched := False;
  InstallerAppEvidenceFromHw(Hw, Ev);
  Check('докази: диск, що не збігається з профілем, закриває ціль',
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
  Check('інсталятор: вікна ще немає', WmFindApp(Wm, AppInstaller) < 0);
  InstallerAppOpen(Wm, Dmg);
  Check('інсталятор: іконка відкриває вікно', WmFindApp(Wm, AppInstaller) >= 0);
  N1 := Wm.Count;
  InstallerAppOpen(Wm, Dmg);
  N2 := Wm.Count;
  Check('інсталятор: повторне відкриття не додає вікна', N1 = N2);
  Check('інсталятор: чужа команда не споживається',
        not InstallerAppCommand(Wm, AppInstaller + 1, CmdAppBase, Dmg));
  WmCloseApp(Wm, AppInstaller, Dmg);
  InstallerAppTake(Wm, Dmg);
  InstallerAppOpen(Wm, Dmg);
  Check('інсталятор: після закриття відкривається знову', WmFindApp(Wm, AppInstaller) >= 0);
  WmCloseApp(Wm, AppInstaller, Dmg);
  InstallerAppTake(Wm, Dmg);
end;

var
  PowerCalls: LongInt = 0;

{ Підставне живлення: тест ніколи не чіпає машину. }
function TestPower(Action: TOsPowerAction; var Message: string): Boolean;
begin
  Inc(PowerCalls);
  Message := '';
  Result := True;
end;

function TestStorageLine(Index: LongInt; var Line: string): Boolean;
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

var
  FakeNext: LongInt = -1;

function FakeBootGet(const Name: string; Buf: PByte; var Size: LongInt): Boolean;

  procedure Give(const B: array of Byte);
  var
    I: LongInt;
  begin
    Size := Length(B);
    for I := 0 to High(B) do
      Buf[I] := B[I];
  end;

begin
  Result := True;
  if Name = 'BootCurrent' then
    Give([1, 0])
  else if Name = 'BootOrder' then
    Give([3, 0, 1, 0, 9, 0, 2, 0])
  else if Name = 'Boot0001' then
    Give([1, 0, 0, 0, 0, 0, Ord('U'), 0, Ord('S'), 0, Ord('B'), 0, 0, 0])
  else if Name = 'Boot0002' then
    Give([0, 0, 0, 0, 0, 0, Ord('x'), 0, 0, 0])                  { вимкнений }
  else if Name = 'Boot0003' then
    Give([1, 0, 0, 0, 4, 0, $14, $04, $38, $04, 0, 0, 1, 2, 3, 4])  { кирилиця }
  else
    Result := False;
end;

function FakeBootSet(const Name: string; Buf: PByte; Size: LongInt): Boolean;
begin
  Result := (Name = 'BootNext') and (Size = 2);
  if Result then
    FakeNext := Buf[0] or (Buf[1] shl 8);
end;

procedure BootSelfTest;
var
  L: TBootList;
  Wm: TWm;
  D: TRegion;
  Cut: array[0..7] of Byte = (1, 0, 0, 0, 0, 0, 65, 0);
begin
  Check('запуск: назва запису', BootVarName($1A2B) = 'Boot1A2B');
  Check('запуск: обрізаний запис відкинуто', BootEntryName(@Cut[0], 8) = '');
  BootListRead(L);
  Check('запуск: без прошивки перелік порожній', L.Count = 0);
  BootGet := @FakeBootGet;
  BootSet := @FakeBootSet;
  BootListRead(L);
  Check('запуск: порядок прошивки, вимкнені й зниклі пропущено',
        (L.Count = 2) and (L.Item[0].Num = 3) and (L.Item[1].Num = 1));
  Check('запуск: назви з UCS-2', (L.Count = 2) and (L.Item[0].Name = 'Ди') and (L.Item[1].Name = 'USB'));
  Check('запуск: позначено, звідки запущено', (L.Count = 2) and L.Item[1].Current and not L.Item[0].Current);

  WmInit(Wm, 480, 270);
  SetLength(D, 0);
  WmBootOpen(Wm, D);
  Check('запуск: вікно відкрито', Wm.BootId <> 0);
  WmDialogKey(Wm, vy_events.kDown, 0, D);
  WmDialogKey(Wm, vy_events.kEnter, 0, D);
  WmBootTake(Wm, D);
  Check('запуск: вибір записує BootNext', FakeNext = 1);
  Check('запуск: перезавантаження лише з підтвердженням', not Wm.QuitRequested);
  BootGet := nil;
  BootSet := nil;
end;

procedure TailSelfTest;
var
  T: TTail;
  I: LongInt;
  Wm: TWm;
  D: TRegion;
begin
  TailClear(T);
  for I := 1 to 20 do
    TailAdd(T, IntToStr(I));
  Check('хвіст: без гортання видно кінець', TailLine(T, TailFirst(T, 5)) = '16');
  TailScroll(T, 5, 5);
  Check('хвіст: назад на сторінку', TailLine(T, TailFirst(T, 5)) = '11');
  TailAdd(T, '21');
  Check('хвіст: новий рядок не зсуває відгорнуте', TailLine(T, TailFirst(T, 5)) = '11');
  TailScroll(T, 1000, 5);
  Check('хвіст: далі першого рядка не йде', TailLine(T, TailFirst(T, 5)) = '1');
  TailScroll(T, -1000, 5);
  Check('хвіст: уперед до кінця', TailLine(T, TailFirst(T, 5)) = '17');
  for I := 22 to TailMax + 30 do
    TailAdd(T, IntToStr(I));
  Check('хвіст: переповнення відкидає найстаріші',
        (T.Count = TailMax) and (T.Total = TailMax + 30) and (TailLine(T, 0) = '31'));
  TailClear(T);
  TailScroll(T, 5, 5);
  Check('хвіст: порожній не гортається', (T.Back = 0) and (TailFirst(T, 5) = 0));

  WmInit(Wm, 480, 270);
  SetLength(D, 0);
  EditorOpenMemory(Wm, 'a.pas', 'begin end.', D);
  EditorRunStarted(Wm, D);
  for I := 1 to 30 do
    EditorRunOutputLine('р' + IntToStr(I), Wm, D);
  Check('редактор: увесь вивід збережено',
        (EditorRunOutputCount = 30) and (EditorRunOutputText(0) = 'р1'));
  Check('редактор: видно кінець виводу', EditorRunOutputShown = 'р26');
  Check('редактор: Ctrl+PgUp гортає вивід',
        EditorHandleKey(Wm, vy_events.kPgUp, vy_events.modCtrl, D) and (EditorRunOutputShown = 'р21'));
  EditorHandleKey(Wm, vy_events.kPgDn, vy_events.modCtrl, D);
  Check('редактор: Ctrl+PgDn вертає', EditorRunOutputShown = 'р26');
  { точки на кнопках [вище] і [нижче] у заголовку панелі при полотні 480x270 }
  EditorMouseDown(Wm, 390, 209, D);
  Check('редактор: клік «вище» гортає', EditorRunOutputShown = 'р21');
  EditorMouseDown(Wm, 444, 209, D);
  Check('редактор: клік «нижче» вертає', EditorRunOutputShown = 'р26');
  EditorRunStarted(Wm, D);
  Check('редактор: новий запуск починає заново', EditorRunOutputCount = 0);
end;

procedure IdleSelfTest;
var
  S: TIdle;
  Was: LongInt;
  P, Q: TPrefs;
const
  Minute = Int64(60000000);
begin
  Was := IdleMinutes;
  IdleMinutes := 10;
  IdleStart(S, 0);
  Check('простій: до строку екран горить', not IdleTick(S, 10 * Minute - 1) and not S.Blank);
  Check('простій: після строку гасне, і лише раз', IdleTick(S, 10 * Minute) and S.Blank and not IdleTick(S, 11 * Minute));
  Check('простій: перша дія лише будить', IdleEvent(S, vy_events.evKey, 12 * Minute) and not S.Blank);
  Check('простій: після пробудження вказівник видно', not S.PointerHidden);
  Check('простій: наступна дія вже проходить', not IdleEvent(S, vy_events.evMouseDown, 12 * Minute + 1));
  Check('простій: відлік від останньої дії', not IdleTick(S, 22 * Minute));
  IdleEvent(S, vy_events.evKey, 23 * Minute);
  Check('вказівник: під час друку схований', S.PointerHidden);
  IdleEvent(S, vy_events.evMouseMove, 23 * Minute + 1);
  Check('вказівник: рух миші повертає', not S.PointerHidden);
  IdleMinutes := 0;
  IdleStart(S, 0);
  Check('простій: «ніколи» не гасить', not IdleTick(S, 1000 * Minute));
  IdleMinutes := 30;
  PrefsCollect(P);
  IdleMinutes := 5;
  Q := P;
  Check('простій: хвилини зберігаються в налаштуваннях',
        (SettingsParse(SettingsSerialize(P), Q) = '') and (Q.IdleMinutes = 30));
  IdleMinutes := Was;
end;

procedure SysInfoSelfTest;
var
  Info: TSysInfo;
  Wm: TWm;
  Dmg: TRegion;
  Root, Err: string;
  I: LongInt;
  Big: Boolean;
  Cap: TOsPowerCapability;
begin
  Check('Guix: рядки-коментарі прибираються, код лишається',
        SysStripComments(';; a' + #10 + '  ;; b' + #10 + '(x ";")' + #10) = '(x ";")' + #10);
  FillChar(Info, SizeOf(Info), 0);
  Check('Guix: parameters дає підпис, ядро й число аргументів',
        (SysParseParameters(SampleParams, Info) = '') and (Info.Label_ = 'GNU with Linux-Libre 7.3.5') and
        (Info.Kernel = 'Linux-Libre 7.3.5') and (Info.ArgCount = 3));
  Check('Guix: parameters з чужим виразом, без підпису й обірваний відхиляються',
        (SysParseParameters('(hello world)', Info) <> '') and
        (SysParseParameters('(boot-parameters (version 1))', Info) <> '') and
        (SysParseParameters('(boot-parameters (version 1) (label "x"', Info) <> '') and
        (SysParseParameters('', Info) <> ''));
  Check('Guix: manifest версії 4 з коментарями й вкладеними search-paths розібрано',
        (SysParseManifest(SampleManifest(3, '4'), Info) = '') and (Info.PkgTotal = 3) and
        (Info.PkgCount = 3) and (Info.Pkg[0].Name = 'pkg101') and (Info.Pkg[2].Version = '1.3'));
  Check('Guix: manifest версії 3 теж читається', SysParseManifest(SampleManifest(1, '3'), Info) = '');
  Check('Guix: невідома версія, порожній перелік і не manifest відхиляються',
        (SysParseManifest(SampleManifest(2, '9'), Info) <> '') and
        (SysParseManifest(SampleManifest(0, '4'), Info) <> '') and
        (SysParseManifest('(parameters)', Info) <> ''));
  Check('Guix: 150 пакетів лічаться всі, а зберігається не більше за межу',
        (SysParseManifest(SampleManifest(150, '4'), Info) = '') and (Info.PkgTotal = 150) and (Info.PkgCount = SyMaxPkgs));
  Check('Guix: номер покоління з назви посилання',
        (SysGenNumber('system-12-link') = 12) and (SysGenNumber('system--link') = -1) and
        (SysGenNumber('system-x-link') = -1) and (SysGenNumber('profile-3-link') = -1) and
        (SysGenNumber('system-1234567890-link') = -1));
  { справжні файли в тимчасовому корені }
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
    Check('Guix: SysRead читає файли з кореня', (Err = '') and (Info.PkgTotal = 20) and (Info.Kernel = 'Linux-Libre 7.3.5'));
    Check('Guix: покоління рахуються за назвою, інші файли ігноруються',
          (Info.GenCount = 2) and (Info.Gen = 3));
    Check('Guix: без файлів SysRead повертає помилку, а не падає',
          SysRead(Root + '/нема', Info) <> '');
    Err := SysRead(Root, Info);
    { сторінка }
    WmInit(Wm, 480, 270);
    SetLength(Dmg, 0);
    WmSystemShow(Wm, Info, '', Dmg);
    Check('сторінка "Система": 4 службових рядки, 11 пакетів і рядок про решту',
          (Wm.SysId <> 0) and (Wm.SysDlg.Ctl[1].ItemCount = 16) and
          (Pos('ще 9', string(Wm.SysDlg.Ctl[1].Items[15])) > 0));
    Big := True;
    for I := 0 to Wm.SysDlg.Ctl[1].ItemCount - 1 do
      if Length(string(Wm.SysDlg.Ctl[1].Items[I])) >= 45 then Big := False;
    Check('сторінка "Система": жоден рядок не впирається в межу елемента списку', Big);
    Wm.SysDlg.Result := 2;
    WmSystemTake(Wm, Dmg);
    Check('сторінка "Система": "Закрити" закриває вікно', Wm.SysId = 0);
    { рядок про диск з хука ядра (K6): без хука сторінка не змінюється, з хуком рядок іде другим }
    Err := SysRead(Root, Info);
    OsSetStorageHook(@TestStorageLine);
    try
      WmSystemShow(Wm, Info, '', Dmg);
      Check('сторінка "Система": хук сховища додає рядки про диски одразу після ядра, список не переповнюється',
            (Wm.SysId <> 0) and (Wm.SysDlg.Ctl[1].ItemCount = 16) and
            (Pos('ще 12', string(Wm.SysDlg.Ctl[1].Items[15])) > 0) and
            (Pos('Ядро: ', string(Wm.SysDlg.Ctl[1].Items[0])) = 1) and
            (string(Wm.SysDlg.Ctl[1].Items[1]) = 'Диск 00:03.0: читання') and
            (string(Wm.SysDlg.Ctl[1].Items[2]) = 'SATA 00:1f.2: диск 1, читання') and
            (string(Wm.SysDlg.Ctl[1].Items[3]) = 'NVMe 00:04.0: диск, читання'));
      Wm.SysDlg.Result := 2;
      WmSystemTake(Wm, Dmg);
      WmSystemShow(Wm, Info, 'нема файлів', Dmg);
      Check('сторінка "Система": диск видно й тоді, коли стану Guix немає (так у ядрі)',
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
    Check('сторінка "Система": після зняття хука рядка про диск нема',
          (Wm.SysDlg.Ctl[1].ItemCount = 16) and (Pos('Диск', string(Wm.SysDlg.Ctl[1].Items[1])) = 0));
    Wm.SysDlg.Result := 2;
    WmSystemTake(Wm, Dmg);
    Wm.SysRoot := Root;
    WmSystemOpen(Wm, Dmg);
    Check('сторінка "Система": Open читає з кореня, перший рядок про ядро',
          (Wm.SysId <> 0) and (Pos('Ядро: Linux-Libre', string(Wm.SysDlg.Ctl[1].Items[0])) = 1));
    Wm.SysRoot := Root + '/нема';
    Wm.SysDlg.Result := 1;
    WmSystemTake(Wm, Dmg);
    Check('сторінка "Система": "Оновити" без файлів показує помилку',
          (Wm.SysId <> 0) and (Wm.SysDlg.Ctl[1].ItemCount = 1) and (Pos('недоступний', string(Wm.SysDlg.Ctl[1].Items[0])) > 0));
    Wm.SysDlg.Result := 2;
    WmSystemTake(Wm, Dmg);
    SetLength(Dmg, 0);
    WmSettingsOpen(Wm, Dmg);
    Check('налаштування: десятий пункт "Система" відкриває сторінку',
          (Wm.SetDlg.Ctl[1].ItemCount = 12) and (Wm.SetDlg.Ctl[1].Items[9] = 'Система'));
    Wm.SetDlg.Ctl[1].Sel := 9;
    Wm.SetDlg.Result := 1;
    WmSettingsTake(Wm, Dmg);
    Check('налаштування: "Система" відкриває сторінку системи', Wm.SysId <> 0);
    Wm.SysDlg.Result := 2;
    WmSystemTake(Wm, Dmg);
    { живлення з вікна "Система" питає так само, як меню }
    Cap.CanShutdown := True;
    Cap.CanReboot := True;
    PowerCalls := 0;
    OsSetPowerHooks(Cap, @TestPower);
    try
      WmSystemShow(Wm, Info, '', Dmg);
      Wm.SysDlg.Result := 3;
      WmSystemTake(Wm, Dmg);
      Check('сторінка "Система": "Вимкнути" спершу питає', (PowerCalls = 0) and (Wm.PowerId <> 0) and
            (Wm.PowerCmd = cmPowerOff));
      Wm.PowerDlg.Result := 2;
      WmPowerTake(Wm, Dmg);
      Check('сторінка "Система": "Скасувати" не чіпає живлення', (PowerCalls = 0) and (Wm.PowerId = 0));
      Wm.SysDlg.Result := 4;
      WmSystemTake(Wm, Dmg);
      Check('сторінка "Система": "Перезавантажити" спершу питає', (PowerCalls = 0) and (Wm.PowerId <> 0) and
            (Wm.PowerCmd = cmPowerReboot));
      Wm.PowerDlg.Result := 1;
      WmPowerTake(Wm, Dmg);
      Check('сторінка "Система": після "Так" дія виконується один раз', PowerCalls = 1);
    finally
      Cap.CanShutdown := False;
      Cap.CanReboot := False;
      OsSetPowerHooks(Cap, nil);
    end;
    Check('порядок назв: апостроф не важить, як його не напиши',
          NameLess('п''ятак', 'п’ять') and NameLess('п’ятак', 'пʼять') and
          NameLess('пр', 'п''ять') and not NameLess('п’ять', 'пр'));
    Check('порядок назв: назви, що різняться лише апострофом, мають сталий порядок',
          NameLess('пять', 'п''ять') <> NameLess('п''ять', 'пять'));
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
  FF, MF: TFs;
  Cm, Dm: TCommander;
  MFs: TMemFs;
  I: LongInt;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'vy-view-test';
  ForceDirectories(Root + '/dir');
  WriteTextFile(Root + '/crlf.txt', 'один' + #13#10 + 'два' + #13#10 + 'три');
  WriteTextFile(Root + '/bin.dat', 'ab' + #0 + 'cd');
  { Літера тут - справжня UTF-8-літера, а не сирий байт: у KOI8-U байт $FF
    був літерою "Ъ", в UTF-8 такий байт літерою вже не є, і компілятор
    перетворив би його на "?" ще до запису у файл - перевірка тоді
    стверджувала б, що літера зіпсувалася. Перевіряємо те саме, але на
    справжній дволітерній кирилиці: обидва байти літери мусять дійти
    до екрана цілими. }
  WriteTextFile(Root + '/bad.txt', 'a' + 'Ъ' + 'b' + #9 + 'c' + #1 + 'ї');
  WriteTextFile(Root + '/empty.txt', '');
  S := '';
  for I := 1 to 7500 do
    S := S + 'abcdefghi' + #10;
  WriteTextFile(Root + '/big.txt', S);
  S := '';
  for I := 1 to 30 do
    S := S + 'рядок ' + IntToStr(I) + #10;
  WriteTextFile(Root + '/thirty.txt', S);
  RealFsInit(Fs, Root);
  FF := RealFsAsFs(Fs);
  CommanderInit(Cm, FF);
  try
    CommanderGoTo(Cm, 0, '/');
    { курсор на файл за назвою }
    I := 0;
    while (I < Cm.Panel[0].Count) and (Cm.Panel[0].E[I].Name <> 'crlf.txt') do Inc(I);
    Cm.Panel[0].Cursor := I;
    CommanderEnter(Cm, 0);
    Check('перегляд: Enter на файлі відкриває перегляд, CRLF прибрано',
          Cm.Viewing and (Length(Cm.ViewLine) = 3) and (Cm.ViewLine[0] = 'один') and
          (Cm.ViewLine[2] = 'три') and (Cm.ViewNote = '') and (Cm.ViewTitle = 'crlf.txt'));
    CommanderKeyDown(Cm, kEsc, 0);
    Check('перегляд: Esc повертає панелі, перелік цілий', (not Cm.Viewing) and (Cm.Panel[0].Count = 7));
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'dir' do Inc(I);
    Cm.Panel[0].Cursor := I;
    CommanderEnter(Cm, 0);
    Check('перегляд: Enter на каталозі, як і раніше, заходить у нього', (not Cm.Viewing) and (Cm.Panel[0].Path = '/dir'));
    CommanderUp(Cm, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'bin.dat' do Inc(I);
    Cm.Panel[0].Cursor := I;
    CommanderEnter(Cm, 0);
    Check('перегляд: двійковий файл не показується, є примітка',
          Cm.Viewing and (Length(Cm.ViewLine) = 0) and (Pos('двійков', Cm.ViewNote) > 0));
    CommanderKeyDown(Cm, kBackspace, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'bad.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    CommanderEnter(Cm, 0);
    Check('перегляд: керівний символ стає "*", табуляція пробілами, літери UTF-8 лишаються',
          Cm.Viewing and (Length(Cm.ViewLine) = 1) and (Cm.ViewLine[0] = 'aЪb    c*ї'));
    CommanderKeyDown(Cm, kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'empty.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    CommanderEnter(Cm, 0);
    Check('перегляд: порожній файл відкривається без рядків', Cm.Viewing and (Length(Cm.ViewLine) = 0));
    CommanderKeyDown(Cm, kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'big.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    CommanderEnter(Cm, 0);
    Check('перегляд: великий файл обрізається до межі рядків і має примітку',
          Cm.Viewing and (Length(Cm.ViewLine) = ViewLines) and (Pos('початок', Cm.ViewNote) > 0));
    CommanderKeyDown(Cm, kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'thirty.txt' do Inc(I);
    Cm.Panel[0].Cursor := I;
    CommanderEnter(Cm, 0);
    Cm.ViewRows := 10;
    CommanderKeyDown(Cm, kDown, 0);
    Check('перегляд: стрілка вниз прокручує на рядок', Cm.ViewTop = 1);
    CommanderKeyDown(Cm, kPgDn, 0);
    Check('перегляд: PgDn на сторінку без одного рядка', Cm.ViewTop = 10);
    CommanderKeyDown(Cm, kEnd, 0);
    Check('перегляд: End до кінця (30 - 10 = 20), далі не їде', Cm.ViewTop = 20);
    CommanderKeyDown(Cm, kDown, 0);
    Check('перегляд: нижче кінця не прокручується', Cm.ViewTop = 20);
    CommanderKeyDown(Cm, kHome, 0);
    CommanderKeyDown(Cm, kUp, 0);
    Check('перегляд: Home і вгору не виходять за початок', Cm.ViewTop = 0);
    Check('перегляд: сторонні клавіші не змінюють перегляд і не діють на панелі',
          (not CommanderKeyDown(Cm, kTab, 0)) and Cm.Viewing and (Cm.Active = 0));
    CommanderKeyDown(Cm, kEsc, 0);
    {$IFDEF UNIX}
    fpSymlink(PChar(Root + '/crlf.txt'), PChar(Root + '/lnk'));
    fpMkfifo(PChar(Root + '/pipe'), &600);
    CommanderGoTo(Cm, 0, '/');
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'pipe' do Inc(I);
    Cm.Panel[0].Cursor := I;
    CommanderEnter(Cm, 0);
    Check('перегляд: канал (FIFO) не відкривається й не зависає',
          Cm.Viewing and (Length(Cm.ViewLine) = 0) and (Pos('не звичайний', Cm.ViewNote) > 0));
    CommanderKeyDown(Cm, kEsc, 0);
    I := 0;
    while Cm.Panel[0].E[I].Name <> 'lnk' do Inc(I);
    Cm.Panel[0].Cursor := I;
    CommanderEnter(Cm, 0);
    Check('перегляд: символічне посилання не відкривається', Cm.Viewing and (Pos('не звичайний', Cm.ViewNote) > 0));
    CommanderKeyDown(Cm, kEsc, 0);
    Check('перегляд: шлях із ".." відхиляється на рівні ФС', FsReadHead(FF, '/../etc/passwd', 100, S) <> '');
    {$ENDIF}
  finally
        DeleteFile(Root + '/lnk');
    DeleteFile(Root + '/pipe');
    for S in ['crlf.txt', 'bin.dat', 'bad.txt', 'empty.txt', 'big.txt', 'thirty.txt'] do
      DeleteFile(Root + '/' + S);
    RemoveDir(Root + '/dir');
    RemoveDir(Root);
  end;
  MemFsInit(MFs);
  MF := MemFsAsFs(MFs);
  MemFsAddFile(MFs, '/a.txt', 10);
  CommanderInit(Dm, MF);
  CommanderGoTo(Dm, 0, '/');
  Dm.Panel[0].Cursor := 0;
  CommanderEnter(Dm, 0);
  Check('перегляд: у демо-файлах у пам''яті теж відкривається', Dm.Viewing and (Length(Dm.ViewLine) = 3));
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
  Check('щиток: п''ята іконка має назву й малюнок', (IconName(IconDashboard) = 'Щиток') and (IconInkCount(IconDashboard) > 100));
  RegInit(Reg);
  RegisterStandard(Reg);
  WmInit(Wm, 480, 270);
  SetLength(Dmg, 0);
  WmDashOpen(Wm, Dmg);
  Check('щиток: відкривається, у списку дев''ять рядків', (Wm.DashId <> 0) and (Wm.DashDlg.Ctl[1].ItemCount = 9));
  Check('щиток: перший рядок про час роботи, третій про екран',
        (Pos('Працює: ', string(Wm.DashDlg.Ctl[1].Items[0])) = 1) and
        (Pos('480x270', string(Wm.DashDlg.Ctl[1].Items[2])) > 0));
  Ok := True;
  for N := 0 to Wm.DashDlg.Ctl[1].ItemCount - 1 do
    if Length(Wm.DashDlg.Ctl[1].Items[N]) >= 44 then Ok := False;   { довгі рядки обрізало б посеред літери }
  Check('щиток: жоден рядок не впирається в межу довжини', Ok);
  N := Wm.Count;
  WmDashOpen(Wm, Dmg);
  Check('щиток: повторне відкриття піднімає наявне вікно', Wm.Count = N);
  Wm.DashDlg.Result := 1;
  WmDashTake(Wm, Dmg);
  Check('щиток: "Оновити" перечитує сторінку й лишає одне вікно', (Wm.DashId <> 0) and (Wm.Count = N));
  Wm.DashDlg.Result := 2;
  WmDashTake(Wm, Dmg);
  Check('щиток: "Закрити" закриває вікно', (Wm.DashId = 0) and (Wm.Count = N - 1));
  Wm.IconsShown := True;
  Wm.IconX[IconDashboard] := 100;
  Wm.IconY[IconDashboard] := 100;
  SetLength(Dmg, 0);
  CoreHandle(Wm, Reg, MakeMouse(evMouseDouble, 110, 110), Dmg);
  Check('щиток: подвійний клік по іконці відкриває вікно', Wm.DashId <> 0);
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
  Check('перенесення іконок: дрібне тремтіння лишається кліком, іконка не зсунулась',
        (R2.L = R.L) and (R2.T = R.T) and (Wm.IconSel = 0));
  Send(evMouseDown, X0, Y0);
  Send(evMouseMove, X0 - 200, Y0 + 60);
  R2 := WmIconRect(Wm, 0);
  Check('перенесення іконок: іконка їде за вказівником', (R2.L = R.L - 200) and (R2.T = R.T + 60));
  Send(evMouseUp, X0 - 200, Y0 + 60);
  R2 := WmIconRect(Wm, 0);
  Check('перенесення іконок: після відпускання лишається там, де вільно',
        (R2.L = R.L - 200) and (R2.T = R.T + 60));
  WmPaintAll(Wm, G);
  Check('перенесення іконок: часткове й повне малювання збігаються', SameFrames(F, G));
  Check('перенесення іконок: стіл не зсунувся', (Wm.ViewX = 0) and (Wm.ViewY = 0) and (not Wm.Panning));
  { кидаємо іконку 2 просто на іконку 1: вона має стати на найближче вільне місце }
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
  Check('перенесення іконок: кинута на зайняте місце стає поруч, іконки не налягають', Ok);
  R2 := WmIconRect(Wm, 2);
  Check('перенесення іконок: вона лишилась біля місця відпускання',
        (Abs(R2.L - R.L) <= 100) and (Abs(R2.T - R.T) <= 60) and (R2.T >= MenuBarH));
  WmPaintAll(Wm, G);
  Check('перенесення іконок: після кидання на зайняте часткове й повне малювання збігаються',
        SameFrames(F, G));
  Send(evMouseDown, WmIconRect(Wm, 0).L + 40, WmIconRect(Wm, 0).T + 12);
  Send(evMouseMove, 5000, 5000);
  R2 := WmIconRect(Wm, 0);
  Send(evMouseUp, 5000, 5000);
  Check('перенесення іконок: за межі екрана не виходить',
        (R2.R <= 480) and (R2.B <= 270) and (R2.L >= 0) and (R2.T >= MenuBarH));
  { збереження }
  Check('перенесення іконок: перестановку позначено для збереження', Wm.IconsDirty);
  WmIconsStore(Wm);
  PrefsCollect(Pf);
  Pf2 := Pf;
  Check('перенесення іконок: налаштування записують і читають місце', 
        (SettingsParse(SettingsSerialize(Pf), Pf2) = '') and (Pf2.IconX[0] = Pf.IconX[0]) and
        (Pf2.IconY[3] = Pf.IconY[3]) and (Pf.IconX[0] >= 0));
  Check('перенесення іконок: хибний номер чи значення відхиляються',
        (SettingsParse('icon.9.x=5', Pf2) <> '') and (SettingsParse('icon.0.x=-3', Pf2) <> '') and
        (SettingsParse('icon.0.x=abc', Pf2) <> ''));
  IconSavedX[1] := 5000;
  IconSavedY[1] := 5000;
  WmInit(Wm, 480, 270);
  WmIconsRestore(Wm);
  R2 := WmIconRect(Wm, 1);
  Check('перенесення іконок: збережене місце за межами екрана втискається в екран',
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
  Check('перенесення іконок: без збереженого лишається початкове місце',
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
  Check('іконки: кожна має назву й малюнок', Ok and (IconName(IconCount) = ''));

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
  Check('іконки: змішаний набір зберігає плоскі значки й затінює об''ємні', Ok);
  Check('іконки: невідомий стиль відхиляється без зміни активного',
    (not IconStyleApply(-1)) and (IconStyle = 1) and
    (not IconStyleApply(IconStyleCount)) and (IconStyle = 1));

  FrameInit(F, IconSize, IconSize);
  DrawIcon(F, 0, 0, IconCommander, False);
  FrameInit(G, IconSize, IconSize);
  DrawIcon(G, 0, 0, IconCommander, True);
  Check('іконки: інверсія міняє чорно-білі пікселі', not SameFrames(F, G));

  { Пробіл у спрайті прозорий: він не затирає вже намальований стіл. }
  FrameInit(F, IconSize + 2, IconSize + 2);
  for Y := 0 to FrameH(F) - 1 do
    for X := 0 to FrameW(F) - 1 do
      FrameSet(F, X, Y, True);
  DrawIcon(F, 1, 1, IconCommander, False);
  Check('іконки: прозорий кут не змінює фон під значком', FrameGet(F, 1, 1));
  FrameClone(F, G);
  DrawIcon(F, 1, 1, -1, False);
  Check('іконки: невідомий номер не змінює кадр', SameFrames(F, G));
  Check('іконки: попередній стиль відновлено після тесту', IconStyleApply(OldStyle));

  RegInit(Reg);
  RegisterStandard(Reg);
  WmInit(Wm, 480, 270);
  FrameInit(F, 480, 270);
  FrameInit(G, 480, 270);
  Check('іконки: у голій сцені вимкнені, під ними нічого не ловиться',
        (not Wm.IconsShown) and (WmIconAt(Wm, 440, 30) = -1));
  WmPaintAll(Wm, F);
  Wm.IconsShown := True;
  WmPaintAll(Wm, G);
  Check('іконки: показані змінюють малюнок стола', not SameFrames(F, G));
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
  Check('іконки: усі вміщаються на екран 480x270 між стрічкою й доком й не налягають', Ok);
  Check('іконки: клітинка під точкою дає номер, порожнє місце дає -1',
        (WmIconAt(Wm, CenterX(0), CenterY(0)) = 0) and (WmIconAt(Wm, CenterX(3), CenterY(3)) = 3) and
        (WmIconAt(Wm, 20, 100) = -1) and (WmIconAt(Wm, CenterX(0), 5) = -1));
  WmPaintAll(Wm, F);
  Send(evMouseDown, CenterX(1), CenterY(1));
  Check('іконки: клік виділяє іконку й не починає зсув столу', (Wm.IconSel = 1) and (not Wm.Panning));
  Send(evMouseUp, CenterX(1), CenterY(1));
  WmPaintAll(Wm, G);
  Check('іконки: вибір перемальовано з пошкодженої області так, як повне перемальовування', SameFrames(F, G));
  Send(evMouseDown, 20, 100);
  Check('іконки: клік по порожньому знімає вибір і тягне стіл', (Wm.IconSel = -1) and Wm.Panning);
  Send(evMouseUp, 20, 100);
  WmPaintAll(Wm, G);
  Check('іконки: після зняття вибору часткове й повне малювання збігаються', SameFrames(F, G));
  { зсув разом зі столом }
  R := WmIconRect(Wm, 0);
  SetLength(Dmg, 0);
  WmPan(Wm, 7, -5, Dmg);
  R2 := WmIconRect(Wm, 0);
  Check('іконки: їдуть разом зі столом', (R2.L = R.L + 7) and (R2.T = R.T - 5));
  WmPanHome(Wm, Dmg);
  R2 := WmIconRect(Wm, 0);
  Check('іконки: "Стіл на місце" повертає їх', (R2.L = R.L) and (R2.T = R.T));
  { вікно над іконкою перекриває її }
  DlgInit(IconDlg);
  R := WmIconRect(Wm, 2);
  SetLength(Dmg, 0);
  Cnt := Wm.Count;
  if WmAddDialog(Wm, R.L, R.T, 60, 40, @IconDlg, 'x', 0) then
    Check('іконки: вікно зверху перекриває іконку, клік у нього не виділяє її',
          (WmIconAt(Wm, CenterX(2), CenterY(2)) = -1) and (Wm.Count = Cnt + 1))
  else
    Check('іконки: вікно зверху (діалог не додано)', False);
  WmCloseTop(Wm, Dmg);
  { подвійний клік відкриває програму }
  Cnt := Wm.Count;
  Send(evMouseDouble, CenterX(1), CenterY(1));
  Check('іконки: подвійний клік по "Налаштуваннях" відкриває їх', Wm.SetId <> 0);
  Send(evMouseDouble, CenterX(3), CenterY(3));
  Check('іконки: подвійний клік по "Зерну" відкриває сторінку', Wm.SeedId <> 0);
  N := Wm.Count;
  Send(evMouseDouble, CenterX(0), CenterY(0));
  Check('іконки: подвійний клік по "Командеру" відкриває вікно', Wm.Count > N);
  N := Wm.Count;
  Send(evMouseDouble, CenterX(2), CenterY(2));
  Check('іконки: подвійний клік по "Диспетчеру" відкриває вікно', Wm.Count > N);
end;

{ Вікно "Увага" (Ctrl+Alt+Del): відкриття, безпечне значення за замовчуванням, дії, повторне відкриття. }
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
  Check('ctrl+alt+del розбирається', ParseBinding('ctrl+alt+del', Key, Mods) and (Key = kDel) and
        (Mods = modCtrl or modAlt));
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  N0 := Wm.Count;
  Press(kDel, modCtrl or modAlt);
  Check('увага: вікно відкрито поверх усіх', (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Kind = 7) and
        (Wm.Win[Wm.Count - 1].Title = 'Увага'));
  WmPaintAll(Wm, G);
  Check('увага: часткове перемалювання збігається з повним', SameFrames(F, G));
  Press(kDel, modCtrl or modAlt);
  Check('увага: повторне відкриття не дублює вікно', Wm.Count = N0 + 1);
  Press(kEnter, 0);
  Check('увага: Enter за замовчуванням лише скасовує', (Wm.Count = N0) and (not Wm.QuitRequested));
  Press(kDel, modCtrl or modAlt);
  Press(kEsc, 0);
  Check('увага: Esc скасовує', (Wm.Count = N0) and (not Wm.QuitRequested));
  { вікно "Екран" (ADR 0018) }
  Check('екран: полотно 960x540 на 1920x1080 дає x2, 480x270 дає x4, 1920x1080 дає x1',
        (ScreenFitScale(1, 1920, 1080) = 2) and (ScreenFitScale(0, 1920, 1080) = 4) and (ScreenFitScale(2, 1920, 1080) = 1));
  Check('екран: що не вміщується, дає 0; на 1280x720 стандарт дає x1',
        (ScreenFitScale(2, 1280, 720) = 0) and (ScreenFitScale(1, 800, 600) = 0) and (ScreenFitScale(1, 1280, 720) = 1));
  ScreenCfg.Canvas := 1; ScreenCfg.ScaleSel := ScaleAuto;
  Check('екран: "Авто" бере найбільший масштаб', ScreenEffectiveScale(ScreenCfg, 1920, 1080) = 2);
  ScreenCfg.ScaleSel := 4;
  Check('екран: примусовий x4 там, де вміщується лише x2, дає x2', ScreenEffectiveScale(ScreenCfg, 1920, 1080) = 2);
  ScreenCfg.ScaleSel := 1;
  Check('екран: примусовий x1 лишається x1', ScreenEffectiveScale(ScreenCfg, 1920, 1080) = 1);
  ScreenCfgDefault(ScreenCfg);
  Check('екран: типове полотно збірки 960x540 (стандарт)', (ScreenCfg.Canvas = 1) and (ScreenCfg.ScaleSel = ScaleAuto));
  SetLength(Dmg, 0);
  WmScreenOpen(Wm, Dmg);
  Check('екран: вікно відкрито, поточний вибір у списках',
        (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Title = 'Екран') and (Wm.ScrDlg.Ctl[1].Sel = 1) and
        (Wm.ScrDlg.Ctl[3].Sel = 0));
  WmScreenOpen(Wm, Dmg);
  Check('екран: повторне відкриття не дублює вікно', Wm.Count = N0 + 1);
  Press(kEsc, 0);
  Check('екран: Esc закриває без змін', (Wm.Count = N0) and not Wm.ScreenApply);
  WmScreenOpen(Wm, Dmg);
  Wm.ScrDlg.Ctl[1].Sel := 0;
  Wm.ScrDlg.Ctl[3].Sel := 2;
  Press(kEnter, 0);
  Check('екран: "Застосувати" віддає обране оболонці й закриває вікно',
        (Wm.Count = N0) and Wm.ScreenApply and (Wm.ScreenCanvas = 0) and (Wm.ScreenScale = 2));
  Wm.ScreenApply := False;
  WmResize(Wm, 480, 270);
  Check('екран: після зменшення полотна жодне вікно не вилізає за нього',
        (Wm.ScreenW = 480) and (Wm.Win[0].X + Wm.Win[0].W <= 480) and (Wm.Win[Wm.Count - 1].X + Wm.Win[Wm.Count - 1].W <= 480) and
        (Wm.Win[Wm.Count - 1].Y + Wm.Win[Wm.Count - 1].H <= 270));
  WmResize(Wm, 960, 540);
  Check('екран: зворотний відлік: 10 с лишилось 10, 0,2 с лишилось 1, час вийшов дає 0',
        (ScreenRevertSeconds(0, 10000) = 10) and (ScreenRevertSeconds(9800, 10000) = 1) and
        (ScreenRevertSeconds(10000, 10000) = 0) and (ScreenRevertSeconds(12000, 10000) = 0));
  N1 := Wm.Count;
  SetLength(Dmg, 0);
  WmScreenConfirmOpen(Wm, 10, Dmg);
  Check('екран: вікно підтвердження відкрито, показує секунди',
        (Wm.Count = N1 + 1) and (Wm.ConfId <> 0) and (Wm.ConfDlg.Ctl[1].Text = 'Повернення через 10 с'));
  WmScreenConfirmTick(Wm, 7, Dmg);
  Check('екран: секунди в підписі оновлюються', Wm.ConfDlg.Ctl[1].Text = 'Повернення через 7 с');
  Press(kEnter, 0);
  Check('екран: Enter у підтвердженні це "Повернути" (безпечне за замовчуванням)',
        Wm.ConfDlg.Result = 2);
  WmScreenConfirmClose(Wm, Dmg);
  WmScreenConfirmOpen(Wm, 10, Dmg);
  Wm.ConfDlg.Result := 1;
  Check('екран: "Лишити" віддає 1 і закриває вікно',
        (WmScreenConfirmTake(Wm, Dmg) = 1) and (Wm.Count = N1) and (Wm.ConfId = 0));
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('увага: "Закрити програму" закриває вікно під нею', Wm.Count = N0 - 1);
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('увага: "Вийти з оболонки" просить вихід', Wm.QuitRequested and (Wm.Count = N0 - 1));
  Wm.QuitRequested := False;
  Press(kDel, modCtrl or modAlt);
  SetLength(Dmg, 0);
  CoreHandle(Wm, Reg, MakeMouse(evMouseDown, 0, 0), Dmg);
  Check('увага: клік поза нею не закриває її без вибору', Wm.Count >= N0);
  Press(kEsc, 0);
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('увага: "Налаштування..." відкриває вікно "Налаштування"', (Wm.AttId = 0) and (Wm.SetId <> 0) and
        (Wm.Win[Wm.Count - 1].Title = 'Налаштування'));
  Press(kEnter, 0);
  Check('налаштування: "Відкрити" на першій сторінці відкриває "Екран", список закрито',
        (Wm.SetId = 0) and (Wm.ScrId <> 0) and (Wm.Win[Wm.Count - 1].Title = 'Екран'));
  Press(kEsc, 0);
  WmSettingsOpen(Wm, Dmg);
  Wm.SetDlg.Ctl[1].Sel := 1;
  Press(kEnter, 0);
  Check('налаштування: друга сторінка це "Клавіатура", у списках поточний вибір',
        (Wm.KeyId <> 0) and (Wm.Win[Wm.Count - 1].Title = 'Клавіатура') and
        (Wm.KeyDlg.Ctl[1].Sel = RepDelaySel) and (Wm.KeyDlg.Ctl[3].Sel = RepRateSel));
  Wm.KeyDlg.Ctl[1].Sel := 3;
  Wm.KeyDlg.Ctl[3].Sel := 0;
  Press(kEnter, 0);
  Check('клавіатура: "Застосувати" віддає вибір, вікно лишається відкритим',
        Wm.KeyApply and (Wm.KeyDelaySel = 3) and (Wm.KeyRateSel = 0) and (Wm.KeyId <> 0));
  Wm.KeyApply := False;
  Check('клавіатура: вибір діє: затримка 800 мс, до неї повторів нема',
        RepApply(3, 0) and (RepDelayMs = 800) and (RepeatCount(799) = 0) and (RepeatCount(800) = 1));
  Check('клавіатура: номер поза межами відхиляється й нічого не міняє',
        (not RepApply(9, 0)) and (not RepApply(0, 9)) and (RepDelayMs = 800));
  RepApply(1, 1);
  Press(kEsc, 0);
  Check('клавіатура: Esc закриває сторінку', Wm.KeyId = 0);
end;

{ Диспетчер завдань: Ctrl+Shift+Esc, список вікон, "Закрити вікно", "Перейти", вхід з "Уваги". }
procedure TaskMgrSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  N0, Key, Mods, Want: LongInt;

  procedure Press(K, M: LongInt);
  begin
    SetLength(Dmg, 0);
    CoreHandle(Wm, Reg, MakeKey(K, M), Dmg);
    if Length(Dmg) > 0 then
      WmPaint(Wm, F, Dmg);
  end;

begin
  Check('ctrl+shift+esc розбирається', ParseBinding('ctrl+shift+esc', Key, Mods) and (Key = kEsc) and
        (Mods = modCtrl or modShift));
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  N0 := Wm.Count;
  Press(kEsc, modCtrl or modShift);
  Check('диспетчер: вікно відкрито поверх усіх', (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Kind = 7) and
        (Wm.Win[Wm.Count - 1].Title = 'Диспетчер завдань'));
  Check('диспетчер: у списку всі вікна, крім нього', (Wm.TaskCount = N0) and
        (Wm.TaskDlg.Ctl[0].ItemCount = N0));
  WmPaintAll(Wm, G);
  Check('диспетчер: часткове перемалювання збігається з повним', SameFrames(F, G));
  Press(kEsc, modCtrl or modShift);
  Check('диспетчер: повторне відкриття не дублює вікно', Wm.Count = N0 + 1);
  Press(kTab, 0);
  Press(kTab, 0);
  Press(kEnter, 0);
  Check('диспетчер: "Закрити вікно" прибирає вибране, диспетчер лишається',
        (Wm.Count = N0) and (Wm.TaskCount = N0 - 1) and (Wm.TaskId <> 0));
  WmPaintAll(Wm, G);
  Check('диспетчер: після закриття кадр збігається з повним', SameFrames(F, G));
  Press(kEsc, 0);
  Check('диспетчер: Esc закриває диспетчер', (Wm.Count = N0 - 1) and (Wm.TaskId = 0));
  Press(kEsc, modCtrl or modShift);
  Press(kDown, 0);
  Want := Wm.TaskIds[Wm.TaskDlg.Ctl[0].Sel];
  Press(kTab, 0);
  Press(kEnter, 0);
  Check('диспетчер: "Перейти" виводить вибране вікно вперед і закриває диспетчер',
        (Wm.TaskId = 0) and (Wm.Win[Wm.Count - 1].Id = Want) and (Wm.Count = N0 - 1));
  Press(kDel, modCtrl or modAlt);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('диспетчер: відкривається з вікна "Увага"', (Wm.AttId = 0) and (Wm.TaskId <> 0) and
        (Wm.Win[Wm.Count - 1].Title = 'Диспетчер завдань'));
  Press(kEnter, 0);
  Check('диспетчер: Enter за замовчуванням лише закриває його', Wm.TaskId = 0);
  { усі вікна закриті з диспетчера: список порожній, кнопки нічого не ламають }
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
  Check('диспетчер: порожній список, "Закрити вікно" і "Перейти" безпечні', Wm.TaskCount = 0);
end;

{ Командер у системі: пункти меню, діалог підтвердження (безпечне "Скасувати" за замовчуванням),
  нова тека, скасування дії. Нічого не виконується, поки діалог не підтверджено. }
procedure CommanderUiSelfTest;
var
  Wm: TWm;
  F, G: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Fm: PCommander;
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
  Fm^.Active := 0;
  CommanderGoTo(Fm^, 0, '/Документи');
  CommanderGoTo(Fm^, 1, '/');
  Fm^.Panel[0].Cursor := 1;       { звіт.txt: каталог за назвою, ".." перший }
  Press(kSpace, 0);              { позначено звіт.txt }
  MenuItem(1);                   { "Копіювати" }
  Check('командер: "Копіювати" лише відкриває діалог підтвердження',
        (Wm.Count = N0 + 1) and (Wm.FmId <> 0) and (Wm.Win[Wm.Count - 1].Title = 'Підтвердження')
        and (not FsExists(Fm^.Fs, '/звіт.txt')));
  WmPaintAll(Wm, G);
  Check('командер: діалог: часткове перемалювання збігається з повним', SameFrames(F, G));
  Press(kEnter, 0);
  Check('командер: Enter за замовчуванням скасовує, нічого не скопійовано',
        (Wm.Count = N0) and (Wm.FmId = 0) and (not FsExists(Fm^.Fs, '/звіт.txt')) and (Fm^.Pend.Kind = opNone));
  MenuItem(1);
  Press(kEsc, 0);
  Check('командер: Esc скасовує', (Wm.Count = N0) and (not FsExists(Fm^.Fs, '/звіт.txt')));
  MenuItem(1);
  Press(kTab, modShift);         { з "Скасувати" на "Виконати" }
  Press(kEnter, 0);
  Check('командер: "Виконати" копіює', (Wm.Count = N0) and FsExists(Fm^.Fs, '/звіт.txt') and (Fm^.LastDone = 1));
  WmPaintAll(Wm, G);
  Check('командер: після дії кадр збігається з повним', SameFrames(F, G));
  { друге копіювання того самого: файл уже є, його пропущено, не перезаписано }
  Fm^.Panel[0].Marked[1] := True;
  MenuItem(1);
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('командер: існуюче не перезаписується', (Fm^.LastDone = 0) and (Fm^.LastSkipped = 1));
  Fm^.Panel[0].Marked[1] := False;
  MenuItem(5);                   { "Скасувати дію" }
  Check('командер: "Скасувати дію" прибирає копію', not FsExists(Fm^.Fs, '/звіт.txt'));
  { видалення йде в Кошик після підтвердження }
  Fm^.Panel[0].Cursor := 2;       { лист.txt }
  MenuItem(3);                   { "Видалити" }
  Check('командер: "Видалити" без підтвердження нічого не видаляє',
        FsExists(Fm^.Fs, '/Документи/лист.txt') and (Wm.FmId <> 0));
  Press(kTab, modShift);
  Press(kEnter, 0);
  Check('командер: підтверджене видалення переносить у Кошик',
        (not FsExists(Fm^.Fs, '/Документи/лист.txt')) and (Fm^.LastDone = 1));
  MenuItem(5);
  Check('командер: скасування видалення повертає файл', FsExists(Fm^.Fs, '/Документи/лист.txt'));
  { нова тека }
  MenuItem(4);
  Check('командер: "Нова тека" відкриває діалог із назвою', (Wm.FmId <> 0) and (Wm.Win[Wm.Count - 1].Title = 'Нова тека'));
  Press(Ord('n'), 0); Press(Ord('t'), 0);
  Press(kEnter, 0);
  Check('командер: нова тека створена з введеною назвою', FsIsDir(Fm^.Fs, '/Документи/nt') and (Wm.FmId = 0));
  MenuItem(4);
  Press(kEnter, 0);
  Check('командер: порожня назва нічого не створює, діалог закрито', (Wm.FmId = 0) and (Wm.Count = N0));
  { друга панель і "Нагору" через меню "Панель" }
  Press(kF1 + 9, 0);
  Press(kRight, 0);
  Press(kDown, 0);
  Press(kEnter, 0);
  Check('командер: "Інша панель" міняє активну', Fm^.Active = 1);
  { команда без командера у передньому вікні ігнорується }
  Wm.Win[Wm.Count - 1].Kind := 1;
  SetLength(Dmg, 0);
  WmCommanderCmd(Wm, cmFmDelete, Dmg);
  Check('командер: команда без Командера у передньому вікні ігнорується', Wm.FmId = 0);
end;

{ Шари вікон (ідея з вивчення Lisa, своїми словами): діалоги системи лежать над звичайними вікнами,
  і підняття звичайного вікна не ховає діалог. Інакше невидимий діалог блокує команди. }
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
  Check('шари: Alt+Tab не виносить звичайне вікно над діалогом "Увага"',
        (Wm.Win[Wm.Count - 1].Id = TopId) and (Wm.Win[Wm.Count - 1].Kind = 7));
  WmPaintAll(Wm, G);
  Check('шари: після Alt+Tab кадр збігається з повним', SameFrames(F, G));
  Press(kEsc, 0);
  Check('шари: Esc закриває діалог, що лишився зверху', Wm.Count = N0);
  Press(kEsc, modCtrl or modShift);
  TopId := Wm.Win[Wm.Count - 1].Id;
  Below := Wm.Win[Wm.Count - 2].Id;
  Press(kTab, modAlt);
  Check('шари: диспетчер завдань теж лишається зверху', Wm.Win[Wm.Count - 1].Id = TopId);
  Check('шари: звичайні вікна під діалогом усе ж міняються місцями', Wm.Win[Wm.Count - 2].Id <> Below);
  Press(kEsc, 0);
  Check('шари: Esc закриває диспетчер', Wm.Count = N0);
end;

{ Запуск Командера системною командою (Super+E): вікно, його меню, повторний виклик не дублює. }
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
  Check('super+e розбирається', ParseBinding('super+e', Key, Mods) and (Key = Ord('e')) and (Mods = modSuper));
  BuildShowcase(Wm, F);
  FrameInitScaled(G, ShowcaseWidth, ShowcaseHeight, 1);
  RegInit(Reg);
  RegisterStandard(Reg);
  N0 := Wm.Count;
  Press(Ord('e'), modSuper);
  Check('файли: Super+E відкриває Командер', (Wm.Count = N0 + 1) and (Wm.Win[Wm.Count - 1].Kind = 8) and
        (Wm.Win[Wm.Count - 1].AppId = AppCommander));
  Check('файли: у заголовку сказано, що файли демонстраційні',
        Pos('демо', Wm.Win[Wm.Count - 1].Title) > 0);
  Check('файли: глобальне меню Командера містить системну power-групу',
        (Wm.Apps[AppCommander].MenuCount[0] = 11) and
        (Wm.Apps[AppCommander].MenuItems[0, 5].Text = 'Спорожнити Кошик...') and
        (Wm.Apps[AppCommander].MenuCount[1] = 2) and
        (Wm.Apps[AppCommander].MenuName[2] = 'Вікно') and
        (Wm.Apps[AppCommander].MenuItems[0, 6].Cmd = MiSeparator) and
        (Wm.Apps[AppCommander].MenuItems[0, 7].Text = 'Перезавантажити') and
        (Wm.Apps[AppCommander].MenuItems[0, 7].Cmd = MiDisabled) and
        (Wm.Apps[AppCommander].MenuItems[0, 7].Hint = 'Потрібне ядро') and
        (Wm.Apps[AppCommander].MenuItems[0, 8].Text = 'Вимкнути') and
        (Wm.Apps[AppCommander].MenuItems[0, 8].Cmd = MiDisabled) and
        (Wm.Apps[AppCommander].MenuItems[0, 9].Cmd = MiSeparator) and
        (Wm.Apps[AppCommander].MenuItems[0, 10].Cmd = cmClose));
  WmPaintAll(Wm, G);
  Check('файли: часткове перемалювання збігається з повним', SameFrames(F, G));
  Press(Ord('e'), modSuper);
  Check('файли: повторний Super+E не дублює вікно', Wm.Count = N0 + 1);
  Press(kDown, 0);
  Press(kF1 + 9, 0);
  Press(kDown, 0);
  Press(kEnter, 0);
  Check('файли: "Копіювати" з меню відкриває підтвердження', Wm.FmId <> 0);
  Press(kEsc, 0);
  Check('файли: Esc скасовує, вікно Командера лишається', (Wm.FmId = 0) and (Wm.Count = N0 + 1));
  Press(kDel, 0);
  Press(Ord('w'), 0);
  Press(kF1 + 3, modAlt);
  Check('файли: Alt+F4 закриває Командер', Wm.Count = N0);
end;

procedure CellsSelfTest;
var
  F: TFrame;
  C: TCell;
  I, X, Y, Bad: LongInt;

  { Клітинку з символом Ch малює у F (7 на 9) і порівнює з еталоном із 9 рядків. }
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
  Check('клітинки: усі видимі знаки ASCII мають літеру', Bad = 0);
  Check('клітинки: ─ це лінія через центр',
    Art($2500, 0, ['.......', '.......', '.......', '.......', '#######', '.......', '.......', '.......', '.......']));
  Check('клітинки: │ це лінія через центр',
    Art($2502, 0, ['...#...', '...#...', '...#...', '...#...', '...#...', '...#...', '...#...', '...#...', '...#...']));
  Check('клітинки: ┌ з''єднує право й низ',
    Art($250C, 0, ['.......', '.......', '.......', '.......', '...####', '...#...', '...#...', '...#...', '...#...']));
  Check('клітинки: ╬ має порожній центр і з''єднані кути',
    Art($256C, 0, ['..#.#..', '..#.#..', '..#.#..', '###.###', '.......', '###.###', '..#.#..', '..#.#..', '..#.#..']));
  Check('клітинки: ╔ має вигнуті подвійні лінії',
    Art($2554, 0, ['.......', '.......', '.......', '..#####', '..#....', '..#.###', '..#.#..', '..#.#..', '..#.#..']));
  Check('клітинки: ╪ (подвійна горизонталь, одинарна вертикаль) розриває вертикаль між лініями',
    Art($256A, 0, ['...#...', '...#...', '...#...', '#######', '.......', '#######', '...#...', '...#...', '...#...']));
  Check('клітинки: інверсія малює чорне тло', Art(32, AttrInverse, ['#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######']));
  Check('клітинки: підкреслення займає нижній рядок',
    Art(32, AttrUnderline, ['.......', '.......', '.......', '.......', '.......', '.......', '.......', '.......', '#######']));
  Check('клітинки: █ заповнює клітинку', Art($2588, 0, ['#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######', '#######']));
  Check('клітинки: ▀ верхня половина', Art($2580, 0, ['#######', '#######', '#######', '#######', '.......', '.......', '.......', '.......', '.......']));
  Check('клітинки: CP437 рамки відображаються в Unicode',
    (Cp437ToUnicode($C9) = $2554) and (Cp437ToUnicode($CD) = $2550) and (Cp437ToUnicode($BA) = $2551) and
    (Cp437ToUnicode($DB) = $2588) and (Cp437ToUnicode($B0) = $2591) and (Cp437ToUnicode(65) = 65) and (Cp437ToUnicode(7) = 32));
  Check('клітинки: IsBoxChar розрізняє рамки й літери', IsBoxChar($2554) and IsBoxChar($2588) and (not IsBoxChar(65)));
  { ключова властивість: сусідні клітинки з'єднуються без розривів }
  FrameInit(F, CellW * 2, CellH);
  C.Ch := $2500;
  C.Attr := 0;
  DrawCell(F, 0, 0, C);
  DrawCell(F, CellW, 0, C);
  Bad := 0;
  for X := 0 to CellW * 2 - 1 do
    if not FrameGet(F, X, 4) then
      Inc(Bad);
  Check('клітинки: горизонтальні лінії двох сусідніх клітинок злиті', Bad = 0);
  Y := 0;
  Check('клітинки: поза сіткою нічого не пишеться', Y = 0);
  GridInit(GTest, 5, 2);
  GridPut(GTest, 9, 9, 65, 0);
  GridPut(GTest, -1, 0, 65, 0);
  GridText(GTest, 3, 0, 'абвг', 0);
  Check('клітинки: текст обрізається межею сітки', (GTest.Cell[3].Ch = $0430) and (GTest.Cell[4].Ch = $0431) and (GTest.Cell[GridColsMax].Ch = 32));
end;

var
  GSurf: TSurface;
  AppWm: TWm;
  GCells: TCellGrid;

function UkAlphabetReachable: Boolean;
const
  { Типізована константа, а не нетипізована: нетипізований рядковий
    літерал з кирилицею FPC 3.3.1 тримає як UnicodeString, тож Length і
    індексація йдуть у кодових одиницях UTF-16, а не в байтах UTF-8. }
  Alphabet: string = 'АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯабвгґдеєжзиіїйклмнопрстуфхцчшщьюя';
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
    { У UTF-8 літера займає 2-3 байти: крокуємо кодовими точками, інакше
      у Seen потрапляють половинки літер і перевірка хибно падає. }
    N := 1;
    while (I + N <= Length(Alphabet)) and ((Ord(Alphabet[I + N]) and $C0) = $80) do
      Inc(N);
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
  Check('клавіші: літера, Shift+літера, Ctrl+літера, Alt+літера',
        (PhysKey(Ord('a'), 0) = $03001E61) and (PhysKey(Ord('a'), 1) = $01011E41 + $02000000) and
        (PhysKey(Ord('c'), 2) = $03040 * 0 + ((3 shl 24) or (4 shl 16) or ($2E shl 8) or 3)) and
        (PhysKey(Ord('x'), 4) = ((3 shl 24) or (8 shl 16) or ($2D shl 8))));
  Check('клавіші: розділові знаки й Shift',
        (PhysKey(kDot, 0) = ((3 shl 24) or (52 shl 8) or Ord('.'))) and
        (PhysKey(kSemicolon, 1) = ((3 shl 24) or (1 shl 16) or (39 shl 8) or Ord(':'))) and
        (PhysKey(Ord('9'), 1) = ((3 shl 24) or (1 shl 16) or (10 shl 8) or Ord('('))) and
        (PhysKey(kLBracket, 0) = ((3 shl 24) or (26 shl 8) or Ord('['))) and
        (PhysKey(kQuote, 1) = ((3 shl 24) or (1 shl 16) or (40 shl 8) or Ord('"'))));
  Check('автоповтор за гіперболою: до затримки нічого, швидкість зростає, наприкінці наближається до максимуму',
        (RepeatCount(0) = 0) and (RepeatCount(RepDelayMs - 1) = 0) and (RepeatCount(RepDelayMs) = 1) and
        (RepeatCount(RepDelayMs + 1000) - RepeatCount(RepDelayMs) < RepeatCount(RepDelayMs + 2000) - RepeatCount(RepDelayMs + 1000)) and
        (RepeatCount(RepDelayMs + 21000) - RepeatCount(RepDelayMs + 20000) >= RepRateMax - 3) and
        (RepeatCount(RepDelayMs + 21000) - RepeatCount(RepDelayMs + 20000) <= RepRateMax));
  Check('автоповтор: ніколи не спадає з часом', RepeatNeverDecreases);
  Check('автоповтор: повторюються текстові й редагувальні клавіші, службові ні',
        KeyRepeats(Ord('a')) and KeyRepeats(kBackspace) and KeyRepeats(kLeft) and KeyRepeats(kDel) and
        KeyRepeats(kSpace) and KeyRepeats(kSlash) and KeyRepeats(Ord('5')) and
        (not KeyRepeats(kEsc)) and (not KeyRepeats(kF1)) and (not KeyRepeats(kF1 + 11)) and
        (not KeyRepeats(kSuper)) and (not KeyRepeats(kLayout)) and (not KeyRepeats(0)));
  Check('розкладка: США дає латинку, УКР дає ЙЦУКЕН за тією самою фізичною клавішею',
        (KeyText(LayoutUs, Ord('q'), 0) = 'q') and (KeyText(LayoutUk, Ord('q'), 0) = 'й') and
        (KeyText(LayoutUk, Ord('q'), modShift) = 'Й') and (KeyText(LayoutUk, Ord('s'), 0) = 'і') and
        (KeyText(LayoutUk, kRBracket, 0) = 'ї') and (KeyText(LayoutUk, kQuote, modShift) = 'Є') and
        (KeyText(LayoutUk, kBackslash, 0) = 'ґ') and (KeyText(LayoutUk, kSlash, 0) = '.') and
        (KeyText(LayoutUk, kSlash, modShift) = ',') and (KeyText(LayoutUk, Ord('2'), modShift) = '"') and
        (KeyText(LayoutUk, Ord('6'), modShift) = ':') and (KeyText(LayoutUs, Ord('2'), modShift) = '@'));
  Check('розкладка: сполучення з Ctrl, Alt, Super тексту не дають в жодній розкладці',
        (KeyText(LayoutUk, Ord('s'), modCtrl) = '') and (KeyText(LayoutUk, Ord('a'), modAlt) = '') and
        (KeyText(LayoutUs, Ord('e'), modSuper) = '') and (KeyText(LayoutUk, kSpace, 0) = ' '));
  Check('розкладка: усі 66 літер української абетки досяжні з клавіатури', UkAlphabetReachable);
  Check('розкладка: байт для fp: ASCII лишається, кирилиця йде в слоти шрифту',
        (FpByteOfText('a') = Ord('a')) and (FpByteOfText('А') = $80) and (FpByteOfText('я') = $F5) and
        (FpByteOfText('ґ') = $80 + 33 + 4) and (FpByteOfText('EUR') = 0) and (FpByteOfText('ab') = 0));
  LayoutCur := LayoutUk;
  Check('розкладка УКР: fp отримує слот літери й фізичний скан-код (Ctrl+S лишається Ctrl+S)',
        { Конкретний слот "й" = $AE перевіряємо числом, а не через FpByteOfText:
          інакше перевірка мирилася б і з нулем, тобто з відсутністю слота, і
          з будь-яким іншим номером. $AE збігається з таблицею UkUni у
          ui/fp/vyshnia_drv.pas (номер 46: 33 великі + 13-та мала). }
        (FpByteOfText('й') = $AE) and
        (PhysKey(Ord('q'), 0) = ((3 shl 24) or ($10 shl 8) or $AE)) and
        ((PhysKey(Ord('q'), 0) and $FF) = $AE) and
        (PhysKey(Ord('s'), modCtrl) = ((3 shl 24) or (4 shl 16) or ($1F shl 8) or 19)));
  LayoutCur := LayoutUs;
  Check('розкладка: Alt+Shift дає подію layout, яку журнал і розбір знають',
        ParseBinding('layout', GK, GM) and (GK = kLayout) and (KeyName(kLayout) = 'layout'));
  LayoutCur := LayoutUs;
  begin
    FillChar(AppWm, SizeOf(AppWm), 0);
    WmInit(AppWm, 480, 270);
    RegInit(Reg);
    SetLength(Dmg, 0);
    CoreHandle(AppWm, Reg, MakeKey(kLayout, modShift), Dmg);
    Check('розкладка: подія layout перемикає розкладку й перемальовує стрічку',
          (LayoutCur = LayoutUk) and (Length(Dmg) > 0));
    CoreHandle(AppWm, Reg, MakeKey(kLayout, 0), Dmg);
    Check('розкладка: друге перемикання повертає США', LayoutCur = LayoutUs);
  end;
  Check('клавіші: Home, End, PgUp, PgDn, Del, Ins доходять до програми зі своїми скан-кодами',
        (PhysKey(kHome, 0) = ((3 shl 24) or ($47 shl 8))) and (PhysKey(kEnd, 0) = ((3 shl 24) or ($4F shl 8))) and
        (PhysKey(kPgUp, 0) = ((3 shl 24) or ($49 shl 8))) and (PhysKey(kPgDn, 0) = ((3 shl 24) or ($51 shl 8))) and
        (PhysKey(kDel, 0) = ((3 shl 24) or ($53 shl 8))) and (PhysKey(kIns, 0) = ((3 shl 24) or ($52 shl 8))) and
        (PhysKey(kDel, 1) = ((3 shl 24) or (1 shl 16) or ($53 shl 8))));
  Check('клавіші: Ctrl+Alt+F1..F12 зарезервовані, програмі не віддаються',
        (PhysKey(kF1 + 1, modCtrl or modAlt) = 0) and (PhysKey(kF1, modCtrl or modAlt) = 0) and
        (PhysKey(kF1 + 1, modAlt) <> 0));
  Check('клавіші: Super-сполучення, не забране системою, програмі не віддається',
        (PhysKey(kF1, modSuper) = 0) and (PhysKey(Ord('e'), modSuper) = 0) and (PhysKey(kUp, modSuper) = 0) and
        (PhysKey(Ord('e'), modSuper or modCtrl) = 0));
  begin
    FillChar(AppWm, SizeOf(AppWm), 0);
    WmInit(AppWm, 480, 270);
    WmAppSetMenuName(AppWm, 4, 0, 'Файл');
    WmAppAddItem(AppWm, 4, 0, 'Зберегти', 'Ctrl+S', 100 + 32);
    WmAppAddItem(AppWm, 4, 0, 'Відкрити', 'Ctrl+O', 100 + 31);
    WmAppAddItem(AppWm, 4, 0, 'Збірка', 'Alt+F9', 100 + 99);
    WmAppAddItem(AppWm, 4, 0, 'Своє', 'Ctrl+K', 100 + 98);
    WmAppAddItem(AppWm, 4, 0, 'Далі', 'F3', MiDisabled);
    Check('програма: затверджене сполучення виконує пункт меню',
          (WmAppKeyCommand(AppWm, 4, Ord('s'), modCtrl) = 32) and (WmAppKeyCommand(AppWm, 4, Ord('o'), modCtrl) = 31));
    Check('програма: вимкнений пункт із затвердженим сполученням: клавіша забирається (-2)', WmAppKeyCommand(AppWm, 4, kF1 + 2, 0) = -2);
    Check('програма: незатверджене сполучення пункт не виконує (власних схем немає)',
          (WmAppKeyCommand(AppWm, 4, kF1 + 8, modAlt) = -1) and (WmAppKeyCommand(AppWm, 4, Ord('k'), modCtrl) = -1) and
          (WmAppKeyCommand(AppWm, 4, Ord('p'), modCtrl) = -1) and (WmAppKeyCommand(AppWm, 5, Ord('s'), modCtrl) = -1));
  end;
  Check('клавіші: імена розділових знаків у журналі',
        (BindingText(kSlash, 0) = 'slash') and ParseBinding('ctrl+comma', GK, GM) and (GK = kComma) and (GM = modCtrl));
  SurfInit(GSurf, 40, 10);
  Check('протокол: розмір сітки', SurfApply(GSurf, 'S 30 8') and (GSurf.Grid.Cols = 30) and (GSurf.Grid.Rows = 8));
  Check('протокол: розмір поза межами відхилено', (not SurfApply(GSurf, 'S 0 8')) and (not SurfApply(GSurf, 'S 81 8')) and (GSurf.Errors = 2));
  Check('протокол: рядок клітинок', SurfApply(GSurf, 'R 1 2 3 41:0 2554:1 44F:8') and
        (GSurf.Grid.Cell[1 * GridColsMax + 2].Ch = $41) and (GSurf.Grid.Cell[1 * GridColsMax + 3].Ch = $2554) and
        (GSurf.Grid.Cell[1 * GridColsMax + 3].Attr = 1) and (GSurf.Grid.Cell[1 * GridColsMax + 4].Ch = $44F) and
        (GSurf.Grid.Cell[1 * GridColsMax + 4].Attr = 8));
  Check('протокол: клітинки поза рядком відхилено й нічого не пишуть', (not SurfApply(GSurf, 'R 1 28 5 41:0 41:0 41:0 41:0 41:0')) and
        (GSurf.Grid.Cell[1 * GridColsMax + 28].Ch = 32));
  Check('протокол: зіпсована клітинка', (not SurfApply(GSurf, 'R 0 0 1 zz:0')) and (not SurfApply(GSurf, 'R 0 0 1 41')));
  Check('протокол: невідома команда й порожній рядок лічаться як помилки', (not SurfApply(GSurf, 'ZZZ 1')) and (not SurfApply(GSurf, '')));
  Check('протокол: назва вікна з пробілами й літерами', SurfApply(GSurf, 'T Без назви 1 - fp') and (GSurf.Title = 'Без назви 1 - fp'));
  Check('протокол: курсор', SurfApply(GSurf, 'P 5 3 1') and (GSurf.CurX = 5) and (GSurf.CurY = 3) and GSurf.CurVisible);
  Check('протокол: кадр і закриття', SurfApply(GSurf, 'F') and GSurf.Dirty and SurfApply(GSurf, 'Q') and GSurf.CloseRequested);
  { меню }
  Ok := SurfApply(GSurf, 'MB') and SurfApply(GSurf, 'MT 0 Файл') and SurfApply(GSurf, 'MT 1 Правка') and
        SurfApply(GSurf, 'MI 0 1 F3' + #9 + 'Відкрити') and SurfApply(GSurf, 'MI 0 - ' + #9) and
        SurfApply(GSurf, 'MI 0 2 Alt+X' + #9 + 'Вихід') and SurfApply(GSurf, 'MI 1 x Ctrl+Z' + #9 + 'Скасувати') and
        SurfApply(GSurf, 'ME');
  Check('протокол: меню описано', Ok and GSurf.MenuReady and (GSurf.Menu.MenuName[0] = 'Файл') and (GSurf.Menu.MenuCount[0] = 3));
  Check('протокол: дії програми зсунуті на CmdAppBase, службові пункти особливі',
        (GSurf.Menu.MenuItems[0, 0].Cmd = CmdAppBase + 1) and (GSurf.Menu.MenuItems[0, 0].Text = 'Відкрити') and
        (GSurf.Menu.MenuItems[0, 0].Hint = 'F3') and (GSurf.Menu.MenuItems[0, 1].Cmd = MiSeparator) and
        (GSurf.Menu.MenuItems[0, 2].Cmd = CmdAppBase + 2) and (GSurf.Menu.MenuItems[1, 0].Cmd = MiDisabled));
  Check('протокол: пункт без табуляції й занадто багато пунктів відхилено',
        (not SurfApply(GSurf, 'MI 0 1 Відкрити')) and (not SurfApply(GSurf, 'MI 10 1 a' + #9 + 'b')));
  SurfApply(GSurf, 'MB');
  Check('протокол: MB забуває старе меню', (GSurf.Menu.MenuCount[0] = 0) and (GSurf.Menu.MenuName[0] = '') and (not GSurf.MenuReady));
  Check('протокол: рядки оболонка -> програма',
        (EvKey(7) = 'K 7') and (EvMouse(3, 4, 1) = 'X 3 4 1') and (EvCommand(2) = 'C 2') and (EvSize(80, 25) = 'Z 80 25') and
        (EvClose = 'Q') and (MsgSize(40, 10) = 'S 40 10') and (MsgFlush = 'F'));
  Cells[0].Ch := $2554; Cells[0].Attr := 0;
  Cells[1].Ch := $41; Cells[1].Attr := 9;
  Cells[2].Ch := $2550; Cells[2].Attr := 1;
  Check('протокол: рядок клітинок кодується й читається назад',
        MsgCells(2, 1, Cells) = 'R 2 1 3 2554:0 41:9 2550:1');
  SurfInit(GSurf, 40, 10);
  Check('протокол: кодований рядок приймається', SurfApply(GSurf, MsgCells(2, 1, Cells)) and (GSurf.Grid.Cell[2 * GridColsMax + 2].Attr = 9));

  { вікно програми: сітка в кадрі, меню замінюється на меню активної програми }
  GridInit(GCells, 12, 4);
  GridText(GCells, 0, 0, 'Привіт, fp!', 0);
  GridPut(GCells, 0, 3, $2554, 0);
  ShowMode := True;
  BuildShowcase(Wm, F);
  Check('поверхня: вікно з сіткою додано й має розмір сітки',
        WmAddSurface(Wm, 20, 30, @GCells, 'fp', 4) and (Wm.Win[Wm.Count - 1].Kind = 6) and
        (Wm.Win[Wm.Count - 1].W = 12 * CellW + 2) and (Wm.Win[Wm.Count - 1].H = TitleH + 4 * CellH + 1));
  RgnClear(D);
  GSurf.Menu.MenuName[0] := 'Файл';
  GSurf.Menu.MenuCount[0] := 1;
  GSurf.Menu.MenuItems[0, 0].Text := 'Вихід';
  GSurf.Menu.MenuItems[0, 0].Hint := 'Alt+X';
  GSurf.Menu.MenuItems[0, 0].Cmd := CmdAppBase + 9;
  WmAppReplaceMenu(Wm, 4, GSurf.Menu, D);
  Check('поверхня: меню підставлене програмі, а стрічка показує його, бо вікно активне',
        (Wm.MenuApp = 4) and (Wm.MenuName[0] = 'Файл') and (Wm.MenuCount[0] = 1) and (Wm.MenuItems[0, 0].Cmd = CmdAppBase + 9));
  Check('поверхня: стрічку позначено на перемалювання', not RgnIsEmpty(D));
  WmMenuReload(Wm);
  FrameInit(F, Wm.ScreenW, Wm.ScreenH);
  WmPaintAll(Wm, F);
  FrameInit(G, Wm.ScreenW, Wm.ScreenH);
  WmPaintReference(Wm, G);
  Check('поверхня: регіональне малювання == повне, у кадрі є чорні пікселі сітки', SameFrames(F, G));
  
  ShowMode := False;
end;

procedure TextSelfTest;
var
  F, G: TFrame;
  Pos, K, W1, W2: LongInt;
  Ok: Boolean;
  S, T: string;
const
  { Типізована константа, а не нетипізована: нетипізований рядковий
    літерал з кирилицею FPC 3.3.1 тримає як UnicodeString, тож Length і
    індексація йдуть у кодових одиницях UTF-16, а не в байтах UTF-8. }
  Alphabet: string = 'АБВГҐДЕЄЖЗИІЇЙКЛМНОПРСТУФХЦЧШЩЬЮЯабвгґдеєжзиіїйклмнопрстуфхцчшщьюя';
begin
  { усі 33 літери української абетки, великі й малі, мають малюнок }
  Ok := True;
  Pos := 1;
  K := 0;
  while Pos <= Length(Alphabet) do
  begin
    Ok := Ok and HasGlyph(NextCodePoint(Alphabet, Pos));
    Inc(K);
  end;
  Check('усі 66 літер української абетки є в шрифті', Ok and (K = 66));
  Check('апостроф (три написання), ґ і Ґ малюються',
        HasGlyph($27) and HasGlyph($2019) and HasGlyph($2BC) and HasGlyph($491) and HasGlyph($490));
  Check('латиниця й цифри є', HasGlyph(Ord('Q')) and HasGlyph(Ord('g')) and HasGlyph(Ord('0')) and HasGlyph(Ord('9')));
  Check('літери чужих абеток немає (є заміна)', (not HasGlyph($0436 + $1000)) and (GlyphW($4E2D) = GlyphW($FFFD)));

  { UTF-8: літера - це 2-3 байти; за межами рядка заміна й зсув, без зациклення }
  Pos := 1;
  Check('Ї розбирається двома байтами UTF-8', (NextCodePoint('Ї', Pos) = $407) and (Pos = 3));
  Pos := 1;
  Check('кожна літера UTF-8 дає свою кодову точку', (NextCodePoint('аб', Pos) = $430) and
        (NextCodePoint('аб', Pos) = $431) and (Pos = 5));
  Pos := 1;
  Check('порожній рядок дає заміну й зсуває позицію', (NextCodePoint('', Pos) = $FFFD) and (Pos = 1));
  Pos := 5;
  Check('позиція за кінцем дає заміну й не зациклюється', (NextCodePoint('аб', Pos) = $FFFD) and (Pos = 5));
  Pos := 1;
  Check('ASCII лишається собою', (NextCodePoint('A', Pos) = Ord('A')) and (Pos = 2));
  S := 'а' + #$FF + 'б';
  Check('зіпсований байт посеред рядка не ламає решту', TextWidthUtf8(S) = GlyphW($430) + GlyphW($FFFD) + GlyphW($431) + 2 * GlyphGap);
  Check('порожній рядок має нульову ширину', TextWidthUtf8('') = 0);

  { ширини й малювання }
  Check('ширина рядка це сума літер і проміжків', TextWidthUtf8('Вишня') = TextWidthUtf8('Виш') + GlyphGap + TextWidthUtf8('ня'));
  Check('і вужча за м (шрифт пропорційний)', GlyphW($456) < GlyphW($43C));
  FrameInit(F, 40, 12);
  FillRect(F, 0, 0, 40, 12, PatWhite);
  W1 := DrawTextUtf8(F, 2, 1, 'Файл', True);
  Check('DrawText повертає кінець тексту', W1 = 2 + TextWidthUtf8('Файл'));
  Ok := False;
  for K := 0 to 39 do
    if FrameGet(F, K, 4) then Ok := True;
  Check('текст справді залишив чорні пікселі', Ok);
  FrameInit(G, 40, 12);
  FillRect(G, 0, 0, 40, 12, PatWhite);
  DrawTextUtf8(G, 2, 1, 'Файл', True);
  Check('малювання детерміноване', SameFrames(F, G));
  DrawTextUtf8(G, 2, 1, 'Файл', False);
  FrameInit(F, 40, 12);
  FillRect(F, 0, 0, 40, 12, PatWhite);
  Check('білий текст стирає чорний', SameFrames(G, F));
  { кліп: літери за межею кадру нічого не псують }
  FrameInit(F, 10, 10);
  DrawTextUtf8(F, -20, -3, 'Вишневий', True);
  DrawTextUtf8(F, 7, 8, 'Вишневий', True);
  { якщо малювання за межею кадру пише в чужу пам'ять, самоперевірка впаде тут }

  { притемнений текст (вимкнені пункти меню) лишається читабельним: не рідший за 70% і не повний }
  FrameInit(F, 80, 12);
  FillRect(F, 0, 0, 80, 12, PatWhite);
  DrawTextUtf8(F, 2, 1, 'Скасувати', True);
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
  Check('притемнений текст має 70..95% пікселів звичайного', (W2 * 100 >= W1 * 70) and (W2 * 100 <= W1 * 95));

  { обрізання }
  T := FitTextUtf8('Нотатки', 1000);
  Check('короткий текст не обрізається', T = 'Нотатки');
  T := FitTextUtf8('Дуже довга назва вікна', 40);
  Check('довгий текст обрізається з трьома крапками', (T <> '') and (Copy(T, Length(T) - 2, 3) = '...') and (TextWidthUtf8(T) <= 40));
  Check('обрізаний текст не ламає літеру навпіл', TextWidthUtf8(FitTextUtf8('Їжак у тумані', 30)) <= 30);
  Check('дуже мало місця дає порожній рядок', FitTextUtf8('Вишня', 3) = '');
end;

procedure M3SelfTest;
var
  Wm: TWm;
  Final: TFrame;
  Reg: TCmdRegistry;
  Key, Mods: LongInt;
begin
  Check('super розбирається як клавіша', ParseBinding('super', Key, Mods) and (Key = kSuper) and (Mods = 0));
  Check('Linux: Meta це super', (LinuxKeyToKey(125) = kSuper) and (LinuxKeyToKey(126) = kSuper));
  RegInit(Reg);
  RegisterStandard(Reg);
  Check('команда dock зареєстрована на super', RegFind(Reg, kSuper, 0) >= 0);
  Check('нестандартна команда не бере super', RegisterCommand(Reg, 'launcher', 'super') <> '');
  RegInit(Reg);
  Check('quit з іншою клавішею відхиляється', RegisterCommand(Reg, 'quit', 'ctrl+x') <> '');
  Check('ctrl+q вільна для програм', RegisterCommand(Reg, 'my-exit', 'ctrl+q') = '');
  RegInit(Reg);
  RegisterStandard(Reg);
  Check('quit не має клавіші в реєстрі', RegFind(Reg, Ord('q'), modCtrl) < 0);
  RegInit(Reg);
  Check('quit не приймає жодної клавіші', RegisterCommand(Reg, 'quit', 'ctrl+q') <> '');
  Check('dock з іншою клавішею відхиляється', RegisterCommand(Reg, 'dock', 'ctrl+d') <> '');

  RunScript('згортання кнопкою', ['m 42 48', 'd', 'u'], Wm, Final);
  Check('переднє вікно згорнуто й пішло вниз',
        (Wm.Count = 3) and Wm.Win[0].Minimized and (Wm.Win[0].Id = 3) and (ActiveTop(Wm) = 2) and (Wm.Win[2].X = 40));
  RunScript('згорнути два вікна', ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u'], Wm, Final);
  Check('два вікна згорнуто, активне заднє',
        Wm.Win[0].Minimized and Wm.Win[1].Minimized and (not Wm.Win[2].Minimized) and (Wm.Win[2].X = 8));
  RunScript('згорнути всі', ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u', 'm 36 20', 'd', 'u'], Wm, Final);
  Check('усі згорнуті, активного немає', (ActiveTop(Wm) = -1) and (Wm.Count = 3));
  RunScript('клавіші без видимих вікон',
    ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u', 'm 36 20', 'd', 'u', 'k alt+f4', 'k super+up', 'k alt+tab', 'm 50 50', 'd', 'u'],
    Wm, Final);
  Check('порожній екран із згорнутими переживає клавіші й кліки', (Wm.Count = 3) and (ActiveTop(Wm) = -1));
  RunScript('alt+tab обминає згорнуті', ['m 42 48', 'd', 'u', 'k alt+tab'], Wm, Final);
  Check('наступним стало видиме вікно', (Wm.Win[0].Id = 3) and (Wm.Win[2].Id = 1));

  RunScript('super відкриває док', ['k super'], Wm, Final);
  Check('док відкритий', Wm.DockOpen);
  RunScript('super двічі закриває док', ['k super', 'k super'], Wm, Final);
  Check('док закритий', not Wm.DockOpen);
  RunScript('док над вікнами', ['k super', 'm 30 47', 'd', 'm 30 70', 'm 30 62', 'u'], Wm, Final);
  Check('вікно тягнеться під док', Wm.DockOpen and (Wm.Win[2].Y > 44));
  RunScript('док забирає кліки', ['k super', 'm 60 72', 'd', 'u', 'm 20 67', 'd', 'u'], Wm, Final);
  Check('клік у доку поза плитками нічого не змінив', (Wm.Count = 3) and (Wm.Win[2].X = 22));
  RunScript('клік по плитці піднімає вікно', ['k super', 'm 10 72', 'd', 'u'], Wm, Final);
  Check('вікно з першої плитки стало переднім', Wm.Win[2].Id = 1);
  RunScript('клік по плитці повертає згорнуте', ['m 42 48', 'd', 'u', 'k super', 'm 38 72', 'd', 'u'], Wm, Final);
  Check('згорнуте повернулось угору', (not Wm.Win[2].Minimized) and (Wm.Win[2].Id = 3) and (Wm.Win[2].X = 22));
  RunScript('док з усіма станами',
    ['m 42 48', 'd', 'u', 'm 72 32', 'd', 'u', 'k super', 'm 10 72', 'd', 'u'], Wm, Final);
  Check('док відкритий, одне вікно повернено', Wm.DockOpen and (not Wm.Win[2].Minimized));
  RunScript('згортання розгорнутого з рядка меню', ['k super+up', 'm 96 5', 'd', 'u'], Wm, Final);
  Check('розгорнуте згорнуто, кнопки пішли зі стрічки', Wm.Win[0].Minimized and Wm.Win[0].Maxed);
  RunScript('повернення розгорнутого з дока', ['k super+up', 'm 96 5', 'd', 'u', 'k super', 'm 38 72', 'd', 'u'], Wm, Final);
  Check('розгорнуте повернулось розгорнутим', Wm.Win[2].Maxed and (not Wm.Win[2].Minimized));
  RunScript('закриття активного з відкритим доком', ['k super', 'k alt+f4', 'k alt+f4'], Wm, Final);
  Check('вікна закриваються, док лишається', (Wm.Count = 1) and Wm.DockOpen);
  RunScript('док спливає біля нижнього краю', ['m 60 79'], Wm, Final);
  Check('наведення розкрило док без Super', Wm.DockOpen and Wm.DockHover and (not Wm.DockPinned));
  RunScript('док тримається, поки вказівник у ньому', ['m 60 79', 'm 60 70'], Wm, Final);
  Check('док досі відкритий', Wm.DockOpen);
  RunScript('док ховається, коли вказівник пішов', ['m 60 79', 'm 60 70', 'm 60 40'], Wm, Final);
  Check('док сховався', not Wm.DockOpen);
  RunScript('закріплений док не ховається', ['k super', 'm 60 79', 'm 60 40'], Wm, Final);
  Check('закріплений док лишився', Wm.DockOpen and Wm.DockPinned and (not Wm.DockHover));
  RunScript('Super закріплює спливлий док', ['m 60 79', 'k super', 'm 60 40'], Wm, Final);
  Check('закріплення втримало док після відведення', Wm.DockOpen and Wm.DockPinned);
  RunScript('відкріплення ховає док поза межами', ['k super', 'k super'], Wm, Final);
  Check('док закритий після двох Super', not Wm.DockOpen);
  RunScript('клік по плитці спливлого дока', ['m 60 79', 'm 24 72', 'd', 'u'], Wm, Final);
  Check('плитка спливлого дока працює', (Wm.Win[2].Id = 2) and Wm.DockOpen);
  RunScript('перетягування не розкриває док', ['m 30 47', 'd', 'm 30 79', 'u'], Wm, Final);
  Check('док не спливав під час перетягування', not Wm.DockOpen);
  RunScript('змішаний сеанс дока',
    ['m 42 48', 'd', 'u', 'k super', 'k alt+tab', 'm 18 72', 'd', 'u', 'k f10', 'k right', 'k esc',
     'm 72 32', 'd', 'u', 'm 38 72', 'd', 'u', 'k super', 'k super+up', 'k super+up'], Wm, Final);
  Check('змішаний сеанс завершився', (Wm.Count = 3) and (not Wm.DockOpen));
end;

{ Перевірка запуску програми без екрана: стартує, чекає кадр, шле клавіші, друкує сітку. }
procedure AppCheck(const Path: string; const Keys: string);
var
  S: TSurface;
  P: TProc;
  L, Err, Tok: string;
  R, C, K, J: LongInt;
  Cell: TCell;
  Line: string;
  Sent: Boolean;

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
      Val(Copy(Tok, 2, 2), K);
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
    S.Menu.MenuCount[0], ' пунктів у першому), помилок протоколу ', S.Errors, ', жива ', P.Alive);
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
  WriteLn('Використання: vyshnia-m0 [--scene desktop|rect|empty] [--pbm ФАЙЛ] [--ascii] [--invert] [--selftest|--selftest-quick] [--fb [ПРИСТРІЙ]] [--hold N] [--replay ФАЙЛ] [--desktop [ПРИСТРІЙ]] [--x11] [--agent] [--mcp] [--journal ФАЙЛ] [--app ПРОГРАМА] [--scale N] [--showcase] [--hw-scheme [КОРІНЬ]]');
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
  { Системна кодова сторінка - UTF-8 до будь-якої роботи з текстом.
    Усе дерево перекодоване в UTF-8, тож RTL не повинен перекодовувати
    UTF-8-літерали в системну сторінку: під локаллю без UTF-8 кожне
    присвоєння в ShortString/AnsiString дало б "?" замість кирилиці.
    Ставимо явно, не покладаючись на локаль процесу. }
  DefaultSystemCodePage := CP_UTF8;
  DefaultFileSystemCodePage := CP_UTF8;
  DefaultRTLFileSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
    else if Arg = '--agent' then DesktopAgent := True
    else if Arg = '--mcp' then
      Halt(AgentBridge)
    else if Arg = '--x11' then
    begin
      UseDesktop := True;
      FbDev := GetEnvironmentVariable('DISPLAY');
      if (FbDev = '') or (FbDev[1] <> ':') then FbDev := ':0';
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

  { Host-адаптер існує лише у звичайному процесі; самотести залишаються ізольованими. }
  if not DoSelfTest then
  begin
    InstallerHostBindHardware;
    InstallerHostBindImage;
    InstallerHostBindPackages(GetEnvironmentVariable('WSM_BAZAR_SOURCE'));
    EditorHostBind;
    EditorSyntaxInstall;
    PackagesHostBind;
  end;

  if UseDesktop then
  begin
    Err := RunDesktop(FbDev, JournalFile, AppPath);
    if Err = '' then
      Halt(0);          { вихід командою "вийти" або хрестиком вікна }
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
    BootSelfTest;
    TailSelfTest;
    IdleSelfTest;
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
      WriteLn(Failures, ' перевірок не пройдено');
      Halt(1);
    end;
    WriteLn('усі перевірки пройдено');
    Halt(0);
  end;

  if ReplayPath <> '' then
  begin
    if not FileExists(ReplayPath) then
    begin
      WriteLn('немає файла: ', ReplayPath);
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
          Break;   { команда "вийти" зупиняє сеанс: решта журналу не виконується }
      end;
    finally
      Lines.Free;
    end;
  end
  else if not BuildScene(SceneName, F) then
  begin
    WriteLn('невідома сцена: ', SceneName);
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
