{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест атомарного перенесення: збій на будь-якому кроці лишає вихідні
  предмети цілими, а ціль без напівготового.

  Запуск: vy_transfer_selftest --selftest }
program vy_transfer_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_fm, vy_fm_fs, vy_transfer;

type
  { Система з уколами збоїв: N-те копіювання "ламається" після того, як
    уже створило цільовий предмет (найгірший випадок: напівготове).
    Колишній підклас TFaultFs - це запис-стан і таблиця процедур, де
    ReadOnly, Copy і Remove свої. }
  TFaultFs = record
    M: TMemFs;                 { сама система в пам'яті }
    Fs: TFs;                   { таблиця процедур із уколами }
    CopyCalls: LongInt;
    FailCopyAt: LongInt;       { 0 - не ламати }
    FailRemovePath: string;    { шлях, який не видаляється }
    RO: Boolean;
  end;
  PFaultFs = ^TFaultFs;

function Go(Fs: TFs; const Src: array of string; const Dst: string;
  Mode: TTransferMode; Needed, Free: Int64): TTransferReport;
var
  P: TTransferPaths;
  I: LongInt;
begin
  for I := 0 to High(Src) do
    P[I] := Src[I];
  Go := TransferItems(Fs, P, Length(Src), Dst, Mode, Needed, Free);
end;


var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

function FaultReadOnly(Ctx: TFsContext): Boolean;
begin
  FaultReadOnly := PFaultFs(Ctx)^.RO;
end;

function FaultCopy(Ctx: TFsContext; const Src, Dst: string): Boolean;
var
  F: PFaultFs;
begin
  F := PFaultFs(Ctx);
  Inc(F^.CopyCalls);
  FaultCopy := FsCopy(MemFsAsFs(F^.M), Src, Dst);
  if FaultCopy and (F^.FailCopyAt = F^.CopyCalls) then
    FaultCopy := False;           { створено, але повідомлено про збій }
end;

function FaultRemove(Ctx: TFsContext; const P: string): Boolean;
var
  F: PFaultFs;
begin
  F := PFaultFs(Ctx);
  if (F^.FailRemovePath <> '') and (P = F^.FailRemovePath) then
    Exit(False);
  FaultRemove := FsRemove(MemFsAsFs(F^.M), P);
end;

procedure FaultFsInit(var F: TFaultFs);
begin
  FillChar(F, SizeOf(F), 0);
  MemFsInit(F.M);
  F.Fs := MemFsAsFs(F.M);
  F.Fs.Ctx := @F;                 { контекст - цей запис, а не M }
  F.Fs.ReadOnly := @FaultReadOnly;
  F.Fs.CopyEntry := @FaultCopy;
  F.Fs.Remove := @FaultRemove;
  F.FailCopyAt := 0;
end;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Failures);
  end;
end;

procedure Fresh(var F: TFaultFs);
begin
  FaultFsInit(F);
  MemFsAddDir(F.M, '/src');
  MemFsAddFile(F.M, '/src/a.txt', 10);
  MemFsAddFile(F.M, '/src/b.txt', 20);
  MemFsAddDir(F.M, '/src/dir');
  MemFsAddFile(F.M, '/src/dir/c.txt', 30);
  MemFsAddDir(F.M, '/dst');
end;

procedure TestRemoveTree;
const
  { Те саме число, що MaxTreeDepth у vy_transfer.pas:76 - воно там
    не експортоване, тож тримаємо копію й стежимо, щоб не розійтись. }
  DepthLimit = 64;
var
  Fs: TFaultFs;
  Cur: string;
  I: LongInt;
begin
  Fresh(Fs);

  { Відсутній шлях - не помилка: прибирати нічого. False тут означав би,
    що "прибери, якщо є" звітує про збій на порожньому місці. }
  Check('RemoveTree: відсутній шлях -> True', RemoveTree(Fs.Fs, '/нема/зовсім'));

  { Реальне дерево прибирається повністю. }
  FsMakeDir(Fs.Fs, '/t');
  MemFsAddFile(Fs.M, '/t/a.txt', 1);
  FsMakeDir(Fs.Fs, '/t/sub');
  MemFsAddFile(Fs.M, '/t/sub/b.txt', 1);
  Check('RemoveTree: дерево прибрано', RemoveTree(Fs.Fs, '/t'));
  Check('RemoveTree: теки більше нема', not FsExists(Fs.Fs, '/t'));

  { Занадто глибоко - чесна відмова, а не переповнення стека. }
  FsMakeDir(Fs.Fs, '/глибоко');
  Cur := '/глибоко';
  for I := 1 to DepthLimit + 2 do
  begin
    Cur := Cur + '/d';
    FsMakeDir(Fs.Fs, Cur);
  end;
  Check('RemoveTree: понад глибину -> False', not RemoveTree(Fs.Fs, '/глибоко'));
