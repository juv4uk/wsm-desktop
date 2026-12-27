{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вишня Командер: двопанельний файловий менеджер як програма системи (ADR 0015).
  Тут лише модель і малювання, без виклику файлової системи ОС: джерело файлів це
  запис TFs із таблицею процедурних полів. Для перевірок є TMemFs у пам'яті;
  справжню файлову систему підключають системними викликами (vy_realfs).

  Класів тут немає (ADR 0043, #2209): спадкування й віртуальних методів
  однопрохідна Кісточка не вміє. Замість них - записи й явні процедури:
  кожне поле таблиці TFs отримує контекст першим параметром (жодного
  прихованого Self), а Командер - це запис, над яким працюють
  процедури CommanderX(var C: TCommander; ...).

  Безпека за замовчуванням: жодна дія не виконується без підтвердження (Request, потім
  Confirm); існуючі файли ніколи не перезаписуються (конфлікти пропускаються й
  рахуються); "видалити" це переміщення в Кошик; кожну дію можна скасувати (Undo).
  Ідея двох панелей належить класичним менеджерам; код написано з нуля.
}
unit vy_fm;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_os, vy_frame, vy_text, vy_events;

const
  EntryMax = 256;
  PendMax = 64;
  TrashLogMax = 256;
  UndoMax = 32;
  UndoItems = 64;
  ViewMax = 65536;       { скільки байтів файла читається для перегляду }
  ViewLines = 2000;      { скільки рядків зберігається }
  ViewLineMax = 240;     { довші рядки обрізаються }

type
  TEntry = record
    Name: string;
    IsDir: Boolean;
    Size: Int64;
  end;
  TEntryArray = array of TEntry;

  { Звичайні процедурні типи: без of object, без is nested, без cdecl.
    Контекст (запис TMemFs, TRealFs чи тестовий) приходить явно першим
    параметром і живе не менше, ніж запис TFs, що на нього вказує. }
  TFsContext = Pointer;
  TFsFlagProc = function(Ctx: TFsContext): Boolean;
  TFsReadHeadProc = function(Ctx: TFsContext; const P: string; Max: LongInt;
    var Text: string): string;
  TFsListProc = function(Ctx: TFsContext; const Dir: string;
    var E: TEntryArray): Boolean;
  TFsPathProc = function(Ctx: TFsContext; const P: string): Boolean;
  TFsPairProc = function(Ctx: TFsContext; const Src, Dst: string): Boolean;
  TFsFreeBytesProc = function(Ctx: TFsContext): Int64;

  { Джерело файлів. Шляхи з '/', корінь '/'. Замість класу з віртуальними
    методами - таблиця процедурних полів: Ctx вказує на запис-контекст, а
    кожна процедура отримує його першим параметром.

    Порожнє поле означає типову відповідь абстрактного джерела (як колись
    у базовому класі): ReadOnly - False, Truncated - False, ReadHead -
    "перегляд недоступний", FreeBytes - -1 (вільного місця не знаємо).
    Решта полів мусять бути заповнені. }
  TFs = record
    Ctx: TFsContext;
    { Лише читання: Командер не пропонує й не виконує жодних дій над такою системою. }
    ReadOnly: TFsFlagProc;
    { Останній List віддав не всі записи (їх більше за EntryMax). }
    Truncated: TFsFlagProc;
    { Перші Max байтів звичайного файла для перегляду. Повертає '' або опис помилки; ніколи не
      пише й не виконує. За замовчуванням перегляд недоступний. }
    ReadHead: TFsReadHeadProc;
    List: TFsListProc;
    Exists: TFsPathProc;
    IsDir: TFsPathProc;
    MakeDir: TFsPathProc;
    { Копіює файл або каталог із вмістом; не перезаписує існуюче. }
    Copy: TFsPairProc;
    Move: TFsPairProc;
    { Остаточне видалення (порожній каталог або файл); Командер користується ним лише
      для скасування власного створення. }
    Remove: TFsPathProc;
    { Скільки байтів вільно; -1, якщо система цього не знає (тоді місце не перевіряється). }
    FreeBytes: TFsFreeBytesProc;
  end;

  { Читач вмісту з-поза пам'яті (ядро: файли «Комори»). '' або опис помилки. }
  TMemFsRead = function(const P: string; Max: LongInt; var Text: string): string;

  { Запис змін поза пам'яттю; False, якщо не вдалося - тоді й у пам'яті нічого
    не міняється. Move отримує і теку з усім вмістом, Copy - лише файл. }
  TMemFsPath = function(const P: string): Boolean;
  TMemFsPair = function(const Src, Dst: string): Boolean;

  { Файлова система в пам'яті для перевірок. З Locked і OnRead — показ файлів, що
    лежать деінде: список тут, вміст віддає читач.

    Сам запис - це стан і контекст; таблицю процедур дає MemFsAsFs(Fs), яка
    кладе в TFs адресу цього запису (Ctx). Тому запис мусить жити не менше,
    ніж кожен TFs, що на нього вказує. }
  TMemFs = record
    Path: array of string;
    Dir: array of Boolean;
    Size: array of Int64;
    Locked: Boolean;          { лише читання: Командер не пропонує дій }
    OnRead: TMemFsRead;       { nil = демонстраційний вміст }
    OnRemove: TMemFsPath;     { nil = зміни лишаються тільки в пам'яті }
    OnMove: TMemFsPair;
    OnCopy: TMemFsPair;
    OnMkDir: TMemFsPath;
  end;
  PMemFs = ^TMemFs;

  TPanel = record
    Path: string;
    E: TEntryArray;       { E[0] це "..", якщо шлях не корінь }
    Count: LongInt;
    Cursor, Top: LongInt;
    Marked: array[0..EntryMax - 1] of Boolean;
    Rows: LongInt;        { скільки рядків видно (задає малювання) }
    More: Boolean;        { у каталозі більше записів, ніж показано (EntryMax) }
  end;

  TOpKind = (opNone, opCopy, opMove, opDelete, opMkDir, opEmptyTrash);

  TPending = record
    Kind: TOpKind;
    N: LongInt;
    Src: array[0..PendMax - 1] of string;
    Dst: array[0..PendMax - 1] of string;
    Conflicts: LongInt;    { скільки цілей уже існує: їх буде пропущено }
  end;

  TUndoItem = record
    Kind: TOpKind;
    A, B: string;         { для переміщення: A це де було, B де тепер }
  end;
  TUndoBatch = record
    N: LongInt;
    Item: array[0..UndoItems - 1] of TUndoItem;
  end;

  { Обмежений рядок для коротких підписів. Ратчет підмножини рахує лише
    необмежені рядки, тож тримаємо підписи вузькими. }
  TFmShort = string[63];

  { Командер - запис із явними даними; процедури CommanderX(var C: TCommander;
    ...) працюють над ним без прихованого Self. Покажчик PCommander потрібен
    там, де Командер живе в іншому записі (вікно TWm) чи в кількох місцях
    одразу: тоді копіювати його не можна. }
  TCommander = record
    Fs: TFs;
    Trash: string;        { каталог Кошика; створюється за потреби }
    Panel: array[0..1] of TPanel;
    Active: LongInt;
    Pend: TPending;
    LastDone, LastSkipped: LongInt;   { підсумок останньої підтвердженої дії }
    { Смітник: режим спорожнення (0 лише вручну, 1 коли бракує місця, 2 за межами), межі,
      скільки прибрано останньою дією й скільки предметів у смітнику перед ручним спорожненням. }
    TrashMode, TrashMaxMB, TrashMaxItems: LongInt;
    LastPurged: LongInt;
    LastPurgedBytes: Int64;
    { Повідомлення про останню дію, вже словами й повністю.
      Порожній рядок - сказати нічого не треба. }
    LastFailText: TFmShort;
    TrashCount: LongInt;
    TrashSeq: LongInt;                { номер останнього видалення: "найстаріше першим" }
    TrashLogN: LongInt;
    TrashLogPath: array[0..TrashLogMax - 1] of string;
    TrashLogSeq: array[0..TrashLogMax - 1] of LongInt;
    UndoStack: array[0..UndoMax - 1] of TUndoBatch;
    UndoN: LongInt;
    { Перегляд файла (лише читання): замість панелей показується текст. }
    Viewing: Boolean;
    ViewTitle: string;
    ViewNote: string;           { "двійковий файл", "показано перші 64 К", помилка або '' }
    ViewLine: array of string;
    ViewTop, ViewRows: LongInt;
    { Куди зараз можна кинути те, що тягнуть: панель (-1: нікуди) і рядок
      теки (-1: уся панель). Малюється лише законна ціль. }
    HintPanel, HintIdx: LongInt;
  end;
  PCommander = ^TCommander;

  { Створює Командер над джерелом AFs (колишній TCommander.Create). }
  procedure CommanderInit(var C: TCommander; AFs: TFs);
  procedure CommanderReload(var C: TCommander; P: LongInt);
  procedure CommanderGoTo(var C: TCommander; P: LongInt; const Path: string);
  function CommanderOther(const C: TCommander): LongInt;
  function CommanderCursorPath(const C: TCommander; P: LongInt): string;
  { Рух і вибір }
  procedure CommanderMove(var C: TCommander; P, Delta: LongInt);
  procedure CommanderHome(var C: TCommander; P: LongInt);
  procedure CommanderEndKey(var C: TCommander; P: LongInt);
  { У каталог або нагору через ".."; на файлі відкриває перегляд. }
  procedure CommanderEnter(var C: TCommander; P: LongInt);
  procedure CommanderOpenView(var C: TCommander; P: LongInt);
  procedure CommanderCloseView(var C: TCommander);
  procedure CommanderUp(var C: TCommander; P: LongInt);    { на рівень вище }
  procedure CommanderToggleMark(var C: TCommander; P: LongInt);
  procedure CommanderSwitchPanel(var C: TCommander);
  { Миша. X, Y - від лівого верхнього кута вмісту розміром W на H.
    Idx = -1: у панелі, але повз рядки. }
  function CommanderHit(var C: TCommander; W, H, X, Y: LongInt;
    var P, Idx: LongInt): Boolean;
  { Перетягнути рядок SI панелі SP на рядок DI панелі DP (DI = -1: у теку
    самої панелі). Рішення ухвалює vy_drop ще до дії. }
  function CommanderCanDrop(var C: TCommander; SP, SI, DP, DI: LongInt): Boolean;
  function CommanderRequestDrop(var C: TCommander;
    SP, SI, DP, DI: LongInt): Boolean;
  { Дії: Request збирає перелік і конфлікти, Confirm виконує, Cancel відкидає. }
  function CommanderRequestCopy(var C: TCommander): Boolean;
  function CommanderRequestMove(var C: TCommander): Boolean;
  function CommanderRequestDelete(var C: TCommander): Boolean;
  function CommanderRequestMkDir(var C: TCommander;
    const Name: string): Boolean;
  { Спорожнення смітника назавжди; виконується після Confirm і не скасовується. }
  function CommanderRequestEmptyTrash(var C: TCommander): Boolean;
  procedure CommanderConfirm(var C: TCommander);
  procedure CommanderCancel(var C: TCommander);
  function CommanderUndo(var C: TCommander): Boolean;
  function CommanderKeyDown(var C: TCommander; Key, Mods: LongInt): Boolean;

{ Явні процедури над записом TMemFs: стан приходить параметром var M. }
procedure MemFsInit(var M: TMemFs);
procedure MemFsAddFile(var M: TMemFs; const P: string; ASize: Int64);
procedure MemFsAddDir(var M: TMemFs; const P: string);
{ Додає файл або оновлює розмір наявного. }
procedure MemFsSetFile(var M: TMemFs; const P: string; ASize: Int64);
function MemFsCount(const M: TMemFs): LongInt;
{ Таблиця процедур для цього запису (Ctx = @M). }
function MemFsAsFs(var M: TMemFs): TFs;

{ Явні процедури над таблицею TFs: передають контекст і типову відповідь
  для порожніх полів. Саме їх кличуть усі, хто працює з джерелом файлів. }
function FsReadOnly(const Fs: TFs): Boolean;
function FsTruncated(const Fs: TFs): Boolean;
function FsReadHead(const Fs: TFs; const P: string; Max: LongInt;
  var Text: string): string;
function FsList(const Fs: TFs; const Dir: string; var E: TEntryArray): Boolean;
function FsExists(const Fs: TFs; const P: string): Boolean;
function FsIsDir(const Fs: TFs; const P: string): Boolean;
function FsMakeDir(const Fs: TFs; const P: string): Boolean;
function FsCopy(const Fs: TFs; const Src, Dst: string): Boolean;
function FsMove(const Fs: TFs; const Src, Dst: string): Boolean;
function FsRemove(const Fs: TFs; const P: string): Boolean;
function FsFreeBytes(const Fs: TFs): Int64;

function JoinPath(const Dir, Name: string): string;
function ParentPath(const P: string): string;
function BaseName(const P: string): string;
{ Тип піктограми для елемента каталогу; розширення визначає лише візуальну категорію. }
function CommanderEntryIcon(const E: TEntry): LongInt;

{ Підсумок останньої дії людською мовою. Порожній рядок - сказати
  нічого не треба. Раніше лічильники й причина збою існували, але до
  екрана не доходили. }
function FmStatusLine(const C: TCommander): TFmShort;

{ Чи порожня тека на панелі.

  ".." - це запис батьківської теки, а не вміст, тож тека з самим лише
  ".." порожня. Без цієї різниці людина бачила "1 ел." і не розуміла,
  що насправді нічого немає. }
function PanelIsEmpty(const P: TPanel): Boolean;

{ Те саме, але з готових значень - щоб підсумок можна було перевірити
  селфтестом, не створюючи файлову систему заради трьох полів. }
function FmStatusLineOf(const FailText: TFmShort; Done, Skipped: LongInt): TFmShort;
{ Налаштування смітника за замовчуванням для нових Командерів (читає й пише vy_settings). }
var
  TrashModePref: LongInt = 1;
  TrashMaxMBPref: LongInt = 100;
  TrashMaxItemsPref: LongInt = 0;

{ Малює обидві панелі у прямокутнику X,Y,W,H кадру. }
procedure DrawCommander(var F: TFrame; X, Y, W, H: LongInt;
  var C: TCommander);

{ Порядок назв за українською абеткою. }
function NameLess(const A, B: string): Boolean;

implementation

uses
  vy_system_icons, vy_transfer, vy_trash, vy_drop;

function PanelIsEmpty(const P: TPanel): Boolean;
begin
  PanelIsEmpty := (P.Count = 0) or ((P.Count = 1) and (P.E[0].Name = '..'));
end;

function FmStatusLineOf(const FailText: TFmShort; Done, Skipped: LongInt): TFmShort;
begin
  if FailText <> '' then
    begin FmStatusLineOf := FailText; Exit; end;
  if (Done > 0) or (Skipped > 0) then
  begin
    FmStatusLineOf := 'виконано ' + OsIntToStr(Done);
    if Skipped > 0 then
      FmStatusLineOf := FmStatusLineOf + ', пропущено ' + OsIntToStr(Skipped);
    Exit;
  end;
  FmStatusLineOf := '';
end;

function FmStatusLine(const C: TCommander): TFmShort;
begin
  FmStatusLine := FmStatusLineOf(C.LastFailText, C.LastDone, C.LastSkipped);
end;

function JoinPath(const Dir, Name: string): string;
var
  D: string;
  N: LongInt;
begin
  { Прибираємо хвостові слеши, щоб 'a/' + 'x' не давало 'a//x'. }
  D := Dir;
  N := Length(D);
  while (N > 1) and (D[N] = '/') do
    Dec(N);
  D := Copy(D, 1, N);
  if (D = '') or (D = '/') then
    JoinPath := '/' + Name
  else
    JoinPath := D + '/' + Name;
end;

function ParentPath(const P: string): string;
var
  I: LongInt;
begin
  ParentPath := '/';
  for I := Length(P) downto 1 do
    if P[I] = '/' then
    begin
      if I > 1 then
        ParentPath := Copy(P, 1, I - 1);
      Exit;
    end;
end;

function BaseName(const P: string): string;
var
  I, Last: LongInt;
begin
  { Хвостові слеші не роблять останню складову порожньою:
    BaseName('a/b/') мусить бути 'b', як у POSIX basename. }
  Last := Length(P);
  while (Last > 1) and (P[Last] = '/') do
    Dec(Last);
  for I := Last downto 1 do
    if P[I] = '/' then
      begin BaseName := Copy(P, I + 1, Last - I); Exit; end;
  BaseName := Copy(P, 1, Last);
end;

{ ---- TFs: явні процедури над таблицею ---- }

function FsReadOnly(const Fs: TFs): Boolean;
begin
  if Assigned(Fs.ReadOnly) then
    FsReadOnly := Fs.ReadOnly(Fs.Ctx)
  else
    FsReadOnly := False;
end;

function FsTruncated(const Fs: TFs): Boolean;
begin
  if Assigned(Fs.Truncated) then
    FsTruncated := Fs.Truncated(Fs.Ctx)
  else
    FsTruncated := False;
end;

function FsReadHead(const Fs: TFs; const P: string; Max: LongInt;
  var Text: string): string;
begin
  if Assigned(Fs.ReadHead) then
    FsReadHead := Fs.ReadHead(Fs.Ctx, P, Max, Text)
  else
  begin
    Text := '';
    FsReadHead := 'перегляд недоступний';
  end;
end;

function FsList(const Fs: TFs; const Dir: string; var E: TEntryArray): Boolean;
begin
  FsList := Fs.List(Fs.Ctx, Dir, E);
end;

function FsExists(const Fs: TFs; const P: string): Boolean;
begin
  FsExists := Fs.Exists(Fs.Ctx, P);
end;

function FsIsDir(const Fs: TFs; const P: string): Boolean;
begin
  FsIsDir := Fs.IsDir(Fs.Ctx, P);
end;

function FsMakeDir(const Fs: TFs; const P: string): Boolean;
begin
  FsMakeDir := Fs.MakeDir(Fs.Ctx, P);
end;

function FsCopy(const Fs: TFs; const Src, Dst: string): Boolean;
begin
  FsCopy := Fs.Copy(Fs.Ctx, Src, Dst);
end;

function FsMove(const Fs: TFs; const Src, Dst: string): Boolean;
begin
  FsMove := Fs.Move(Fs.Ctx, Src, Dst);
end;

function FsRemove(const Fs: TFs; const P: string): Boolean;
begin
  FsRemove := Fs.Remove(Fs.Ctx, P);
end;

function FsFreeBytes(const Fs: TFs): Int64;
begin
  if Assigned(Fs.FreeBytes) then
    FsFreeBytes := Fs.FreeBytes(Fs.Ctx)
  else
    FsFreeBytes := -1;
end;

{ ---- TMemFs ---- }

{ Кожна процедура нижче отримує запис-стан явно (var M), а поле таблиці TFs
  лише передає його через Ctx. }

function MemFsFind(const M: TMemFs; const P: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(M.Path) do
    if M.Path[I] = P then
      begin MemFsFind := I; Exit; end;
  MemFsFind := -1;
end;

procedure MemFsPut(var M: TMemFs; const P: string; ADir: Boolean; ASize: Int64);
var
  N: LongInt;
begin
  N := Length(M.Path);
  SetLength(M.Path, N + 1);
  SetLength(M.Dir, N + 1);
  SetLength(M.Size, N + 1);
  M.Path[N] := P;
  M.Dir[N] := ADir;
  M.Size[N] := ASize;
end;

function MemFsExists(const M: TMemFs; const P: string): Boolean;
begin
  MemFsExists := MemFsFind(M, P) >= 0;
end;

function MemFsIsDir(const M: TMemFs; const P: string): Boolean;
var
  I: LongInt;
begin
  I := MemFsFind(M, P);
  MemFsIsDir := (I >= 0) and M.Dir[I];
end;

function MemFsReadHead(var M: TMemFs; const P: string; Max: LongInt;
  var Text: string): string;
begin
  Text := '';
  MemFsReadHead := '';
  if (MemFsFind(M, P) < 0) or MemFsIsDir(M, P) then
    begin MemFsReadHead := 'немає такого файла'; Exit; end;
  if Assigned(M.OnRead) then
    begin MemFsReadHead := M.OnRead(P, Max, Text); Exit; end;
  Text := 'Демонстраційний файл ' + P + #10 + 'Вміст у пам''яті не зберігається.' + #10 + 'Їжак, ґанок, єнот, щука, юшка, яблуко.' + #10;
  if Length(Text) > Max then
    SetLength(Text, Max);
end;

function MemFsList(var M: TMemFs; const Dir: string;
  var E: TEntryArray): Boolean;
var
  I, N: LongInt;
begin
  SetLength(E, 0);
  I := MemFsFind(M, Dir);
  if (I < 0) or (not M.Dir[I]) then
    begin MemFsList := False; Exit; end;
  for I := 1 to High(M.Path) do
    if (M.Path[I] <> '') and (ParentPath(M.Path[I]) = Dir) then
    begin
      N := Length(E);
      SetLength(E, N + 1);
      E[N].Name := BaseName(M.Path[I]);
      E[N].IsDir := M.Dir[I];
      E[N].Size := M.Size[I];
    end;
  MemFsList := True;
end;

function MemFsMakeDir(var M: TMemFs; const P: string): Boolean;
begin
  if MemFsExists(M, P) or (not MemFsIsDir(M, ParentPath(P))) then
    begin MemFsMakeDir := False; Exit; end;
  if Assigned(M.OnMkDir) and not M.OnMkDir(P) then
    begin MemFsMakeDir := False; Exit; end;
  MemFsPut(M, P, True, 0);
  MemFsMakeDir := True;
end;

function MemFsCopy(var M: TMemFs; const Src, Dst: string): Boolean;
var
  I, N: LongInt;
  Old: array of string;
  OldDir: array of Boolean;
  OldSize: array of Int64;
begin
  MemFsCopy := False;
  I := MemFsFind(M, Src);
  if (I < 0) or MemFsExists(M, Dst) or (not MemFsIsDir(M, ParentPath(Dst))) then
    Exit;
  { каталог не копіюється сам у себе }
  if M.Dir[I] and ((Dst = Src) or (System.Copy(Dst, 1, Length(Src) + 1) = Src + '/')) then
    Exit;
  SetLength(Old, Length(M.Path));
  SetLength(OldDir, Length(M.Path));
  SetLength(OldSize, Length(M.Path));
  for N := 0 to High(M.Path) do
  begin
    Old[N] := M.Path[N];
    OldDir[N] := M.Dir[N];
    OldSize[N] := M.Size[N];
  end;
  for N := 0 to High(Old) do
    if (Old[N] = Src) or (System.Copy(Old[N], 1, Length(Src) + 1) = Src + '/') then
    begin
      { Записуємо по одному: теки перед вмістом, бо вони додані раніше. }
      if OldDir[N] then
      begin
        if Assigned(M.OnMkDir) and
           not M.OnMkDir(Dst + System.Copy(Old[N], Length(Src) + 1, Length(Old[N]))) then
          Exit;
      end
      else if Assigned(M.OnCopy) and
         not M.OnCopy(Old[N], Dst + System.Copy(Old[N], Length(Src) + 1, Length(Old[N]))) then
        Exit;
      MemFsPut(M, Dst + System.Copy(Old[N], Length(Src) + 1, Length(Old[N])), OldDir[N], OldSize[N]);
    end;
  MemFsCopy := True;
end;

function MemFsMove(var M: TMemFs; const Src, Dst: string): Boolean;
var
  I, N: LongInt;
begin
  MemFsMove := False;
  I := MemFsFind(M, Src);
  if (I <= 0) or MemFsExists(M, Dst) or (not MemFsIsDir(M, ParentPath(Dst))) then
    Exit;
  if M.Dir[I] and ((Dst = Src) or (System.Copy(Dst, 1, Length(Src) + 1) = Src + '/')) then
    Exit;
  if Assigned(M.OnMove) and not M.OnMove(Src, Dst) then
    Exit;
  for N := 1 to High(M.Path) do
    if (M.Path[N] = Src) or (System.Copy(M.Path[N], 1, Length(Src) + 1) = Src + '/') then
      M.Path[N] := Dst + System.Copy(M.Path[N], Length(Src) + 1, Length(M.Path[N]));
  MemFsMove := True;
end;

function MemFsRemove(var M: TMemFs; const P: string): Boolean;
var
  I, N: LongInt;
begin
  MemFsRemove := False;
  I := MemFsFind(M, P);
  if I <= 0 then
    Exit;
  if M.Dir[I] then
    for N := 1 to High(M.Path) do
      if ParentPath(M.Path[N]) = P then
        Exit;                  { непорожній каталог не видаляється }
  if Assigned(M.OnRemove) and not M.OnRemove(P) then
    Exit;
  for N := I to High(M.Path) - 1 do
  begin
    M.Path[N] := M.Path[N + 1];
    M.Dir[N] := M.Dir[N + 1];
    M.Size[N] := M.Size[N + 1];
  end;
  SetLength(M.Path, Length(M.Path) - 1);
  SetLength(M.Dir, Length(M.Dir) - 1);
  SetLength(M.Size, Length(M.Size) - 1);
  MemFsRemove := True;
end;

{ Поля таблиці TFs для TMemFs: лише передають контекст далі. }

function MemFsReadOnlyProc(Ctx: TFsContext): Boolean;
begin
  MemFsReadOnlyProc := PMemFs(Ctx)^.Locked;
end;

function MemFsReadHeadProc(Ctx: TFsContext; const P: string; Max: LongInt;
  var Text: string): string;
begin
  MemFsReadHeadProc := MemFsReadHead(PMemFs(Ctx)^, P, Max, Text);
end;

function MemFsListProc(Ctx: TFsContext; const Dir: string;
  var E: TEntryArray): Boolean;
begin
  MemFsListProc := MemFsList(PMemFs(Ctx)^, Dir, E);
end;

function MemFsExistsProc(Ctx: TFsContext; const P: string): Boolean;
begin
  MemFsExistsProc := MemFsExists(PMemFs(Ctx)^, P);
end;

function MemFsIsDirProc(Ctx: TFsContext; const P: string): Boolean;
begin
  MemFsIsDirProc := MemFsIsDir(PMemFs(Ctx)^, P);
end;

function MemFsMakeDirProc(Ctx: TFsContext; const P: string): Boolean;
begin
  MemFsMakeDirProc := MemFsMakeDir(PMemFs(Ctx)^, P);
end;

function MemFsCopyProc(Ctx: TFsContext; const Src, Dst: string): Boolean;
begin
  MemFsCopyProc := MemFsCopy(PMemFs(Ctx)^, Src, Dst);
end;

function MemFsMoveProc(Ctx: TFsContext; const Src, Dst: string): Boolean;
begin
  MemFsMoveProc := MemFsMove(PMemFs(Ctx)^, Src, Dst);
end;

function MemFsRemoveProc(Ctx: TFsContext; const P: string): Boolean;
begin
  MemFsRemoveProc := MemFsRemove(PMemFs(Ctx)^, P);
end;

function MemFsAsFs(var M: TMemFs): TFs;
begin
  MemFsAsFs.Ctx := @M;
  MemFsAsFs.ReadOnly := @MemFsReadOnlyProc;
  MemFsAsFs.Truncated := nil;      { не обрізає: записів стільки, скільки додали }
  MemFsAsFs.ReadHead := @MemFsReadHeadProc;
  MemFsAsFs.List := @MemFsListProc;
  MemFsAsFs.Exists := @MemFsExistsProc;
  MemFsAsFs.IsDir := @MemFsIsDirProc;
  MemFsAsFs.MakeDir := @MemFsMakeDirProc;
  MemFsAsFs.Copy := @MemFsCopyProc;
  MemFsAsFs.Move := @MemFsMoveProc;
  MemFsAsFs.Remove := @MemFsRemoveProc;
  MemFsAsFs.FreeBytes := nil;      { вільного місця не знає }
end;

procedure MemFsInit(var M: TMemFs);
begin
  { Те саме, що й у CommanderInit: чистий запис, без сміття в полях. }
  FillChar(M, SizeOf(M), 0);
  SetLength(M.Path, 1);
  SetLength(M.Dir, 1);
  SetLength(M.Size, 1);
  M.Path[0] := '/';
  M.Dir[0] := True;
  M.Size[0] := 0;
end;

procedure MemFsAddFile(var M: TMemFs; const P: string; ASize: Int64);
begin
  if MemFsFind(M, P) < 0 then
    MemFsPut(M, P, False, ASize);
end;

procedure MemFsSetFile(var M: TMemFs; const P: string; ASize: Int64);
var
  I: LongInt;
begin
  I := MemFsFind(M, P);
  if I < 0 then
    MemFsAddFile(M, P, ASize)
  else
    M.Size[I] := ASize;
end;

procedure MemFsAddDir(var M: TMemFs; const P: string);
begin
  if MemFsFind(M, P) < 0 then
    MemFsPut(M, P, True, 0);
end;

function MemFsCount(const M: TMemFs): LongInt;
begin
  MemFsCount := Length(M.Path);
end;
{ ---- Командер ---- }

{ Вага літери в порядку назв: регістр не має важити, а ґ, є, і, ї стоять
  за українською абеткою (кодові точки кладуть їх після "я"). Літера а..я дає
  свій код, помножений на 4, вставні беруть місце одразу за сусідкою. }
function NameWeight(Cp: LongInt): LongInt;
begin
  if (Cp >= $41) and (Cp <= $5A) then
    Inc(Cp, $20)
  else if (Cp >= $0410) and (Cp <= $042F) then
    Inc(Cp, $20)
  else if (Cp >= $0400) and (Cp <= $040F) then
    Inc(Cp, $50)
  else if Cp = $0490 then
    Cp := $0491;
  case Cp of
    $0491: NameWeight := $0433 * 4 + 1;  { ґ після г }
    $0454: NameWeight := $0435 * 4 + 1;  { є після е }
    $0451: NameWeight := $0435 * 4 + 2;  { ё }
    $0456: NameWeight := $0438 * 4 + 1;  { і після и }
    $0457: NameWeight := $0438 * 4 + 2;  { ї після і }
  else
    NameWeight := Cp * 4;
  end;
end;

{ Апостроф (три написання) у порядку назв не важить, як у словнику. }
function NextLetter(const S: string; var P: LongInt; var Cp: LongInt): Boolean;
begin
  Cp := 0;
  while P <= Length(S) do
  begin
    Cp := NextCodePoint(S, P);
    if (Cp <> $27) and (Cp <> $2019) and (Cp <> $02BC) then
      begin NextLetter := True; Exit; end;
  end;
  NextLetter := False;
end;

{ Порядок назв за абеткою, а не за байтами: порівнюємо ваги літер. }
function NameLess(const A, B: string): Boolean;
var
  Pa, Pb: LongInt;
  Ca, Cb: LongInt;
  Ha, Hb: Boolean;
begin
  Pa := 1;
  Pb := 1;
  repeat
    Ha := NextLetter(A, Pa, Ca);
    Hb := NextLetter(B, Pb, Cb);
    if not (Ha and Hb) then
      Break;
    Ca := NameWeight(Ca);
    Cb := NameWeight(Cb);
    if Ca <> Cb then
      begin NameLess := Ca < Cb; Exit; end;
  until False;
  { Спільний початок збігся: коротший іде першим. Літери однакові, а різняться
    лише апострофи чи регістр: порядок за байтами, щоб він був сталий. }
  if Ha <> Hb then
    begin NameLess := Hb; Exit; end;
  NameLess := A < B;
end;

function LessEntry(const A, B: TEntry): Boolean;
begin
  if A.IsDir <> B.IsDir then
    begin LessEntry := A.IsDir; Exit; end;
  LessEntry := NameLess(A.Name, B.Name);
end;

{ Розширення з крапкою; без SysUtils. }
function DotExt(const Name: string): string;
var
  I: LongInt;
begin
  for I := Length(Name) downto 1 do
    if Name[I] = '.' then
      begin DotExt := Copy(Name, I, Length(Name) - I + 1); Exit; end;
  DotExt := '';
end;

function CommanderEntryIcon(const E: TEntry): LongInt;
var
  Ext: string;
begin
  if E.IsDir then
  begin
    if E.Name = '..' then
      begin CommanderEntryIcon := SystemIconBack; Exit; end;
    CommanderEntryIcon := SystemIconFolder; Exit;
  end;
  Ext := OsLowerCase(DotExt(E.Name));
  if (Ext = '.png') or (Ext = '.jpg') or (Ext = '.jpeg') or
     (Ext = '.gif') or (Ext = '.bmp') or (Ext = '.webp') or
     (Ext = '.svg') or (Ext = '.pbm') or (Ext = '.tif') or
     (Ext = '.tiff') or (Ext = '.ico') or (Ext = '.avif') or
     (Ext = '.heic') then
    begin CommanderEntryIcon := SystemIconImage; Exit; end;
  if (Ext = '.wav') or (Ext = '.mp3') or (Ext = '.flac') or
     (Ext = '.ogg') or (Ext = '.opus') or (Ext = '.m4a') or
     (Ext = '.mid') or (Ext = '.aac') or (Ext = '.aif') or
     (Ext = '.aiff') or (Ext = '.wma') or (Ext = '.ape') or
     (Ext = '.amr') then
    begin CommanderEntryIcon := SystemIconAudio; Exit; end;
  if (Ext = '.mp4') or (Ext = '.mkv') or (Ext = '.webm') or
     (Ext = '.avi') or (Ext = '.mov') or (Ext = '.mpeg') or
     (Ext = '.mpg') or (Ext = '.m4v') or (Ext = '.3gp') or
     (Ext = '.3g2') or (Ext = '.wmv') or (Ext = '.flv') then
    begin CommanderEntryIcon := SystemIconVideo; Exit; end;
  if (Ext = '.zip') or (Ext = '.tar') or (Ext = '.gz') or
     (Ext = '.xz') or (Ext = '.7z') or (Ext = '.rar') or
     (Ext = '.bz2') or (Ext = '.zst') or (Ext = '.tgz') or
     (Ext = '.tbz') or (Ext = '.tbz2') or (Ext = '.txz') or
     (Ext = '.lz') or (Ext = '.lzma') or (Ext = '.lz4') or
     (Ext = '.br') or (Ext = '.deb') or (Ext = '.rpm') or
     (Ext = '.pkg') or (Ext = '.apk') or (Ext = '.appimage') then
    begin CommanderEntryIcon := SystemIconArchive; Exit; end;
  if (Ext = '.iso') or (Ext = '.img') or (Ext = '.dmg') or
     (Ext = '.vhd') or (Ext = '.vhdx') or (Ext = '.qcow2') then
    begin CommanderEntryIcon := SystemIconStorage; Exit; end;
  CommanderEntryIcon := SystemIconDocument;
end;

procedure CommanderInit(var C: TCommander; AFs: TFs);
begin
  { Запис мусить бути чистим, як свіжий об'єкт: місцеві записи компілятор
    обнуляє лише в керованих полях, решта лишається сміттям. Тому
    CommanderInit призначено для нового запису, а не для повторного. }
  FillChar(C, SizeOf(C), 0);
  C.HintPanel := -1;
  C.Fs := AFs;
  C.Trash := '/Кошик';
  C.Active := 0;
  C.Panel[0].Path := '/';
  C.Panel[1].Path := '/';
  C.Panel[0].Rows := 12;
  C.Panel[1].Rows := 12;
  C.UndoN := 0;
  C.Pend.Kind := opNone;
  C.TrashMode := TrashModePref;
  C.TrashMaxMB := TrashMaxMBPref;
  C.TrashMaxItems := TrashMaxItemsPref;
  C.TrashSeq := 0;
  C.TrashLogN := 0;
  CommanderReload(C, 0);
  CommanderReload(C, 1);
end;

function CommanderOther(const C: TCommander): LongInt;
begin
  CommanderOther := 1 - C.Active;
end;

procedure CommanderReload(var C: TCommander; P: LongInt);
var
  L: TEntryArray;
  I, J, N: LongInt;
  T: TEntry;
begin
  if not FsList(C.Fs, C.Panel[P].Path, L) then
  begin
    C.Panel[P].Path := '/';
    FsList(C.Fs, '/', L);
  end;
  { сортування вставкою: каталоги першими, далі за назвою без урахування регістру }
  for I := 1 to High(L) do
  begin
    T := L[I];
    J := I - 1;
    while (J >= 0) and LessEntry(T, L[J]) do
    begin
      L[J + 1] := L[J];
      Dec(J);
    end;
    L[J + 1] := T;
  end;
  N := 0;
  if C.Panel[P].Path <> '/' then
  begin
    SetLength(C.Panel[P].E, Length(L) + 1);
    C.Panel[P].E[0].Name := '..';
    C.Panel[P].E[0].IsDir := True;
    C.Panel[P].E[0].Size := 0;
    N := 1;
  end
  else
    SetLength(C.Panel[P].E, Length(L));
  for I := 0 to High(L) do
    C.Panel[P].E[N + I] := L[I];
  C.Panel[P].Count := Length(C.Panel[P].E);
  C.Panel[P].More := FsTruncated(C.Fs);
  if C.Panel[P].Count > EntryMax then
  begin
    C.Panel[P].Count := EntryMax;
    C.Panel[P].More := True;
  end;
  FillChar(C.Panel[P].Marked, SizeOf(C.Panel[P].Marked), 0);
  if C.Panel[P].Cursor >= C.Panel[P].Count then
    C.Panel[P].Cursor := C.Panel[P].Count - 1;
  if C.Panel[P].Cursor < 0 then
    C.Panel[P].Cursor := 0;
  C.Panel[P].Top := 0;
  CommanderMove(C, P, 0);
end;

procedure CommanderGoTo(var C: TCommander; P: LongInt; const Path: string);
begin
  C.Panel[P].Path := Path;
  C.Panel[P].Cursor := 0;
  CommanderReload(C, P);
end;

function CommanderCursorPath(const C: TCommander; P: LongInt): string;
begin
  CommanderCursorPath := '';
  if (C.Panel[P].Count = 0) or (C.Panel[P].E[C.Panel[P].Cursor].Name = '..') then
    Exit;
  CommanderCursorPath := JoinPath(C.Panel[P].Path, C.Panel[P].E[C.Panel[P].Cursor].Name);
end;

procedure CommanderMove(var C: TCommander; P, Delta: LongInt);
begin
  C.Panel[P].Cursor := C.Panel[P].Cursor + Delta;
  if C.Panel[P].Cursor >= C.Panel[P].Count then
    C.Panel[P].Cursor := C.Panel[P].Count - 1;
  if C.Panel[P].Cursor < 0 then
    C.Panel[P].Cursor := 0;
  if C.Panel[P].Cursor < C.Panel[P].Top then
    C.Panel[P].Top := C.Panel[P].Cursor;
  if C.Panel[P].Rows < 1 then
    C.Panel[P].Rows := 1;
  if C.Panel[P].Cursor >= C.Panel[P].Top + C.Panel[P].Rows then
    C.Panel[P].Top := C.Panel[P].Cursor - C.Panel[P].Rows + 1;
end;

procedure CommanderHome(var C: TCommander; P: LongInt);
begin
  CommanderMove(C, P, -C.Panel[P].Count);
end;

procedure CommanderEndKey(var C: TCommander; P: LongInt);
begin
  CommanderMove(C, P, C.Panel[P].Count);
end;

procedure CommanderUp(var C: TCommander; P: LongInt);
var
  Old: string;
  I: LongInt;
begin
  if C.Panel[P].Path = '/' then
    Exit;
  Old := BaseName(C.Panel[P].Path);
  C.Panel[P].Path := ParentPath(C.Panel[P].Path);
  C.Panel[P].Cursor := 0;
  CommanderReload(C, P);
  for I := 0 to C.Panel[P].Count - 1 do
    if C.Panel[P].E[I].Name = Old then
    begin
      C.Panel[P].Cursor := I;
      Break;
    end;
  CommanderMove(C, P, 0);
end;

procedure CommanderEnter(var C: TCommander; P: LongInt);
begin
  if C.Panel[P].Count = 0 then
    Exit;
  if C.Panel[P].E[C.Panel[P].Cursor].Name = '..' then
    CommanderUp(C, P)
  else if C.Panel[P].E[C.Panel[P].Cursor].IsDir then
    CommanderGoTo(C, P, CommanderCursorPath(C, P))
  else
    CommanderOpenView(C, P);
end;

{ Прибирає з байтів те, що зіпсувало б екран: табуляція стає чотирма
  проміжками, керівні символи - "*". Байти старші за 127 лишаються собою.
  Рядок заповнюється байтами на місці: приклеювання по одному символу просить
  перетворення кодувань, а в ядрі його нема, і кожна літера ставала б "?".
  Нуль (двійковий вміст) відстежує OpenView. }
function CleanText(const S: string): string;
var
  I, N, K: LongInt;
  C: Byte;
begin
  N := Length(S);
  for I := 1 to Length(S) do
    if S[I] = #9 then
      Inc(N, 3);
  SetLength(CleanText, N);
  K := 0;
  for I := 1 to Length(S) do
  begin
    C := Ord(S[I]);
    if C = 9 then
      for N := 1 to 4 do
      begin
        Inc(K);
        CleanText[K] := ' ';
      end
    else
    begin
      Inc(K);
      if (C < 32) or (C = 127) then
        CleanText[K] := '*'
      else
        CleanText[K] := S[I];
    end;
  end;
end;

procedure CommanderOpenView(var C: TCommander; P: LongInt);
var
  Raw, Err, Line: string;
  I, Start, N: LongInt;
begin
  if (C.Panel[P].Count = 0) or C.Panel[P].E[C.Panel[P].Cursor].IsDir then
    Exit;
  C.ViewTitle := C.Panel[P].E[C.Panel[P].Cursor].Name;
  C.ViewNote := '';
  SetLength(C.ViewLine, 0);
  C.ViewTop := 0;
  C.Viewing := True;
  Err := FsReadHead(C.Fs, CommanderCursorPath(C, P), ViewMax, Raw);
  if Err <> '' then
  begin
    C.ViewNote := Err;
    Exit;
  end;
  if Pos(#0, Raw) > 0 then
  begin
    C.ViewNote := 'двійковий файл, не показується';
    Exit;
  end;
  if C.Panel[P].E[C.Panel[P].Cursor].Size > Length(Raw) then
    C.ViewNote := 'показано початок файла: ' + OsIntToStr(Length(Raw) div 1024) + ' К';
  N := 0;
  Start := 1;
  for I := 1 to Length(Raw) + 1 do
    if (I > Length(Raw)) or (Raw[I] = #10) then
    begin
      if (I <= Length(Raw)) or (I > Start) then
      begin
        Line := Copy(Raw, Start, I - Start);
        if (Length(Line) > 0) and (Line[Length(Line)] = #13) then
          SetLength(Line, Length(Line) - 1);
        if Length(Line) > ViewLineMax then
          SetLength(Line, ViewLineMax);
        if N >= ViewLines then
          Break;
        SetLength(C.ViewLine, N + 1);
        C.ViewLine[N] := CleanText(Line);
        Inc(N);
      end;
      Start := I + 1;
    end;
end;

procedure CommanderCloseView(var C: TCommander);
begin
  C.Viewing := False;
  SetLength(C.ViewLine, 0);
end;

procedure CommanderToggleMark(var C: TCommander; P: LongInt);
begin
  if (C.Panel[P].Count = 0) or (C.Panel[P].E[C.Panel[P].Cursor].Name = '..') then
    Exit;
  C.Panel[P].Marked[C.Panel[P].Cursor] := not C.Panel[P].Marked[C.Panel[P].Cursor];
  CommanderMove(C, P, 1);
end;

procedure CommanderSwitchPanel(var C: TCommander);
begin
  C.Active := CommanderOther(C);
end;

procedure CountConflicts(var C: TCommander);
var
  I: LongInt;
begin
  C.Pend.Conflicts := 0;
  for I := 0 to C.Pend.N - 1 do
    if FsExists(C.Fs, C.Pend.Dst[I]) then
      Inc(C.Pend.Conflicts);
end;

function PanelRowH(W, H: LongInt): LongInt;
begin
  { 32x32 гліф використовуємо лише там, де він повністю вміщується. }
  if (W >= 112) and (H >= 58) then
    PanelRowH := 36
  else
    PanelRowH := 10;
end;

function CommanderHit(var C: TCommander; W, H, X, Y: LongInt; var P, Idx: LongInt): Boolean;
var
  HalfW, PW, RowH, Row: LongInt;
begin
  P := -1;
  Idx := -1;
  CommanderHit := (not C.Viewing) and (X >= 0) and (Y >= 0) and (X < W) and (Y < H);
  if not CommanderHit then
    Exit;
  HalfW := W div 2;
  if X < HalfW then
  begin
    P := 0;
    PW := HalfW;
  end
  else
  begin
    P := 1;
    PW := W - HalfW;
  end;
  RowH := PanelRowH(PW, H);
  if Y < 11 then
    Exit;
  Row := (Y - 11) div RowH;
  if (Row < (H - 22) div RowH) and (C.Panel[P].Top + Row < C.Panel[P].Count) then
    Idx := C.Panel[P].Top + Row;
end;

{ Тека, куди впаде кинуте на (P, Idx). }
function DropDir(const C: TCommander; P, Idx: LongInt): string;
begin
  DropDir := C.Panel[P].Path;
  if (Idx >= 0) and C.Panel[P].E[Idx].IsDir then
    if C.Panel[P].E[Idx].Name = '..' then
      DropDir := ParentPath(DropDir)
    else
      DropDir := JoinPath(DropDir, C.Panel[P].E[Idx].Name);
end;

{ Позначене тягнеться разом, непозначений рядок - сам. }
procedure CollectDragged(var C: TCommander; SP, SI: LongInt);
var
  I: LongInt;
begin
  C.Pend.N := 0;
  for I := 0 to C.Panel[SP].Count - 1 do
    if (C.Pend.N < PendMax) and
       (((I = SI) and not C.Panel[SP].Marked[SI]) or
        (C.Panel[SP].Marked[SI] and C.Panel[SP].Marked[I])) then
    begin
      C.Pend.Src[C.Pend.N] := JoinPath(C.Panel[SP].Path, C.Panel[SP].E[I].Name);
      Inc(C.Pend.N);
    end;
end;

function CommanderCanDrop(var C: TCommander; SP, SI, DP, DI: LongInt): Boolean;
var
  Context: TDropContext;
  Target, Src: string;
  Kind: TObjectKind;
  I: LongInt;
begin
  CommanderCanDrop := False;
  if FsReadOnly(C.Fs) or (SI < 0) or (SI >= C.Panel[SP].Count) or
     (C.Panel[SP].E[SI].Name = '..') or (DP < 0) then
    Exit;
  { Кидок на файл - це кидок у панель, де він лежить. }
  Target := DropDir(C, DP, DI);
  if Target = C.Panel[SP].Path then
    Exit;
  if C.Panel[SP].E[SI].IsDir then
    Kind := okFolder
  else
    Kind := okFile;
  DropContextInit(Context);
  for I := 0 to C.Panel[SP].Count - 1 do
    if (I = SI) or (C.Panel[SP].Marked[SI] and C.Panel[SP].Marked[I]) then
    begin
      Src := JoinPath(C.Panel[SP].Path, C.Panel[SP].E[I].Name);
      if (Target = Src) or (Copy(Target, 1, Length(Src) + 1) = Src + '/') then
        Context.IntoSelfOrDescendant := True;
    end;
  CommanderCanDrop := DropVerdictIn(Kind, okFolder, Context) <> dvDeny;
end;

function CommanderRequestDrop(var C: TCommander; SP, SI, DP, DI: LongInt): Boolean;
var
  I: LongInt;
  Target: string;
begin
  CommanderRequestDrop := False;
  C.Pend.Kind := opNone;
  if not CommanderCanDrop(C, SP, SI, DP, DI) then
    Exit;
  Target := DropDir(C, DP, DI);
  CollectDragged(C, SP, SI);
  for I := 0 to C.Pend.N - 1 do
    C.Pend.Dst[I] := JoinPath(Target, BaseName(C.Pend.Src[I]));
  C.Pend.Kind := opMove;
  CountConflicts(C);
  CommanderRequestDrop := True;
end;

{ Збирає вибрані (або елемент під курсором) у Pend.Src. }
procedure CollectSources(var C: TCommander; P: LongInt);
var
  I: LongInt;
  Any: Boolean;
begin
  C.Pend.N := 0;
  Any := False;
  for I := 0 to C.Panel[P].Count - 1 do
    if C.Panel[P].Marked[I] and (C.Pend.N < PendMax) then
    begin
      C.Pend.Src[C.Pend.N] := JoinPath(C.Panel[P].Path, C.Panel[P].E[I].Name);
      Inc(C.Pend.N);
      Any := True;
    end;
  if (not Any) and (CommanderCursorPath(C, P) <> '') then
  begin
    C.Pend.Src[0] := CommanderCursorPath(C, P);
    C.Pend.N := 1;
  end;
end;

function RequestTransfer(var C: TCommander; AKind: TOpKind): Boolean;
var
  I: LongInt;
begin
  RequestTransfer := False;
  C.Pend.Kind := opNone;
  if FsReadOnly(C.Fs) then
    Exit;
  CollectSources(C, C.Active);
  if (C.Pend.N = 0) or (C.Panel[C.Active].Path = C.Panel[CommanderOther(C)].Path) then
    Exit;
  for I := 0 to C.Pend.N - 1 do
    C.Pend.Dst[I] := JoinPath(C.Panel[CommanderOther(C)].Path, BaseName(C.Pend.Src[I]));
  C.Pend.Kind := AKind;
  CountConflicts(C);
  RequestTransfer := True;
end;

function CommanderRequestCopy(var C: TCommander): Boolean;
begin
  CommanderRequestCopy := RequestTransfer(C, opCopy);
end;

function CommanderRequestMove(var C: TCommander): Boolean;
begin
  CommanderRequestMove := RequestTransfer(C, opMove);
end;

function CommanderRequestDelete(var C: TCommander): Boolean;
var
  I: LongInt;
begin
  CommanderRequestDelete := False;
  C.Pend.Kind := opNone;
  if FsReadOnly(C.Fs) then
    Exit;
  CollectSources(C, C.Active);
  if C.Pend.N = 0 then
    Exit;
  for I := 0 to C.Pend.N - 1 do
    C.Pend.Dst[I] := '';        { адреса в Кошику вибирається при виконанні }
  C.Pend.Kind := opDelete;
  C.Pend.Conflicts := 0;
  CommanderRequestDelete := True;
end;

function CommanderRequestEmptyTrash(var C: TCommander): Boolean;
var
  L: TTrashList;
begin
  CommanderRequestEmptyTrash := False;
  C.Pend.Kind := opNone;
  if FsReadOnly(C.Fs) then
    Exit;
  if (not TrashScan(C.Fs, C.Trash, L)) or (L.N = 0) then
    Exit;
  C.TrashCount := L.N;
  C.Pend.N := 0;
  C.Pend.Conflicts := 0;
  C.Pend.Kind := opEmptyTrash;
  CommanderRequestEmptyTrash := True;
end;

function CommanderRequestMkDir(var C: TCommander; const Name: string): Boolean;
begin
  CommanderRequestMkDir := False;
  C.Pend.Kind := opNone;
  if FsReadOnly(C.Fs) then
    Exit;
  if (Name = '') or (Pos('/', Name) > 0) or (Name = '..') then
    Exit;
  C.Pend.N := 1;
  C.Pend.Src[0] := '';
  C.Pend.Dst[0] := JoinPath(C.Panel[C.Active].Path, Name);
  C.Pend.Kind := opMkDir;
  CountConflicts(C);
  CommanderRequestMkDir := True;
end;

procedure CommanderCancel(var C: TCommander);
begin
  C.Pend.Kind := opNone;
  C.Pend.N := 0;
end;

function UniqueIn(const C: TCommander; const Dir, Name: string): string;
var
  K: LongInt;
begin
  UniqueIn := JoinPath(Dir, Name);
  K := 1;
  while FsExists(C.Fs, UniqueIn) do
  begin
    UniqueIn := JoinPath(Dir, Name + '.' + OsIntToStr(K));
    Inc(K);
  end;
end;

procedure PushUndo(var C: TCommander; const B: TUndoBatch);
var
  I: LongInt;
begin
  if B.N = 0 then
    Exit;
  if C.UndoN = UndoMax then
  begin
    for I := 1 to UndoMax - 1 do
      C.UndoStack[I - 1] := C.UndoStack[I];
    Dec(C.UndoN);
  end;
  C.UndoStack[C.UndoN] := B;
  Inc(C.UndoN);
end;

function PolicyOf(const C: TCommander): TTrashPolicy;
begin
  if (C.TrashMode >= 0) and (C.TrashMode <= Ord(High(TTrashMode))) then
    PolicyOf.Mode := TTrashMode(C.TrashMode)
  else
    PolicyOf.Mode := tpWhenFull;
  PolicyOf.MaxBytes := Int64(C.TrashMaxMB) * 1024 * 1024;
  PolicyOf.MaxItems := C.TrashMaxItems;
end;

{ Застосовує політику смітника. Повертає True, якщо мету досягнуто. }
function EnforceTrash(var C: TCommander; ProtectSeq: LongInt;
  Needed, Free: Int64): Boolean;
var
  L: TTrashList;
  I, K, Failed: LongInt;
  Freed: Int64;
begin
  EnforceTrash := True;
  if not TrashScan(C.Fs, C.Trash, L) then
    Exit;
  K := C.TrashLogN;
  if K > TrashLogMax then
    K := TrashLogMax;
  for I := 0 to K - 1 do
    TrashSetSeq(L, C.TrashLogPath[I], C.TrashLogSeq[I]);
  EnforceTrash := TrashPlan(PolicyOf(C), L, Needed, Free, ProtectSeq);
  Inc(C.LastPurged, TrashPurge(C.Fs, L, Freed, Failed));
  C.LastPurgedBytes := C.LastPurgedBytes + Freed;
end;

function SourcesBytes(const C: TCommander): Int64;
var
  I: LongInt;
begin
  SourcesBytes := 0;
  for I := 0 to C.Pend.N - 1 do
    SourcesBytes := SourcesBytes + TreeBytes(C.Fs, C.Pend.Src[I]);
end;

{ Копіювання й перенесення виконуються разом "все або нічого" (vy_transfer):
  предмети, чиї імена в цілі вже зайняті, пропускаються наперед, як і раніше,
  решта йде одним пакетом; збій на будь-якому з них прибирає зроблене. }
procedure ConfirmTransfer(var C: TCommander; var B: TUndoBatch);
var
  Paths: TTransferPaths;
  Index: array[0..PendMax - 1] of LongInt;
  N, I: LongInt;
  Mode: TTransferMode;
  R: TTransferReport;
  Needed, Free: Int64;
begin
  N := 0;
  for I := 0 to C.Pend.N - 1 do
    if FsExists(C.Fs, C.Pend.Dst[I]) then
      Inc(C.LastSkipped)            { існуюче не перезаписуємо }
    else
    begin
      Paths[N] := C.Pend.Src[I];
      Index[N] := I;
      Inc(N);
    end;
  if N = 0 then
    Exit;
  Needed := 0;
  Free := -1;
  if C.Pend.Kind = opCopy then
  begin
    Mode := tmCopy;
    { Копія займає місце: якщо система знає вільне, перевіряємо, а коли бракує -
      за політикою спорожнюємо смітник (найстаріше першим). }
    Free := FsFreeBytes(C.Fs);
    if Free >= 0 then
    begin
      Needed := SourcesBytes(C);
      if (Needed > Free) and (C.TrashMode = Ord(tpWhenFull)) then
      begin
        EnforceTrash(C, 0, Needed, Free);
        Free := FsFreeBytes(C.Fs);
      end;
    end;
  end
  else
    Mode := tmRename;
  if Free < 0 then
    Needed := 0;
  R := TransferItems(C.Fs, Paths, N, ParentPath(C.Pend.Dst[Index[0]]), Mode,
    Needed, Free);
  if (R.Result <> trOk) and (R.Result <> trCommittedLeftovers) then
  begin
    C.LastFailText := 'не вдалося: ' + TransferResultName(R.Result);
    Inc(C.LastSkipped, N);          { пакет не виконано, зроблене прибрано }
    Exit;
  end;
  C.LastFailText := '';
  for I := 0 to N - 1 do
  begin
    Inc(C.LastDone);
    B.Item[B.N].Kind := C.Pend.Kind;
    B.Item[B.N].A := C.Pend.Src[Index[I]];
    B.Item[B.N].B := C.Pend.Dst[Index[I]];
    Inc(B.N);
  end;
end;

procedure CommanderConfirm(var C: TCommander);
var
  I, BatchStart: LongInt;
  B: TUndoBatch;
  D: string;
begin
  C.LastDone := 0;
  if FsReadOnly(C.Fs) then
  begin
    CommanderCancel(C);      { друга лінія захисту: дії над системою лише для читання не виконуються }
    Exit;
  end;
  C.LastSkipped := 0;
  B.N := 0;
  if C.Pend.Kind = opNone then
    Exit;
  C.LastPurged := 0;
  C.LastPurgedBytes := 0;
  if C.Pend.Kind = opEmptyTrash then
  begin
    C.LastDone := TrashEmpty(C.Fs, C.Trash, C.LastPurgedBytes, C.LastSkipped);
    C.LastPurged := C.LastDone;
    C.UndoN := 0;               { у відкладених діях були посилання на смітник }
    CommanderCancel(C);
    CommanderReload(C, 0);
    CommanderReload(C, 1);
    Exit;
  end;
  if (C.Pend.Kind = opDelete) and (not FsExists(C.Fs, C.Trash)) then
    FsMakeDir(C.Fs, C.Trash);
  BatchStart := C.TrashSeq + 1;
  if (C.Pend.Kind = opCopy) or (C.Pend.Kind = opMove) then
    ConfirmTransfer(C, B);
  for I := 0 to C.Pend.N - 1 do
  begin
    case C.Pend.Kind of
      opDelete:
        begin
          D := UniqueIn(C, C.Trash, BaseName(C.Pend.Src[I]));
          if FsMove(C.Fs, C.Pend.Src[I], D) then
          begin
            Inc(C.TrashSeq);
            C.TrashLogPath[C.TrashLogN mod TrashLogMax] := D;
            C.TrashLogSeq[C.TrashLogN mod TrashLogMax] := C.TrashSeq;
            Inc(C.TrashLogN);
            Inc(C.LastDone);
            B.Item[B.N].Kind := opMove;
            B.Item[B.N].A := C.Pend.Src[I];
            B.Item[B.N].B := D;
            Inc(B.N);
          end
          else
            Inc(C.LastSkipped);
        end;
      opMkDir:
        if FsMakeDir(C.Fs, C.Pend.Dst[I]) then
        begin
          Inc(C.LastDone);
          B.Item[B.N].Kind := opMkDir;
          B.Item[B.N].A := '';
          B.Item[B.N].B := C.Pend.Dst[I];
          Inc(B.N);
        end
        else
          Inc(C.LastSkipped);
    end;
  end;
  if (C.Pend.Kind = opDelete) and (C.TrashMode = Ord(tpLimit)) then
    EnforceTrash(C, BatchStart, 0, -1);   { щойно видалене лишаємо для "Скасувати" }
  PushUndo(C, B);
  CommanderCancel(C);
  CommanderReload(C, 0);
  CommanderReload(C, 1);
end;

function CommanderUndo(var C: TCommander): Boolean;
var
  I: LongInt;
  B: TUndoBatch;
begin
  CommanderUndo := False;
  if C.UndoN = 0 then
    Exit;
  B := C.UndoStack[C.UndoN - 1];
  Dec(C.UndoN);
  for I := B.N - 1 downto 0 do
    case B.Item[I].Kind of
      opMove: FsMove(C.Fs, B.Item[I].B, B.Item[I].A);
      opCopy: FsRemove(C.Fs, B.Item[I].B);       { копія була створена нами; тека-копія лише порожня }
      opMkDir: FsRemove(C.Fs, B.Item[I].B);
    end;
  CommanderReload(C, 0);
  CommanderReload(C, 1);
  CommanderUndo := True;
end;

function CommanderKeyDown(var C: TCommander; Key, Mods: LongInt): Boolean;
var
  Last, Page: LongInt;
begin
  CommanderKeyDown := True;
  if Mods <> 0 then
    begin CommanderKeyDown := False; Exit; end;
  if C.Viewing then
  begin
    Page := C.ViewRows - 1;
    if Page < 1 then
      Page := 1;
    Last := Length(C.ViewLine) - C.ViewRows;
    if Last < 0 then
      Last := 0;
    case Key of
      kUp: Dec(C.ViewTop);
      kDown: Inc(C.ViewTop);
      kPgUp: Dec(C.ViewTop, Page);
      kPgDn: Inc(C.ViewTop, Page);
      kHome: C.ViewTop := 0;
      kEnd: C.ViewTop := Last;
      kEsc, kBackspace, kEnter: CommanderCloseView(C);
    else
      begin CommanderKeyDown := False; Exit; end;
    end;
    if C.ViewTop > Last then
      C.ViewTop := Last;
    if C.ViewTop < 0 then
      C.ViewTop := 0;
    Exit;
  end;
  case Key of
    kUp: CommanderMove(C, C.Active, -1);
    kDown: CommanderMove(C, C.Active, 1);
    kLeft: C.Active := 0;
    kRight: C.Active := 1;
    kTab: CommanderSwitchPanel(C);
    kEnter: CommanderEnter(C, C.Active);
    kBackspace: CommanderUp(C, C.Active);
    kSpace: CommanderToggleMark(C, C.Active);
    kHome: CommanderHome(C, C.Active);
    kEnd: CommanderEndKey(C, C.Active);
    kPgUp: CommanderMove(C, C.Active, -(C.Panel[C.Active].Rows - 1));
    kPgDn: CommanderMove(C, C.Active, C.Panel[C.Active].Rows - 1);
  else
    CommanderKeyDown := False;
  end;
end;

{ ---- малювання ---- }

function SizeText(N: Int64): string;
begin
  if N < 1024 then
    SizeText := OsIntToStr(N)
  else if N < 1024 * 1024 then
    SizeText := OsIntToStr(N div 1024) + ' К'
  else
    SizeText := OsIntToStr(N div (1024 * 1024)) + ' М';
end;

procedure DrawOnePanel(var F: TFrame; X, Y, W, H: LongInt; var P: TPanel; Active: Boolean);
var
  Rows, I, RowY, Idx, RowH: LongInt;
  Plus: string;
  S, Sz: string;
  InverseIcon, UseGlyphs: Boolean;
begin
  FillRect(F, X, Y, X + W, Y + H, PatWhite);
  FrameRect(F, X, Y, X + W, Y + H, True);
  { заголовок із шляхом }
  if Active then
    FillRect(F, X + 1, Y + 1, X + W - 1, Y + 10, PatBlack);
  DrawTextUtf8(F, X + 3, Y + 1, FitTextUtf8(P.Path, W - 6), not Active);
  HLine(F, X, X + W, Y + 10, True);

  { У вузьких або низьких вікнах залишається компактний текстовий режим. }
  RowH := PanelRowH(W, H);
  UseGlyphs := RowH = 36;
  Rows := (H - 22) div RowH;
  if Rows < 0 then
    Rows := 0;
  P.Rows := Rows;

  for I := 0 to Rows - 1 do
  begin
    Idx := P.Top + I;
    if Idx >= P.Count then
      Break;
    RowY := Y + 11 + I * RowH;
    S := P.E[Idx].Name;
    if P.E[Idx].IsDir then
      S := S + '/';
    if P.Marked[Idx] then
      S := '* ' + S;
    if P.E[Idx].IsDir then
      Sz := ''
    else
      Sz := SizeText(P.E[Idx].Size);

    InverseIcon := False;
    if Idx = P.Cursor then
    begin
      if Active then
      begin
        FillRect(F, X + 1, RowY, X + W - 1, RowY + RowH, PatBlack);
        InverseIcon := UseGlyphs;
      end
      else if UseGlyphs then
        FrameRect(F, X + 1, RowY, X + W - 1, RowY + RowH, True);
    end;

    if UseGlyphs then
    begin
      DrawSystemIcon(F, X + 4, RowY + 2,
        CommanderEntryIcon(P.E[Idx]), InverseIcon);
      if Idx = P.Cursor then
      begin
        if Active then
        begin
          DrawTextUtf8(F, X + 40, RowY + 14,
            FitTextUtf8(S, W - 44 - TextWidthUtf8(Sz)), False);
          DrawTextUtf8(F, X + W - 3 - TextWidthUtf8(Sz), RowY + 14, Sz, False);
        end
        else
        begin
          DrawTextUtf8(F, X + 40, RowY + 14,
            FitTextUtf8(S, W - 44 - TextWidthUtf8(Sz)), True);
          DrawTextUtf8(F, X + W - 3 - TextWidthUtf8(Sz), RowY + 14, Sz, True);
        end;
      end
      else
      begin
        DrawTextUtf8(F, X + 40, RowY + 14,
          FitTextUtf8(S, W - 44 - TextWidthUtf8(Sz)), True);
        DrawTextUtf8(F, X + W - 3 - TextWidthUtf8(Sz), RowY + 14, Sz, True);
      end;
    end
    else
    begin
      { Компактний режим не малює гліфи за межами доступного місця. }
      if Idx = P.Cursor then
      begin
        if Active then
        begin
          DrawTextUtf8(F, X + 3, RowY + 1,
            FitTextUtf8(S, W - 8 - TextWidthUtf8(Sz)), False);
          DrawTextUtf8(F, X + W - 3 - TextWidthUtf8(Sz), RowY + 1, Sz, False);
        end
        else
        begin
          FrameRect(F, X + 1, RowY, X + W - 1, RowY + RowH, True);
          DrawTextUtf8(F, X + 3, RowY + 1,
            FitTextUtf8(S, W - 8 - TextWidthUtf8(Sz)), True);
          DrawTextUtf8(F, X + W - 3 - TextWidthUtf8(Sz), RowY + 1, Sz, True);
        end;
      end
      else
      begin
        DrawTextUtf8(F, X + 3, RowY + 1,
          FitTextUtf8(S, W - 8 - TextWidthUtf8(Sz)), True);
        DrawTextUtf8(F, X + W - 3 - TextWidthUtf8(Sz), RowY + 1, Sz, True);
      end;
    end;
  end;

  { нижній рядок: скільки елементів і скільки позначено }
  if P.More then Plus := '+' else Plus := '';
  HLine(F, X, X + W, Y + H - 11, True);
  Idx := 0;
  for I := 0 to P.Count - 1 do
    if P.Marked[I] then
      Inc(Idx);
  if PanelIsEmpty(P) then
    DrawTextUtf8(F, X + 3, Y + H - 10, 'тека порожня', True)
  else
    DrawTextUtf8(F, X + 3, Y + H - 10, OsIntToStr(P.Count) + Plus + ' ел.' +
      '  позн. ' + OsIntToStr(Idx), True);
end;

procedure DrawView(var F: TFrame; X, Y, W, H: LongInt;
  var C: TCommander);
const
  RowH = 10;
var
  I, Idx, Rows: LongInt;
  Pos_: string;
begin
  FillRect(F, X, Y, X + W, Y + H, PatWhite);
  FrameRect(F, X, Y, X + W, Y + H, True);
  FillRect(F, X + 1, Y + 1, X + W - 1, Y + 10, PatBlack);
  DrawTextUtf8(F, X + 3, Y + 1, FitTextUtf8(C.ViewTitle, W - 6), False);
  HLine(F, X, X + W, Y + 10, True);
  Rows := (H - 11 - 11) div RowH;
  if Rows < 1 then
    Rows := 1;
  C.ViewRows := Rows;
  for I := 0 to Rows - 1 do
  begin
    Idx := C.ViewTop + I;
    if Idx >= Length(C.ViewLine) then
      Break;
    DrawTextUtf8(F, X + 3, Y + 11 + I * RowH + 1, FitTextUtf8(C.ViewLine[Idx], W - 8), True);
  end;
  HLine(F, X, X + W, Y + H - 11, True);
  Pos_ := '';
  if Length(C.ViewLine) > 0 then
    Pos_ := 'рядок ' + OsIntToStr(C.ViewTop + 1) + ' з ' + OsIntToStr(Length(C.ViewLine));
  if C.ViewNote <> '' then
  begin
    if Pos_ <> '' then
      Pos_ := Pos_ + ' * ';
    Pos_ := Pos_ + C.ViewNote;
  end;
  DrawTextUtf8(F, X + 3, Y + H - 10, FitTextUtf8(Pos_, W - 6), True);
end;

{ Подвійна рамка навколо законної цілі кидка. }
procedure DrawDropHint(var F: TFrame; X, Y, W, H: LongInt; const P: TPanel; Idx: LongInt);
var
  Top, Bottom, RowH: LongInt;
begin
  Top := Y + 11;
  Bottom := Y + H - 11;
  if (Idx >= 0) and P.E[Idx].IsDir then
  begin
    RowH := PanelRowH(W, H);
    Top := Y + 11 + (Idx - P.Top) * RowH;
    Bottom := Top + RowH;
  end;
  FrameRect(F, X + 1, Top, X + W - 1, Bottom, True);
  FrameRect(F, X + 2, Top + 1, X + W - 2, Bottom - 1, True);
end;

procedure DrawCommander(var F: TFrame; X, Y, W, H: LongInt;
  var C: TCommander);
var
  HalfW: LongInt;
  Status: TFmShort;
begin
  if C.Viewing then
  begin
    DrawView(F, X, Y, W, H, C);
    Exit;
  end;
  HalfW := W div 2;
  DrawOnePanel(F, X, Y, HalfW, H, C.Panel[0], C.Active = 0);
  DrawOnePanel(F, X + HalfW, Y, W - HalfW, H, C.Panel[1], C.Active = 1);

  if C.HintPanel >= 0 then
    DrawDropHint(F, X + C.HintPanel * HalfW, Y,
      HalfW + C.HintPanel * (W - 2 * HalfW), H, C.Panel[C.HintPanel], C.HintIdx);

  { Підсумок останньої дії - у смузі під панелями. Малюємо тут, а не в
    DrawOnePanel: підсумок стосується командера цілком, не однієї панелі. }
  Status := FmStatusLine(C);
  if Status <> '' then
  begin
    { Підсумок замінює лічильники панелей, а не друкується поверх них. }
    FillRect(F, X + 1, Y + H - 11, X + W - 1, Y + H - 1, PatWhite);
    DrawTextUtf8(F, X + 3, Y + H - 10, Status, True);
  end;
end;

end.
