{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ В╕кно "Диски": перегляд сектора на п╕дставних дисках. Перев╕ря╓ лог╕ку (vy_disk_view), шар ОС
  (vy_os) ╕ саму програму каркаса (vy_diski): меню, клав╕ш╕, малювання. Чита╓ лише п╕дставн╕
  хуки, а не справжн╕ диски. }
program vy_diski_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}


uses
  cwstring, SysUtils, Classes, vy_region, vy_frame, vy_cells, vy_events, vy_cmd, vy_core,
  vy_wm, vy_scene, vy_app, vy_actions, vy_os, vy_os_types, vy_disk_view,
  vy_diski, vy_out;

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
  FailLba: QWord = QWord(-1);   { сектор диска 1, на якому драйвер "збо╖ть" }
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

function Info(Index: LongInt; out Name: string; out Sectors: QWord): Boolean;
begin
  Name := '';
  Sectors := 0;
  Result := (Index >= 0) and (Index < HookCount);
  if not Result then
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
    Exit(OsDiskFail);
  for I := 0 to 511 do
    Data[I] := Byte((Lba * 7 + QWord(I) + QWord(Index) * 100) and $FF);
  { П╕дпис, щоб було що читати: ASCII у перших байтах. }
  if Lba = 0 then
  begin
    Data[0] := Ord('W'); Data[1] := Ord('S'); Data[2] := Ord('M'); Data[3] := Ord('B');
  end;
  Result := OsDiskOk;
end;

procedure Send(const E: TEvent);
begin
  CoreHandle(Wm, Reg, E, Dmg);
end;

function MenuCmd(const Text: string): LongInt;
var
  M, I, A: LongInt;
begin
  Result := -100;
  A := ActiveApp(Wm);
  for M := 0 to 9 do
    for I := 0 to Wm.Apps[A].MenuCount[M] - 1 do
      if Wm.Apps[A].MenuItems[M, I].Text = Text then
        Exit(Wm.Apps[A].MenuItems[M, I].Cmd);
end;

{ Чи зб╕гаються два файли побайтово. }
function SameFile(const A, B: string): Boolean;
var
  FA, FB: TFileStream;
  BufA, BufB: array[0..4095] of Byte;
  NA, NB: LongInt;
