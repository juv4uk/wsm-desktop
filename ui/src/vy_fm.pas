{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вишня Командер: двопанельний файловий менеджер як програма системи (ADR 0015).
  Тут лише модель і малювання, без виклику файлової системи ОС: джерело файлів це
  абстрактний клас TFs. Для перевірок є TMemFs у пам'яті; справжню файлову систему
  підключатимуть системними викликами пізніше й лише в QEMU.

  Безпека за замовчуванням: жодна дія не виконується без підтвердження (Request, потім
  Confirm); існуючі файли ніколи не перезаписуються (конфлікти пропускаються й
  рахуються); "видалити" це переміщення в Кошик; кожну дію можна скасувати (Undo).
  Ідея двох панелей належить класичним менеджерам; код написано з нуля.
}
unit vy_fm;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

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

  { Джерело файлів. Шляхи з '/', корінь '/'. }
  TFs = class
  public
    { Лише читання: Командер не пропонує й не виконує жодних дій над такою системою. }
    function ReadOnly: Boolean; virtual;
    { Останній List віддав не всі записи (їх більше за EntryMax). }
    function Truncated: Boolean; virtual;
    { Перші Max байтів звичайного файла для перегляду. Повертає '' або опис помилки; ніколи не
      пише й не виконує. За замовчуванням перегляд недоступний. }
    function ReadHead(const P: string; Max: LongInt; out Text: string): string; virtual;
    function List(const Dir: string; out E: TEntryArray): Boolean; virtual; abstract;
    function Exists(const P: string): Boolean; virtual; abstract;
    function IsDir(const P: string): Boolean; virtual; abstract;
    function MakeDir(const P: string): Boolean; virtual; abstract;
    { Копіює файл або каталог із вмістом; не перезаписує існуюче. }
    function Copy(const Src, Dst: string): Boolean; virtual; abstract;
    function Move(const Src, Dst: string): Boolean; virtual; abstract;
    { Остаточне видалення (порожній каталог або файл); Командер користується ним лише
      для скасування власного створення. }
    function Remove(const P: string): Boolean; virtual; abstract;
    { Скільки байтів вільно; -1, якщо система цього не знає (тоді місце не перевіряється). }
    function FreeBytes: Int64; virtual;
  end;

  { Читач вмісту з-поза пам'яті (ядро: файли «Комори»). '' або опис помилки. }
  TMemFsRead = function(const P: string; Max: LongInt; out Text: string): string;

  { Запис змін поза пам'яттю; False, якщо не вдалося - тоді й у пам'яті нічого
    не міняється. Move отримує і теку з усім вмістом, Copy - лише файл. }
  TMemFsPath = function(const P: string): Boolean;
  TMemFsPair = function(const Src, Dst: string): Boolean;

  { Файлова система в пам'яті для перевірок. З Locked і OnRead — показ файлів, що
    лежать деінде: список тут, вміст віддає читач. }
  TMemFs = class(TFs)
  private
    FPath: array of string;
    FDir: array of Boolean;
    FSize: array of Int64;
    function Find(const P: string): LongInt;
    procedure Put(const P: string; ADir: Boolean; ASize: Int64);
  public
    Locked: Boolean;          { лише читання: Командер не пропонує дій }
    OnRead: TMemFsRead;       { nil = демонстраційний вміст }
    OnRemove: TMemFsPath;     { nil = зміни лишаються тільки в пам'яті }
    OnMove: TMemFsPair;
    OnCopy: TMemFsPair;
    OnMkDir: TMemFsPath;
    constructor Create;
    function ReadOnly: Boolean; override;
    procedure AddFile(const P: string; ASize: Int64);
    procedure AddDir(const P: string);
    { Додає файл або оновлює розмір наявного. }
    procedure SetFile(const P: string; ASize: Int64);
    function ReadHead(const P: string; Max: LongInt; out Text: string): string; override;
    function List(const Dir: string; out E: TEntryArray): Boolean; override;
    function Exists(const P: string): Boolean; override;
    function IsDir(const P: string): Boolean; override;
    function MakeDir(const P: string): Boolean; override;
    function Copy(const Src, Dst: string): Boolean; override;
    function Move(const Src, Dst: string): Boolean; override;
    function Remove(const P: string): Boolean; override;
    function Count: LongInt;
  end;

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

  TCommander = class
  public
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
    constructor Create(AFs: TFs);
    procedure Reload(P: LongInt);
    procedure GoTo_(P: LongInt; const Path: string);
    function Other: LongInt;
    function CursorPath(P: LongInt): string;
    { Рух і вибір }
    procedure Move(P, Delta: LongInt);
    procedure Home(P: LongInt);
    procedure EndKey(P: LongInt);
    procedure Enter(P: LongInt);        { у каталог або нагору через ".."; на файлі відкриває перегляд }
    procedure OpenView(P: LongInt);
    procedure CloseView;
    procedure Up(P: LongInt);           { на рівень вище }
    procedure ToggleMark(P: LongInt);
    procedure SwitchPanel;
    { Миша. X, Y - від лівого верхнього кута вмісту розміром W на H.
      Idx = -1: у панелі, але повз рядки. }
    function Hit(W, H, X, Y: LongInt; out P, Idx: LongInt): Boolean;
    { Перетягнути рядок SI панелі SP на рядок DI панелі DP (DI = -1: у теку
      самої панелі). Рішення ухвалює vy_drop ще до дії. }
    function CanDrop(SP, SI, DP, DI: LongInt): Boolean;
    function RequestDrop(SP, SI, DP, DI: LongInt): Boolean;
    { Дії: Request збирає перелік і конфлікти, Confirm виконує, Cancel відкидає. }
    function RequestCopy: Boolean;
    function RequestMove: Boolean;
    function RequestDelete: Boolean;
    function RequestMkDir(const Name: string): Boolean;
    { Спорожнення смітника назавжди; виконується після Confirm і не скасовується. }
    function RequestEmptyTrash: Boolean;
    procedure Confirm;
    procedure Cancel;
    function Undo: Boolean;
    function KeyDown(Key, Mods: LongInt): Boolean;
  end;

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
procedure DrawCommander(var F: TFrame; X, Y, W, H: LongInt; C: TCommander);

{ Порядок назв за українською абеткою. }
function NameLess(const A, B: string): Boolean;

implementation

uses
  vy_system_icons, vy_transfer, vy_trash, vy_drop;

function PanelIsEmpty(const P: TPanel): Boolean;
begin
  Result := (P.Count = 0) or ((P.Count = 1) and (P.E[0].Name = '..'));
end;

function FmStatusLineOf(const FailText: TFmShort; Done, Skipped: LongInt): TFmShort;
begin
  if FailText <> '' then
    Exit(FailText);
  if (Done > 0) or (Skipped > 0) then
  begin
    Result := 'виконано ' + OsIntToStr(Done);
    if Skipped > 0 then
      Result := Result + ', пропущено ' + OsIntToStr(Skipped);
    Exit;
  end;
  Result := '';
end;

function FmStatusLine(const C: TCommander): TFmShort;
begin
  Result := FmStatusLineOf(C.LastFailText, C.LastDone, C.LastSkipped);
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
    Result := '/' + Name
  else
    Result := D + '/' + Name;
end;

function ParentPath(const P: string): string;
var
  I: LongInt;
begin
  Result := '/';
  for I := Length(P) downto 1 do
    if P[I] = '/' then
    begin
      if I > 1 then
        Result := Copy(P, 1, I - 1);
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
      Exit(Copy(P, I + 1, Last - I));
  Result := Copy(P, 1, Last);
end;

{ ---- TMemFs ---- }

function TFs.ReadOnly: Boolean;
begin
  Result := False;
end;

function TFs.Truncated: Boolean;
begin
  Result := False;
end;

function TFs.ReadHead(const P: string; Max: LongInt; out Text: string): string;
begin
  Text := '';
  Result := 'перегляд недоступний';
end;

function TMemFs.ReadHead(const P: string; Max: LongInt; out Text: string): string;
begin
  Text := '';
  Result := '';
  if (Find(P) < 0) or IsDir(P) then
    Exit('немає такого файла');
  if Assigned(OnRead) then
    Exit(OnRead(P, Max, Text));
  Text := 'Демонстраційний файл ' + P + #10 + 'Вміст у пам''яті не зберігається.' + #10 + 'Їжак, ґанок, єнот, щука, юшка, яблуко.' + #10;
  if Length(Text) > Max then
    SetLength(Text, Max);
end;

function TMemFs.ReadOnly: Boolean;
begin
  Result := Locked;
end;

constructor TMemFs.Create;
begin
  inherited Create;
  SetLength(FPath, 1);
  SetLength(FDir, 1);
  SetLength(FSize, 1);
  FPath[0] := '/';
  FDir[0] := True;
  FSize[0] := 0;
end;

function TMemFs.Find(const P: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(FPath) do
    if FPath[I] = P then
      Exit(I);
  Result := -1;
end;

procedure TMemFs.Put(const P: string; ADir: Boolean; ASize: Int64);
var
  N: LongInt;
begin
  N := Length(FPath);
  SetLength(FPath, N + 1);
  SetLength(FDir, N + 1);
  SetLength(FSize, N + 1);
  FPath[N] := P;
  FDir[N] := ADir;
  FSize[N] := ASize;
end;

procedure TMemFs.AddFile(const P: string; ASize: Int64);
begin
  if Find(P) < 0 then
    Put(P, False, ASize);
end;

procedure TMemFs.SetFile(const P: string; ASize: Int64);
var
  I: LongInt;
begin
  I := Find(P);
  if I < 0 then
    AddFile(P, ASize)
  else
    FSize[I] := ASize;
end;

procedure TMemFs.AddDir(const P: string);
begin
  if Find(P) < 0 then
    Put(P, True, 0);
end;

function TMemFs.Count: LongInt;
begin
  Result := Length(FPath);
end;

function TMemFs.List(const Dir: string; out E: TEntryArray): Boolean;
var
  I, N: LongInt;
begin
  SetLength(E, 0);
  I := Find(Dir);
  if (I < 0) or (not FDir[I]) then
    Exit(False);
  for I := 1 to High(FPath) do
    if (FPath[I] <> '') and (ParentPath(FPath[I]) = Dir) then
    begin
      N := Length(E);
      SetLength(E, N + 1);
      E[N].Name := BaseName(FPath[I]);
      E[N].IsDir := FDir[I];
      E[N].Size := FSize[I];
    end;
  Result := True;
end;

function TMemFs.Exists(const P: string): Boolean;
begin
  Result := Find(P) >= 0;
end;

function TMemFs.IsDir(const P: string): Boolean;
var
  I: LongInt;
begin
  I := Find(P);
  Result := (I >= 0) and FDir[I];
end;

function TMemFs.MakeDir(const P: string): Boolean;
begin
  if Exists(P) or (not IsDir(ParentPath(P))) then
    Exit(False);
  if Assigned(OnMkDir) and not OnMkDir(P) then
    Exit(False);
  Put(P, True, 0);
  Result := True;
end;

function TMemFs.Copy(const Src, Dst: string): Boolean;
var
  I, N: LongInt;
  Old: array of string;
  OldDir: array of Boolean;
  OldSize: array of Int64;
begin
  Result := False;
  I := Find(Src);
  if (I < 0) or Exists(Dst) or (not IsDir(ParentPath(Dst))) then
    Exit;
  { каталог не копіюється сам у себе }
  if FDir[I] and ((Dst = Src) or (System.Copy(Dst, 1, Length(Src) + 1) = Src + '/')) then
    Exit;
  SetLength(Old, Length(FPath));
  SetLength(OldDir, Length(FPath));
  SetLength(OldSize, Length(FPath));
  for N := 0 to High(FPath) do
  begin
    Old[N] := FPath[N];
    OldDir[N] := FDir[N];
    OldSize[N] := FSize[N];
  end;
  for N := 0 to High(Old) do
    if (Old[N] = Src) or (System.Copy(Old[N], 1, Length(Src) + 1) = Src + '/') then
    begin
      { Записуємо по одному: теки перед вмістом, бо вони додані раніше. }
      if OldDir[N] then
      begin
        if Assigned(OnMkDir) and
           not OnMkDir(Dst + System.Copy(Old[N], Length(Src) + 1, Length(Old[N]))) then
          Exit;
      end
      else if Assigned(OnCopy) and
         not OnCopy(Old[N], Dst + System.Copy(Old[N], Length(Src) + 1, Length(Old[N]))) then
        Exit;
      Put(Dst + System.Copy(Old[N], Length(Src) + 1, Length(Old[N])), OldDir[N], OldSize[N]);
    end;
  Result := True;
end;

function TMemFs.Move(const Src, Dst: string): Boolean;
var
  I, N: LongInt;
begin
  Result := False;
  I := Find(Src);
  if (I <= 0) or Exists(Dst) or (not IsDir(ParentPath(Dst))) then
    Exit;
  if FDir[I] and ((Dst = Src) or (System.Copy(Dst, 1, Length(Src) + 1) = Src + '/')) then
    Exit;
  if Assigned(OnMove) and not OnMove(Src, Dst) then
    Exit;
  for N := 1 to High(FPath) do
    if (FPath[N] = Src) or (System.Copy(FPath[N], 1, Length(Src) + 1) = Src + '/') then
      FPath[N] := Dst + System.Copy(FPath[N], Length(Src) + 1, Length(FPath[N]));
  Result := True;
end;

function TMemFs.Remove(const P: string): Boolean;
var
  I, N: LongInt;
begin
  Result := False;
  I := Find(P);
  if I <= 0 then
    Exit;
  if FDir[I] then
    for N := 1 to High(FPath) do
      if ParentPath(FPath[N]) = P then
        Exit;                  { непорожній каталог не видаляється }
  if Assigned(OnRemove) and not OnRemove(P) then
    Exit;
  for N := I to High(FPath) - 1 do
  begin
    FPath[N] := FPath[N + 1];
    FDir[N] := FDir[N + 1];
    FSize[N] := FSize[N + 1];
  end;
  SetLength(FPath, Length(FPath) - 1);
  SetLength(FDir, Length(FDir) - 1);
  SetLength(FSize, Length(FSize) - 1);
  Result := True;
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
    $0491: Result := $0433 * 4 + 1;  { ґ після г }
    $0454: Result := $0435 * 4 + 1;  { є після е }
    $0451: Result := $0435 * 4 + 2;  { ё }
    $0456: Result := $0438 * 4 + 1;  { і після и }
    $0457: Result := $0438 * 4 + 2;  { ї після і }
  else
    Result := Cp * 4;
  end;
end;

{ Апостроф (три написання) у порядку назв не важить, як у словнику. }
function NextLetter(const S: string; var P: LongInt; out Cp: LongInt): Boolean;
begin
  Cp := 0;
  while P <= Length(S) do
  begin
    Cp := NextCodePoint(S, P);
    if (Cp <> $27) and (Cp <> $2019) and (Cp <> $02BC) then
      Exit(True);
  end;
  Result := False;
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
      Exit(Ca < Cb);
  until False;
  { Спільний початок збігся: коротший іде першим. Літери однакові, а різняться
    лише апострофи чи регістр: порядок за байтами, щоб він був сталий. }
  if Ha <> Hb then
    Exit(Hb);
  Result := A < B;
end;

function LessEntry(const A, B: TEntry): Boolean;
begin
  if A.IsDir <> B.IsDir then
    Exit(A.IsDir);
  Result := NameLess(A.Name, B.Name);
end;

{ Розширення з крапкою; без SysUtils. }
function DotExt(const Name: string): string;
var
  I: LongInt;
begin
  for I := Length(Name) downto 1 do
    if Name[I] = '.' then
      Exit(Copy(Name, I, Length(Name) - I + 1));
  Result := '';
end;

function CommanderEntryIcon(const E: TEntry): LongInt;
var
  Ext: string;
begin
  if E.IsDir then
  begin
    if E.Name = '..' then
      Exit(SystemIconBack);
    Exit(SystemIconFolder);
  end;
  Ext := OsLowerCase(DotExt(E.Name));
  if (Ext = '.png') or (Ext = '.jpg') or (Ext = '.jpeg') or
     (Ext = '.gif') or (Ext = '.bmp') or (Ext = '.webp') or
     (Ext = '.svg') or (Ext = '.pbm') or (Ext = '.tif') or
     (Ext = '.tiff') or (Ext = '.ico') or (Ext = '.avif') or
     (Ext = '.heic') then
    Exit(SystemIconImage);
  if (Ext = '.wav') or (Ext = '.mp3') or (Ext = '.flac') or
     (Ext = '.ogg') or (Ext = '.opus') or (Ext = '.m4a') or
     (Ext = '.mid') or (Ext = '.aac') or (Ext = '.aif') or
     (Ext = '.aiff') or (Ext = '.wma') or (Ext = '.ape') or
     (Ext = '.amr') then
    Exit(SystemIconAudio);
  if (Ext = '.mp4') or (Ext = '.mkv') or (Ext = '.webm') or
     (Ext = '.avi') or (Ext = '.mov') or (Ext = '.mpeg') or
     (Ext = '.mpg') or (Ext = '.m4v') or (Ext = '.3gp') or
     (Ext = '.3g2') or (Ext = '.wmv') or (Ext = '.flv') then
    Exit(SystemIconVideo);
  if (Ext = '.zip') or (Ext = '.tar') or (Ext = '.gz') or
     (Ext = '.xz') or (Ext = '.7z') or (Ext = '.rar') or
     (Ext = '.bz2') or (Ext = '.zst') or (Ext = '.tgz') or
     (Ext = '.tbz') or (Ext = '.tbz2') or (Ext = '.txz') or
     (Ext = '.lz') or (Ext = '.lzma') or (Ext = '.lz4') or
     (Ext = '.br') or (Ext = '.deb') or (Ext = '.rpm') or
     (Ext = '.pkg') or (Ext = '.apk') or (Ext = '.appimage') then
    Exit(SystemIconArchive);
  if (Ext = '.iso') or (Ext = '.img') or (Ext = '.dmg') or
     (Ext = '.vhd') or (Ext = '.vhdx') or (Ext = '.qcow2') then
    Exit(SystemIconStorage);
  Result := SystemIconDocument;
end;

constructor TCommander.Create(AFs: TFs);
begin
  HintPanel := -1;
  inherited Create;
  Fs := AFs;
  Trash := '/Кошик';
  Active := 0;
  Panel[0].Path := '/';
  Panel[1].Path := '/';
  Panel[0].Rows := 12;
  Panel[1].Rows := 12;
  UndoN := 0;
  Pend.Kind := opNone;
  TrashMode := TrashModePref;
  TrashMaxMB := TrashMaxMBPref;
  TrashMaxItems := TrashMaxItemsPref;
  TrashSeq := 0;
  TrashLogN := 0;
  Reload(0);
  Reload(1);
end;

function TCommander.Other: LongInt;
begin
  Result := 1 - Active;
end;

procedure TCommander.Reload(P: LongInt);
var
  L: TEntryArray;
  I, J, N: LongInt;
  T: TEntry;
begin
  if not Fs.List(Panel[P].Path, L) then
  begin
    Panel[P].Path := '/';
    Fs.List('/', L);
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
  if Panel[P].Path <> '/' then
  begin
    SetLength(Panel[P].E, Length(L) + 1);
    Panel[P].E[0].Name := '..';
    Panel[P].E[0].IsDir := True;
    Panel[P].E[0].Size := 0;
    N := 1;
  end
  else
    SetLength(Panel[P].E, Length(L));
  for I := 0 to High(L) do
    Panel[P].E[N + I] := L[I];
  Panel[P].Count := Length(Panel[P].E);
  Panel[P].More := Fs.Truncated;
  if Panel[P].Count > EntryMax then
  begin
    Panel[P].Count := EntryMax;
    Panel[P].More := True;
  end;
  FillChar(Panel[P].Marked, SizeOf(Panel[P].Marked), 0);
  if Panel[P].Cursor >= Panel[P].Count then
    Panel[P].Cursor := Panel[P].Count - 1;
  if Panel[P].Cursor < 0 then
    Panel[P].Cursor := 0;
  Panel[P].Top := 0;
  Move(P, 0);
end;

procedure TCommander.GoTo_(P: LongInt; const Path: string);
begin
  Panel[P].Path := Path;
  Panel[P].Cursor := 0;
  Reload(P);
end;

function TCommander.CursorPath(P: LongInt): string;
begin
  Result := '';
  if (Panel[P].Count = 0) or (Panel[P].E[Panel[P].Cursor].Name = '..') then
    Exit;
  Result := JoinPath(Panel[P].Path, Panel[P].E[Panel[P].Cursor].Name);
end;

procedure TCommander.Move(P, Delta: LongInt);
begin
  with Panel[P] do
  begin
    Cursor := Cursor + Delta;
    if Cursor >= Count then Cursor := Count - 1;
    if Cursor < 0 then Cursor := 0;
    if Cursor < Top then Top := Cursor;
    if Rows < 1 then Rows := 1;
    if Cursor >= Top + Rows then Top := Cursor - Rows + 1;
  end;
end;

procedure TCommander.Home(P: LongInt);
begin
  Move(P, -Panel[P].Count);
end;

procedure TCommander.EndKey(P: LongInt);
begin
  Move(P, Panel[P].Count);
end;

procedure TCommander.Up(P: LongInt);
var
  Old: string;
  I: LongInt;
begin
  if Panel[P].Path = '/' then
    Exit;
  Old := BaseName(Panel[P].Path);
  Panel[P].Path := ParentPath(Panel[P].Path);
  Panel[P].Cursor := 0;
  Reload(P);
  for I := 0 to Panel[P].Count - 1 do
    if Panel[P].E[I].Name = Old then
    begin
      Panel[P].Cursor := I;
      Break;
    end;
  Move(P, 0);
end;

procedure TCommander.Enter(P: LongInt);
begin
  if Panel[P].Count = 0 then
    Exit;
  if Panel[P].E[Panel[P].Cursor].Name = '..' then
    Up(P)
  else if Panel[P].E[Panel[P].Cursor].IsDir then
    GoTo_(P, CursorPath(P))
  else
    OpenView(P);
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
  SetLength(Result, N);
  K := 0;
  for I := 1 to Length(S) do
  begin
    C := Ord(S[I]);
    if C = 9 then
      for N := 1 to 4 do
      begin
        Inc(K);
        Result[K] := ' ';
      end
    else
    begin
      Inc(K);
      if (C < 32) or (C = 127) then
        Result[K] := '*'
      else
        Result[K] := S[I];
    end;
  end;
end;

procedure TCommander.OpenView(P: LongInt);
var
  Raw, Err, Line: string;
  I, Start, N: LongInt;
begin
  if (Panel[P].Count = 0) or Panel[P].E[Panel[P].Cursor].IsDir then
    Exit;
  ViewTitle := Panel[P].E[Panel[P].Cursor].Name;
  ViewNote := '';
  SetLength(ViewLine, 0);
  ViewTop := 0;
  Viewing := True;
  Err := Fs.ReadHead(CursorPath(P), ViewMax, Raw);
  if Err <> '' then
  begin
    ViewNote := Err;
    Exit;
  end;
  if Pos(#0, Raw) > 0 then
  begin
    ViewNote := 'двійковий файл, не показується';
    Exit;
  end;
  if Panel[P].E[Panel[P].Cursor].Size > Length(Raw) then
    ViewNote := 'показано початок файла: ' + OsIntToStr(Length(Raw) div 1024) + ' К';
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
        SetLength(ViewLine, N + 1);
        ViewLine[N] := CleanText(Line);
        Inc(N);
      end;
      Start := I + 1;
    end;
end;

procedure TCommander.CloseView;
begin
  Viewing := False;
  SetLength(ViewLine, 0);
end;

procedure TCommander.ToggleMark(P: LongInt);
begin
  if (Panel[P].Count = 0) or (Panel[P].E[Panel[P].Cursor].Name = '..') then
    Exit;
  Panel[P].Marked[Panel[P].Cursor] := not Panel[P].Marked[Panel[P].Cursor];
  Move(P, 1);
end;

procedure TCommander.SwitchPanel;
begin
  Active := Other;
end;

procedure CountConflicts(C: TCommander);
var
  I: LongInt;
begin
  C.Pend.Conflicts := 0;
  for I := 0 to C.Pend.N - 1 do
    if C.Fs.Exists(C.Pend.Dst[I]) then
      Inc(C.Pend.Conflicts);
end;

function PanelRowH(W, H: LongInt): LongInt;
begin
  { 32x32 гліф використовуємо лише там, де він повністю вміщується. }
  if (W >= 112) and (H >= 58) then
    Result := 36
  else
    Result := 10;
end;

function TCommander.Hit(W, H, X, Y: LongInt; out P, Idx: LongInt): Boolean;
var
  HalfW, PW, RowH, Row: LongInt;
begin
  P := -1;
  Idx := -1;
  Result := (not Viewing) and (X >= 0) and (Y >= 0) and (X < W) and (Y < H);
  if not Result then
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
  if (Row < (H - 22) div RowH) and (Panel[P].Top + Row < Panel[P].Count) then
    Idx := Panel[P].Top + Row;
end;

{ Тека, куди впаде кинуте на (P, Idx). }
function DropDir(C: TCommander; P, Idx: LongInt): string;
begin
  Result := C.Panel[P].Path;
  if (Idx >= 0) and C.Panel[P].E[Idx].IsDir then
    if C.Panel[P].E[Idx].Name = '..' then
      Result := ParentPath(Result)
    else
      Result := JoinPath(Result, C.Panel[P].E[Idx].Name);
end;

{ Позначене тягнеться разом, непозначений рядок - сам. }
procedure CollectDragged(C: TCommander; SP, SI: LongInt);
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

function TCommander.CanDrop(SP, SI, DP, DI: LongInt): Boolean;
var
  Context: TDropContext;
  Target, Src: string;
  Kind: TObjectKind;
  I: LongInt;
begin
  Result := False;
  if Fs.ReadOnly or (SI < 0) or (SI >= Panel[SP].Count) or
     (Panel[SP].E[SI].Name = '..') or (DP < 0) then
    Exit;
  { Кидок на файл - це кидок у панель, де він лежить. }
  Target := DropDir(Self, DP, DI);
  if Target = Panel[SP].Path then
    Exit;
  if Panel[SP].E[SI].IsDir then
    Kind := okFolder
  else
    Kind := okFile;
  DropContextInit(Context);
  for I := 0 to Panel[SP].Count - 1 do
    if (I = SI) or (Panel[SP].Marked[SI] and Panel[SP].Marked[I]) then
    begin
      Src := JoinPath(Panel[SP].Path, Panel[SP].E[I].Name);
      if (Target = Src) or (Copy(Target, 1, Length(Src) + 1) = Src + '/') then
        Context.IntoSelfOrDescendant := True;
    end;
  Result := DropVerdictIn(Kind, okFolder, Context) <> dvDeny;
end;

function TCommander.RequestDrop(SP, SI, DP, DI: LongInt): Boolean;
var
  I: LongInt;
  Target: string;
begin
  Result := False;
  Pend.Kind := opNone;
  if not CanDrop(SP, SI, DP, DI) then
    Exit;
  Target := DropDir(Self, DP, DI);
  CollectDragged(Self, SP, SI);
  for I := 0 to Pend.N - 1 do
    Pend.Dst[I] := JoinPath(Target, BaseName(Pend.Src[I]));
  Pend.Kind := opMove;
  CountConflicts(Self);
  Result := True;
end;

{ Збирає вибрані (або елемент під курсором) у Pend.Src. }
procedure CollectSources(C: TCommander; P: LongInt);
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
  if (not Any) and (C.CursorPath(P) <> '') then
  begin
    C.Pend.Src[0] := C.CursorPath(P);
    C.Pend.N := 1;
  end;
end;

function RequestTransfer(C: TCommander; AKind: TOpKind): Boolean;
var
  I: LongInt;
begin
  Result := False;
  C.Pend.Kind := opNone;
  if C.Fs.ReadOnly then
    Exit;
  CollectSources(C, C.Active);
  if (C.Pend.N = 0) or (C.Panel[C.Active].Path = C.Panel[C.Other].Path) then
    Exit;
  for I := 0 to C.Pend.N - 1 do
    C.Pend.Dst[I] := JoinPath(C.Panel[C.Other].Path, BaseName(C.Pend.Src[I]));
  C.Pend.Kind := AKind;
  CountConflicts(C);
  Result := True;
end;

function TCommander.RequestCopy: Boolean;
begin
  Result := RequestTransfer(Self, opCopy);
end;

function TCommander.RequestMove: Boolean;
begin
  Result := RequestTransfer(Self, opMove);
end;

function TCommander.RequestDelete: Boolean;
var
  I: LongInt;
begin
  Result := False;
  Pend.Kind := opNone;
  if Fs.ReadOnly then
    Exit;
  CollectSources(Self, Active);
  if Pend.N = 0 then
    Exit;
  for I := 0 to Pend.N - 1 do
    Pend.Dst[I] := '';        { адреса в Кошику вибирається при виконанні }
  Pend.Kind := opDelete;
  Pend.Conflicts := 0;
  Result := True;
end;

function TCommander.RequestEmptyTrash: Boolean;
var
  L: TTrashList;
begin
  Result := False;
  Pend.Kind := opNone;
  if Fs.ReadOnly then
    Exit;
  if (not TrashScan(Fs, Trash, L)) or (L.N = 0) then
    Exit;
  TrashCount := L.N;
  Pend.N := 0;
  Pend.Conflicts := 0;
  Pend.Kind := opEmptyTrash;
  Result := True;
end;

function TCommander.RequestMkDir(const Name: string): Boolean;
begin
  Result := False;
  Pend.Kind := opNone;
  if Fs.ReadOnly then
    Exit;
  if (Name = '') or (Pos('/', Name) > 0) or (Name = '..') then
    Exit;
  Pend.N := 1;
  Pend.Src[0] := '';
  Pend.Dst[0] := JoinPath(Panel[Active].Path, Name);
  Pend.Kind := opMkDir;
  CountConflicts(Self);
  Result := True;
end;

procedure TCommander.Cancel;
begin
  Pend.Kind := opNone;
  Pend.N := 0;
end;

function UniqueIn(C: TCommander; const Dir, Name: string): string;
var
  K: LongInt;
begin
  Result := JoinPath(Dir, Name);
  K := 1;
  while C.Fs.Exists(Result) do
  begin
    Result := JoinPath(Dir, Name + '.' + OsIntToStr(K));
    Inc(K);
  end;
end;

procedure PushUndo(C: TCommander; const B: TUndoBatch);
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

function TFs.FreeBytes: Int64;
begin
  Result := -1;
end;

function PolicyOf(C: TCommander): TTrashPolicy;
begin
  if (C.TrashMode >= 0) and (C.TrashMode <= Ord(High(TTrashMode))) then
    Result.Mode := TTrashMode(C.TrashMode)
  else
    Result.Mode := tpWhenFull;
  Result.MaxBytes := Int64(C.TrashMaxMB) * 1024 * 1024;
  Result.MaxItems := C.TrashMaxItems;
end;

{ Застосовує політику смітника. Повертає True, якщо мету досягнуто. }
function EnforceTrash(C: TCommander; ProtectSeq: LongInt;
  Needed, Free: Int64): Boolean;
var
  L: TTrashList;
  I, K, Failed: LongInt;
  Freed: Int64;
begin
  Result := True;
  if not TrashScan(C.Fs, C.Trash, L) then
    Exit;
  K := C.TrashLogN;
  if K > TrashLogMax then
    K := TrashLogMax;
  for I := 0 to K - 1 do
    TrashSetSeq(L, C.TrashLogPath[I], C.TrashLogSeq[I]);
  Result := TrashPlan(PolicyOf(C), L, Needed, Free, ProtectSeq);
  Inc(C.LastPurged, TrashPurge(C.Fs, L, Freed, Failed));
  C.LastPurgedBytes := C.LastPurgedBytes + Freed;
end;

function SourcesBytes(C: TCommander): Int64;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to C.Pend.N - 1 do
    Result := Result + TreeBytes(C.Fs, C.Pend.Src[I]);
end;

{ Копіювання й перенесення виконуються разом "все або нічого" (vy_transfer):
  предмети, чиї імена в цілі вже зайняті, пропускаються наперед, як і раніше,
  решта йде одним пакетом; збій на будь-якому з них прибирає зроблене. }
procedure ConfirmTransfer(C: TCommander; var B: TUndoBatch);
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
    if C.Fs.Exists(C.Pend.Dst[I]) then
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
    Free := C.Fs.FreeBytes;
    if Free >= 0 then
    begin
      Needed := SourcesBytes(C);
      if (Needed > Free) and (C.TrashMode = Ord(tpWhenFull)) then
      begin
        EnforceTrash(C, 0, Needed, Free);
        Free := C.Fs.FreeBytes;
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

procedure TCommander.Confirm;
var
  I, BatchStart: LongInt;
  B: TUndoBatch;
  D: string;
begin
  LastDone := 0;
  if Fs.ReadOnly then
  begin
    Cancel;      { друга лінія захисту: дії над системою лише для читання не виконуються }
    Exit;
  end;
  LastSkipped := 0;
  B.N := 0;
  if Pend.Kind = opNone then
    Exit;
  LastPurged := 0;
  LastPurgedBytes := 0;
  if Pend.Kind = opEmptyTrash then
  begin
    LastDone := TrashEmpty(Fs, Trash, LastPurgedBytes, LastSkipped);
    LastPurged := LastDone;
    UndoN := 0;               { у відкладених діях були посилання на смітник }
    Cancel;
    Reload(0);
    Reload(1);
    Exit;
  end;
  if (Pend.Kind = opDelete) and (not Fs.Exists(Trash)) then
    Fs.MakeDir(Trash);
  BatchStart := TrashSeq + 1;
  if (Pend.Kind = opCopy) or (Pend.Kind = opMove) then
    ConfirmTransfer(Self, B);
  for I := 0 to Pend.N - 1 do
  begin
    case Pend.Kind of
      opDelete:
        begin
          D := UniqueIn(Self, Trash, BaseName(Pend.Src[I]));
          if Fs.Move(Pend.Src[I], D) then
          begin
            Inc(TrashSeq);
            TrashLogPath[TrashLogN mod TrashLogMax] := D;
            TrashLogSeq[TrashLogN mod TrashLogMax] := TrashSeq;
            Inc(TrashLogN);
            Inc(LastDone);
            B.Item[B.N].Kind := opMove;
            B.Item[B.N].A := Pend.Src[I];
            B.Item[B.N].B := D;
            Inc(B.N);
          end
          else
            Inc(LastSkipped);
        end;
      opMkDir:
        if Fs.MakeDir(Pend.Dst[I]) then
        begin
          Inc(LastDone);
          B.Item[B.N].Kind := opMkDir;
          B.Item[B.N].A := '';
          B.Item[B.N].B := Pend.Dst[I];
          Inc(B.N);
        end
        else
          Inc(LastSkipped);
    end;
  end;
  if (Pend.Kind = opDelete) and (TrashMode = Ord(tpLimit)) then
    EnforceTrash(Self, BatchStart, 0, -1);   { щойно видалене лишаємо для "Скасувати" }
  PushUndo(Self, B);
  Cancel;
  Reload(0);
  Reload(1);
end;

function TCommander.Undo: Boolean;
var
  I: LongInt;
  B: TUndoBatch;
begin
  Result := False;
  if UndoN = 0 then
    Exit;
  B := UndoStack[UndoN - 1];
  Dec(UndoN);
  for I := B.N - 1 downto 0 do
    case B.Item[I].Kind of
      opMove: Fs.Move(B.Item[I].B, B.Item[I].A);
      opCopy: Fs.Remove(B.Item[I].B);       { копія була створена нами; тека-копія лише порожня }
      opMkDir: Fs.Remove(B.Item[I].B);
    end;
  Reload(0);
  Reload(1);
  Result := True;
end;

function TCommander.KeyDown(Key, Mods: LongInt): Boolean;
var
  Last, Page: LongInt;
begin
  Result := True;
  if Mods <> 0 then
    Exit(False);
  if Viewing then
  begin
    Page := ViewRows - 1;
    if Page < 1 then
      Page := 1;
    Last := Length(ViewLine) - ViewRows;
    if Last < 0 then
      Last := 0;
    case Key of
      kUp: Dec(ViewTop);
      kDown: Inc(ViewTop);
      kPgUp: Dec(ViewTop, Page);
      kPgDn: Inc(ViewTop, Page);
      kHome: ViewTop := 0;
      kEnd: ViewTop := Last;
      kEsc, kBackspace, kEnter: CloseView;
    else
      Exit(False);
    end;
    if ViewTop > Last then
      ViewTop := Last;
    if ViewTop < 0 then
      ViewTop := 0;
    Exit;
  end;
  case Key of
    kUp: Move(Active, -1);
    kDown: Move(Active, 1);
    kLeft: Active := 0;
    kRight: Active := 1;
    kTab: SwitchPanel;
    kEnter: Enter(Active);
    kBackspace: Up(Active);
    kSpace: ToggleMark(Active);
    kHome: Home(Active);
    kEnd: EndKey(Active);
    kPgUp: Move(Active, -(Panel[Active].Rows - 1));
    kPgDn: Move(Active, Panel[Active].Rows - 1);
  else
    Result := False;
  end;
end;

{ ---- малювання ---- }

function SizeText(N: Int64): string;
begin
  if N < 1024 then
    Result := OsIntToStr(N)
  else if N < 1024 * 1024 then
    Result := OsIntToStr(N div 1024) + ' К'
  else
    Result := OsIntToStr(N div (1024 * 1024)) + ' М';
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

procedure DrawView(var F: TFrame; X, Y, W, H: LongInt; C: TCommander);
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

procedure DrawCommander(var F: TFrame; X, Y, W, H: LongInt; C: TCommander);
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