end;

procedure TestHappy;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  Fresh(Fs);
  R := Go(Fs.Fs, ['/src/a.txt', '/src/dir'], '/dst', tmCopy, 0, 0);
  Check('копіювання: результат Ok', R.Result = trOk);
  Check('копіювання: обидва предмети в цілі',
    FsExists(Fs.Fs, '/dst/a.txt') and FsExists(Fs.Fs, '/dst/dir/c.txt'));
  Check('копіювання: джерела на місці',
    FsExists(Fs.Fs, '/src/a.txt') and FsExists(Fs.Fs, '/src/dir/c.txt'));

  Fresh(Fs);
  R := Go(Fs.Fs, ['/src/a.txt', '/src/dir'], '/dst', tmMove, 0, 0);
  Check('перенесення: результат Ok', (R.Result = trOk) and (R.Done = 2));
  Check('перенесення: джерел нема',
    (not FsExists(Fs.Fs, '/src/a.txt')) and (not FsExists(Fs.Fs, '/src/dir')));
  Check('перенесення: усе в цілі',
    FsExists(Fs.Fs, '/dst/a.txt') and FsExists(Fs.Fs, '/dst/dir/c.txt'));
  Check('перенесення: сусідній файл не зачеплено', FsExists(Fs.Fs, '/src/b.txt'));
end;

procedure TestPlanRefusals;
var
  Fs: TFaultFs;
  R: TTransferReport;
  P: TTransferPaths;