begin
  Result := False;
  if (not FileExists(A)) or (not FileExists(B)) then
    Exit;
  FA := TFileStream.Create(A, fmOpenRead or fmShareDenyNone);
  FB := TFileStream.Create(B, fmOpenRead or fmShareDenyNone);
  try
    if FA.Size <> FB.Size then
      Exit;
    repeat
      NA := FA.Read(BufA, SizeOf(BufA));
      NB := FB.Read(BufB, SizeOf(BufB));
      if (NA <> NB) or ((NA > 0) and (not CompareMem(@BufA, @BufB, NA))) then
        Exit;
    until NA = 0;
    Result := True;
  finally
    FA.Free;
    FB.Free;
  end;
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
  { Внутр╕шн╕й текст самотесту - KOI8-U (л╕терали CP21866). Локаль ранера да╓
    CP_NONE, ╕ текст, з╕браний у рантайм╕, перекодовувався ╕накше за л╕терали.
    Ф╕ксу╓мо стор╕нку явно, щоб п╕дписи меню зб╕галися побайтово. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  { --- без хук╕в: н╕чого не вигаду╓ться --- }
  Check('без хук╕в диск╕в нема', (OsDiskCount = 0) and (not OsDiskInfo(0, Name, N)));
  FillChar(Data, SizeOf(Data), $AA);
  Check('без хук╕в читання в╕дмовля╓ кодом "вимкнено"', OsDiskRead(0, 0, Data) = OsDiskOff);
  Check('в╕дмова не лиша╓ чужих байт╕в', Data[0] = 0);
  DiskViewReset;
  Check('без диск╕в в╕кно поясню╓ причину',
    (DiskViewLine(0) = 'Диск╕в для читання нема') and (not DiskViewHasDisk));
  Check('без диск╕в нема╓ рядк╕в байт╕в', DiskViewLine(DiskViewFirstByteRow) = '');
  DiskViewNextDisk;
  DiskViewMoveSector(5);
  DiskViewLast;
  Check('без диск╕в д╕╖ н╕чого не ламають', DiskViewSectorNumber = 0);

  { --- шар ОС з хуками --- }
  OsSetDiskHooks(@Info, @ReadHook);
  Check('╓ два диски', OsDiskCount = 2);
  Check('межа к╕лькост╕: 9-й диск не пита╓ться', not OsDiskInfo(OsDiskMax, Name, N));
  Calls := 0;
  Check('сектор за межами не доходить до хука',
    (OsDiskRead(0, Sectors0, Data) = OsDiskRange) and (Calls = 0));
  Check('в╕д''╓мний ╕ндекс ╕ зайвий диск', (OsDiskRead(-1, 0, Data) = OsDiskNone) and
    (OsDiskRead(2, 0, Data) = OsDiskNone) and (Calls = 0));
  Check('читання проходить', (OsDiskRead(1, 2, Data) = OsDiskOk) and (Calls = 1) and
    (LastIndex = 1) and (LastLba = 2) and (Data[0] = Byte((2 * 7 + 100) and $FF)));
  FailLba := 5;
  Check('зб╕й драйвера: код ╕ нульов╕ байти',
    (OsDiskRead(1, 5, Data) = OsDiskFail) and (Data[0] = 0) and (Data[511] = 0));
  FailLba := QWord(-1);

  { --- перегляд --- }
  DiskViewReset;
  Check('перший диск, сектор 0', (DiskViewDiskIndex = 0) and (DiskViewSectorNumber = 0) and
    (DiskViewHalfIndex = 0) and DiskViewIsFirst);
  Check('шапка', DiskViewLine(0) = 'Диск 1 з 2: VirtIO 00:03.0');
  Check('сектор ╕ меж╕ байт╕в', DiskViewLine(1) = 'Сектор 0 з 3, байти 0000-00FF');
  Line := DiskViewLine(DiskViewFirstByteRow);
  Check('перший рядок байт╕в: зсув, hex ╕ ASCII',
    (Copy(Line, 1, 18) = '0000: 57 53 4D 42 ') and (Copy(Line, 55, 6) = '|WSMB.'));
  Check('довжина рядка байт╕в у межах в╕кна', Length(Line) = 72);
  Check('ус╕ рядки не ширш╕ за в╕кно', True);
  for I := 0 to DiskViewRows - 1 do
    if Length(DiskViewLine(I)) > DiskViewCols * 2 then   { UTF-8: до двох байт╕в на л╕теру }
      Check('рядок ' + IntToStr(I) + ' влазить', False);
  Check('останн╕й рядок байт╕в почина╓ться з╕ зсуву 00F0',
    Copy(DiskViewLine(DiskViewFirstByteRow + 15), 1, 5) = '00F0:');
  DiskViewToggleHalf;
  Check('друга половина: зсуви 0100-01FF',
    (DiskViewLine(1) = 'Сектор 0 з 3, байти 0100-01FF') and
    (Copy(DiskViewLine(DiskViewFirstByteRow), 1, 5) = '0100:'));
  Calls := 0;
  DiskViewToggleHalf;
  Check('перемикання половини не чита╓ диск', Calls = 0);

  { --- рух --- }
  DiskViewMoveSector(1);
  Check('сектор +1', DiskViewSectorNumber = 1);
  DiskViewMoveSector(100);
  Check('понад к╕нець: сто╖ть на останньому', DiskViewSectorNumber = Sectors0 - 1);
  DiskViewMoveSector(-100);
  Check('перед початок: сто╖ть на нул╕', DiskViewSectorNumber = 0);
  DiskViewLast;
  Check('останн╕й сектор', DiskViewSectorNumber = Sectors0 - 1);
  DiskViewFirst;
  Check('сектор 0', DiskViewSectorNumber = 0);
  DiskViewStepDown;
  Check('вниз: друга половина того ж сектора',
    (DiskViewSectorNumber = 0) and (DiskViewHalfIndex = 1));
  DiskViewStepDown;
  Check('вниз ще раз: наступний сектор, перша половина',
    (DiskViewSectorNumber = 1) and (DiskViewHalfIndex = 0));
  DiskViewStepUp;
  Check('вгору: попередн╕й сектор, друга половина',
    (DiskViewSectorNumber = 0) and (DiskViewHalfIndex = 1));
  DiskViewLast;
  DiskViewStepDown;
  DiskViewStepDown;
  Check('вниз на останньому сектор╕ дал╕ не йде',
    (DiskViewSectorNumber = Sectors0 - 1) and (DiskViewHalfIndex = 1) and DiskViewIsLast);
  DiskViewFirst;
  DiskViewStepUp;
  Check('вгору на нул╕ дал╕ не йде', DiskViewIsFirst);

  { --- вв╕д номера --- }
  DiskViewDigit(2);
  Check('рядок вводу', DiskViewLine(2) = 'Перейти до сектора: 2_');
  DiskViewEnter;
  Check('Enter переходить', DiskViewSectorNumber = 2);
  DiskViewDigit(9); DiskViewDigit(9);
  DiskViewEnter;
  Check('сектор за межами: лиша╓ться, ╓ помилка',
    (DiskViewSectorNumber = 2) and (DiskViewStatus = OsDiskRange) and
    (DiskViewLine(3) = 'Сектор за межами диска'));
  Check('п╕сля в╕дмови поточн╕ байти лишаються на екран╕',
    Copy(DiskViewLine(DiskViewFirstByteRow), 1, 6) = '0000: ');
  DiskViewToggleHalf;
  Check('прим╕тка зника╓, коли людина руха╓ться дал╕', DiskViewLine(3) = '');
  DiskViewToggleHalf;
  DiskViewDigit(1);
  DiskViewBackspace;
  DiskViewBackspace;
  Check('Backspace на порожньому не лама╓', DiskViewLine(2) = 'Цифри й Enter: перейти до сектора');
  DiskViewDigit(1);
  DiskViewClearInput;
  Check('Esc чистить вв╕д', DiskViewLine(2) = 'Цифри й Enter: перейти до сектора');
  for I := 1 to 30 do
    DiskViewDigit(7);
  Line := DiskViewLine(2);
  Check('довжина вводу обмежена 18 цифрами', Copy(Line, Length(Line) - 19, 20) = ' 777777777777777777_');
  DiskViewEnter;
  Check('величезний номер це помилка, а не обгортання', DiskViewStatus = OsDiskRange);
  DiskViewDigit(0); DiskViewDigit(0); DiskViewDigit(1);
  DiskViewEnter;
  Check('ведуч╕ нул╕', DiskViewSectorNumber = 1);

  { --- диски --- }
  DiskViewNextDisk;
  Check('наступний диск, сектор 0', (DiskViewDiskIndex = 1) and (DiskViewSectorNumber = 0) and
    (DiskViewLine(0) = 'Диск 2 з 2: NVMe 00:04.0'));
  DiskViewNextDisk;
  Check('п╕сля останнього диска перший', DiskViewDiskIndex = 0);
  DiskViewNextDisk;
  DiskViewMoveSector(1000);
  Check('на диску 2 останн╕й сектор 39', DiskViewSectorNumber = Sectors1 - 1);

  { --- зб╕й читання: байт╕в нема, ╓ причина --- }
  FailLba := 5;
  DiskViewFirst;
  DiskViewMoveSector(5);
  Check('зб╕й: причина в рядку 3', DiskViewLine(3) = 'Диск не прочитався; байт╕в нема');
  Check('зб╕й: рядк╕в байт╕в нема', DiskViewLine(DiskViewFirstByteRow) = '');
  FailLba := QWord(-1);
  DiskViewReload;
  Check('"Прочитати знову" зн╕ма╓ помилку', (DiskViewStatus = OsDiskOk) and
    (DiskViewLine(DiskViewFirstByteRow) <> ''));

  { --- наб╕р диск╕в зм╕нився: стан не лиша╓ться застар╕лим --- }
  OsSetDiskHooks(nil, nil);
  DiskViewRefresh;
  Check('без хук╕в п╕сля хук╕в: диск╕в нема', not DiskViewHasDisk);
  HookCount := 1;
  OsSetDiskHooks(@Info, @ReadHook);
  DiskViewRefresh;
  Check('диски з''явились: стан ╕з нуля',
    DiskViewHasDisk and (DiskViewDiskIndex = 0) and (DiskViewSectorNumber = 0));
  HookCount := 2;

  { --- програма каркаса --- }
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, F);
  P := DiskiRegister;
  Check('програму заре╓стровано один раз', (P >= AppFirstUser) and (DiskiRegister = P));
  Check('пункт запуску в меню столу', MenuCmd('Диски...') = CmdLaunch + (P - AppFirstUser));
  AppOpen(Wm, P, Dmg);
  Check('╓ в╕кно й власне меню', (WmFindApp(Wm, P) >= 0) and (ActiveApp(Wm) = P) and
    (MenuCmd('Наступний диск') <> -100) and (MenuCmd('Сектор 0') <> -100) and
    (MenuCmd('Прочитати сектор знову') <> -100));
  I := AppActionFind(P, 'disk.reload');
  Check('читання сектора належить драйверу block.disks',
    (I >= 0) and AppActionAt(P, I, Action) and
    (Action.Source.Kind = askDevice) and
    (Action.Source.Identifier = 'block.disks'));
  Check('"Сектор 0" вимкнено на нульовому сектор╕', MenuCmd('Сектор 0') = MiDisabled);
  Check('"Попередн╕й сектор" вимкнено на нул╕', MenuCmd('Попередн╕й сектор') = MiDisabled);
  Send(MakeKey(kRight, 0));
  Send(MakeKey(kRight, 0));
  Check('клав╕ша вправо чита╓ наступн╕ сектори', DiskViewSectorNumber = 2);
  Check('меню оновлено: "Наступний сектор" ще доступний на половин╕', MenuCmd('Наступний сектор') <> MiDisabled);
  Send(MakeKey(kEnd, 0));
  Check('End: останн╕й сектор', DiskViewSectorNumber = Sectors0 - 1);
  Send(MakeKey(kHome, 0));
  Send(MakeKey(kTab, 0));
  Check('Tab: другий диск', DiskViewDiskIndex = 1);
  Send(MakeKey(Ord('1'), 0));
  Send(MakeKey(Ord('7'), 0));
  Send(MakeKey(kEnter, 0));
  Check('цифри й Enter: сектор 17', DiskViewSectorNumber = 17);
  Send(MakeKey(kEsc, 0));
  Send(MakeKey(Ord('x'), 0));
  Check('чуж╕ клав╕ш╕ не зм╕нюють стан', DiskViewSectorNumber = 17);
  Send(MakeKey(Ord('5'), modCtrl));
  Check('цифра з Ctrl не вводиться', DiskViewLine(2) = 'Цифри й Enter: перейти до сектора');
  WmPostAppCmd(Wm, P, CmdAppBase + 0);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check('команда меню "Наступний диск" викону╓ться', DiskViewDiskIndex = 0);
  Calls := 0;
  WmPostAppCmd(Wm, P, CmdAppBase + I);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check('команда читання йде до виконавця драйвера',
    (Calls = 1) and (LastIndex = DiskViewDiskIndex) and
    (LastLba = DiskViewSectorNumber));
  { --frame ФАЙЛ запису╓ кадр в╕кна; --check ФАЙЛ зв╕ря╓ кадр ╕з записаним (еталон ui/expected/diski-window.pbm). }
  if (ParamCount >= 2) and (ParamStr(1) = '--frame') then
  begin
    WmPaintAll(Wm, F);
    Check('зн╕мок записано', WritePbm(F, ParamStr(2)) = '');
  end;
  if (ParamCount >= 2) and (ParamStr(1) = '--check') then
  begin
    WmPaintAll(Wm, F);
    Check('кадр записано для зв╕рки', WritePbm(F, ParamStr(2) + '.now') = '');
    Check('кадр зб╕га╓ться з еталоном', SameFile(ParamStr(2), ParamStr(2) + '.now'));
    DeleteFile(ParamStr(2) + '.now');
  end;

  N := DiskViewSectorNumber;
  WmCloseTop(Wm, Dmg);
  Send(MakeKey(kRight, 0));
  Check('п╕сля закриття клав╕ш╕ не доходять', DiskViewSectorNumber = N);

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
