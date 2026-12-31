{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Стіл ~Вишні~ в ядрі: той самий vy_wm, що й на хості (одна віконна система, #1326).
  Тут лише місток: кадр vy_wm на GOP і події вводу в спільний обробник vy_core,
  тож меню, значки й клавіші поводяться так само, як на хості.
}
unit wsm.desktop;

{$mode fpc}{$H+}{$J-}{$CODEPAGE UTF8}

interface

uses
  wsm.input, vy_wm_menu, vy_wm_desk, vy_wm_paint, vy_wm_events, vy_wm_core;

procedure WsmDesktopInputReady;

{ 0 = гаразд; інакше крок, на якому відмовило. }
function WsmDesktopInit(BootInfo: Pointer): LongInt;
procedure WsmDesktopEvent(const Event: TWsmInputEvent);
{ Оновлює годинник у доку, коли змінилась хвилина. }
{ Відкриває вікно ~Система~ без участі людини: пробна збірка USB показує в ньому
  результат, навіть коли клавіатура й миша не запрацювали. }
procedure WsmDesktopShowSystem;
procedure WsmDesktopTick;
{ Читає налаштування з «Комори» й застосовує; викликати після проби диска. }
procedure WsmDesktopSettingsLoad;
{ Під'єднує Командер до файлів на томі системи (пакет wsm.home). }
procedure WsmDesktopFilesAttach;


implementation

uses
  wsm.pci,
  wsm.bootinfo,
  wsm.crash_screen,
  wsm.gop_surface,
  wsm.kernel_input,
  wsm.kernel_irq,
  wsm.serial,
  wsm.time,
  wsm.kernel_komora,
  vy_wm_types,
  vy_fm, vy_fm_fs,
  SysUtils,
  vy_os,
  vy_install_hw,
  vy_install_app,
  wsm.cpu,
  wsm.memmap,
  wsm.watchdog,
  wsm_komora_read,
  wsm_komora_types,
  vy_settings,
  vy_idle,
  vy_clock,
  vy_frame,
  vy_region,
  vy_wm_pages, vy_wm_settings, vy_wm_screen,
  vy_scene,
  vy_events,
  vy_cmd,
  vy_core,
  vy_screen,
  vy_galaxy,
  vy_icons,
  vy_frametime,
  vy_editbuf,
  vy_editor,
  vy_app;

var
  Surface: TWsmGopSurface;
  { Стан навмисного зависання для перевірки сторожового таймера. }
  HangInjected: Boolean = False;
  HangSpins: QWord = 0;
  OriginX, OriginY, Scale: LongInt;
  Wm: TWm;
  Frame: TFrame;
  Idle: TIdle;
  Reg: TCmdRegistry;
  Clicks: TClickTracker;
  ScreenBefore: TScreenCfg;
  ScreenConfirmActive: Boolean;
  ScreenConfirmDeadline: Int64;
  ScreenConfirmLeft: LongInt;
  SavedSettings: AnsiString;

{ Поточні налаштування текстом: той самий формат, що й у host-оболонці. }
function SettingsNow: AnsiString;
var
  P: TPrefs;
begin
  FillChar(P, SizeOf(P), 0);
  PrefsCollect(P);
  SettingsNow := SettingsSerialize(P);
end;

procedure SaveSettingsIfChanged;
var
  Text: AnsiString;
  Error: LongInt;
begin
  { Непідтверджений екран не зберігається: інакше чорний екран переживе перезапуск. }
  if ScreenConfirmActive or (not WsmKernelKomoraStateWritable) then
    Exit;
  Text := SettingsNow;
  if Text = SavedSettings then
    Exit;
  Error := WsmKernelKomoraSettingsWrite(@Text[1], Length(Text));
  if Error = KmOk then
  begin
    SavedSettings := Text;
    Say('WSM-K5 SETTINGS saved bytes=');
    SayDec(Length(Text));
  end
  else
  begin
    Say('WSM-K5 SETTINGS save=fail code=');
    SayDec(Error);
  end;
  Say(#10);
end;

{ Переносить прямокутник кадру на екран. Кадр уже намальований у фізичній
  роздільності (Scale пікселів на логічний), тож переносимо кожен піксель, а не
  кожен логічний: інакше зникають дрібний візерунок тла й тонкі штрихи. }
procedure Blit(const R: TRect);
var
  Y: LongInt;
  A: TRect;
begin
  A := RectIntersect(R, MakeRect(0, 0, FrameW(Frame), FrameH(Frame)));
  if RectIsEmpty(A) then
    Exit;
  for Y := A.T * Scale to A.B * Scale - 1 do
    WsmGopSurfaceBlitMono(Surface, @Frame.Bits[Y * Frame.Stride],
      A.L * Scale, A.R * Scale, OriginX, OriginY + Y);
end;


procedure SayScreenLayout;
begin
  Say('WSM-K1 SCREEN canvas=');
  SayDec(FrameW(Frame));
  Say('x');
  SayDec(FrameH(Frame));
  Say(' scale=');
  SayDec(Scale);
  Say(#10);
end;

function RelayoutDesktop: Boolean;
var
  CW, CH, NewScale: LongInt;
begin
  RelayoutDesktop := False;
  if (ScreenCfg.Canvas < 0) or (ScreenCfg.Canvas >= CanvasCount) then
    Exit;
  CW := CanvasWidths[ScreenCfg.Canvas];
  CH := CanvasHeights[ScreenCfg.Canvas];
  NewScale := ScreenEffectiveScale(ScreenCfg, LongInt(Surface.Width),
    LongInt(Surface.Height));
  if (NewScale < 1) or (NewScale > 4) then
    Exit;
  WsmKernelInputHideCursor;
  Scale := NewScale;
  Wm.DisplayScale := Scale;
  OriginX := (LongInt(Surface.Width) - CW * Scale) div 2;
  OriginY := (LongInt(Surface.Height) - CH * Scale) div 2;
  WmResize(Wm, CW, CH);
  FrameInitScaled(Frame, CW, CH, NewScale);
  WsmKernelInputSetViewport(CW, CH, OriginX, OriginY, Scale);
  WmPaintAll(Wm, Frame);
  Blit(MakeRect(0, 0, CW, CH));
  WsmKernelInputDrawCursor;
  SayScreenLayout;
  RelayoutDesktop := True;
end;

{ Вибраний у «Вишні» пояс передаємо годиннику ядра. }
procedure ApplyZone;
begin
  WsmTimeSetZone(ClockZoneStdMin[ClockZone], ClockZoneEuDst[ClockZone]);
end;

{ Файли користувача: пакет wsm.home, плоска тека, лише читання. }
type
  TDirList = record
    Count: LongInt;
    Items: array[0..63] of TKmDirEntry;
  end;
  PDirList = ^TDirList;

var
  { Поза стеком: записи всієї домівки. }
  Found: TDirList;

function Collect(Context: Pointer; const E: TKmDirEntry): Boolean;
var
  List: PDirList;
begin
  { Без `with`: Кісточка його не розбирає, а переписати тут простіше, ніж
    розширювати мову (#2760). Семантика та сама. }
  List := PDirList(Context);
  if List^.Count > High(List^.Items) then
  begin
    Collect := False;
    Exit;
  end;
  List^.Items[List^.Count] := E;
  Inc(List^.Count);
  Collect := True;
end;

function Scan: Boolean;
var
  Rc: LongInt;
begin
  Found.Count := 0;
  Rc := WsmKernelKomoraHomeEach(@Collect, @Found);
  { Пакета ще нема — порожня тека, а не помилка. }
  Scan := (Rc = KmOk) or (Rc = KmErrNotFound);
end;

function EntryName(const E: TKmDirEntry): string;
var
  I: LongInt;
begin
  SetLength(EntryName, E.NameLen);
  for I := 1 to E.NameLen do
    EntryName[I] := AnsiChar(E.Name[I - 1]);
end;

{ Імена в «Коморі» пласкі, тож теки це частина імені: '/а/б' зберігається як
  'а\б', а сама тека - записом 'а\' без вмісту. }
function StoredName(const P: string): AnsiString;
var
  I: LongInt;
begin
  StoredName := System.Copy(P, 2, Length(P));        { без початкової '/' }
  for I := 1 to Length(StoredName) do
    if StoredName[I] = '/' then
      StoredName[I] := '\';
end;

{ '/ім'я' -> запис у Found; False, якщо такого файла нема. }
function Find(const P: string; var Index: LongInt): Boolean;
var
  I: LongInt;
begin
  Index := -1;
  if (Length(P) < 2) or (P[1] <> '/') or (not Scan) then
  begin
    Find := False;
    Exit;
  end;
  for I := 0 to Found.Count - 1 do
    if EntryName(Found.Items[I]) = StoredName(P) then
    begin
      Index := I;
      Find := True;
      Exit;
    end;
  Find := False;
end;

function ReadHomeFile(const P: string; Max: LongInt; var Text: string): string;
var
  I: LongInt;
  Got: QWord;
begin
  Text := '';
  { запис налаштувань міг ущільнити том, тож адреси беремо свіжі }
  if (Max <= 0) or (not Scan) or (not Find(P, I)) then
  begin
    ReadHomeFile := 'файла нема';
    Exit;
  end;
  SetLength(Text, Max);
  Got := 0;
  if WsmKernelKomoraReadFile(Found.Items[I], 0, Max, @Text[1], Got) <> KmOk then
  begin
    Text := '';
    ReadHomeFile := 'файл не читається';
    Exit;
  end;
  SetLength(Text, Got);
  ReadHomeFile := '';
end;

{ Редактор у ядрі: читає й пише файли пакета wsm.home. }
const
  EditorFileMax = 64 * 1024;       { більший файл не відкриваємо, щоб не обрізати }

var
  HomeFs: TMemFs;

{ Відкриті вікна Командера тримають свій список: перечитуємо після запису. }
procedure ReloadCommanders(var W: TWm; var Damage: TRegion);
var
  I: LongInt;
begin
  for I := 0 to W.Count - 1 do
    if (W.Win[I].Fm <> nil) and (W.Win[I].Fm^.Fs.Ctx = @HomeFs) then
    begin
      CommanderReload(W.Win[I].Fm^, 0);
      CommanderReload(W.Win[I].Fm^, 1);
      RgnAddRect(Damage, WinExtent(W.Win[I]));
    end;
end;

procedure HomeEditorIO(var W: TWm; var Damage: TRegion);
var
  Kind: TEditorIOKind;
  Path, Err: string;
  Text, Name: AnsiString;
  B: PEditBuf;
  I, Status: LongInt;
begin
  if not EditorTakeIORequest(Kind, Path) then
    Exit;
  B := EditorBuffer;
  if B = nil then
    Exit;
  Err := '';
  if Kind = eioOpen then
  begin
    if Find(Path, I) and (Found.Items[I].Kind = KmKindFile) and
       (Found.Items[I].Child.Length > EditorFileMax) then
      Err := 'файл завеликий для редактора'
    else
      Err := ReadHomeFile(Path, EditorFileMax, Text);
    if Err = '' then
    begin
      EditSetText(B^, Text);
      EditMarkSaved(B^);
    end;
    Say('WSM-K5 EDIT open=');
  end
  else
  begin
    Text := EditGetText(B^);
    Name := StoredName(Path);
    Status := WsmKernelKomoraHomeWrite(Name, PAnsiChar(Text), Length(Text));
    if (Status <> KmOk) or (not Scan) then
      Err := 'файл не записано'
    else
    begin
      EditMarkSaved(B^);
      MemFsSetFile(HomeFs, Path, Length(Text));
      ReloadCommanders(W, Damage);
    end;
    Say('WSM-K5 EDIT save=');
  end;
  if Err = '' then
    Say('ok'#10)
  else
    Say('fail'#10);
  EditorCompleteIO(W, Kind, Path, Err, Damage);
end;

{ Перша вільна назва для нового файла. }
function HomeNewPath: string;
var
  N, I: LongInt;
  Num: string[11];
begin
  HomeNewPath := '/записка.txt';
  N := 1;
  while Find(HomeNewPath, I) do
  begin
    Inc(N);
    Str(N, Num);
    HomeNewPath := '/записка-' + Num + '.txt';
  end;
end;

var
  MoveBuf: array[0..EditorFileMax - 1] of Byte;
  EmptyByte: Byte = 0;

function Done(Verb: PAnsiChar; Ok: Boolean): Boolean;
begin
  Done := Ok and Scan;
  Say('WSM-K5 FILE ');
  Say(Verb);
  if Done then
    Say('=ok'#10)
  else
    Say('=fail'#10);
end;

{ Прочитати запис з іменем Name й записати його копію під іменем NewName. }
function CopyEntry(const Name, NewName: AnsiString): Boolean;
var
  I: LongInt;
  Got: QWord;
  Len: LongWord;
begin
  CopyEntry := False;
  if not Scan then
    Exit;
  for I := 0 to Found.Count - 1 do
    if EntryName(Found.Items[I]) = Name then
    begin
      if (Found.Items[I].Kind <> KmKindFile) or
         (Found.Items[I].Child.Length > EditorFileMax) then
        Exit;
      Len := Found.Items[I].Child.Length;
      Got := 0;
      if (Len > 0) and
         ((WsmKernelKomoraReadFile(Found.Items[I], 0, Len, @MoveBuf[0], Got) <> KmOk) or
          (Got <> Len)) then
        Exit;
      CopyEntry := WsmKernelKomoraHomeWrite(NewName, @MoveBuf[0], Len) = KmOk;
      Exit;
    end;
end;

function HomeMkDir(const P: string): Boolean;
begin
  HomeMkDir := Done('mkdir',
    WsmKernelKomoraHomeWrite(StoredName(P) + '\', @EmptyByte, 0) = KmOk);
end;

{ Видаляється файл або порожня тека (порожність перевіряє Командер). }
function HomeRemove(const P: string): Boolean;
var
  Index: LongInt;
  Name: AnsiString;
begin
  Name := StoredName(P);
  if not Find(P, Index) then
    Name := Name + '\';
  HomeRemove := Done('remove', WsmKernelKomoraHomeRemove(Name) = KmOk);
end;

function HomeCopy(const Src, Dst: string): Boolean;
begin
  HomeCopy := Done('copy', CopyEntry(StoredName(Src), StoredName(Dst)));
end;

{ Перейменування: спершу новий запис, потім прибрати старий. Збій посередині
  лишає дві копії, а не жодної. Тека переносить усі записи зі своїм початком. }
function HomeMove(const Src, Dst: string): Boolean;
var
  Old: array[0..63] of AnsiString;
  From, Dest: AnsiString;
  I, N: LongInt;
  Ok: Boolean;
begin
  From := StoredName(Src);
  Dest := StoredName(Dst);
  Ok := Scan;
  N := 0;
  if Ok then
    for I := 0 to Found.Count - 1 do
      if (EntryName(Found.Items[I]) = From) or
         (System.Copy(EntryName(Found.Items[I]), 1, Length(From) + 1) = From + '\') then
      begin
        Old[N] := EntryName(Found.Items[I]);
        Inc(N);
      end;
  Ok := Ok and (N > 0);
  for I := 0 to N - 1 do
    Ok := Ok and CopyEntry(Old[I], Dest + System.Copy(Old[I], Length(From) + 1, Length(Old[I])));
  for I := 0 to N - 1 do
    Ok := Ok and (WsmKernelKomoraHomeRemove(Old[I]) = KmOk);
  HomeMove := Done('move', Ok);
end;

{ Запис зі сховища - у дерево Командера разом з усіма теками на шляху. }
procedure AddStored(var Fs: TMemFs; const Name: AnsiString; Size: Int64);
var
  I: LongInt;
  Path: AnsiString;
begin
  Path := '/' + Name;
  for I := 2 to Length(Path) do
    if Path[I] = '\' then
    begin
      Path[I] := '/';
      MemFsAddDir(Fs, System.Copy(Path, 1, I - 1));
    end;
  if Path[Length(Path)] <> '/' then
    MemFsAddFile(Fs, Path, Size);
end;

procedure WsmDesktopFilesAttach;
const
  WelcomeName: AnsiString = 'прочитай.txt';
  Welcome: AnsiString =
    'Це файл на диску Вишні.'#10 +
    'Він лежить у «Коморі» й переживає перезапуск.'#10;
var
  I: LongInt;
  Size: Int64;
begin
  if not WsmKernelKomoraStateWritable then
    Exit;                        { власного тому нема: лишаються демо-файли }
  if WsmKernelKomoraHomeSeed(WelcomeName, @Welcome[1], Length(Welcome)) <> KmOk then
    Exit;
  if not Scan then
    Exit;
  { Стан живе в HomeFs (він же FilesSource): покажчик Ctx у TFs вказує саме
    на цей запис, тож місцева копія тут не годилася б. }
  MemFsInit(HomeFs);
  HomeFs.OnRead := @ReadHomeFile;
  HomeFs.OnRemove := @HomeRemove;
  HomeFs.OnMove := @HomeMove;
  HomeFs.OnCopy := @HomeCopy;
  HomeFs.OnMkDir := @HomeMkDir;
  Say('WSM-K5 KOMORA compactions=');
  SayDec(WsmKernelKomoraCompactions);
  Say(#10);
  for I := 0 to Found.Count - 1 do
  begin
    Size := 0;
    if Found.Items[I].Kind = KmKindFile then
      Size := Found.Items[I].Child.Length;   { довжина вказівника файла — його розмір }
    AddStored(HomeFs, EntryName(Found.Items[I]), Size);
  end;
  FilesSource := MemFsAsFs(HomeFs);
  EditorSetIOHandler(@HomeEditorIO);
  EditorSetNewPath(@HomeNewPath);
  Say('WSM-K5 FILES count=');
  SayDec(Found.Count);
  Say(#10);
end;

procedure WsmDesktopSettingsLoad;
var
  Buffer: array[0..4095] of Byte;
  Len: LongWord;
  Text, Error: AnsiString;
  P: TPrefs;
begin
  if WsmKernelKomoraStateWritable then
    WmSettingsTitleText := 'Налаштування системи';
  if WsmKernelKomoraSettingsRead(@Buffer[0], SizeOf(Buffer), Len) = KmOk then
  begin
    SetString(Text, PAnsiChar(@Buffer[0]), Len);
    SetCodePage(RawByteString(Text), CP_UTF8, False);
    FillChar(P, SizeOf(P), 0);
    PrefsCollect(P);
    Error := SettingsParse(Text, P);
    if Error <> '' then
      Say('WSM-K5 SETTINGS load=fail'#10)
    else
    begin
      PrefsApply(P);
      ApplyZone;
      WsmKernelInputRepeatRestart;
      WsmKernelInputSetMouseScale(PtrNumTab[PtrSel], PtrDenTab[PtrSel]);
      WsmKernelInputSetCaptured(PtrCaptured = 1);
      Wm.BgMode := BgMode;
      Wm.BgNegative := BgNegative;
      Wm.ClockText := '';
      WmIconsRestore(Wm);
      RelayoutDesktop;
      Say('WSM-K5 SETTINGS loaded bytes=');
      SayDec(Len);
      Say(#10);
    end;
  end;
  SavedSettings := SettingsNow;
end;

procedure WsmDesktopInputReady;
begin
  WsmKernelInputSetViewport(FrameW(Frame), FrameH(Frame),
    OriginX, OriginY, Scale);
  PtrModeSettable := WsmKernelInputModeSettable;
  { The pointer is drawn after the first input event. Keeping this handoff free
    of a cursor overlay preserves the deterministic K0 boot framebuffer. }
  SayScreenLayout;
end;

function ClockNowString: string;
begin
  { Через шар, а не просто з RTC. Інакше в ядрі було б ДВА джерела часу:
    це - з CMOS напряму, і vy_clock - через OsClockNow. Вони можуть
    розійтися, і тоді маркер у серіалі показує одне, а на екрані інше.

    Тепер джерело одне: vy_clock -> OsClockNow -> хук -> wsm.time. }
  ClockNowString := ClockNowText;
end;

{ Такт таймера - мілісекунда. }
function KernelClockUs: Int64;
begin
  KernelClockUs := Int64(WsmKernelIrqTicksRead) * 1000;
end;

{ Інсталяторові: лише те, що ядро саме виміряло. Ідентичність дисків не
  оцінена, тож ціль установки лишається недоступною. }
var
  HwMemoryMiB: LongInt = 0;

var
  FirmwareDisks: PByte = nil;   { перелік від завантажувача: BootInfo + $200 }

{ Диски, які назвала прошивка (wsm_disks.inc завантажувача). Лише для показу:
  додаються диски тих шин, яких власні драйвери не дали. Повертає кількість доданих. }
function AddFirmwareDisks(var Hw: THwSnapshot): LongInt;
var
  I, J, Own: LongInt;
  At: PByte;
  Name: ShortString;

  { чи має ядро свій диск тієї самої шини (перші три літери назви) }
  function OwnBus: Boolean;
  var
    K: LongInt;
  begin
    OwnBus := False;
    { диск без відомої шини з тим самим розміром уже показано (VirtIO) }
    if Name = 'disk' then
    begin
      for K := 0 to Own - 1 do
        if Hw.Disks[K].SizeBytes = Int64(PQWord(At)^) * 512 then
        begin
          OwnBus := True;
          Exit;
        end;
      Exit;
    end;
    for K := 0 to Own - 1 do
      if (Length(Name) >= 3) and (Copy(Hw.Disks[K].Name, 1, 3) = Copy(Name, 1, 3)) then
      begin
        OwnBus := True;
        Exit;
      end;
  end;

begin
  AddFirmwareDisks := 0;
  if (FirmwareDisks = nil) or (PLongWord(FirmwareDisks)^ <> $4B534457) or
     (PLongWord(FirmwareDisks + 4)^ > 16) then
    Exit;
  Own := Length(Hw.Disks);
  for I := 0 to LongInt(PLongWord(FirmwareDisks + 4)^) - 1 do
  begin
    At := FirmwareDisks + 8 + PtrUInt(I) * 64;
    J := 0;
    while (J < 47) and (At[16 + J] <> 0) do
    begin
      Name[J + 1] := AnsiChar(At[16 + J]);
      Inc(J);
    end;
    SetLength(Name, J);
    if OwnBus then
      Continue;
    SetLength(Hw.Disks, Own + AddFirmwareDisks + 1);
    Hw.Disks[Own + AddFirmwareDisks] := Default(THwDisk);
    Hw.Disks[Own + AddFirmwareDisks].Name := Name;
    Hw.Disks[Own + AddFirmwareDisks].SizeBytes := Int64(PQWord(At)^) * 512;
    Hw.Disks[Own + AddFirmwareDisks].Removable := PLongWord(At + 8)^ <> 0;
    Inc(AddFirmwareDisks);
  end;
end;

{ Відеокарти за PCI (лише читання конфігурації). }
procedure AddDisplayCards(var Hw: THwSnapshot);
var
  Bus, Dev, Func: LongInt;
  Id: LongWord;
begin
  for Bus := 0 to 7 do
    for Dev := 0 to 31 do
      for Func := 0 to 7 do
      begin
        Id := WsmPciPortRead32(Bus, Dev, Func, 0);
        if ((Id and $FFFF) = $FFFF) or ((WsmPciPortRead32(Bus, Dev, Func, 8) shr 24) <> 3) then
          Continue;
        SetLength(Hw.NotAssessed, Length(Hw.NotAssessed) + 1);
        Hw.NotAssessed[High(Hw.NotAssessed)] := 'відеокарта ' +
          LowerCase(HexStr(Id and $FFFF, 4) + ':' + HexStr(Id shr 16, 4));
      end;
end;

procedure KernelHardware(var Hw: THwSnapshot);
var
  Cpu: TWsmCpuInfo;
  I, N: LongInt;
  Name: string;
  Sectors: QWord;
begin
  Hw := Default(THwSnapshot);
  Hw.Report := hrsFresh;
  Hw.ReportId := 'ядро';
  Hw.SchemaVersion := '1';
  Hw.ReportSource := 'ядро Вишні';
  Hw.Firmware := 'uefi';
  Hw.MemoryMiB := HwMemoryMiB;
  WsmCpuDetect(Cpu);
  { Байти напряму: склеювання по літері тягне перетворення кодувань, якого в ядрі нема. }
  SetLength(Hw.CpuModel, 12);
  for I := 0 to 11 do
    Hw.CpuModel[I + 1] := AnsiChar(Cpu.Vendor[I]);
  N := 0;
  for I := 0 to OsDiskCount - 1 do
    if OsDiskInfo(I, Name, Sectors) then
    begin
      SetLength(Hw.Disks, N + 1);
      Hw.Disks[N] := Default(THwDisk);
      Hw.Disks[N].Name := Name;
      Hw.Disks[N].SizeBytes := Int64(Sectors) * 512;
      Inc(N);
    end;
  AddFirmwareDisks(Hw);
  AddDisplayCards(Hw);
  Hw.SelectedDiskIndex := -1;
end;

{ Для приймальні: скільки дисків назвала прошивка. }
procedure ReportFirmwareDisks;
var
  Hw: THwSnapshot;
  N, I: LongInt;
begin
  Hw := Default(THwSnapshot);
  N := AddFirmwareDisks(Hw);
  Say('WSM-INSTALL firmware-disks=');
  SayDec(N);
  Say(#10);
  for I := 0 to N - 1 do
  begin
    Say('WSM-INSTALL disk=');
    Say(PAnsiChar(AnsiString(Hw.Disks[I].Name)));
    Say(' bytes=');
    SayDec(Hw.Disks[I].SizeBytes);
    Say(#10);
  end;
end;

{ Перевірка при запуску: ці виклики раніше валили ядро порожнім вказівником. }
procedure CheckStrings;
var
  S: AnsiString;
  Ok: Boolean;
begin
  Say('WSM-RTL strings=');
  S := Format('%s %d', ['Вишня', 7]);
  Ok := (S = 'Вишня 7') and (AnsiUpperCase('abc') = 'ABC') and
    (AnsiLowerCase('ABC') = 'abc') and (AnsiCompareStr('a', 'b') < 0) and
    (AnsiCompareText('Ab', 'aB') = 0) and (CompareText('x', 'X') = 0);
  if Ok then
    Say('ok'#10)
  else
    Say('fail'#10);
end;

function WsmDesktopInit(BootInfo: Pointer): LongInt;
var
  Memory: TWsmMemSummary;
  FB: TWsmFramebufferInfo;
  Diagnostic: QWord;
  White: TWsmGopColor;
  I: LongInt;
begin
  WsmDesktopInit := 1;
  if WsmBootInfoReadFramebuffer(BootInfo, FB, Diagnostic) <> WSM_BOOTINFO_STATUS_OK then
    Exit;
  Say('WSM-K0 GOP width=');
  SayDec(FB.Width);
  Say(' height=');
  SayDec(FB.Height);
  Say(#10);
  if (FB.Width < CanvasWidths[0]) or (FB.Height < CanvasHeights[0]) then
  begin
    WsmDesktopInit := 4;
    Exit;
  end;
  if (FB.Width = 1920) and (FB.Height = 1080) then
    Say('WSM-K0 GOP full_hd=pass'#10);
  WsmDesktopInit := 2;
  if WsmGopSurfaceInit(Surface, FB.Buffer, FB.ByteLength, FB.Width, FB.Height,
    FB.Stride, FB.BytesPerPixel, FB.PixelFormat) <> WSM_GOP_STATUS_OK then
    Exit;
  WsmDesktopInit := 3;
  if (Surface.Width < QWord(CanvasWidths[0])) or
     (Surface.Height < QWord(CanvasHeights[0])) then
    Exit;
  WsmGopSurfaceSetClipWhole(Surface);
  { Fatal-шлях має куди малювати екран аварії навіть тоді, коли стіл уже не
    може нічого намалювати. Прив'язуємо живу поверхню один раз. }
  WsmCrashScreenBind(Surface);
  { Стіл готовий — від цієї миті сторожовий таймер має що охороняти. }
  WsmKernelWatchdogArm(WsmWatchdogTimeoutTicks);
  Say('WSM-WATCHDOG armed timeout=');
  SayDec(WsmWatchdogTimeoutTicks);
  Say(#10);
  ScreenCfgDefault(ScreenCfg);
  if ScreenFitScale(ScreenCfg.Canvas, LongInt(Surface.Width),
    LongInt(Surface.Height)) < 1 then
  begin
    for I := CanvasCount - 1 downto 0 do
      if ScreenFitScale(I, LongInt(Surface.Width),
        LongInt(Surface.Height)) > 0 then
      begin
        ScreenCfg.Canvas := I;
        Break;
      end;
  end;
  Scale := ScreenEffectiveScale(ScreenCfg, LongInt(Surface.Width),
    LongInt(Surface.Height));
  if Scale < 1 then
    Exit;
  if Scale > 4 then
    Scale := 4;
  OriginX := (LongInt(Surface.Width) -
    CanvasWidths[ScreenCfg.Canvas] * Scale) div 2;
  OriginY := (LongInt(Surface.Height) -
    CanvasHeights[ScreenCfg.Canvas] * Scale) div 2;
  ScreenConfirmActive := False;
  ScreenConfirmDeadline := 0;
  ScreenConfirmLeft := 0;
  InstallerAppSetHardwareSource(@KernelHardware);
  FirmwareDisks := PByte(BootInfo) + $200;
  ReportFirmwareDisks;
  if WsmMemMapFromBootInfo(PByte(BootInfo), Memory) then
    HwMemoryMiB := Memory.UsableBytes shr 20;
  CheckStrings;
  EditorRegister;          { першим: Ctrl+N належить редактору, а не прикладу-лічильнику }
  White.Red := 255;
  White.Green := 255;
  White.Blue := 255;
  WsmGopSurfaceFillRect(Surface, 0, 0, LongInt(Surface.Width), LongInt(Surface.Height), White);
  ClockZoneSettable := True;
  FtSetClock(@KernelClockUs);   { до створення стола: "Працює" рахується від запуску }
  BuildBootDesktop(Wm, Frame, ClockNowString);
  Wm.DisplayScale := Scale;
  WmResize(Wm, CanvasWidths[ScreenCfg.Canvas],
    CanvasHeights[ScreenCfg.Canvas]);
  FrameInitScaled(Frame, CanvasWidths[ScreenCfg.Canvas],
    CanvasHeights[ScreenCfg.Canvas], Scale);
  WmPaintAll(Wm, Frame);
  RegInit(Reg);
  RegisterStandard(Reg);
  FillChar(Clicks, SizeOf(Clicks), 0);
  Blit(MakeRect(0, 0, FrameW(Frame), FrameH(Frame)));
  WsmDesktopInit := 0;
end;

procedure SayWindow(What: PAnsiChar; Id, X, Y: LongInt);
begin
  Say('WSM-WM ');
  Say(What);
  Say(' id=');
  SayDec(Id);
  Say(' x=');
  SayDec(X);
  Say(' y=');
  SayDec(Y);
  Say(#10);
end;

procedure WsmDesktopEvent(const Event: TWsmInputEvent);
var
  EditApp, EditCmd: LongInt;
  E: TEvent;
  Damage: TRegion;
  I, Count, Id, X, Y, Menu, ScreenResult: LongInt;
  StarWasOpen, WhiskerOpened, WhiskerAction: Boolean;
begin
  { Навмисне зависання для приймання: Ctrl+Alt+Shift+W заморожує цикл ядра
    з увімкненими перериваннями, тож таймер мусить перезапустити машину.
    Комбінація не перетинається зі сценаріями приймання й не є дією стола. }
  { Розкладка PS/2 віддає літеру в нижньому регістрі навіть із Shift,
    тому приймаємо обидва варіанти. }
  if (Event.Kind = WSM_EV_KEY) and
     ((Event.Key = Ord('w')) or (Event.Key = Ord('W'))) and
     ((Event.Mods and (WSM_MOD_CTRL or WSM_MOD_ALT or WSM_MOD_SHIFT)) =
      (WSM_MOD_CTRL or WSM_MOD_ALT or WSM_MOD_SHIFT)) then
  begin
    Say('WSM-WATCHDOG hang injected'#10);
    HangInjected := True;
    while HangInjected do
      Inc(HangSpins);
  end;

  { TWsmInputEvent і TEvent мають однакові поля й однакові коди. }
  E.Kind := Event.Kind;
  E.X := Event.X;
  E.Y := Event.Y;
  E.Key := Event.Key;
  E.Mods := Event.Mods;
  if (E.Kind = evMouseDown) and
     ClickIsDouble(Clicks, E.X, E.Y, Int64(WsmKernelIrqTicksRead)) then
    E.Kind := evMouseDouble;

  { Перша дія на згаслому екрані лише будить: вона нічого не натискає. }
  if IdleEvent(Idle, E.Kind, Int64(WsmKernelIrqTicksRead) * 1000) then
  begin
    WsmPointerHidden := False;
    WmPaintAll(Wm, Frame);
    Blit(MakeRect(0, 0, Wm.ScreenW, Wm.ScreenH));
    Exit;
  end;
  WsmPointerHidden := Idle.PointerHidden;

  if Wm.Count > 0 then
  begin
    Id := Wm.Win[Wm.Count - 1].Id;
    X := Wm.Win[Wm.Count - 1].X;
    Y := Wm.Win[Wm.Count - 1].Y;
  end
  else
  begin
    Id := 0;
    X := 0;
    Y := 0;
  end;
  Count := Wm.Count;
  Menu := Wm.MenuSel;
  StarWasOpen := Wm.StarOpen;
  WhiskerOpened := False;
  WhiskerAction := False;
  RgnClear(Damage);
  WsmKernelInputHideCursor;
  CoreHandle(Wm, Reg, E, Damage);
  { Докази фіксуємо як умови переходу моделі, але друкуємо лише після Blit:
    QEMU acceptance бачить маркер після фактичного малювання нового стану на GOP. }
  WhiskerOpened := (E.Kind = evMouseMenu) and (not StarWasOpen) and Wm.StarOpen;
  WhiskerAction := StarWasOpen and (E.Kind = evMouseUp) and
    (not Wm.StarOpen) and (Wm.FmId <> 0);

  { Виходити з ядра нікуди: стіл і є система. Перетворення «Вийти» на
    вимкнення належить смузі стола (#3072), а не мосту ядра: інакше
    приймання ISO, яке ходить меню «Файл», гасить машину посеред сценарію. }
  Wm.QuitRequested := False;

  { Ті самі дії налаштувань, що й у host оболонці: змінюємо живий стан ядра. }
  if Wm.KeyApply then
  begin
    Wm.KeyApply := False;
    if RepApply(Wm.KeyDelaySel, Wm.KeyRateSel) then
    begin
      WsmKernelInputRepeatRestart;
      Say('WSM-K1 SETTINGS KEYBOARD=APPLIED'#10);
    end;
  end;

  if Wm.MouseApply then
  begin
    Wm.MouseApply := False;
    if MouseApply(Wm.MouseDblSel, Wm.MousePtrSel) then
    begin
      WsmKernelInputSetMouseScale(PtrNumTab[PtrSel], PtrDenTab[PtrSel]);
      PtrCaptured := Wm.MouseModeSel;
      WsmKernelInputSetCaptured(PtrCaptured = 1);
      FillChar(Clicks, SizeOf(Clicks), 0);
      Say('WSM-K1 SETTINGS MOUSE=APPLIED'#10);
    end;
  end;

  if Wm.ClockApply then
  begin
    Wm.ClockApply := False;
    if ClockApply(Wm.ClockSel) and ClockZoneApply(Wm.ClockZoneSel) then
    begin
      ApplyZone;
      WmClockRefresh(Wm, Damage);
      Wm.ClockText := '';
      Say('WSM-K1 SETTINGS CLOCK=APPLIED'#10);
    end;
  end;

  if Wm.DeskApply then
  begin
    Wm.DeskApply := False;
    if BgApply(Wm.DeskBgSel, Wm.DeskViewSel = 1) then
    begin
      IconStyleApply(Wm.DeskIconSel);
      Wm.BgMode := BgMode;
      Wm.BgNegative := BgNegative;
      RgnAddRect(Damage, MakeRect(0, 0, Wm.ScreenW, Wm.ScreenH));
      Say('WSM-K1 SETTINGS DESKTOP=APPLIED'#10);
    end;
  end;

  if Wm.IconsDirty then
  begin
    Wm.IconsDirty := False;
    WmIconsStore(Wm);
  end;

  if Wm.ScreenApply then
  begin
    Wm.ScreenApply := False;
    ScreenBefore := ScreenCfg;
    ScreenCfg.Canvas := Wm.ScreenCanvas;
    ScreenCfg.ScaleSel := Wm.ScreenScale;
    if RelayoutDesktop then
    begin
      ScreenConfirmActive := True;
      ScreenConfirmDeadline := Int64(WsmKernelIrqTicksRead) +
        ScreenConfirmSeconds * 1000;
      ScreenConfirmLeft := ScreenConfirmSeconds;
      RgnClear(Damage);
      WmScreenConfirmOpen(Wm, ScreenConfirmSeconds, Damage);
    end
    else
    begin
      ScreenCfg := ScreenBefore;
      RelayoutDesktop;
      RgnClear(Damage);
    end;
  end;

  if ScreenConfirmActive then
  begin
    ScreenResult := WmScreenConfirmTake(Wm, Damage);
    if ScreenResult = 1 then
      ScreenConfirmActive := False
    else if (ScreenResult = 2) or
      (Int64(WsmKernelIrqTicksRead) >= ScreenConfirmDeadline) then
    begin
      WmScreenConfirmClose(Wm, Damage);
      ScreenConfirmActive := False;
      ScreenCfg := ScreenBefore;
      RelayoutDesktop;
      RgnClear(Damage);
    end;
  end;

  { Меню й клавіші редактора стають командами в черзі; тут їх ніхто інший не забирає. }
  while (Wm.AppCmdN > 0) and (Wm.AppCmdApp[0] = AppEditor) do
  begin
    if not WmTakeAppCmd(Wm, EditApp, EditCmd) then
      Break;
    if not AppDispatchCommand(Wm, EditApp, EditCmd, Damage) and
       AppCommandDispatch(EditApp, EditCmd) then
      EditorCommand(Wm, EditCmd, Damage);
  end;
  EditorPump(Wm, Damage);     { відкрити чи зберегти, якщо редактор просить }

  if Damage.Count > 0 then
  begin
    WsmKernelInputHideCursor;
    WmPaint(Wm, Frame, Damage);
    for I := 0 to Damage.Count - 1 do
      Blit(Damage.Items[I]);
  end;

  { Зберігаємо після завершеної дії, а не на кожному русі миші. }
  if (E.Kind = evMouseUp) or (E.Kind = evKey) then
    SaveSettingsIfChanged;

  { OPEN - right-click відкрив вуса; ACTION - вибрана дія встановила Wm.FmId,
    тобто саме діалог підтвердження Командера, і він уже намальований на GOP. }
  if WhiskerOpened then
    Say('WSM-WM WHISKER OPEN'#10);
  if WhiskerAction then
    Say('WSM-WM WHISKER ACTION=PASS'#10);

  { Звіт після малювання: позначка в журналі означає, що кадр уже на екрані. }
  if Wm.MenuSel <> Menu then
  begin
    { SayDec беззнаковий, тому ~меню немає~ називаємо словом. }
    if Wm.MenuSel < 0 then
      Say('WSM-WM MENU closed'#10)
    else
    begin
      Say('WSM-WM MENU sel=');
      SayDec(Wm.MenuSel);
      Say(#10);
    end;
  end;
  if Wm.Count < Count then
    SayWindow('CLOSED', Id, X, Y)
  else if Wm.Count > 0 then
  begin
    if Wm.Count > Count then
      SayWindow('OPENED', Wm.Win[Wm.Count - 1].Id, Wm.Win[Wm.Count - 1].X, Wm.Win[Wm.Count - 1].Y)
    else if Wm.Win[Wm.Count - 1].Id <> Id then
      SayWindow('FOCUSED', Wm.Win[Wm.Count - 1].Id, Wm.Win[Wm.Count - 1].X, Wm.Win[Wm.Count - 1].Y)
    else if (Wm.Win[Wm.Count - 1].X <> X) or (Wm.Win[Wm.Count - 1].Y <> Y) then
      SayWindow('MOVED', Id, Wm.Win[Wm.Count - 1].X, Wm.Win[Wm.Count - 1].Y);
  end;
end;

procedure WsmDesktopShowSystem;
var
  Damage: TRegion;
  I: LongInt;
begin
  RgnClear(Damage);
  WmSystemOpen(Wm, Damage);
  if Damage.Count > 0 then
  begin
    WsmKernelInputHideCursor;
    WmPaint(Wm, Frame, Damage);
    for I := 0 to Damage.Count - 1 do
      Blit(Damage.Items[I]);
  end;
end;

procedure WsmDesktopTick;
var
  Now: string;
  Damage: TRegion;
  I, Left: LongInt;
  Ticks: Int64;
begin
  { Цикл ядра живий — оновлюємо позначку сторожового таймера. }
  WsmKernelWatchdogKick;
  RgnClear(Damage);
  Ticks := Int64(WsmKernelIrqTicksRead);
  if ScreenConfirmActive then
  begin
    Left := ScreenRevertSeconds(Ticks, ScreenConfirmDeadline);
    if Left = 0 then
    begin
      WmScreenConfirmClose(Wm, Damage);
      ScreenConfirmActive := False;
      ScreenCfg := ScreenBefore;
      RelayoutDesktop;
      RgnClear(Damage);
    end
    else if Left <> ScreenConfirmLeft then
    begin
      ScreenConfirmLeft := Left;
      WmScreenConfirmTick(Wm, Left, Damage);
    end;
  end;

  if not ScreenConfirmActive and IdleTick(Idle, Ticks * 1000) then
  begin
    WsmPointerHidden := True;
    WsmKernelInputHideCursor;
    FillRect(Frame, 0, 0, Wm.ScreenW, Wm.ScreenH, PatBlack);
    Blit(MakeRect(0, 0, Wm.ScreenW, Wm.ScreenH));
    Say('WSM-K1 SCREEN=IDLE'#10);
  end;
  if Idle.Blank then
    Exit;

  Now := ClockNowString;
  if Now <> string(Wm.ClockText) then
  begin
    Wm.ClockText := Now;
    WmLayoutDamage(Wm, Damage);
  end;
  if Damage.Count = 0 then
    Exit;
  WsmKernelInputHideCursor;
  WmPaint(Wm, Frame, Damage);
  for I := 0 to Damage.Count - 1 do
    Blit(Damage.Items[I]);
  WsmKernelInputDrawCursor;
end;

end.
