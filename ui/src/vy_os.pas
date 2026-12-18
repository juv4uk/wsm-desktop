{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вузький шар над системою (K3, #1326).

  Модул╕ ui/src звикли до SysUtils ╕ Classes. У в╕льному середовищ╕ ╖х
  нема╓, тому все, що справд╕ потр╕бне, з╕брано тут п╕д ╕менами з
  преф╕ксом Os. Преф╕кс не косметика: коли в тому самому `uses`
  стоять ╕ SysUtils, ╕ vy_os, голе ╕м'я вибира╓ SysUtils - ╕ шар
  непом╕тно переста╓ бути шаром.

  Обсяг узято не з голови, а з ╕нвентаря docs/K3-DEPENDENCIES.md: поза
  System в ui/src лиша╓ться 16 ╕мен, ╕ 60% з них це OsIntToStr та
  OsTrim. Тут саме вони, а не "все, що може знадобитись".

  Дв╕ реал╕зац╕╖, одна API:
    vy_os_host.pas    - Linux, тести, звичайна зб╕рка;
    vy_os_kernel.pas  - ядро (K0-K2), без SysUtils.

  Виб╕р - деф╕н╕ц╕╓ю WSM_KERNEL, а не вт╕канням у модул╕-споживач╕.
}

unit vy_os;

{$mode objfpc}{$H+}{$codepage UTF8}

interface

uses
  vy_os_types;

const
  { М╕н╕мальний наб╕р специф╕катор╕в: в ui/src уживаються лише ц╕ два.
    Ширина й точн╕сть не п╕дтримуються навмисно - ╖х н╕хто не просив,
    а мовчазна п╕дтримка "на всяк випадок" це те, в╕д чого шар ма╓
    захищати. }
  OsFormatMaxArgs = 8;

type
  TOsStringArray = array of string;

  { Зам╕нник TStringList для тих файл╕в, що вживають його як
    ВПОРЯДКОВАНУ МНОЖИНУ: Sorted + Duplicates (╕нвентар
    docs/K3-DEPENDENCIES.md). Тому це не список, а множина: Add не
    дода╓ повтор╕в ╕ трима╓ порядок, а IndexOf ╕де б╕нарним пошуком.

    Чому не масив рядк╕в: IndexOf на масив╕ був би л╕н╕йним на кожен
    додаток, а Add у цикл╕ дав би квадрат. }
  { Множина рядк╕в без клас╕в: запис ╕ звичайн╕ процедури.

    Чому не клас: усе, що потрапля╓ в образ системи, мусить бути
    зрозум╕ле однопрох╕дному комп╕лятору (ADR 0043). Клас тягне
    VMT ╕ в╕дкладену генерац╕ю; запис ╕з процедурами - н╕.

    Повед╕нка та сама: порядок збережено, пошук дв╕йковий,
    Add поверта╓ ╕ндекс або -1, якщо рядок уже ╓. }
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
  { Зам╕нник TFileStream. ╤нвентар показав увесь ужиток: Create з
    fmOpenRead, пот╕м .Size ╕ .Read - тобто читання файла ц╕лком.
    Тому тут не пот╕к ╕з позиц╕╓ю й пошуком, а "в╕дкрити й прочитати":
    р╕вно те, що потр╕бно, ╕ н╕чого понад.

    У ядр╕ цього не буде до K5 (#1328): там файли це блоки й власна
    файлова система, а не шлях у дерев╕. }
  { Читання файла без класу: запис ╕ звичайн╕ процедури.
    Те саме, що й TOsStringSet: усе, що йде в образ, мусить бути
    зрозум╕ле однопрох╕дному комп╕лятору (ADR 0043). }
  TOsFile = record
    Handle: File;
    IsOpen: Boolean;
    Size: Int64;
  end;



{ --- група 1: чист╕ перетворення, обидв╕ реал╕зац╕╖ ╕дентичн╕ --- }

{ Обнуля╓ запис. Обов'язково перед першим ужитком.

  Пастка переходу клас->запис: екземпляр класу створю╓ться
  обнуленим, а локальна зм╕нна-запис м╕стить см╕ття. Якщо там
  випадково "в╕дкрито", Close пол╕зе закривати файл, якого не
  в╕дкривали, ╕ д╕стане EInOutError. }
procedure OsFileInit(var F: TOsFile);
function OsFileOpen(var F: TOsFile; const Path: string): TOsResult;
function OsFileReadAll(var F: TOsFile; out Data: string): TOsResult;
function OsFileReadUpTo(var F: TOsFile; Max: Int64; out Data: string): TOsResult;
procedure OsFileClose(var F: TOsFile);

function OsIntToStr(Value: LongInt): string;
function OsIntToStr64(Value: Int64): string;
function OsTrim(const S: string): string;
function OsTrimLeft(const S: string): string;
function OsTrimRight(const S: string): string;
function OsLowerCase(const S: string): string;
function OsUpperCase(const S: string): string;

{ П╕дтриму╓ лише %d ╕ %s. На ╕ншому специф╕катор╕ лиша╓ його як ╓,
  щоб помилка була видима у вивод╕, а не ковталась. }
function OsFormat(const Fmt: string; const Args: array of const): string;

{ Розб╕р ц╕лого з поверненням запасу, коли не вийшло. Потр╕бен там, де
  ран╕ше стояв StrToIntDef: виклик ма╓ право не знати, чи рядок число,
  ╕ не повинен через це кидати. }
function OsStrToIntDef(const S: string; Def: LongInt): LongInt;

{ Ш╕стнадцяткове подання з м╕н╕мальною к╕льк╕стю цифр. Потр╕бне там, де
  ран╕ше стояв CreateFmt з %.4X: пов╕домлення про помилку не ма╓
  залежати в╕д форматера, якого в ядр╕ нема╓. }
function OsIntToHex(Value: LongInt; Digits: LongInt): string;

{ Розбива╓ текст на рядки за #10, зн╕маючи #13.

  Це НЕ TOsStringSet ╕ не зам╕нник TStringList "взагал╕": тут потр╕бен
  саме порядок ╕ повтори. На цьому вже можна було б сп╕ткнутися -
  vy_settings.SettingsParse чита╓ файл налаштувань рядок за рядком, ╕
  множина пересортувала б ╖х та викинула б повторн╕ ключ╕. }
function OsSplitLines(const Text: string): TOsStringArray;

{ Текстовий опис коду - щоб зам╕нити E.Message там, де ран╕ше ловили
  виняток. У ядр╕ винятк╕в нема╓, тож пов╕домлення мусить приходити з
  коду, а не з об'╓кта винятку. }
function OsResultText(R: TOsResult): string;

{ --- група 2: час --- }

{ М╕л╕секунди в╕д запуску. У ядр╕ - з PIT/TSC (K1, #1324).
  До того ядрова реал╕зац╕я поверта╓ 0 ╕ ставить osNotSupported. }
{ Джерело часу: хост бере системний, ядро - те, що п╕дставили.
  Якщо джерела нема╓, поверта╓ False ╕ нул╕ - це не помилка, а "годинника
  ще не завели". }
procedure OsSetClockHook(H: TOsClockHook);
function OsClockNow(out Y, Mo, D, H, Mi, S: LongInt): Boolean;

{ Рядок номер Index (0..OsStorageLines - 1) про диски для стор╕нки "Система". Без хука або коли хук
  мовчить про цей номер, поверта╓ False. }
const
  OsStorageLines = 4;

procedure OsSetStorageHook(H: TOsStorageHook);
function OsStorageLine(Index: LongInt; out Line: string): Boolean;

{ Диски для в╕кна "Диски". Лише читання. Без хук╕в (хост, ф╕зична машина в режим╕ огляду) диск╕в нема,
  а OsDiskRead поверта╓ OsDiskOff, а не вигаду╓ дан╕. }
const
  OsDiskMax = 8;
  OsDiskOk = 0;
  OsDiskNone = 1;     { такого диска нема }
  OsDiskRange = 2;    { сектор за межами диска }
  OsDiskFail = 3;     { драйвер не зм╕г прочитати }
  OsDiskOff = 4;      { читання диск╕в недоступне в ц╕й зб╕рц╕ чи режим╕ }

procedure OsSetDiskHooks(Info: TOsDiskInfoHook; Read: TOsDiskReadHook);
function OsDiskInfo(Index: LongInt; out Name: string; out Sectors: QWord): Boolean;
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

{ Тека частини шляху. Порожн╕й результат означа╓ "у поточн╕й тец╕" -
  так само, як ExtractFileDir у SysUtils. }
function OsExtractFileDir(const Path: string): string;

function OsExtractFileName(const Path: string): string;

{ Значення зм╕нно╖ оточення; порожн╕й рядок, якщо ╖╖ нема╓. У ядр╕
  оточення нема╓ - поверта╓ порожньо, ╕ це не помилка. }
function OsGetEnv(const Name: string): string;

{ Дода╓ '/' у к╕нець, якщо його там нема╓. Порожн╕й шлях лиша╓ться
  порожн╕м: додавати розд╕льник до н╕чого означало б зробити "кор╕нь"
  з того, що коренем не ╓. }
function OsIncludeTrailingPathDelimiter(const Path: string): string;

{ --- обх╕д теки --- }

{ Аналог FindFirst/FindNext/FindClose. Поверта╓ osOk, поки ╓ що
  показати, ╕ osNotFound, коли записи ск╕нчились - тобто к╕нець це не
  помилка, ╕ плутати ╖х не можна. }
function OsFindFirst(const Pattern: string; Attr: LongInt;
  out Rec: TOsSearchRec): TOsResult;
function OsFindNext(var Rec: TOsSearchRec): TOsResult;
procedure OsFindClose(var Rec: TOsSearchRec);

{ Чи шар з╕брано в ядров╕й конф╕гурац╕╖. Потр╕бно тестам, щоб вони
  могли пропустити те, чого в ц╕й конф╕гурац╕╖ нема╓, ╕ сказати про це
  вголос, а не вдавати, що перев╕рили. }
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

{ Дв╕йковий пошук у в╕дсортованому масив╕. Поверта╓ True, якщо
  знайдено; Index - або позиц╕я знайденого, або м╕сце вставки. }
function OsSetFind(const S: TOsStringSet; const V: string;
  out Index: LongInt): Boolean;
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
      Exit(True);
    end;
    if S.Items[Mid] < V then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Index := Lo;
  Result := False;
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
    Exit(-1);
  if S.Count >= Length(S.Items) then
    SetLength(S.Items, Length(S.Items) * 2 + 8);
  for I := S.Count downto At + 1 do
    S.Items[I] := S.Items[I - 1];
  S.Items[At] := V;
  Inc(S.Count);
  Result := At;
end;

function OsSetIndexOf(const S: TOsStringSet; const V: string): LongInt;
begin
  if not OsSetFind(S, V, Result) then
    Result := -1;
end;

function OsSetGet(const S: TOsStringSet; Index: LongInt): string;
begin
  if (Index < 0) or (Index >= S.Count) then
    Exit('');
  Result := S.Items[Index];
end;

procedure OsSetClear(var S: TOsStringSet);
begin
  S.Count := 0;
end;

function OsSetText(const S: TOsStringSet): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to S.Count - 1 do
    Result := Result + S.Items[I] + #10;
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
  Result := ImplFileOpen(F.Handle, Path, F.Size);
  F.IsOpen := Result = osOk;
end;

function OsFileReadAll(var F: TOsFile; out Data: string): TOsResult;
begin
  Data := '';
  if not F.IsOpen then
    Exit(osFailed);
  Result := ImplFileReadAll(F.Handle, F.Size, Data);
end;

function OsFileReadUpTo(var F: TOsFile; Max: Int64; out Data: string): TOsResult;
begin
  Data := '';
  if not F.IsOpen then
    Exit(osFailed);
  if Max < 0 then
    Exit(osFailed);
  Result := ImplFileReadUpTo(F.Handle, F.Size, Max, Data);
end;

procedure OsFileClose(var F: TOsFile);
begin
  if F.IsOpen then
    ImplFileClose(F.Handle);
  F.IsOpen := False;
  F.Size := 0;
end;

{ --- в╕льн╕ функц╕╖ --- }

function OsIntToStr(Value: LongInt): string;
begin
  Result := ImplIntToStr(Value);
end;

function OsIntToStr64(Value: Int64): string;
begin
  Result := ImplIntToStr64(Value);
end;

function OsTrim(const S: string): string;
begin
  Result := ImplTrim(S);
end;

function OsTrimLeft(const S: string): string;
begin
  Result := ImplTrimLeft(S);
end;

function OsTrimRight(const S: string): string;
begin
  Result := ImplTrimRight(S);
end;

function OsLowerCase(const S: string): string;
begin
  Result := ImplLowerCase(S);
end;

function OsUpperCase(const S: string): string;
begin
  Result := ImplUpperCase(S);
end;

function OsFormat(const Fmt: string; const Args: array of const): string;
begin
  Result := ImplFormat(Fmt, Args);
end;

function OsStrToIntDef(const S: string; Def: LongInt): LongInt;
begin
  Result := ImplStrToIntDef(S, Def);
end;

function OsIntToHex(Value: LongInt; Digits: LongInt): string;
begin
  Result := ImplIntToHex(Value, Digits);
end;

function OsSplitLines(const Text: string): TOsStringArray;
var
  I, N: LongInt;
  Cur: string;
begin
  Result := nil;
  N := 0;
  Cur := '';
  for I := 1 to Length(Text) do
  begin
    if Text[I] = #10 then
    begin
      if N >= Length(Result) then
        SetLength(Result, Length(Result) * 2 + 8);
      Result[N] := Cur;
      Inc(N);
      Cur := '';
    end
    else if Text[I] <> #13 then
      Cur := Cur + Text[I];
  end;
  { Останн╕й рядок без #10 теж рядок, але порожн╕й хв╕ст п╕сля
    останнього #10 рядком не ╓ - ╕накше файл "a#10" давав би два рядки. }
  if Cur <> '' then
  begin
    if N >= Length(Result) then
      SetLength(Result, Length(Result) * 2 + 8);
    Result[N] := Cur;
    Inc(N);
  end;
  SetLength(Result, N);
end;

function OsResultText(R: TOsResult): string;
begin
  case R of
    osOk: Result := #$CF#$CB'';
    osNotFound: Result := #$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF'';
    osNotSupported: Result := #$CE#$C5' '#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$C3#$A6#$CA' '#$CB#$CF#$CE#$C6#$A6#$C7#$D5#$D2#$C1#$C3#$A6#$A7'';
    osFailed: Result := #$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1'';
  else
    Result := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CB#$CF#$C4' ' + ImplIntToStr(Ord(R));
  end;
end;

procedure OsSetClockHook(H: TOsClockHook);
begin
  ImplSetClockHook(H);
end;

function OsClockNow(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
begin
  Result := ImplClockNow(Y, Mo, D, H, Mi, S);
end;

var
  StorageHook: TOsStorageHook = nil;

procedure OsSetStorageHook(H: TOsStorageHook);
begin
  StorageHook := H;
end;

function OsStorageLine(Index: LongInt; out Line: string): Boolean;
begin
  Line := '';
  Result := Assigned(StorageHook) and (Index >= 0) and (Index < OsStorageLines) and
    StorageHook(Index, Line);
  if not Result then
    Line := '';
end;

var
  DiskInfoHook: TOsDiskInfoHook = nil;
  DiskReadHook: TOsDiskReadHook = nil;

procedure OsSetDiskHooks(Info: TOsDiskInfoHook; Read: TOsDiskReadHook);
begin
  DiskInfoHook := Info;
  DiskReadHook := Read;
end;

function OsDiskInfo(Index: LongInt; out Name: string; out Sectors: QWord): Boolean;
begin
  Name := '';
  Sectors := 0;
  Result := Assigned(DiskInfoHook) and (Index >= 0) and (Index < OsDiskMax) and
    DiskInfoHook(Index, Name, Sectors);
  if not Result then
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
  Result := N;
end;

{ Д╕апазон перев╕ря╓ сам шар, а не хук: хук драйвера не мусить бути ╓диним захистом. }
function OsDiskRead(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;
var
  Name: string;
  Sectors: QWord;
begin
  FillChar(Data, SizeOf(Data), 0);
  if (not Assigned(DiskInfoHook)) or (not Assigned(DiskReadHook)) then
    Exit(OsDiskOff);
  if not OsDiskInfo(Index, Name, Sectors) then
    Exit(OsDiskNone);
  if Lba >= Sectors then
    Exit(OsDiskRange);
  Result := DiskReadHook(Index, Lba, Data);
  if Result <> OsDiskOk then
    FillChar(Data, SizeOf(Data), 0);
end;

function OsTicks: Int64;
begin
  Result := ImplTicks;
end;

function OsTicksResult: TOsResult;
begin
  Result := ImplTicksResult;
end;

function OsFileExists(const Path: string): TOsResult;
begin
  Result := ImplFileExists(Path);
end;

function OsDirExists(const Path: string): TOsResult;
begin
  Result := ImplDirExists(Path);
end;

function OsDeleteFile(const Path: string): TOsResult;
begin
  Result := ImplDeleteFile(Path);
end;

function OsRenameFile(const Src, Dst: string): TOsResult;
begin
  Result := ImplRenameFile(Src, Dst);
end;

function OsForceDirs(const Path: string): TOsResult;
begin
  Result := ImplForceDirs(Path);
end;

function OsExtractFileDir(const Path: string): string;
begin
  Result := ImplExtractFileDir(Path);
end;

function OsExtractFileName(const Path: string): string;
begin
  Result := ImplExtractFileName(Path);
end;

function OsGetEnv(const Name: string): string;
begin
  Result := ImplGetEnv(Name);
end;

function OsIncludeTrailingPathDelimiter(const Path: string): string;
begin
  Result := ImplIncludeTrailingPathDelimiter(Path);
end;

function OsFindFirst(const Pattern: string; Attr: LongInt;
  out Rec: TOsSearchRec): TOsResult;
begin
  Result := ImplFindFirst(Pattern, Attr, Rec);
end;

function OsFindNext(var Rec: TOsSearchRec): TOsResult;
begin
  Result := ImplFindNext(Rec);
end;

procedure OsFindClose(var Rec: TOsSearchRec);
begin
  ImplFindClose(Rec);
end;

function OsIsKernel: Boolean;
begin
{$IFDEF WSM_KERNEL}
  Result := True;
{$ELSE}
  Result := False;
{$ENDIF}
end;

end.
