{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вузький шар над системою (K3, #1326).

  Модулі ui/src звикли до SysUtils і Classes. У вільному середовищі їх
  немає, тому все, що справді потрібне, зібрано тут під іменами з
  префіксом Os. Префікс не косметика: коли в тому самому `uses`
  стоять і SysUtils, і vy_os, голе ім'я вибирає SysUtils - і шар
  непомітно перестає бути шаром.

  Обсяг узято не з голови, а з інвентаря docs/K3-DEPENDENCIES.md: поза
  System в ui/src лишається 16 імен, і 60% з них це OsIntToStr та
  OsTrim. Тут саме вони, а не "все, що може знадобитись".

  Дві реалізації, одна API:
    vy_os_host.pas    - Linux, тести, звичайна збірка;
    vy_os_kernel.pas  - ядро (K0-K2), без SysUtils.

  Вибір - дефініцією WSM_KERNEL, а не втіканням у модулі-споживачі.
}

unit vy_os;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_os_types;

type
  TOsStringArray = array of string;

  { Замінник TStringList для тих файлів, що вживають його як
    ВПОРЯДКОВАНУ МНОЖИНУ: Sorted + Duplicates (інвентар
    docs/K3-DEPENDENCIES.md). Тому це не список, а множина: Add не
    додає повторів і тримає порядок, а IndexOf іде бінарним пошуком.

    Чому не масив рядків: IndexOf на масиві був би лінійним на кожен
    додаток, а Add у циклі дав би квадрат. }
  { Множина рядків без класів: запис і звичайні процедури.

    Чому не клас: усе, що потрапляє в образ системи, мусить бути
    зрозуміле однопрохідному компілятору (ADR 0043). Клас тягне
    VMT і відкладену генерацію; запис із процедурами - ні.

    Поведінка та сама: порядок збережено, пошук двійковий,
    Add повертає індекс або -1, якщо рядок уже є. }
  TOsStringSet = record
    Items: array of string;
    Count: LongInt;
  end;

procedure OsSetInit(var S: TOsStringSet);
function OsSetAdd(var S: TOsStringSet; const V: string): LongInt;
function OsSetIndexOf(const S: TOsStringSet; const V: string): LongInt;
function OsSetGet(const S: TOsStringSet; Index: LongInt): string;
procedure OsSetClear(var S: TOsStringSet);
function OsSetText(const S: TOsStringSet): string;

type
  { Замінник TFileStream. Інвентар показав увесь ужиток: Create з
    fmOpenRead, потім .Size і .Read - тобто читання файла цілком.
    Тому тут не потік із позицією й пошуком, а "відкрити й прочитати":
    рівно те, що потрібно, і нічого понад.

    У ядрі цього не буде до K5 (#1328): там файли це блоки й власна
    файлова система, а не шлях у дереві. }
  { Читання файла без класу: запис і звичайні процедури.
    Те саме, що й TOsStringSet: усе, що йде в образ, мусить бути
    зрозуміле однопрохідному компілятору (ADR 0043). }
  TOsFile = record
    Handle: File;
    IsOpen: Boolean;
    Size: Int64;
  end;



{ --- група 1: чисті перетворення, обидві реалізації ідентичні --- }

{ Обнуляє запис. Обов'язково перед першим ужитком.

  Пастка переходу клас->запис: екземпляр класу створюється
  обнуленим, а локальна змінна-запис містить сміття. Якщо там
  випадково "відкрито", Close полізе закривати файл, якого не
  відкривали, і дістане EInOutError. }
procedure OsFileInit(var F: TOsFile);
function OsFileOpen(var F: TOsFile; const Path: string): TOsResult;
function OsFileReadAll(var F: TOsFile; var Data: string): TOsResult;
function OsFileReadUpTo(var F: TOsFile; Max: Int64; var Data: string): TOsResult;
procedure OsFileClose(var F: TOsFile);

function OsIntToStr(Value: LongInt): string;
function OsIntToStr64(Value: Int64): string;
function OsTrim(const S: string): string;
function OsTrimLeft(const S: string): string;
function OsTrimRight(const S: string): string;
function OsLowerCase(const S: string): string;
function OsUpperCase(const S: string): string;

{ Підтримує лише %s і %d: на місце специфікатора стає відповідний
  аргумент - готовий рядок (число виклик переказує через OsIntToStr).
  На іншому специфікаторі лишає його як є, щоб помилка була видима у
  виводі, а не ковталась.

  Чому не FPC `array of const`: він тягне TVarRec, якого Кісточка не
  знає; формат лише підставляє текст, тож вистачає масиву рядків. }
function OsFormat(const Fmt: string; const Args: array of string): string;

{ Розбір цілого з поверненням запасу, коли не вийшло. Потрібен там, де
  раніше стояв StrToIntDef: виклик має право не знати, чи рядок число,
  і не повинен через це кидати. }
function OsStrToIntDef(const S: string; Def: LongInt): LongInt;

{ Шістнадцяткове подання з мінімальною кількістю цифр. Потрібне там, де
  раніше стояв CreateFmt з %.4X: повідомлення про помилку не має
  залежати від форматера, якого в ядрі немає. }
function OsIntToHex(Value: LongInt; Digits: LongInt): string;

{ Розбиває текст на рядки за #10, знімаючи #13.

  Це НЕ TOsStringSet і не замінник TStringList "взагалі": тут потрібен
  саме порядок і повтори. На цьому вже можна було б спіткнутися -
  vy_settings.SettingsParse читає файл налаштувань рядок за рядком, і
  множина пересортувала б їх та викинула б повторні ключі. }
function OsSplitLines(const Text: string): TOsStringArray;

{ Текстовий опис коду - щоб замінити E.Message там, де раніше ловили
  виняток. У ядрі винятків немає, тож повідомлення мусить приходити з
  коду, а не з об'єкта винятку. }
function OsResultText(R: TOsResult): string;

{ --- група 2: час --- }

{ Мілісекунди від запуску. У ядрі - з PIT/TSC (K1, #1324).
  До того ядрова реалізація повертає 0 і ставить osNotSupported. }
{ Джерело часу: хост бере системний, ядро - те, що підставили.
  Якщо джерела немає, повертає False і нулі - це не помилка, а "годинника
  ще не завели". }
procedure OsSetClockHook(H: TOsClockHook);
function OsClockNow(var Y, Mo, D, H, Mi, S: LongInt): Boolean;

{ Рядок номер Index (0..OsStorageLines - 1) про диски для сторінки "Система". Без хука або коли хук
  мовчить про цей номер, повертає False. }
const
  OsStorageLines = 4;

procedure OsSetStorageHook(H: TOsStorageHook);
function OsStorageLine(Index: LongInt; var Line: string): Boolean;

{ Те саме про прошивку машини (Intel ME). }
const
  OsFirmwareLines = 6;   { чотири рядки ME, мікрокод і VMX }

procedure OsSetFirmwareHook(H: TOsStorageHook);
function OsFirmwareLine(Index: LongInt; var Line: string): Boolean;

{ Перелік заліза для вікна "Залізо": рядки з нуля, False за кінцем. Дає ядро. }
procedure OsSetHardwareHook(H: TOsStorageHook);
function OsHardwareLine(Index: LongInt; var Line: string): Boolean;

{ Живлення: "Вимкнути" і "Перезавантажити". Можливість і виконавець
  приходять із ядра: у хост-режимі хука немає, і обидві дії лишаються
  видимими, але недоступними з причиною. }
type
  TOsPowerAction = (osPowerShutdown, osPowerReboot);

  TOsPowerCapability = record
    CanShutdown: Boolean;
    CanReboot: Boolean;
  end;

  TOsPowerExecuteHook = function(Action: TOsPowerAction;
    var Message: string): Boolean;

procedure OsSetPowerHooks(const Capability: TOsPowerCapability;
  Execute: TOsPowerExecuteHook);
function OsPowerCapability: TOsPowerCapability;
function OsPowerExecute(Action: TOsPowerAction; var Message: string): Boolean;

{ Диски для вікна "Диски". Лише читання. Без хуків (хост, фізична машина в режимі огляду) дисків нема,
  а OsDiskRead повертає OsDiskOff, а не вигадує дані. }
const
  OsDiskMax = 8;
  OsDiskOk = 0;
  OsDiskNone = 1;     { такого диска нема }
  OsDiskRange = 2;    { сектор за межами диска }
  OsDiskFail = 3;     { драйвер не зміг прочитати }
  OsDiskOff = 4;      { читання дисків недоступне в цій збірці чи режимі }

procedure OsSetDiskHooks(Info: TOsDiskInfoHook; Read: TOsDiskReadHook);
function OsDiskInfo(Index: LongInt; var Name: string; var Sectors: QWord): Boolean;
function OsDiskRead(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;
function OsDiskCount: LongInt;

function OsTicks: Int64;
function OsTicksResult: TOsResult;


{ --- група 3: ресурси --- }

function OsFileExists(const Path: string): TOsResult;
function OsDirExists(const Path: string): TOsResult;
function OsDeleteFile(const Path: string): TOsResult;
function OsRenameFile(const Src, Dst: string): TOsResult;
function OsForceDirs(const Path: string): TOsResult;

{ Тека частини шляху. Порожній результат означає "у поточній теці" -
  так само, як ExtractFileDir у SysUtils. }
function OsExtractFileDir(const Path: string): string;

function OsExtractFileName(const Path: string): string;

{ Значення змінної оточення; порожній рядок, якщо її немає. У ядрі
  оточення немає - повертає порожньо, і це не помилка. }
function OsGetEnv(const Name: string): string;

{ Додає '/' у кінець, якщо його там немає. Порожній шлях лишається
  порожнім: додавати роздільник до нічого означало б зробити "корінь"
  з того, що коренем не є. }
function OsIncludeTrailingPathDelimiter(const Path: string): string;

{ --- обхід теки --- }

{ Аналог FindFirst/FindNext/FindClose. Повертає osOk, поки є що
  показати, і osNotFound, коли записи скінчились - тобто кінець це не
  помилка, і плутати їх не можна. }
function OsFindFirst(const Pattern: string; Attr: LongInt;
  var Rec: TOsSearchRec): TOsResult;
function OsFindNext(var Rec: TOsSearchRec): TOsResult;
procedure OsFindClose(var Rec: TOsSearchRec);

{ Чи шар зібрано в ядровій конфігурації. Потрібно тестам, щоб вони
  могли пропустити те, чого в цій конфігурації немає, і сказати про це
  вголос, а не вдавати, що перевірили. }
function OsIsKernel: Boolean;

implementation

{$IFDEF WSM_KERNEL}
uses
  vy_os_kernel;
{$ELSE}
uses
  vy_os_host;
{$ENDIF}

{ --- TOsStringSet --- }

{ Двійковий пошук у відсортованому масиві. Повертає True, якщо
  знайдено; Index - або позиція знайденого, або місце вставки. }
function OsSetFind(const S: TOsStringSet; const V: string;
  var Index: LongInt): Boolean;
var
  Lo, Hi, Mid: LongInt;
begin
  Lo := 0;
  Hi := S.Count - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if S.Items[Mid] = V then
    begin
      Index := Mid;
      OsSetFind := True; Exit;
    end;
    if S.Items[Mid] < V then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Index := Lo;
  OsSetFind := False;
end;

procedure OsSetInit(var S: TOsStringSet);
begin
  S.Count := 0;
  SetLength(S.Items, 0);
end;

function OsSetAdd(var S: TOsStringSet; const V: string): LongInt;
var
  At, I: LongInt;
begin
  if OsSetFind(S, V, At) then
    begin OsSetAdd := -1; Exit; end;
  if S.Count >= Length(S.Items) then
    SetLength(S.Items, Length(S.Items) * 2 + 8);
  for I := S.Count downto At + 1 do
    S.Items[I] := S.Items[I - 1];
  S.Items[At] := V;
  Inc(S.Count);
  OsSetAdd := At;
end;

function OsSetIndexOf(const S: TOsStringSet; const V: string): LongInt;
begin
  if not OsSetFind(S, V, OsSetIndexOf) then
    OsSetIndexOf := -1;
end;

function OsSetGet(const S: TOsStringSet; Index: LongInt): string;
begin
  if (Index < 0) or (Index >= S.Count) then
    begin OsSetGet := ''; Exit; end;
  OsSetGet := S.Items[Index];
end;

procedure OsSetClear(var S: TOsStringSet);
begin
  S.Count := 0;
end;

function OsSetText(const S: TOsStringSet): string;
var
  I: LongInt;
begin
  OsSetText := '';
  for I := 0 to S.Count - 1 do
    OsSetText := OsSetText + S.Items[I] + #10;
end;

{ --- TOsFile --- }

procedure OsFileInit(var F: TOsFile);
begin
  F.IsOpen := False;
  F.Size := 0;
end;

function OsFileOpen(var F: TOsFile; const Path: string): TOsResult;
begin
  if F.IsOpen then
    OsFileClose(F);
  F.Size := 0;
  OsFileOpen := ImplFileOpen(F.Handle, Path, F.Size);
  F.IsOpen := OsFileOpen = osOk;
end;

function OsFileReadAll(var F: TOsFile; var Data: string): TOsResult;
begin
  Data := '';
  if not F.IsOpen then
    begin OsFileReadAll := osFailed; Exit; end;
  OsFileReadAll := ImplFileReadAll(F.Handle, F.Size, Data);
end;

function OsFileReadUpTo(var F: TOsFile; Max: Int64; var Data: string): TOsResult;
begin
  Data := '';
  if not F.IsOpen then
    begin OsFileReadUpTo := osFailed; Exit; end;
  if Max < 0 then
    begin OsFileReadUpTo := osFailed; Exit; end;
  OsFileReadUpTo := ImplFileReadUpTo(F.Handle, F.Size, Max, Data);
end;

procedure OsFileClose(var F: TOsFile);
begin
  if F.IsOpen then
    ImplFileClose(F.Handle);
  F.IsOpen := False;
  F.Size := 0;
end;

{ --- вільні функції --- }

function OsIntToStr(Value: LongInt): string;
begin
  OsIntToStr := ImplIntToStr(Value);
end;

function OsIntToStr64(Value: Int64): string;
begin
  OsIntToStr64 := ImplIntToStr64(Value);
end;

function OsTrim(const S: string): string;
begin
  OsTrim := ImplTrim(S);
end;

function OsTrimLeft(const S: string): string;
begin
  OsTrimLeft := ImplTrimLeft(S);
end;

function OsTrimRight(const S: string): string;
begin
  OsTrimRight := ImplTrimRight(S);
end;

function OsLowerCase(const S: string): string;
begin
  OsLowerCase := ImplLowerCase(S);
end;

function OsUpperCase(const S: string): string;
begin
  OsUpperCase := ImplUpperCase(S);
end;

function OsFormat(const Fmt: string; const Args: array of string): string;
begin
  OsFormat := ImplFormat(Fmt, Args);
end;

function OsStrToIntDef(const S: string; Def: LongInt): LongInt;
begin
  OsStrToIntDef := ImplStrToIntDef(S, Def);
end;

function OsIntToHex(Value: LongInt; Digits: LongInt): string;
begin
  OsIntToHex := ImplIntToHex(Value, Digits);
end;

function OsSplitLines(const Text: string): TOsStringArray;
var
  I, N: LongInt;
  Cur: string;
begin
  OsSplitLines := nil;
  N := 0;
  Cur := '';
  for I := 1 to Length(Text) do
  begin
    if Text[I] = #10 then
    begin
      if N >= Length(OsSplitLines) then
        SetLength(OsSplitLines, Length(OsSplitLines) * 2 + 8);
      OsSplitLines[N] := Cur;
      Inc(N);
      Cur := '';
    end
    else if Text[I] <> #13 then
      Cur := Cur + Text[I];
  end;
  { Останній рядок без #10 теж рядок, але порожній хвіст після
    останнього #10 рядком не є - інакше файл "a#10" давав би два рядки. }
  if Cur <> '' then
  begin
    if N >= Length(OsSplitLines) then
      SetLength(OsSplitLines, Length(OsSplitLines) * 2 + 8);
    OsSplitLines[N] := Cur;
    Inc(N);
  end;
  SetLength(OsSplitLines, N);
end;

function OsResultText(R: TOsResult): string;
begin
  case R of
    osOk: OsResultText := 'ок';
    osNotFound: OsResultText := 'не знайдено';
    osNotSupported: OsResultText := 'не підтримується в цій конфігурації';
    osFailed: OsResultText := 'не вдалося';
  else
    OsResultText := 'невідомий код ' + ImplIntToStr(Ord(R));
  end;
end;

procedure OsSetClockHook(H: TOsClockHook);
begin
  ImplSetClockHook(H);
end;

function OsClockNow(var Y, Mo, D, H, Mi, S: LongInt): Boolean;
begin
  OsClockNow := ImplClockNow(Y, Mo, D, H, Mi, S);
end;

var
  StorageHook: TOsStorageHook = nil;
  FirmwareHook: TOsStorageHook = nil;

procedure OsSetFirmwareHook(H: TOsStorageHook);
begin
  FirmwareHook := H;
end;

function OsFirmwareLine(Index: LongInt; var Line: string): Boolean;
begin
  Line := '';
  OsFirmwareLine := Assigned(FirmwareHook) and (Index >= 0) and (Index < OsFirmwareLines) and
    FirmwareHook(Index, Line);
  if not OsFirmwareLine then
    Line := '';
end;

procedure OsSetStorageHook(H: TOsStorageHook);
begin
  StorageHook := H;
end;

function OsStorageLine(Index: LongInt; var Line: string): Boolean;
begin
  Line := '';
  OsStorageLine := Assigned(StorageHook) and (Index >= 0) and (Index < OsStorageLines) and
    StorageHook(Index, Line);
  if not OsStorageLine then
    Line := '';
end;

var
  HardwareHook: TOsStorageHook = nil;

procedure OsSetHardwareHook(H: TOsStorageHook);
begin
  HardwareHook := H;
end;

function OsHardwareLine(Index: LongInt; var Line: string): Boolean;
begin
  Line := '';
  OsHardwareLine := Assigned(HardwareHook) and (Index >= 0) and HardwareHook(Index, Line);
  if not OsHardwareLine then
    Line := '';
end;

var
  PowerCapability: TOsPowerCapability;
  PowerExecuteHook: TOsPowerExecuteHook = nil;

procedure OsSetPowerHooks(const Capability: TOsPowerCapability;
  Execute: TOsPowerExecuteHook);
begin
  PowerCapability := Capability;
  PowerExecuteHook := Execute;
end;

function OsPowerCapability: TOsPowerCapability;
begin
  OsPowerCapability := PowerCapability;
end;

function OsPowerExecute(Action: TOsPowerAction; var Message: string): Boolean;
begin
  Message := '';
  if not Assigned(PowerExecuteHook) then
  begin
    Message := 'Ядро не завантажене';
    OsPowerExecute := False;
    Exit;
  end;
  OsPowerExecute := PowerExecuteHook(Action, Message);
end;

var
  DiskInfoHook: TOsDiskInfoHook = nil;
  DiskReadHook: TOsDiskReadHook = nil;

procedure OsSetDiskHooks(Info: TOsDiskInfoHook; Read: TOsDiskReadHook);
begin
  DiskInfoHook := Info;
  DiskReadHook := Read;
end;

function OsDiskInfo(Index: LongInt; var Name: string; var Sectors: QWord): Boolean;
begin
  Name := '';
  Sectors := 0;
  OsDiskInfo := Assigned(DiskInfoHook) and (Index >= 0) and (Index < OsDiskMax) and
    DiskInfoHook(Index, Name, Sectors);
  if not OsDiskInfo then
  begin
    Name := '';
    Sectors := 0;
  end;
end;

function OsDiskCount: LongInt;
var
  N: LongInt;
  Name: string;
  Sectors: QWord;
begin
  N := 0;
  while (N < OsDiskMax) and OsDiskInfo(N, Name, Sectors) do
    Inc(N);
  OsDiskCount := N;
end;

{ Діапазон перевіряє сам шар, а не хук: хук драйвера не мусить бути єдиним захистом. }
function OsDiskRead(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;
var
  Name: string;
  Sectors: QWord;
begin
  FillChar(Data, SizeOf(Data), 0);
  if (not Assigned(DiskInfoHook)) or (not Assigned(DiskReadHook)) then
    begin OsDiskRead := OsDiskOff; Exit; end;
  if not OsDiskInfo(Index, Name, Sectors) then
    begin OsDiskRead := OsDiskNone; Exit; end;
  if Lba >= Sectors then
    begin OsDiskRead := OsDiskRange; Exit; end;
  OsDiskRead := DiskReadHook(Index, Lba, Data);
  if OsDiskRead <> OsDiskOk then
    FillChar(Data, SizeOf(Data), 0);
end;

function OsTicks: Int64;
begin
  OsTicks := ImplTicks;
end;

function OsTicksResult: TOsResult;
begin
  OsTicksResult := ImplTicksResult;
end;

function OsFileExists(const Path: string): TOsResult;
begin
  OsFileExists := ImplFileExists(Path);
end;

function OsDirExists(const Path: string): TOsResult;
begin
  OsDirExists := ImplDirExists(Path);
end;

function OsDeleteFile(const Path: string): TOsResult;
begin
  OsDeleteFile := ImplDeleteFile(Path);
end;

function OsRenameFile(const Src, Dst: string): TOsResult;
begin
  OsRenameFile := ImplRenameFile(Src, Dst);
end;

function OsForceDirs(const Path: string): TOsResult;
begin
  OsForceDirs := ImplForceDirs(Path);
end;

function OsExtractFileDir(const Path: string): string;
begin
  OsExtractFileDir := ImplExtractFileDir(Path);
end;

function OsExtractFileName(const Path: string): string;
begin
  OsExtractFileName := ImplExtractFileName(Path);
end;

function OsGetEnv(const Name: string): string;
begin
  OsGetEnv := ImplGetEnv(Name);
end;

function OsIncludeTrailingPathDelimiter(const Path: string): string;
begin
  OsIncludeTrailingPathDelimiter := ImplIncludeTrailingPathDelimiter(Path);
end;

function OsFindFirst(const Pattern: string; Attr: LongInt;
  var Rec: TOsSearchRec): TOsResult;
begin
  OsFindFirst := ImplFindFirst(Pattern, Attr, Rec);
end;

function OsFindNext(var Rec: TOsSearchRec): TOsResult;
begin
  OsFindNext := ImplFindNext(Rec);
end;

procedure OsFindClose(var Rec: TOsSearchRec);
begin
  ImplFindClose(Rec);
end;

function OsIsKernel: Boolean;
begin
{$IFDEF WSM_KERNEL}
  OsIsKernel := True;
{$ELSE}
  OsIsKernel := False;
{$ENDIF}
end;

end.
