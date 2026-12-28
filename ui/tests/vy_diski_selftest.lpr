{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вікно "Диски": перегляд сектора на підставних дисках. Перевіряє логіку (vy_disk_view), шар ОС
  (vy_os) і саму програму каркаса (vy_diski): меню, клавіші, малювання. Читає лише підставні
  хуки, а не справжні диски. }
program vy_diski_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}


uses
  vy_wm_types,
  cwstring, SysUtils, Classes, vy_region, vy_frame, vy_cells, vy_events, vy_cmd, vy_core,
  vy_scene, vy_app, vy_actions, vy_os, vy_os_types, vy_disk_view,
  vy_diski, vy_out, vy_wm_menu, vy_wm_paint, vy_wm_windows;

const
  Sectors0 = 3;
  Sectors1 = 40;

var
  Wm: TWm;
  F: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Checks, Fails: LongInt;
  Calls: LongInt;
  LastIndex: LongInt;
  LastLba: QWord;
  FailLba: QWord = QWord(-1);   { сектор диска 1, на якому драйвер "збоїть" }
  HookCount: LongInt = 2;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

function Info(Index: LongInt; var Name: string; var Sectors: QWord): Boolean;
begin
  Name := '';
  Sectors := 0;
  Info := (Index >= 0) and (Index < HookCount);
  if not Info then
    Exit;
  if Index = 0 then
  begin
    Name := 'VirtIO 00:03.0';
    Sectors := Sectors0;
  end
  else
  begin
    Name := 'NVMe 00:04.0';
    Sectors := Sectors1;
  end;
end;

