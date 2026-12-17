{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Атомарне перенесення: усе або нічого.

  Ідея з вивчення Lisa (docs/UI-LISA-NOTES.md, розділ про Desktop Manager):
  якщо місця не вистачило чи щось пішло не так, усе вже скопійоване
  прибирається, а вихідні предмети лишаються недоторканими.

  Порядок такий, щоб дані ніколи не опинялися лише «посередині»:
    1. План: нічого не змінюється, лише перевіряється (джерело існує, ім'я
       вільне, не в себе саму, місця вистачає, імена в наборі не повторюються).
    2. Копіювання кожного предмета. Шляхи, створені цією операцією, запам'ятано.
    3. Збій копіювання: створене прибирається в зворотному порядку; джерела
       не чіпали. Прибирати можна лише те, чого до операції не існувало
       (це перевірено в плані), тому відкіт не зачепить чужих даних.
    4. Усі копії на місці, і лише тоді (для перенесення) видаляються джерела.
       Якщо видалення джерела не вдалося, дані все одно є в цілі: результат
       «зроблено, лишилося прибрати», а не втрата.

  Працює над будь-якою TFs (справжньою чи TMemFs). Нічого не кидає. }
unit vy_transfer;

{$mode objfpc}{$H+}

interface

uses
  vy_fm;

const
  TRANSFER_MAX_ITEMS = 64;
  { Мітки результатів перенесення мають скінченний набір значень, а не довільний текст інтерфейсу. }
  TRANSFER_RESULT_LABEL_MAX = 127;

