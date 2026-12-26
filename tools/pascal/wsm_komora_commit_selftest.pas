{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест wsm_komora_commit: запис, заміна, багато поколінь, зникнення живлення
  на кожному записі (зокрема з наполовину записаним блоком), відкат на старше
  покоління і великі файли з деревом хешів. Том у пам'яті. }
{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}
program wsm_komora_commit_selftest;

uses
  SysUtils, Classes, wsm_sha256, wsm_komora_types, wsm_komora_read, wsm_komora_write,
  wsm_komora_commit, wsm_komora_build, wsm_komora_walk;

var
  { Розмір тому: типово 1024 блоки, для глибокого дерева — більше. }
  DiskBlocks: LongInt = 1024;

type
  TDisk = record
    Data: array of Byte;
    Writes: LongInt;
    CutAt: LongInt;      { на якому записі «зникає живлення»; -1 = ніколи }
    Torn: Boolean;       { перервати посеред блока }
    Dead: Boolean;
    FailAt: LongInt;     { на якому записі пристрій відмовив один раз; -1 = ніколи }
  end;
  PDisk = ^TDisk;

var
  Disk: TDisk;
  Vol: TKmVolume;
  Work: TKmCommitWork;
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(Ok: Boolean; const What: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    WriteLn('FAIL: ', What);
    Inc(Failures);
  end;
end;

function DiskRead(Ctx: Pointer; Block: QWord; Buf: Pointer): Boolean;
begin
  if Block >= QWord(DiskBlocks) then
    Exit(False);
  Move(PDisk(Ctx)^.Data[Block * KmBlockSize], Buf^, KmBlockSize);
  Result := True;
end;

function DiskWrite(Ctx: Pointer; Block: QWord; Buf: Pointer): Boolean;
var
  D: PDisk;
begin
  D := PDisk(Ctx);
  if D^.Dead or (Block >= QWord(DiskBlocks)) then
    Exit(False);
  { Поодинокий збій: пристрій відмовляє один раз і далі працює. }
  if D^.Writes = D^.FailAt then
  begin
    Inc(D^.Writes);
    Exit(False);
  end;
  if D^.Writes = D^.CutAt then
  begin
    D^.Dead := True;
    if D^.Torn then
      Move(Buf^, D^.Data[Block * KmBlockSize], 1800);
    Exit(False);
  end;
  Inc(D^.Writes);
  Move(Buf^, D^.Data[Block * KmBlockSize], KmBlockSize);
  Result := True;
end;

function DiskFlush(Ctx: Pointer): Boolean;
begin
  Result := not PDisk(Ctx)^.Dead;
end;

function Key(const Text: string): TKmHash;
begin
  Sha256Buf(@Text[1], Length(Text), Result);
end;

function Open: LongInt;
begin
  Result := KmOpen(Vol, @DiskRead, @Disk, DiskBlocks);
end;

function Put(const Pkg, Name, Content: string): LongInt;
var
  P: Pointer;
begin
  Result := Open;
  if Result <> KmOk then
    Exit;
  P := nil;
  if Content <> '' then
    P := @Content[1];
  Result := KmPutFile(Vol, @DiskWrite, @DiskFlush, Key(Pkg), @Name[1], Length(Name),
    P, Length(Content), Work);
end;

{ Вміст заданого розміру з передбачуваним візерунком: будь-яка підміна байта
  видна в порівнянні. }
function Content(Size, Seed: LongInt): string;
var
  I: LongInt;
begin
  SetLength(Result, Size);
  for I := 1 to Size do
    Result[I] := AnsiChar(Ord('a') + ((I * 7 + Seed * 13) mod 26));
end;

{ Розкладка файла в уже відкритому томі: блоки даних і дерево. }
function FileExtent(const Pkg, Name: string; out Ext: TKmExtent): Boolean;
var
  Root: TKmBlockPtr;
  E: TKmDirEntry;
begin
  Result := False;
  if KmIndexLookup(Vol, Key(Pkg), Root) <> KmOk then
    Exit;
  if KmResolve(Vol, Root, @Name[1], Length(Name), E) <> KmOk then
    Exit;
  Result := KmOpenFile(Vol, E.Child, E.Mode, Ext) = KmOk;
end;

{ Код помилки читання всього файла: KmOk або точна причина. }
function ReadCode(const Pkg, Name: string): LongInt;
var
  Ext: TKmExtent;
  Buf: string;
  Got: QWord;
begin
  Result := KmErrCorrupt;
  if not FileExtent(Pkg, Name, Ext) then
    Exit;
  SetLength(Buf, Ext.Size);
  if Ext.Size = 0 then
    Exit(KmOk);
  Result := KmExtentRead(Vol, Ext, 0, Ext.Size, @Buf[1], Got);
  if (Result = KmOk) and (Got <> Ext.Size) then
    Result := KmErrCorrupt;
end;

{ Вміст файла пакета в уже відкритому томі; '<none>' якщо його нема. }
function Get(const Pkg, Name: string): string;
var
  Root: TKmBlockPtr;
  E: TKmDirEntry;
  X: TKmExtent;
  Got: QWord;
begin
  Result := '<none>';
  if KmIndexLookup(Vol, Key(Pkg), Root) <> KmOk then
    Exit;
  if KmResolve(Vol, Root, @Name[1], Length(Name), E) <> KmOk then
    Exit;
  if KmOpenFile(Vol, E.Child, E.Mode, X) <> KmOk then
    Exit;
  SetLength(Result, X.Size);
  if X.Size > 0 then
    if (KmExtentRead(Vol, X, 0, X.Size, @Result[1], Got) <> KmOk) or (Got <> X.Size) then
      Result := '<broken>';
end;

procedure Format_;
var
  S: TMemoryStream;
  Err: string;
  None: TKwPackages;
begin
  None := nil;
  S := TMemoryStream.Create;
  S.Size := DiskBlocks * KmBlockSize;
  FillChar(S.Memory^, S.Size, 0);
  Check(KomoraFormat(S, 0, DiskBlocks, 'commit', None, Err), 'формат: ' + Err);
  SetLength(Disk.Data, DiskBlocks * KmBlockSize);
  Move(S.Memory^, Disk.Data[0], Length(Disk.Data));
  S.Free;
  Disk.Writes := 0;
  Disk.CutAt := -1;
  Disk.Torn := False;
  Disk.Dead := False;
  Disk.FailAt := -1;
end;

procedure Basics;
var
  I: LongInt;
  Count: QWord;
  S: string;
begin
  Format_;
  Check(Put('settings', 'settings.conf', 'canvas=960x540') = KmOk, 'перший запис');
  Check((Open = KmOk) and (Vol.Slot.Generation = 2), 'покоління 2');
  Check(Get('settings', 'settings.conf') = 'canvas=960x540', 'читання після запису');
  Check(Put('note', 'note.txt', '') = KmOk, 'порожній файл');
  Check(Put('settings', 'settings.conf', 'canvas=1920x1080') = KmOk, 'заміна');
  Check(Open = KmOk, 'відкриття');
  Check(Get('settings', 'settings.conf') = 'canvas=1920x1080', 'нове значення');
  Check(Get('note', 'note.txt') = '', 'інший пакет на місці');
  { старе покоління лишається доступним: це відкат }
  Check(KmSelectRing(Vol, 1) = KmOk, 'вибір старого кільця');
  Check(Get('settings', 'settings.conf') = 'canvas=960x540', 'відкат бачить старе');

  { понад 32 покоління й понад 128 слотів }
  for I := 1 to 140 do
  begin
    Str(I, S);
    if Put('settings', 'settings.conf', S) <> KmOk then
    begin
      Check(False, 'запис ' + S);
      Break;
    end;
  end;
  Check(Open = KmOk, 'відкриття після 140');
  Check(Get('settings', 'settings.conf') = '140', 'останнє значення');
  Check((KmRingCount(Vol, Count) = KmOk) and (Count = 32), 'лишаються 32 кільця');

  { місце скінчилось: відмова, а том цілий }
  repeat
  until Put('settings', 'settings.conf', 'x') <> KmOk;
  Check(Open = KmOk, 'повний том відкривається');
  Check(Get('settings', 'settings.conf') = 'x', 'повний том читається');
  Check(Put('settings', 'settings.conf', 'y') = KmErrLimit, 'повний том відмовляє');
end;

procedure PowerCuts(Torn: Boolean);
var
  Cut, R: LongInt;
  Before: array of Byte;
  Now: string;
  Done: Boolean;
begin
  Format_;
  Check(Put('settings', 'settings.conf', 'old') = KmOk, 'підготовка');
  Check(Put('note', 'note.txt', 'memo') = KmOk, 'підготовка 2');
  Before := Copy(Disk.Data);
  Cut := 0;
  Done := False;
  repeat
    Disk.Data := Copy(Before);
    Disk.Writes := 0;
    Disk.Dead := False;
    Disk.CutAt := Cut;
    Disk.Torn := Torn;
    R := Put('settings', 'settings.conf', 'new');
    Done := R = KmOk;
    Disk.Dead := False;
    Disk.CutAt := -1;
    Check(Open = KmOk, 'том відкривається після обриву');
    Now := Get('settings', 'settings.conf');
    Check((Now = 'old') or (Now = 'new'), 'старе або нове, не інше: ' + Now);
    Check(Get('note', 'note.txt') = 'memo', 'сусідній пакет цілий');
    if Done then
      Check(Now = 'new', 'успішний запис видно');
    { після обриву можна писати далі }
    Check(Put('settings', 'settings.conf', 'more') = KmOk, 'запис після обриву');
    Check((Open = KmOk) and (Get('settings', 'settings.conf') = 'more'), 'читання після обриву');
    Inc(Cut);
  until Done or (Cut > 100);
  Check(Done and (Cut > 5), 'перебрано всі точки обриву');
end;

{ Відкат: старий вміст стає чинним і лишається таким після відкриття тому. }
procedure Rollback;
var
  Count: QWord;
begin
  Format_;
  Check(Put('settings', 'settings.conf', 'old') = KmOk, 'відкат: підготовка 1');
  Check(Put('note', 'note.txt', 'memo') = KmOk, 'відкат: підготовка 2');
  Check(Put('settings', 'settings.conf', 'new') = KmOk, 'відкат: підготовка 3');
  Check((Open = KmOk) and (Vol.Slot.Generation = 4), 'відкат: покоління 4');
  Check((KmRingCount(Vol, Count) = KmOk) and (Count = 4), 'відкат: чотири кільця');

  { Кільце 2 описує покоління 3: settings=old і note=memo. }
  Check(KmRollback(Vol, @DiskWrite, @DiskFlush, 2, Work) = KmOk, 'відкат до кільця 2');
  Check(Open = KmOk, 'відкат: том відкривається');
  Check(Vol.Slot.Generation = 5, 'відкат: нове покоління 5');
  Check(Get('settings', 'settings.conf') = 'old', 'відкат: старий вміст');
  Check(Get('note', 'note.txt') = 'memo', 'відкат: сусідній пакет цілий');
  Check((KmRingCount(Vol, Count) = KmOk) and (Count = 5), 'відкат: кільце додано');

  { Перезавантаження: том відкривається знову й бачить саме відкат. }
  Check(Open = KmOk, 'відкат: відкриття після reboot');
  Check(Get('settings', 'settings.conf') = 'old', 'відкат пережив reboot');

  { Поворот назад (redo): кільце 3 — покоління 4, settings=new. }
  Check(KmRollback(Vol, @DiskWrite, @DiskFlush, 3, Work) = KmOk, 'redo до кільця 3');
  Check((Open = KmOk) and (Vol.Slot.Generation = 6), 'redo: покоління 6');
  Check(Get('settings', 'settings.conf') = 'new', 'redo: новий вміст');

  { Після відкату том живий: запис і читання далі. }
  Check(Put('extra', 'extra.txt', 'z') = KmOk, 'запис після відкату');
  Check((Open = KmOk) and (Get('extra', 'extra.txt') = 'z'), 'читання після відкату');
  Check(Get('settings', 'settings.conf') = 'new', 'відкат не зіпсував індекс');

  { Відмова на неіснуючому кільці. }
  Check((Open = KmOk) and (KmRingCount(Vol, Count) = KmOk), 'відмова: том і кільця');
  Check(KmRollback(Vol, @DiskWrite, @DiskFlush, Count, Work) = KmErrArg,
    'відкат на неіснуюче кільце відмовляє');
  Check((Open = KmOk) and (Get('settings', 'settings.conf') = 'new'),
    'відмова у відкаті не зіпсувала том');

  { Порожній том: відкат на єдине кільце дає нове покоління без вмісту. }
  Format_;
  Check(Open = KmOk, 'порожній відкат: відкриття');
  Check(KmRollback(Vol, @DiskWrite, @DiskFlush, 0, Work) = KmOk, 'відкат порожнього тому');
  Check((Open = KmOk) and (Vol.Slot.Generation = 2), 'порожній відкат: покоління 2');
  Check(Get('settings', 'settings.conf') = '<none>', 'порожній відкат: вмісту нема');
  Check(Put('settings', 'settings.conf', 'after') = KmOk, 'порожній відкат: запис далі');
  Check((Open = KmOk) and (Get('settings', 'settings.conf') = 'after'),
    'порожній відкат: читання далі');
end;

{ Обрив живлення на кожному записі відкату: старий або відкочений стан. }
procedure RollbackCuts(Torn: Boolean);
var
  Cut, R: LongInt;
  Before: array of Byte;
  Now_: string;
  Done: Boolean;
begin
  Format_;
  Check(Put('settings', 'settings.conf', 'old') = KmOk, 'відкат-обрив: підготовка 1');
  Check(Put('note', 'note.txt', 'memo') = KmOk, 'відкат-обрив: підготовка 2');
  Check(Put('settings', 'settings.conf', 'new') = KmOk, 'відкат-обрив: підготовка 3');
  Before := Copy(Disk.Data);
  Cut := 0;
  Done := False;
  repeat
    Disk.Data := Copy(Before);
    Disk.Writes := 0;
    Disk.Dead := False;
    Disk.CutAt := Cut;
    Disk.Torn := Torn;
    Check(Open = KmOk, 'відкат-обрив: відкриття перед відкатом');
    R := KmRollback(Vol, @DiskWrite, @DiskFlush, 2, Work);
    Done := R = KmOk;
    Disk.Dead := False;
    Disk.CutAt := -1;
    Check(Open = KmOk, 'відкат-обрив: том відкривається');
    Now_ := Get('settings', 'settings.conf');
    Check((Now_ = 'old') or (Now_ = 'new'), 'відкат-обрив: старий або відкочений: ' + Now_);
    Check(Get('note', 'note.txt') = 'memo', 'відкат-обрив: сусідній пакет цілий');
    if Done then
      Check(Now_ = 'old', 'відкат-обрив: успішний відкат видно');
    { після обриву том приймає новий запис }
    Check(Put('after', 'after.txt', 'a') = KmOk, 'відкат-обрив: запис після обриву');
    Check((Open = KmOk) and (Get('after', 'after.txt') = 'a'),
      'відкат-обрив: читання після обриву');
    Inc(Cut);
  until Done or (Cut > 100);
  Check(Done and (Cut > 3), 'відкат-обрив: перебрано всі точки обриву');
end;

{ Великий файл: межа вбудованого, один блок даних, кілька блоків, дерево. }
procedure Large;
const
  Sizes: array[0..7] of LongInt = (3840, 3841, 4096, 4097, 8192, 520192, 524288, 524289);
var
  I: LongInt;
  Src, Back: string;
  Name_: string;
  Ext: TKmExtent;
begin
  for I := 0 to High(Sizes) do
  begin
    Str(Sizes[I], Name_);
    Format_;
    Src := Content(Sizes[I], I);
    Check(Put('big', 'big.bin', Src) = KmOk, 'великий файл: запис ' + Name_);
    Check(Open = KmOk, 'великий файл: відкриття ' + Name_);
    Back := Get('big', 'big.bin');
    Check(Back = Src, 'великий файл: вміст після повторного відкриття ' + Name_);
    Check(Length(Back) = Sizes[I], 'великий файл: довжина ' + Name_);
  end;

  { Заміна великого файла великим і малим, і навпаки. }
  Format_;
  Src := Content(9000, 1);
  Check(Put('big', 'big.bin', Src) = KmOk, 'великий: перший запис');
  Src := Content(5000, 2);
  Check(Put('big', 'big.bin', Src) = KmOk, 'великий: заміна великим');
  Check((Open = KmOk) and (Get('big', 'big.bin') = Src), 'великий: заміна читається');
  Src := Content(10, 3);
  Check(Put('big', 'big.bin', Src) = KmOk, 'великий: заміна малим');
  Check((Open = KmOk) and (Get('big', 'big.bin') = Src), 'великий: малий після великого');

  { Побиття байта в блоці даних мусить ловитися ланцюгом хешів. }
  Format_;
  Src := Content(3 * KmBlockSize, 4);
  Check(Put('big', 'big.bin', Src) = KmOk, 'побиття: запис');
  Check(Open = KmOk, 'побиття: том відкривається');
  Check(FileExtent('big', 'big.bin', Ext), 'побиття: заголовок файла читається');
  Disk.Data[Ext.DataBlock * KmBlockSize + 100] :=
    Disk.Data[Ext.DataBlock * KmBlockSize + 100] xor $FF;
  Check(Open = KmOk, 'побиття: том відкривається після псування');
  Check(Get('big', 'big.bin') = '<broken>', 'побиття блока даних не дає іншого вмісту');
  Check(ReadCode('big', 'big.bin') = KmErrHash, 'побиття блока даних дає KmErrHash');

  { Побиття байта в блоці дерева теж ловиться. }
  Format_;
  Src := Content(3 * KmBlockSize, 5);
  Check(Put('big', 'big.bin', Src) = KmOk, 'побиття дерева: запис');
  Check(Open = KmOk, 'побиття дерева: том відкривається');
  Check(FileExtent('big', 'big.bin', Ext), 'побиття дерева: заголовок читається');
  Check(Ext.TreeBlock <> 0, 'побиття дерева: дерево на місці');
  Disk.Data[Ext.TreeBlock * KmBlockSize + 5] :=
    Disk.Data[Ext.TreeBlock * KmBlockSize + 5] xor $FF;
  Check(Open = KmOk, 'побиття дерева: том відкривається після псування');
  Check(Get('big', 'big.bin') = '<broken>', 'побиття блока дерева не дає іншого вмісту');
  Check(ReadCode('big', 'big.bin') = KmErrHash, 'побиття блока дерева дає KmErrHash');

  { Місця не стає: відмова, том цілий. }
  Format_;
  Src := Content(1000 * KmBlockSize, 6);
  Check(Put('big', 'big.bin', Src) = KmErrLimit, 'великий файл без місця відмовляє');
  Check((Open = KmOk) and (Get('big', 'big.bin') = '<none>'),
    'відмова великого файла не зіпсувала том');
end;

{ Обрив живлення на кожному записі великого файла: старий або новий вміст. }
procedure LargeCuts(Torn: Boolean);
var
  Cut, R: LongInt;
  Before: array of Byte;
  Old_, New_, Now_: string;
  Done: Boolean;
begin
  Format_;
  Check(Put('note', 'note.txt', 'memo') = KmOk, 'великий обрив: підготовка');
  Old_ := Content(5 * KmBlockSize, 7);
  Check(Put('big', 'big.bin', Old_) = KmOk, 'великий обрив: старий файл');
  New_ := Content(4 * KmBlockSize, 8);
  Before := Copy(Disk.Data);
  Cut := 0;
  Done := False;
  repeat
    Disk.Data := Copy(Before);
    Disk.Writes := 0;
    Disk.Dead := False;
    Disk.CutAt := Cut;
    Disk.Torn := Torn;
    Check(Open = KmOk, 'великий обрив: відкриття перед записом');
    R := Put('big', 'big.bin', New_);
    Done := R = KmOk;
    Disk.Dead := False;
    Disk.CutAt := -1;
    Check(Open = KmOk, 'великий обрив: том відкривається');
    Now_ := Get('big', 'big.bin');
    Check((Now_ = Old_) or (Now_ = New_), 'великий обрив: старий або новий, не інше');
    Check(Get('note', 'note.txt') = 'memo', 'великий обрив: сусідній пакет цілий');
    if Done then
      Check(Now_ = New_, 'великий обрив: успішний запис видно');
    Check(Put('after', 'after.txt', 'a') = KmOk, 'великий обрив: запис після обриву');
    Check((Open = KmOk) and (Get('after', 'after.txt') = 'a'),
      'великий обрив: читання після обриву');
    Inc(Cut);
  until Done or (Cut > 100);
  Check(Done and (Cut > 5), 'великий обрив: перебрано всі точки обриву');
end;

{ Пристрій відмовляє рівно один раз і далі працює: KmPutFile мусить або
  повернути KmOk із новим вмістом, або помилку, але ніколи не опублікувати
  покоління, яке читач не прочитає. }
procedure SingleFailures;
var
  Cut: LongInt;
  Before: array of Byte;
  Old_, New_, Now_: string;
  R: LongInt;
  Done: Boolean;
begin
  Format_;
  Check(Put('note', 'note.txt', 'memo') = KmOk, 'один збій: підготовка');
  Old_ := Content(3 * KmBlockSize, 11);
  Check(Put('big', 'big.bin', Old_) = KmOk, 'один збій: старий файл');
  New_ := Content(3 * KmBlockSize, 12);
  Before := Copy(Disk.Data);
  Cut := 0;
  Done := False;
  repeat
    Disk.Data := Copy(Before);
    Disk.Writes := 0;
    Disk.Dead := False;
    Disk.CutAt := -1;
    Disk.FailAt := Cut;
    Check(Open = KmOk, 'один збій: відкриття перед записом');
    R := Put('big', 'big.bin', New_);
    Done := R = KmOk;
    Disk.FailAt := -1;
    Check(Open = KmOk, 'один збій: том відкривається');
    Now_ := Get('big', 'big.bin');
    Check((Now_ = Old_) or (Now_ = New_), 'один збій: старий або новий, не інше');
    if Done then
      Check(Now_ = New_, 'один збій: успішний запис видно');
    Check(ReadCode('big', 'big.bin') = KmOk, 'один збій: файл читається цілком');
    Check(Get('note', 'note.txt') = 'memo', 'один збій: сусідній пакет цілий');
    Inc(Cut);
  until Done or (Cut > 40);
  Check(Done and (Cut > 5), 'один збій: перебрано всі записи');
end;

function Remove(const Pkg, Name: string): LongInt;
begin
  Result := Open;
  if Result <> KmOk then
    Exit;
  Result := KmRemoveFile(Vol, @DiskWrite, @DiskFlush, Key(Pkg), @Name[1], Length(Name), Work);
end;

{ Кілька файлів у пакеті: сусіди переживають запис і вилучення, тека росте за
  один блок (понад 15 записів), обрив живлення лишає старий або новий стан. }
procedure ManyFiles;
var
  I, Cut: LongInt;
  Name_: string;
  Before: array of Byte;
  Done, AllKept: Boolean;

  function Kept(Skip: LongInt): Boolean;
  var
    K: LongInt;
    N_: string;
  begin
    Result := Open = KmOk;
    for K := 1 to 40 do
      if K <> Skip then
      begin
        Str(K, N_);
        Result := Result and (Get('home', 'f' + N_) = 'data ' + N_);
      end;
  end;

begin
  DiskBlocks := 8192;
  Format_;
  AllKept := True;
  for I := 1 to 40 do
  begin
    Str(I, Name_);
    AllKept := AllKept and (Put('home', 'f' + Name_, 'data ' + Name_) = KmOk);
  end;
  Check(AllKept and Kept(0), 'багато файлів: 40 записано й читаються');
  Check(Put('home', 'f7', 'other') = KmOk, 'багато файлів: заміна');
  Check((Open = KmOk) and (Get('home', 'f7') = 'other') and Kept(7),
    'багато файлів: заміна не чіпає сусідів');
  Check(Remove('home', 'f7') = KmOk, 'багато файлів: вилучення');
  Check((Open = KmOk) and (Get('home', 'f7') = '<none>') and Kept(7),
    'багато файлів: вилучено лише названий');
  Check(Remove('home', 'f7') = KmErrNotFound, 'багато файлів: вдруге нема чого вилучати');
  Check(Remove('nothing', 'f1') = KmErrNotFound, 'багато файлів: нема пакета');

  Before := Copy(Disk.Data);
  Cut := 0;
  repeat
    Disk.Data := Copy(Before);
    Disk.Writes := 0;
    Disk.Dead := False;
    Disk.CutAt := Cut;
    Done := Remove('home', 'f3') = KmOk;
    Disk.CutAt := -1;
    Disk.Dead := False;
    Check((Open = KmOk) and ((Get('home', 'f3') = 'data 3') or (Get('home', 'f3') = '<none>')),
      'обрив вилучення: старий або новий стан');
    Check(Get('home', 'f40') = 'data 40', 'обрив вилучення: сусід цілий');
    Inc(Cut);
  until Done or (Cut > 40);
  Check(Done, 'обрив вилучення: перебрано всі записи');

  AllKept := True;
  for I := 41 to 65 do
  begin
    Str(I, Name_);
    AllKept := AllKept and (Put('home', 'f' + Name_, 'x') = KmOk);
  end;
  Check(AllKept, 'багато файлів: 63 записи вміщаються (38 + 25)');
  Check(Put('home', 'zzz', 'x') = KmErrLimit, 'багато файлів: 64-й відхилено');
  Check(Put('home', 'f1', 'y') = KmOk, 'багато файлів: заміна в повній теці');
  for I := 1 to 65 do
    if I <> 7 then
    begin
      Str(I, Name_);
      Remove('home', 'f' + Name_);
    end;
  Check((Open = KmOk) and (Get('home', 'f1') = '<none>'), 'багато файлів: порожня тека');
  Check(Put('home', 'a', 'z') = KmOk, 'багато файлів: запис у порожню теку');
  Check((Open = KmOk) and (Get('home', 'a') = 'z'), 'багато файлів: читання після порожньої');
  DiskBlocks := 1024;
end;

{ Глибоке дерево: три рівні, тобто Push піднімається вище одного кроку. }
procedure DeepTree;
const
  BigBlocks = 20000;
  DataBlocks = 16385;
var
  Src: string;
  Ext: TKmExtent;
  Chunk: string;
  Got: QWord;
  At: QWord;
  I: LongInt;
begin
  DiskBlocks := BigBlocks;
  Format_;
  Src := Content(DataBlocks * KmBlockSize + 1, 13);
  Check(Put('deep', 'deep.bin', Src) = KmOk, 'глибоке дерево: запис');
  Check(Open = KmOk, 'глибоке дерево: відкриття');
  Check(FileExtent('deep', 'deep.bin', Ext), 'глибоке дерево: заголовок');
  Check(Ext.TreeLevels = 3, 'глибоке дерево: три рівні');
  SetLength(Chunk, KmBlockSize);
  for I := 0 to 2 do
  begin
    At := QWord(I) * (DataBlocks div 2) * KmBlockSize;
    Got := 0;
    Check((KmExtentRead(Vol, Ext, At, KmBlockSize, @Chunk[1], Got) = KmOk) and
      (Got = KmBlockSize), 'глибоке дерево: читання блока');
    Check(Chunk = Copy(Src, LongInt(At) + 1, KmBlockSize),
      'глибоке дерево: вміст блока збігається');
  end;
  Got := 0;
  Check((KmExtentRead(Vol, Ext, Ext.Size - 1, 1, @Chunk[1], Got) = KmOk) and (Got = 1),
    'глибоке дерево: останній байт читається');
  Check(Chunk[1] = Src[Length(Src)], 'глибоке дерево: останній байт збігається');
  DiskBlocks := 1024;
end;

{ Ущільнення до кінця: одним або двома проходами. }
function Compact: LongInt;
var
  AtStart: Boolean;
  Pass: LongInt;
begin
  for Pass := 1 to 2 do
  begin
    Result := Open;
    if Result <> KmOk then
      Exit;
    Result := KmCompact(Vol, @DiskWrite, @DiskFlush, Work, AtStart);
    if (Result <> KmOk) or AtStart then
      Exit;
  end;
end;

{ Том із кількома пакетами: малий, порожній і великий файл та багато сміття. }
procedure FillForCompact;
var
  I: LongInt;
  S: string;
begin
  Format_;
  Put('a', 'big.bin', Content(20000, 1));
  Put('a', 'small.txt', 'tiny');
  Put('b', 'empty.txt', '');
  for I := 1 to 40 do
  begin
    Str(I, S);
    Put('b', 'count.txt', S);
  end;
end;

function Intact: Boolean;
begin
  Result := (Open = KmOk) and (Get('a', 'big.bin') = Content(20000, 1)) and
    (Get('a', 'small.txt') = 'tiny') and (Get('b', 'empty.txt') = '') and
    (Get('b', 'count.txt') = '40');
end;

procedure Compaction;
var
  Before, After: QWord;
  Round, I: LongInt;
  S: string;
begin
  FillForCompact;
  Check(Intact, 'ущільнення: вихідний стан');
  Before := Vol.Slot.NextFree;
  Check(Compact = KmOk, 'ущільнення вдалося');
  Check(Intact, 'ущільнення: усе читається');
  After := Vol.Slot.NextFree;
  Check(After < Before, 'ущільнення звільнило місце');

  { багато кругів на малому томі: без ущільнення він давно б заповнився }
  for Round := 1 to 60 do
  begin
    for I := 1 to 20 do
    begin
      Str(Round * 100 + I, S);
      if Put('b', 'count.txt', S) <> KmOk then
      begin
        Check(False, 'ущільнення: запис у крузі ' + S);
        Exit;
      end;
    end;
    if Compact <> KmOk then
    begin
      Check(False, 'ущільнення: круг');
      Exit;
    end;
  end;
  Check((Open = KmOk) and (Get('b', 'count.txt') = '6020') and
    (Get('a', 'big.bin') = Content(20000, 1)), 'ущільнення: 1200 записів на 4 МіБ');
end;

{ Живлення зникає на кожному записі ущільнення по черзі, двічі: коли копія
  йде в кінець і коли на початок. }
{ Том, наповнений з хоста: підтеки, символьне посилання, великий файл і тека,
  більша за 63 записи (стеля пакета, якого пише сама система). }
procedure CompactionTree;
var
  B: TKomoraBuilder;
  R, D: TKbNode;
  I: LongInt;
  Before: RawByteString;
  Used: QWord;
begin
  B := TKomoraBuilder.Create(DiskBlocks);
  R := TKbNode.Create(KmKindDir, '');
  D := R.AddDir('bin');
  D.AddFile('run', Content(9000, 3), True);
  D.AddDir('deep').AddDir('er').AddFile('file', 'deep', False);
  R.AddSymlink('link', 'bin/run');
  D := R.AddDir('many');
  for I := 100 to 179 do
    D.AddFile('f' + IntToStr(I), IntToStr(I), False);
  R.AddDir('none');
  B.AddPackage(Key('tree'), R);
  B.Commit('tree');
  SetLength(Disk.Data, Length(B.Image));
  Move(B.Image[0], Disk.Data[0], Length(B.Image));
  B.Free;
  Disk.Writes := 0;
  Disk.CutAt := -1;
  Disk.Torn := False;
  Disk.Dead := False;
  Disk.FailAt := -1;
  Check(Open = KmOk, 'дерево: відкриття');
  Before := WalkIndex(Vol);
  Check(Pos('bin/deep/er/file', Before) > 0, 'дерево: вихідний перелік повний');
  { сміття, щоб було що звільняти }
  for I := 1 to 20 do
    Check(Put('junk', 'x', Content(5000, I)) = KmOk, 'дерево: запис поряд');
  Check(Open = KmOk, 'дерево: відкриття після записів');
  Before := WalkIndex(Vol);
  Used := Vol.Slot.NextFree;
  Check(Compact = KmOk, 'дерево: ущільнення вдалося');
  Check(Open = KmOk, 'дерево: відкриття після ущільнення');
  Check(WalkIndex(Vol) = Before, 'дерево: перелік той самий');
  Check(Vol.Slot.NextFree < Used, 'дерево: місце звільнено');
end;

procedure CompactionCuts(Torn: Boolean);
var
  BadCut: string;
  Phase, Cut, R: LongInt;
  Before: array of Byte;
  AtStart, Done: Boolean;
begin
  FillForCompact;
  for Phase := 1 to 2 do
  begin
    Before := Copy(Disk.Data);
    Cut := 0;
    repeat
      Disk.Data := Copy(Before);
      Disk.Writes := 0;
      Disk.CutAt := Cut;
      Disk.Torn := Torn;
      Disk.Dead := False;
      Check(Open = KmOk, 'обрив ущільнення: відкриття');
      R := KmCompact(Vol, @DiskWrite, @DiskFlush, Work, AtStart);
      Done := R = KmOk;
      Disk.CutAt := -1;
      Disk.Dead := False;
      if not Intact then
      begin
        Str(Cut, BadCut);
        Check(False, 'обрив ущільнення губить дані, запис ' + BadCut);
        Exit;
      end;
      Inc(Cut);
    until Done or (Cut > 2000);
    Check(Done, 'обрив ущільнення: прохід завершується');
  end;
end;

begin
  Basics;
  PowerCuts(False);
  PowerCuts(True);
  Rollback;
  RollbackCuts(False);
  RollbackCuts(True);
  Large;
  LargeCuts(False);
  LargeCuts(True);
  SingleFailures;
  DeepTree;
  ManyFiles;
  Compaction;
  CompactionTree;
  CompactionCuts(False);
  CompactionCuts(True);
  if Failures > 0 then
    Halt(1);
  WriteLn('wsm-komora-commit-selftest: PASS (', Checks, ' перевірок)');
end.