function ReadHook(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;
var
  I: LongInt;
begin
  Inc(Calls);
  LastIndex := Index;
  LastLba := Lba;
  if (Index = 1) and (Lba = FailLba) then
    begin
      ReadHook := OsDiskFail;
      Exit;
    end;
  for I := 0 to 511 do
    Data[I] := Byte((Lba * 7 + QWord(I) + QWord(Index) * 100) and $FF);
  { Підпис, щоб було що читати: ASCII у перших байтах. }
  if Lba = 0 then
  begin
    Data[0] := Ord('W'); Data[1] := Ord('S'); Data[2] := Ord('M'); Data[3] := Ord('B');
  end;
  ReadHook := OsDiskOk;
end;

procedure Send(const E: TEvent);
begin
  CoreHandle(Wm, Reg, E, Dmg);
end;

function MenuCmd(const Text: string): LongInt;
var
  M, I, A: LongInt;
begin
  MenuCmd := -100;
  A := ActiveApp(Wm);
  for M := 0 to 9 do
    for I := 0 to Wm.Apps[A].MenuCount[M] - 1 do
      if Wm.Apps[A].MenuItems[M, I].Text = Text then
        begin
          MenuCmd := Wm.Apps[A].MenuItems[M, I].Cmd;
          Exit;
        end;
end;

{ Чи збігаються два файли побайтово. }
function SameFile(const A, B: string): Boolean;
var
  FA, FB: TFileStream;
  BufA, BufB: array[0..4095] of Byte;
  NA, NB: LongInt;
  Same: Boolean;
begin
  SameFile := False;
  if (not FileExists(A)) or (not FileExists(B)) then
    Exit;
  FA := TFileStream.Create(A, fmOpenRead or fmShareDenyNone);
  FB := TFileStream.Create(B, fmOpenRead or fmShareDenyNone);
  Same := FA.Size = FB.Size;
  while Same do
  begin
    NA := FA.Read(BufA, SizeOf(BufA));
    NB := FB.Read(BufB, SizeOf(BufB));
    if (NA <> NB) or ((NA > 0) and (not CompareMem(@BufA, @BufB, NA))) then
      Same := False
    else if NA = 0 then
      Break;
  end;
  SameFile := Same;
  FA.Free;
  FB.Free;
end;

procedure Dump;
var
  R: LongInt;
begin
  for R := 0 to DiskViewRows - 1 do
    WriteLn('  ', R:2, ' ', DiskViewLine(R));
end;

var
  Data: TOsSector;
  P, I: LongInt;
  Action: TActionSpec;
  Name: string;
  N: QWord;
  Line: string;
begin
  { Внутрішній текст самотесту - UTF-8. Локаль ранера дає
    CP_NONE, і текст, зібраний у рантаймі, перекодовувався інакше за літерали.
    Фіксуємо сторінку явно, щоб підписи меню збігалися побайтово. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  RgnClear(Dmg);
  { --- без хуків: нічого не вигадується --- }
  Check('без хуків дисків нема', (OsDiskCount = 0) and (not OsDiskInfo(0, Name, N)));
  FillChar(Data, SizeOf(Data), $AA);
  Check('без хуків читання відмовляє кодом "вимкнено"', OsDiskRead(0, 0, Data) = OsDiskOff);
  Check('відмова не лишає чужих байтів', Data[0] = 0);
  DiskViewReset;
  Check('без дисків вікно пояснює причину',
    (DiskViewLine(0) = 'Дисків для читання нема') and (not DiskViewHasDisk));
  Check('без дисків немає рядків байтів', DiskViewLine(DiskViewFirstByteRow) = '');
  DiskViewNextDisk;
  DiskViewMoveSector(5);
  DiskViewLast;
  Check('без дисків дії нічого не ламають', DiskViewSectorNumber = 0);

  { --- шар ОС з хуками --- }
  OsSetDiskHooks(@Info, @ReadHook);
  Check('є два диски', OsDiskCount = 2);
  Check('межа кількості: 9-й диск не питається', not OsDiskInfo(OsDiskMax, Name, N));
  Calls := 0;
  Check('сектор за межами не доходить до хука',
    (OsDiskRead(0, Sectors0, Data) = OsDiskRange) and (Calls = 0));
  Check('від''ємний індекс і зайвий диск', (OsDiskRead(-1, 0, Data) = OsDiskNone) and
    (OsDiskRead(2, 0, Data) = OsDiskNone) and (Calls = 0));
  Check('читання проходить', (OsDiskRead(1, 2, Data) = OsDiskOk) and (Calls = 1) and
    (LastIndex = 1) and (LastLba = 2) and (Data[0] = Byte((2 * 7 + 100) and $FF)));
  FailLba := 5;
  Check('збій драйвера: код і нульові байти',
    (OsDiskRead(1, 5, Data) = OsDiskFail) and (Data[0] = 0) and (Data[511] = 0));
  FailLba := QWord(-1);

  { --- перегляд --- }
  DiskViewReset;
  Check('перший диск, сектор 0', (DiskViewDiskIndex = 0) and (DiskViewSectorNumber = 0) and
    (DiskViewHalfIndex = 0) and DiskViewIsFirst);
  Check('шапка', DiskViewLine(0) = 'Диск 1 з 2: VirtIO 00:03.0');
  Check('сектор і межі байтів', DiskViewLine(1) = 'Сектор 0 з 3, байти 0000-00FF');
  Line := DiskViewLine(DiskViewFirstByteRow);
  Check('перший рядок байтів: зсув, hex і ASCII',
    (Copy(Line, 1, 18) = '0000: 57 53 4D 42 ') and (Copy(Line, 55, 6) = '|WSMB.'));
  Check('довжина рядка байтів у межах вікна', Length(Line) = 72);
  Check('усі рядки не ширші за вікно', True);
  for I := 0 to DiskViewRows - 1 do
    if Length(DiskViewLine(I)) > DiskViewCols * 2 then   { UTF-8: до двох байтів на літеру }
      Check('рядок ' + IntToStr(I) + ' влазить', False);
  Check('останній рядок байтів починається зі зсуву 00F0',
    Copy(DiskViewLine(DiskViewFirstByteRow + 15), 1, 5) = '00F0:');
  DiskViewToggleHalf;
  Check('друга половина: зсуви 0100-01FF',
    (DiskViewLine(1) = 'Сектор 0 з 3, байти 0100-01FF') and
    (Copy(DiskViewLine(DiskViewFirstByteRow), 1, 5) = '0100:'));
  Calls := 0;
  DiskViewToggleHalf;
  Check('перемикання половини не читає диск', Calls = 0);

  { --- рух --- }
  DiskViewMoveSector(1);
  Check('сектор +1', DiskViewSectorNumber = 1);
  DiskViewMoveSector(100);
  Check('понад кінець: стоїть на останньому', DiskViewSectorNumber = Sectors0 - 1);
  DiskViewMoveSector(-100);
  Check('перед початок: стоїть на нулі', DiskViewSectorNumber = 0);
  DiskViewLast;
  Check('останній сектор', DiskViewSectorNumber = Sectors0 - 1);
  DiskViewFirst;
  Check('сектор 0', DiskViewSectorNumber = 0);
  DiskViewStepDown;
  Check('вниз: друга половина того ж сектора',
    (DiskViewSectorNumber = 0) and (DiskViewHalfIndex = 1));
  DiskViewStepDown;
  Check('вниз ще раз: наступний сектор, перша половина',
    (DiskViewSectorNumber = 1) and (DiskViewHalfIndex = 0));
  DiskViewStepUp;
  Check('вгору: попередній сектор, друга половина',
    (DiskViewSectorNumber = 0) and (DiskViewHalfIndex = 1));
  DiskViewLast;
  DiskViewStepDown;
  DiskViewStepDown;
  Check('вниз на останньому секторі далі не йде',
    (DiskViewSectorNumber = Sectors0 - 1) and (DiskViewHalfIndex = 1) and DiskViewIsLast);
  DiskViewFirst;
  DiskViewStepUp;
  Check('вгору на нулі далі не йде', DiskViewIsFirst);

  { --- ввід номера --- }
  DiskViewDigit(2);
  Check('рядок вводу', DiskViewLine(2) = 'Перейти до сектора: 2_');
  DiskViewEnter;
  Check('Enter переходить', DiskViewSectorNumber = 2);
  DiskViewDigit(9); DiskViewDigit(9);
  DiskViewEnter;
  Check('сектор за межами: лишається, є помилка',
    (DiskViewSectorNumber = 2) and (DiskViewStatus = OsDiskRange) and
    (DiskViewLine(3) = 'Сектор за межами диска'));
  Check('після відмови поточні байти лишаються на екрані',
    Copy(DiskViewLine(DiskViewFirstByteRow), 1, 6) = '0000: ');
  DiskViewToggleHalf;
  Check('примітка зникає, коли людина рухається далі', DiskViewLine(3) = '');
  DiskViewToggleHalf;
  DiskViewDigit(1);
  DiskViewBackspace;
  DiskViewBackspace;
  Check('Backspace на порожньому не ламає', DiskViewLine(2) = 'Цифри й Enter: перейти до сектора. Enter без цифр: файли');
  DiskViewDigit(1);
  DiskViewClearInput;
  Check('Esc чистить ввід', DiskViewLine(2) = 'Цифри й Enter: перейти до сектора. Enter без цифр: файли');
  for I := 1 to 30 do
    DiskViewDigit(7);
  Line := DiskViewLine(2);
  Check('довжина вводу обмежена 18 цифрами', Copy(Line, Length(Line) - 19, 20) = ' 777777777777777777_');
  DiskViewEnter;
  Check('величезний номер це помилка, а не обгортання', DiskViewStatus = OsDiskRange);
  DiskViewDigit(0); DiskViewDigit(0); DiskViewDigit(1);
  DiskViewEnter;
  Check('ведучі нулі', DiskViewSectorNumber = 1);

  { --- диски --- }
  DiskViewNextDisk;
  Check('наступний диск, сектор 0', (DiskViewDiskIndex = 1) and (DiskViewSectorNumber = 0) and
    (DiskViewLine(0) = 'Диск 2 з 2: NVMe 00:04.0'));
  DiskViewNextDisk;
  Check('після останнього диска перший', DiskViewDiskIndex = 0);
  DiskViewNextDisk;
  DiskViewMoveSector(1000);
  Check('на диску 2 останній сектор 39', DiskViewSectorNumber = Sectors1 - 1);

  { --- збій читання: байтів нема, є причина --- }
  FailLba := 5;
  DiskViewFirst;
  DiskViewMoveSector(5);
  Check('збій: причина в рядку 3', DiskViewLine(3) = 'Диск не прочитався; байтів нема');
  Check('збій: рядків байтів нема', DiskViewLine(DiskViewFirstByteRow) = '');
  { Відмова діапазону не робить жодного читання, тож вона й мусить бути тим,
    що бачить людина: інакше попередній збій читання ховає її під «байтів
    нема» — саме так вікно відповідало на сектор за межею у K6 NVMe. }
  Check('передумова: збій читання видно', DiskViewStatus = OsDiskFail);
  DiskViewGoto(Sectors1);
  Check('відмова діапазону старша за попередній збій читання',
    (DiskViewStatus = OsDiskRange) and
    (DiskViewLine(3) = 'Сектор за межами диска'));

  FailLba := QWord(-1);
  DiskViewReload;
  Check('"Прочитати знову" знімає помилку', (DiskViewStatus = OsDiskOk) and
    (DiskViewLine(DiskViewFirstByteRow) <> ''));

  { --- набір дисків змінився: стан не лишається застарілим --- }
  OsSetDiskHooks(nil, nil);
  DiskViewRefresh;
  Check('без хуків після хуків: дисків нема', not DiskViewHasDisk);
  HookCount := 1;
  OsSetDiskHooks(@Info, @ReadHook);
  DiskViewRefresh;
  Check('диски з''явились: стан із нуля',
    DiskViewHasDisk and (DiskViewDiskIndex = 0) and (DiskViewSectorNumber = 0));
  HookCount := 2;

  { --- програма каркаса --- }
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, F);
  P := DiskiRegister;
  Check('програму зареєстровано один раз', (P >= AppFirstUser) and (DiskiRegister = P));
  Check('пункт запуску в меню столу', MenuCmd('Диски...') = CmdLaunch + (P - AppFirstUser));
  AppOpen(Wm, P, Dmg);
  Check('є вікно й власне меню', (WmFindApp(Wm, P) >= 0) and (ActiveApp(Wm) = P) and
    (MenuCmd('Наступний диск') <> -100) and (MenuCmd('Сектор 0') <> -100) and
    (MenuCmd('Прочитати сектор знову') <> -100));
  I := AppActionFind(P, 'disk.reload');
  Check('читання сектора належить драйверу block.disks',
    (I >= 0) and AppActionAt(P, I, Action) and
    (Action.Source.Kind = askDevice) and
    (Action.Source.Identifier = 'block.disks'));
  Check('"Сектор 0" вимкнено на нульовому секторі', MenuCmd('Сектор 0') = MiDisabled);
  Check('"Попередній сектор" вимкнено на нулі', MenuCmd('Попередній сектор') = MiDisabled);
  Send(MakeKey(kRight, 0));
  Send(MakeKey(kRight, 0));
  Check('клавіша вправо читає наступні сектори', DiskViewSectorNumber = 2);
  Check('меню оновлено: "Наступний сектор" ще доступний на половині', MenuCmd('Наступний сектор') <> MiDisabled);
  Send(MakeKey(kEnd, 0));
  Check('End: останній сектор', DiskViewSectorNumber = Sectors0 - 1);
  Send(MakeKey(kHome, 0));
  Send(MakeKey(kTab, 0));
  Check('Tab: другий диск', DiskViewDiskIndex = 1);
  Send(MakeKey(Ord('1'), 0));
  Send(MakeKey(Ord('7'), 0));
  Send(MakeKey(kEnter, 0));
  Check('цифри й Enter: сектор 17', DiskViewSectorNumber = 17);
  Send(MakeKey(kEsc, 0));
  Send(MakeKey(Ord('x'), 0));
  Check('чужі клавіші не змінюють стан', DiskViewSectorNumber = 17);
  Send(MakeKey(Ord('5'), modCtrl));
  Check('цифра з Ctrl не вводиться', DiskViewLine(2) = 'Цифри й Enter: перейти до сектора. Enter без цифр: файли');
  WmPostAppCmd(Wm, P, CmdAppBase + 0);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check('команда меню "Наступний диск" виконується', DiskViewDiskIndex = 0);
  Calls := 0;
  WmPostAppCmd(Wm, P, CmdAppBase + I);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check('команда читання йде до виконавця драйвера',
    (Calls = 1) and (LastIndex = DiskViewDiskIndex) and
    (LastLba = DiskViewSectorNumber));
  { --frame ФАЙЛ записує кадр вікна; --check ФАЙЛ звіряє кадр із записаним (еталон ui/expected/diski-window.pbm). }
  if (ParamCount >= 2) and (ParamStr(1) = '--frame') then
  begin
    WmPaintAll(Wm, F);
    Check('знімок записано', WritePbm(F, ParamStr(2)) = '');
  end;
  if (ParamCount >= 2) and (ParamStr(1) = '--check') then
  begin
    WmPaintAll(Wm, F);
    Check('кадр записано для звірки', WritePbm(F, ParamStr(2) + '.now') = '');
    Check('кадр збігається з еталоном', SameFile(ParamStr(2), ParamStr(2) + '.now'));
    DeleteFile(ParamStr(2) + '.now');
  end;

  N := DiskViewSectorNumber;
  WmCloseTop(Wm, Dmg);
  Send(MakeKey(kRight, 0));
  Check('після закриття клавіші не доходять', DiskViewSectorNumber = N);

  if Fails = 0 then
  begin
    WriteLn('checks=', Checks, ' failures=0');
    WriteLn('VY_DISKI_SELFTEST_OK');
  end
  else
  begin
    WriteLn('checks=', Checks, ' failures=', Fails);
    Halt(1);
  end;
end.