type
  TTransferPaths = array[0..TRANSFER_MAX_ITEMS - 1] of string;
  TTransferResultLabel = string[TRANSFER_RESULT_LABEL_MAX];

  { tmRename: перейменування в межах одного тому (як Fs.Move); швидке, без копій.
    Відкіт це зворотне перейменування. }
  TTransferMode = (tmCopy, tmMove, tmRename);

  TTransferResult = (
    trOk,                 { усе виконано }
    trNothingToDo,        { порожній набір або більше за TRANSFER_MAX_ITEMS }
    trReadOnly,           { система лише для читання }
    trSourceMissing,      { одного з джерел нема }
    trTargetMissing,      { цільового каталогу нема або це не каталог }
    trTargetExists,       { у цілі вже є предмет із таким іменем }
    trDuplicateName,      { два джерела мають однакове ім'я }
    trIntoSelf,           { каталог у себе чи свого нащадка }
    trNoSpace,            { бракує місця }
    trCopyFailed,         { збій копіювання; створене прибрано, джерела цілі }
    trRollbackIncomplete, { збій копіювання, і частину створеного прибрати не вдалося }
    trCommittedLeftovers  { усе скопійовано, але частину джерел видалити не вдалося }
  );

  TTransferReport = record
    Result: TTransferResult;
    Done: LongInt;        { скільки предметів успішно скопійовано }
    Failed: LongInt;      { індекс предмета, що не пішов (-1, якщо нема) }
    Leftovers: LongInt;   { скільки шляхів не вдалося прибрати }
  end;

{ NeededBytes — скільки місця потрібно (0, якщо невідомо: перевірку пропущено);
  FreeBytes — скільки вільно. }
function TransferItems(Fs: TFs; const Sources: TTransferPaths; Count: LongInt;
  const DstDir: string; Mode: TTransferMode;
  NeededBytes, FreeBytes: Int64): TTransferReport;

{ Зрозуміла назва результату для журналу й підказок. }
function TransferResultName(R: TTransferResult): TTransferResultLabel;

{ Прибрати дерево, яке створили ми. Повертає False, якщо щось лишилося. }
function RemoveTree(Fs: TFs; const P: string): Boolean;

implementation

const
  MaxTreeDepth = 64;

function IsInside(const Inner, Outer: string): Boolean;
begin
  Result := (Inner = Outer) or
    ((Length(Inner) > Length(Outer)) and
     (Copy(Inner, 1, Length(Outer) + 1) = Outer + '/')) or
    (Outer = '/');
end;

function RemoveDepth(Fs: TFs; const P: string; Depth: LongInt): Boolean;
var
  E: TEntryArray;
  I, PageItems: LongInt;
  More, PageFailed: Boolean;
  ChildPath: string;
begin
  Result := True;
  if not Fs.Exists(P) then
    Exit;
  if Fs.IsDir(P) then
  begin
    if Depth >= MaxTreeDepth then
      Exit(False);
    repeat
      if not Fs.List(P, E) then
        Exit(False);
      { Вкладений List змінює Truncated, тому ознаку сторінки зберігаємо перед рекурсією. }
      More := Fs.Truncated;
      PageItems := 0;
      PageFailed := False;
      for I := 0 to High(E) do
        if (E[I].Name <> '..') and (E[I].Name <> '.') then
        begin
          Inc(PageItems);
          ChildPath := JoinPath(P, E[I].Name);
          if (not RemoveDepth(Fs, ChildPath, Depth + 1)) or Fs.Exists(ChildPath) then
            PageFailed := True;
        end;
      if PageFailed then
        Exit(False);
      if not More then
        Break;
      { Сторінка без записів не дає поступу; не зациклюємося на ній. }
      if PageItems = 0 then
        Exit(False);
    until False;
  end;
  if not Fs.Remove(P) then
    Result := False;
end;

function RemoveTree(Fs: TFs; const P: string): Boolean;
begin
  Result := RemoveDepth(Fs, P, 0);
end;

function Report(R: TTransferResult; Done, Failed, Left: LongInt): TTransferReport;
begin
  Result.Result := R;
  Result.Done := Done;
  Result.Failed := Failed;
  Result.Leftovers := Left;
end;

function TransferItems(Fs: TFs; const Sources: TTransferPaths; Count: LongInt;
  const DstDir: string; Mode: TTransferMode;
  NeededBytes, FreeBytes: Int64): TTransferReport;
var
  Dst: TTransferPaths;
  I, J, Done, Left: LongInt;
  Cleaned, Leftover, Moved: Boolean;
begin
  if (Count <= 0) or (Count > TRANSFER_MAX_ITEMS) then
    Exit(Report(trNothingToDo, 0, -1, 0));
  if Fs.ReadOnly then
    Exit(Report(trReadOnly, 0, -1, 0));
  if (not Fs.Exists(DstDir)) or (not Fs.IsDir(DstDir)) then
    Exit(Report(trTargetMissing, 0, -1, 0));

  { 1. План: ніщо не змінюється. }
  for I := 0 to Count - 1 do
  begin
    if not Fs.Exists(Sources[I]) then
      Exit(Report(trSourceMissing, 0, I, 0));
    Dst[I] := JoinPath(DstDir, BaseName(Sources[I]));
    if Fs.IsDir(Sources[I]) and IsInside(DstDir, Sources[I]) then
      Exit(Report(trIntoSelf, 0, I, 0));
    if Fs.Exists(Dst[I]) then
      Exit(Report(trTargetExists, 0, I, 0));
    for J := 0 to I - 1 do
      if Dst[J] = Dst[I] then
        Exit(Report(trDuplicateName, 0, I, 0));
  end;
  if (NeededBytes > 0) and (NeededBytes > FreeBytes) then
    Exit(Report(trNoSpace, 0, -1, 0));

  { 2–3. Копіювання (чи перейменування) з відкотом. }
  Done := 0;
  for I := 0 to Count - 1 do
  begin
    if Mode = tmRename then
      Moved := Fs.Move(Sources[I], Dst[I])
    else
      Moved := Fs.Copy(Sources[I], Dst[I]);
    if not Moved then
    begin
      if Mode = tmRename then
      begin
        { Збійне перейменування могло встигнути зрушити предмет: повертаємо. }
        Left := 0;
        if Fs.Exists(Dst[I]) and (not Fs.Exists(Sources[I])) then
          if not Fs.Move(Dst[I], Sources[I]) then
            Inc(Left);
        for J := I - 1 downto 0 do
          if not Fs.Move(Dst[J], Sources[J]) then
            Inc(Left);
        if Left > 0 then
          Exit(Report(trRollbackIncomplete, Done, I, Left));
        Exit(Report(trCopyFailed, 0, I, 0));
      end;
      { Прибираємо у зворотному порядку те, що створили; частково створений
        сам предмет теж: до операції його не було. }
      Left := 0;
      for J := I downto 0 do
      begin
        Cleaned := RemoveTree(Fs, Dst[J]);
        if not Cleaned then
          Inc(Left);
      end;
      if Left > 0 then
        Exit(Report(trRollbackIncomplete, Done, I, Left));
      Exit(Report(trCopyFailed, 0, I, 0));
    end;
    Inc(Done);
  end;

  { 4. Усе скопійовано: для перенесення прибираємо джерела. }
  Left := 0;
  if Mode = tmMove then
    for I := 0 to Count - 1 do
    begin
      Leftover := not RemoveTree(Fs, Sources[I]);
      if Leftover then
        Inc(Left);
    end;
  if Left > 0 then
    Exit(Report(trCommittedLeftovers, Done, -1, Left));
  Result := Report(trOk, Done, -1, 0);
end;

function TransferResultName(R: TTransferResult): TTransferResultLabel;
begin
  case R of
    trOk: Result := 'виконано';
    trNothingToDo: Result := 'нічого переносити';
    trReadOnly: Result := 'система лише для читання';
    trSourceMissing: Result := 'вихідного предмета нема';
    trTargetMissing: Result := 'цільового каталогу нема';
    trTargetExists: Result := 'у цілі вже є предмет із таким іменем';
    trDuplicateName: Result := 'два предмети мають однакове ім''я';
    trIntoSelf: Result := 'каталог не можна покласти в себе';
    trNoSpace: Result := 'бракує місця';
    trCopyFailed: Result := 'збій копіювання, зроблене прибрано';
    trRollbackIncomplete: Result := 'збій копіювання, частину зробленого прибрати не вдалося';
    trCommittedLeftovers: Result := 'перенесено, але частину джерел прибрати не вдалося';
  else
    Result := 'невідомий результат';
  end;
end;

end.
