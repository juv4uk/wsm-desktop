{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Атомарне перенесення: усе або нічого.

  Ідея з вивчення Lisa (docs/UI-LISA-NOTES.md, розділ про Desktop Manager):
  якщо місця не вистачило чи щось пішло не так, усе вже скопійоване
  прибирається, а вихідні предмети лишаються недоторканими.

  Порядок такий, щоб дані ніколи не опинялися лише "посередині":
    1. План: нічого не змінюється, лише перевіряється (джерело існує, ім'я
       вільне, не в себе саму, місця вистачає, імена в наборі не повторюються).
    2. Копіювання кожного предмета. Шляхи, створені цією операцією, запам'ятано.
    3. Збій копіювання: створене прибирається в зворотному порядку; джерела
       не чіпали. Прибирати можна лише те, чого до операції не існувало
       (це перевірено в плані), тому відкіт не зачепить чужих даних.
    4. Усі копії на місці, і лише тоді (для перенесення) видаляються джерела.
       Якщо видалення джерела не вдалося, дані все одно є в цілі: результат
       "зроблено, лишилося прибрати", а не втрата.

  Працює над будь-якою TFs (справжньою чи TMemFs). Нічого не кидає. }
unit vy_transfer;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_fm, vy_fm_fs;

const
  TRANSFER_MAX_ITEMS = 64;

type
  TTransferPaths = array[0..TRANSFER_MAX_ITEMS - 1] of string;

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

{ NeededBytes - скільки місця потрібно (0, якщо невідомо: перевірку пропущено);
  FreeBytes - скільки вільно. }
function TransferItems(Fs: TFs; const Sources: TTransferPaths; Count: LongInt;
  const DstDir: string; Mode: TTransferMode;
  NeededBytes, FreeBytes: Int64): TTransferReport;

{ Зрозуміла назва результату для журналу й підказок. }
function TransferResultName(R: TTransferResult): string;

{ Прибрати дерево, яке створили ми. Повертає False, якщо щось лишилося. }
function RemoveTree(Fs: TFs; const P: string): Boolean;

implementation

const
  MaxTreeDepth = 64;

function IsInside(const Inner, Outer: string): Boolean;
begin
  IsInside := (Inner = Outer) or
    ((Length(Inner) > Length(Outer)) and
     (Copy(Inner, 1, Length(Outer) + 1) = Outer + '/')) or
    (Outer = '/');
end;

function RemoveDepth(Fs: TFs; const P: string; Depth: LongInt): Boolean;
var
  E: TEntryArray;
  I: LongInt;
begin
  RemoveDepth := True;
  if not FsExists(Fs, P) then
    Exit;
  if FsIsDir(Fs, P) then
  begin
    if Depth >= MaxTreeDepth then
      begin RemoveDepth := False; Exit; end;
    if not FsList(Fs, P, E) then
      begin RemoveDepth := False; Exit; end;
    for I := 0 to High(E) do
      if (E[I].Name <> '..') and (E[I].Name <> '.') then
        if not RemoveDepth(Fs, JoinPath(P, E[I].Name), Depth + 1) then
          RemoveDepth := False;
  end;
  if not FsRemove(Fs, P) then
    RemoveDepth := False;
end;

function RemoveTree(Fs: TFs; const P: string): Boolean;
begin
  RemoveTree := RemoveDepth(Fs, P, 0);
end;

function Report(R: TTransferResult; Done, Failed, Left: LongInt): TTransferReport;
begin
  Report.Result := R;
  Report.Done := Done;
  Report.Failed := Failed;
  Report.Leftovers := Left;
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
    begin TransferItems := Report(trNothingToDo, 0, -1, 0); Exit; end;
  if FsReadOnly(Fs) then
    begin TransferItems := Report(trReadOnly, 0, -1, 0); Exit; end;
  if (not FsExists(Fs, DstDir)) or (not FsIsDir(Fs, DstDir)) then
    begin TransferItems := Report(trTargetMissing, 0, -1, 0); Exit; end;

  { 1. План: ніщо не змінюється. }
  for I := 0 to Count - 1 do
  begin
    if not FsExists(Fs, Sources[I]) then
      begin TransferItems := Report(trSourceMissing, 0, I, 0); Exit; end;
    Dst[I] := JoinPath(DstDir, BaseName(Sources[I]));
    if FsIsDir(Fs, Sources[I]) and IsInside(DstDir, Sources[I]) then
      begin TransferItems := Report(trIntoSelf, 0, I, 0); Exit; end;
    if FsExists(Fs, Dst[I]) then
      begin TransferItems := Report(trTargetExists, 0, I, 0); Exit; end;
    for J := 0 to I - 1 do
      if Dst[J] = Dst[I] then
        begin TransferItems := Report(trDuplicateName, 0, I, 0); Exit; end;
  end;
  if (NeededBytes > 0) and (NeededBytes > FreeBytes) then
    begin TransferItems := Report(trNoSpace, 0, -1, 0); Exit; end;

  { 2-3. Копіювання (чи перейменування) з відкотом. }
  Done := 0;
  for I := 0 to Count - 1 do
  begin
    if Mode = tmRename then
      Moved := FsMove(Fs, Sources[I], Dst[I])
    else
      Moved := FsCopy(Fs, Sources[I], Dst[I]);
    if not Moved then
    begin
      if Mode = tmRename then
      begin
        { Збійне перейменування могло встигнути зрушити предмет: повертаємо. }
        Left := 0;
        if FsExists(Fs, Dst[I]) and (not FsExists(Fs, Sources[I])) then
          if not FsMove(Fs, Dst[I], Sources[I]) then
            Inc(Left);
        for J := I - 1 downto 0 do
          if not FsMove(Fs, Dst[J], Sources[J]) then
            Inc(Left);
        if Left > 0 then
          begin TransferItems := Report(trRollbackIncomplete, Done, I, Left); Exit; end;
        TransferItems := Report(trCopyFailed, 0, I, 0); Exit;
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
        begin TransferItems := Report(trRollbackIncomplete, Done, I, Left); Exit; end;
      TransferItems := Report(trCopyFailed, 0, I, 0); Exit;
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
    begin TransferItems := Report(trCommittedLeftovers, Done, -1, Left); Exit; end;
  TransferItems := Report(trOk, Done, -1, 0);
end;

function TransferResultName(R: TTransferResult): string;
begin
  case R of
    trOk: TransferResultName := 'виконано';
    trNothingToDo: TransferResultName := 'нічого переносити';
    trReadOnly: TransferResultName := 'система лише для читання';
    trSourceMissing: TransferResultName := 'вихідного предмета нема';
    trTargetMissing: TransferResultName := 'цільового каталогу нема';
    trTargetExists: TransferResultName := 'у цілі вже є предмет із таким іменем';
    trDuplicateName: TransferResultName := 'два предмети мають однакове ім''я';
    trIntoSelf: TransferResultName := 'каталог не можна покласти в себе';
    trNoSpace: TransferResultName := 'бракує місця';
    trCopyFailed: TransferResultName := 'збій копіювання, зроблене прибрано';
    trRollbackIncomplete: TransferResultName := 'збій копіювання, частину зробленого прибрати не вдалося';
    trCommittedLeftovers: TransferResultName := 'перенесено, але частину джерел прибрати не вдалося';
  else
    TransferResultName := 'невідомий результат';
  end;
end;

end.