begin
  Fresh(Fs);
  R := Go(Fs.Fs, [], '/dst', tmMove, 0, 0);
  Check('порожній набір', R.Result = trNothingToDo);
  { Верхня межа набору: більше за TRANSFER_MAX_ITEMS - та сама
    відмова, що й порожній набір. Без цієї перевірки 65-й предмет
    або мовчки губився, або переповнював масив. }
  R := TransferItems(Fs.Fs, P, TRANSFER_MAX_ITEMS + 1, '/dst', tmMove, 0, 0);
  Check('понад межу набору', R.Result = trNothingToDo);

  R := Go(Fs.Fs, ['/src/a.txt'], '/нема', tmMove, 0, 0);
  Check('цілі нема', R.Result = trTargetMissing);
  R := Go(Fs.Fs, ['/src/a.txt'], '/src/a.txt', tmMove, 0, 0);
  Check('ціль не каталог', R.Result = trTargetMissing);
  R := Go(Fs.Fs, ['/src/a.txt', '/src/нема.txt'], '/dst', tmMove, 0, 0);
  Check('другого джерела нема: відмова до першого копіювання',
    (R.Result = trSourceMissing) and (R.Failed = 1) and
    (not FsExists(Fs.Fs, '/dst/a.txt')) and (Fs.CopyCalls = 0));
  MemFsAddFile(Fs.M, '/dst/b.txt', 1);
  R := Go(Fs.Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('ім''я вже є в цілі: нічого не скопійовано',
    (R.Result = trTargetExists) and (R.Failed = 1) and
    (not FsExists(Fs.Fs, '/dst/a.txt')) and FsExists(Fs.Fs, '/src/a.txt'));
  MemFsAddDir(Fs.M, '/other');
  MemFsAddFile(Fs.M, '/other/a.txt', 5);
  R := Go(Fs.Fs, ['/src/a.txt', '/other/a.txt'], '/dst', tmCopy, 0, 0);
  Check('два джерела з однаковим іменем', R.Result = trDuplicateName);
  R := Go(Fs.Fs, ['/src'], '/src/dir', tmMove, 0, 0);
  Check('каталог у свого нащадка - петля', R.Result = trIntoSelf);
  R := Go(Fs.Fs, ['/src'], '/src', tmCopy, 0, 0);
  Check('каталог сам у себе - петля', R.Result = trIntoSelf);
  R := Go(Fs.Fs, ['/src/a.txt'], '/dst', tmCopy, 100, 99);
  Check('бракує місця на один байт', R.Result = trNoSpace);
  Check('після відмови за місцем нічого не створено',
    (not FsExists(Fs.Fs, '/dst/a.txt')) and (Fs.CopyCalls = 0));
  R := Go(Fs.Fs, ['/src/a.txt'], '/dst', tmCopy, 100, 100);
  Check('місця рівно стільки, скільки треба', R.Result = trOk);

  Fresh(Fs);
  Fs.RO := True;
  R := Go(Fs.Fs, ['/src/a.txt'], '/dst', tmMove, 0, 0);
  Check('система лише для читання', (R.Result = trReadOnly) and
    (Fs.CopyCalls = 0));
end;

procedure TestRollback;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  { Збій на третьому предметі: перші два вже скопійовані й мають зникнути. }
  Fresh(Fs);
  MemFsAddFile(Fs.M, '/src/e.txt', 5);
  Fs.FailCopyAt := 3;
  R := Go(Fs.Fs, ['/src/a.txt', '/src/dir', '/src/e.txt'], '/dst',
    tmMove, 0, 0);
  Check('збій на третьому: результат "зроблене прибрано"',
    (R.Result = trCopyFailed) and (R.Failed = 2));
  Check('збій: у цілі нічого не лишилося',
    (not FsExists(Fs.Fs, '/dst/a.txt')) and (not FsExists(Fs.Fs, '/dst/dir')) and
    (not FsExists(Fs.Fs, '/dst/dir/c.txt')) and (not FsExists(Fs.Fs, '/dst/e.txt')));
  Check('збій: усі джерела цілі',
    FsExists(Fs.Fs, '/src/a.txt') and FsExists(Fs.Fs, '/src/dir/c.txt') and
    FsExists(Fs.Fs, '/src/e.txt'));

  { Збій на першому: напівготовий предмет теж прибирається. }
  Fresh(Fs);
  Fs.FailCopyAt := 1;
  R := Go(Fs.Fs, ['/src/dir'], '/dst', tmMove, 0, 0);
  Check('збій на першому: ціль порожня',
    (R.Result = trCopyFailed) and (not FsExists(Fs.Fs, '/dst/dir')) and
    FsExists(Fs.Fs, '/src/dir/c.txt'));

  { Вже існуюче в цілі не чіпається відкотом. }
  Fresh(Fs);
  MemFsAddFile(Fs.M, '/dst/mine.txt', 7);
  Fs.FailCopyAt := 2;
  R := Go(Fs.Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('відкіт не зачіпає чужого в цілі',
    (R.Result = trCopyFailed) and FsExists(Fs.Fs, '/dst/mine.txt') and
    (not FsExists(Fs.Fs, '/dst/a.txt')));

  { Відкіт сам не вдається: це видно, а не мовчки ковтається. }
  Fresh(Fs);
  Fs.FailCopyAt := 2;
  Fs.FailRemovePath := '/dst/a.txt';
  R := Go(Fs.Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('не вдалося прибрати частину: окремий результат і лічильник',
    (R.Result = trRollbackIncomplete) and (R.Leftovers = 1));
  Check('при цьому джерела цілі', FsExists(Fs.Fs, '/src/a.txt') and
    FsExists(Fs.Fs, '/src/b.txt'));
end;

{ Перейменування в межах тому: швидко, і відкіт - зворотне перейменування. }
procedure TestRename;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  Fresh(Fs);
  R := Go(Fs.Fs, ['/src/a.txt', '/src/dir'], '/dst', tmRename, 0, 0);
  Check('перейменування: Ok без жодного копіювання',
    (R.Result = trOk) and (Fs.CopyCalls = 0));
  Check('перейменування: предмети в цілі, джерел нема',
    FsExists(Fs.Fs, '/dst/a.txt') and FsExists(Fs.Fs, '/dst/dir/c.txt') and
    (not FsExists(Fs.Fs, '/src/a.txt')) and (not FsExists(Fs.Fs, '/src/dir')));

  { Сусід у системі збоїв: третє перейменування не вдається - перші два
    повертаються на місце. }
  FaultFsInit(Fs);
  MemFsAddDir(Fs.M, '/s'); MemFsAddDir(Fs.M, '/d');
  MemFsAddFile(Fs.M, '/s/a', 1); MemFsAddFile(Fs.M, '/s/b', 2); MemFsAddFile(Fs.M, '/s/c', 3);
  MemFsAddFile(Fs.M, '/d/c', 9);       { ім'я зайняте - відмова вже на плані }
  R := Go(Fs.Fs, ['/s/a', '/s/b', '/s/c'], '/d', tmRename, 0, 0);
  Check('зайняте ім''я: перейменування не починалося',
    (R.Result = trTargetExists) and FsExists(Fs.Fs, '/s/a') and
    FsExists(Fs.Fs, '/s/b') and (not FsExists(Fs.Fs, '/d/a')));
end;

{ Те саме через Командер: збій другого копіювання не лишає в цілі нічого. }
procedure TestCommander;
var
  Fs: TFaultFs;
  C: TCommander;
  I: LongInt;
  Undone: Boolean;
begin
  FaultFsInit(Fs);
  MemFsAddDir(Fs.M, '/Від'); MemFsAddDir(Fs.M, '/До');
  MemFsAddFile(Fs.M, '/Від/a.txt', 1);
  MemFsAddFile(Fs.M, '/Від/b.txt', 2);
  MemFsAddFile(Fs.M, '/Від/c.txt', 3);
  MemFsAddFile(Fs.M, '/До/b.txt', 9);   { вже є: пропускається, як і раніше }
  CommanderInit(C, Fs.Fs);
  CommanderGoTo(C, 0, '/Від');
  CommanderGoTo(C, 1, '/До');
  C.Active := 0;
  for I := 1 to 3 do         { 0 - це ".." }
  begin
    C.Panel[0].Cursor := I;
    CommanderToggleMark(C, 0);
  end;
  Fs.FailCopyAt := 2;           { друге з двох копіювань ламається }
  Check('запит копіювання', CommanderRequestCopy(C) and (C.Pend.N = 3));
  CommanderConfirm(C);
  Check('Командер: збій пакета - нічого не скопійовано',
    (not FsExists(Fs.Fs, '/До/a.txt')) and (not FsExists(Fs.Fs, '/До/c.txt')) and
    (C.LastDone = 0));
  Check('Командер: існуюче в цілі не зачеплено', FsExists(Fs.Fs, '/До/b.txt'));
  Check('Командер: джерела цілі',
    FsExists(Fs.Fs, '/Від/a.txt') and FsExists(Fs.Fs, '/Від/b.txt') and
    FsExists(Fs.Fs, '/Від/c.txt'));
  Check('Командер: пропущені всі (конфлікт і невиконаний пакет)',
    C.LastSkipped = 3);
  Fs.FailCopyAt := 0;
  for I := 1 to 3 do         { позначки після виконання скинуті }
  begin
    C.Panel[0].Cursor := I;
    CommanderToggleMark(C, 0);
  end;
  Check('повторний запит без збою', CommanderRequestCopy(C));
  CommanderConfirm(C);
  { Значення в самому підписі: Check друкує лише PASS/FAIL, і без них
    не видно, ЩО саме розійшлося - файл, LastDone чи LastSkipped. }
  Check(Format('Командер: без збою копіюються два, конфлікт пропущено'
    + ' [a=%s c=%s Done=%d Skipped=%d]',
    [BoolToStr(FsExists(Fs.Fs, '/До/a.txt'), True),
     BoolToStr(FsExists(Fs.Fs, '/До/c.txt'), True),
     C.LastDone, C.LastSkipped]),
    FsExists(Fs.Fs, '/До/a.txt') and FsExists(Fs.Fs, '/До/c.txt') and (C.LastDone = 2) and
    (C.LastSkipped = 1));
  Check('Командер: Undo зберіг обидва успішні копіювання',
    (C.UndoN = 1) and (C.UndoStack[0].N = 2));
  Undone := CommanderUndo(C);
  Check('Командер: Undo прибирає обидві копії',
    Undone and (not FsExists(Fs.Fs, '/До/a.txt')) and (not FsExists(Fs.Fs, '/До/c.txt')));
end;

procedure TestLeftovers;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  { Усе скопійовано, але джерело не видаляється: дані в цілі є, втрати нема. }
  Fresh(Fs);
  Fs.FailRemovePath := '/src/a.txt';
  R := Go(Fs.Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('джерело не видалилося: "зроблено, лишилося прибрати"',
    (R.Result = trCommittedLeftovers) and (R.Leftovers = 1));
  Check('дані є і в цілі, і в джерелі: нічого не втрачено',
    FsExists(Fs.Fs, '/dst/a.txt') and FsExists(Fs.Fs, '/src/a.txt') and
    FsExists(Fs.Fs, '/dst/b.txt') and (not FsExists(Fs.Fs, '/src/b.txt')));

  { Копіювання не видаляє джерел, тож залишків у ньому не буває. }
  Fresh(Fs);
  Fs.FailRemovePath := '/src/a.txt';
  R := Go(Fs.Fs, ['/src/a.txt'], '/dst', tmCopy, 0, 0);
  Check('копіювання не торкається джерел', R.Result = trOk);
end;

procedure TestNames;
var
  R: TTransferResult;
  Seen: array of string;
  I, J: LongInt;
  Dup: Boolean;
begin
  SetLength(Seen, Ord(High(TTransferResult)) + 1);
  Dup := False;
  for R := Low(TTransferResult) to High(TTransferResult) do
    Seen[Ord(R)] := TransferResultName(R);
  for I := 0 to High(Seen) do
  begin
    if (Seen[I] = '') or (Seen[I] = 'невідомий результат') then
      Dup := True;
    for J := I + 1 to High(Seen) do
      if Seen[I] = Seen[J] then Dup := True;
  end;
  Check('кожен результат має власну назву', not Dup);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WriteLn('== Атомарне перенесення ==');
  TestHappy;
  TestPlanRefusals;
  TestRollback;
  TestRename;
  TestCommander;
  TestRemoveTree;
  TestLeftovers;
  TestNames;
  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failures);
  if Failures <> 0 then Halt(1);
end.
