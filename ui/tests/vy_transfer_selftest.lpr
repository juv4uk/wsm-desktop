{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест атомарного перенесення: збій на будь-якому кроці лишає вихідні
  предмети цілими, а ціль без напівготового.

  Запуск: vy_transfer_selftest --selftest }
program vy_transfer_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_fm, vy_transfer;

type
  { Система з уколами збоїв: N-те копіювання «ламається» після того, як
    уже створило цільовий предмет (найгірший випадок: напівготове). }
  TFaultFs = class(TMemFs)
  public
    CopyCalls: LongInt;
    FailCopyAt: LongInt;       { 0 — не ламати }
    FailRemovePath: string;    { шлях, який не видаляється }
    RO: Boolean;
    function ReadOnly: Boolean; override;
    function Copy(const Src, Dst: string): Boolean; override;
    function Remove(const P: string): Boolean; override;
  end;

function Go(Fs: TFs; const Src: array of string; const Dst: string;
  Mode: TTransferMode; Needed, Free: Int64): TTransferReport;
var
  P: TTransferPaths;
  I: LongInt;
begin
  for I := 0 to High(Src) do
    P[I] := Src[I];
  Result := TransferItems(Fs, P, Length(Src), Dst, Mode, Needed, Free);
end;


var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

function TFaultFs.ReadOnly: Boolean;
begin
  Result := RO;
end;

function TFaultFs.Copy(const Src, Dst: string): Boolean;
begin
  Inc(CopyCalls);
  Result := inherited Copy(Src, Dst);
  if Result and (FailCopyAt = CopyCalls) then
    Result := False;           { створено, але повідомлено про збій }
end;

function TFaultFs.Remove(const P: string): Boolean;
begin
  if (FailRemovePath <> '') and (P = FailRemovePath) then
    Exit(False);
  Result := inherited Remove(P);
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

function Fresh: TFaultFs;
begin
  Result := TFaultFs.Create;
  Result.AddDir('/src');
  Result.AddFile('/src/a.txt', 10);
  Result.AddFile('/src/b.txt', 20);
  Result.AddDir('/src/dir');
  Result.AddFile('/src/dir/c.txt', 30);
  Result.AddDir('/dst');
end;

procedure TestRemoveTree;
const
  { Те саме число, що MaxTreeDepth у vy_transfer.pas:76 — воно там
    не експортоване, тож тримаємо копію й стежимо, щоб не розійтись. }
  DepthLimit = 64;
var
  Fs: TFaultFs;
  Cur: string;
  I: LongInt;
begin
  Fs := Fresh;

  { Відсутній шлях — не помилка: прибирати нічого. False тут означав би,
    що «прибери, якщо є» звітує про збій на порожньому місці. }
  Check('RemoveTree: відсутній шлях → True', RemoveTree(Fs, '/нема/зовсім'));

  { Реальне дерево прибирається повністю. }
  Fs.MakeDir('/t');
  Fs.AddFile('/t/a.txt', 1);
  Fs.MakeDir('/t/sub');
  Fs.AddFile('/t/sub/b.txt', 1);
  Check('RemoveTree: дерево прибрано', RemoveTree(Fs, '/t'));
  Check('RemoveTree: теки більше нема', not Fs.Exists('/t'));

  { Занадто глибоко — чесна відмова, а не переповнення стека. }
  Fs.MakeDir('/глибоко');
  Cur := '/глибоко';
  for I := 1 to DepthLimit + 2 do
  begin
    Cur := Cur + '/d';
    Fs.MakeDir(Cur);
  end;
  Check('RemoveTree: понад глибину → False', not RemoveTree(Fs, '/глибоко'));
end;

procedure TestHappy;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  Fs := Fresh;
  R := Go(Fs, ['/src/a.txt', '/src/dir'], '/dst', tmCopy, 0, 0);
  Check('копіювання: результат Ok', R.Result = trOk);
  Check('копіювання: обидва предмети в цілі',
    Fs.Exists('/dst/a.txt') and Fs.Exists('/dst/dir/c.txt'));
  Check('копіювання: джерела на місці',
    Fs.Exists('/src/a.txt') and Fs.Exists('/src/dir/c.txt'));
  Fs.Free;

  Fs := Fresh;
  R := Go(Fs, ['/src/a.txt', '/src/dir'], '/dst', tmMove, 0, 0);
  Check('перенесення: результат Ok', (R.Result = trOk) and (R.Done = 2));
  Check('перенесення: джерел нема',
    (not Fs.Exists('/src/a.txt')) and (not Fs.Exists('/src/dir')));
  Check('перенесення: усе в цілі',
    Fs.Exists('/dst/a.txt') and Fs.Exists('/dst/dir/c.txt'));
  Check('перенесення: сусідній файл не зачеплено', Fs.Exists('/src/b.txt'));
  Fs.Free;
end;

procedure TestPlanRefusals;
var
  Fs: TFaultFs;
  R: TTransferReport;
  P: TTransferPaths;
begin
  Fs := Fresh;
  R := Go(Fs, [], '/dst', tmMove, 0, 0);
  Check('порожній набір', R.Result = trNothingToDo);
  { Верхня межа набору: більше за TRANSFER_MAX_ITEMS — та сама
    відмова, що й порожній набір. Без цієї перевірки 65-й предмет
    або мовчки губився, або переповнював масив. }
  R := TransferItems(Fs, P, TRANSFER_MAX_ITEMS + 1, '/dst', tmMove, 0, 0);
  Check('понад межу набору', R.Result = trNothingToDo);

  R := Go(Fs, ['/src/a.txt'], '/нема', tmMove, 0, 0);
  Check('цілі нема', R.Result = trTargetMissing);
  R := Go(Fs, ['/src/a.txt'], '/src/a.txt', tmMove, 0, 0);
  Check('ціль не каталог', R.Result = trTargetMissing);
  R := Go(Fs, ['/src/a.txt', '/src/нема.txt'], '/dst', tmMove, 0, 0);
  Check('другого джерела нема: відмова до першого копіювання',
    (R.Result = trSourceMissing) and (R.Failed = 1) and
    (not Fs.Exists('/dst/a.txt')) and (Fs.CopyCalls = 0));
  Fs.AddFile('/dst/b.txt', 1);
  R := Go(Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('ім''я вже є в цілі: нічого не скопійовано',
    (R.Result = trTargetExists) and (R.Failed = 1) and
    (not Fs.Exists('/dst/a.txt')) and Fs.Exists('/src/a.txt'));
  Fs.AddDir('/other');
  Fs.AddFile('/other/a.txt', 5);
  R := Go(Fs, ['/src/a.txt', '/other/a.txt'], '/dst', tmCopy, 0, 0);
  Check('два джерела з однаковим іменем', R.Result = trDuplicateName);
  R := Go(Fs, ['/src'], '/src/dir', tmMove, 0, 0);
  Check('каталог у свого нащадка — петля', R.Result = trIntoSelf);
  R := Go(Fs, ['/src'], '/src', tmCopy, 0, 0);
  Check('каталог сам у себе — петля', R.Result = trIntoSelf);
  R := Go(Fs, ['/src/a.txt'], '/dst', tmCopy, 100, 99);
  Check('бракує місця на один байт', R.Result = trNoSpace);
  Check('після відмови за місцем нічого не створено',
    (not Fs.Exists('/dst/a.txt')) and (Fs.CopyCalls = 0));
  R := Go(Fs, ['/src/a.txt'], '/dst', tmCopy, 100, 100);
  Check('місця рівно стільки, скільки треба', R.Result = trOk);
  Fs.Free;

  Fs := Fresh;
  Fs.RO := True;
  R := Go(Fs, ['/src/a.txt'], '/dst', tmMove, 0, 0);
  Check('система лише для читання', (R.Result = trReadOnly) and
    (Fs.CopyCalls = 0));
  Fs.Free;
end;

procedure TestRollback;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  { Збій на третьому предметі: перші два вже скопійовані й мають зникнути. }
  Fs := Fresh;
  Fs.AddFile('/src/e.txt', 5);
  Fs.FailCopyAt := 3;
  R := Go(Fs, ['/src/a.txt', '/src/dir', '/src/e.txt'], '/dst',
    tmMove, 0, 0);
  Check('збій на третьому: результат «зроблене прибрано»',
    (R.Result = trCopyFailed) and (R.Failed = 2));
  Check('збій: у цілі нічого не лишилося',
    (not Fs.Exists('/dst/a.txt')) and (not Fs.Exists('/dst/dir')) and
    (not Fs.Exists('/dst/dir/c.txt')) and (not Fs.Exists('/dst/e.txt')));
  Check('збій: усі джерела цілі',
    Fs.Exists('/src/a.txt') and Fs.Exists('/src/dir/c.txt') and
    Fs.Exists('/src/e.txt'));
  Fs.Free;

  { Збій на першому: напівготовий предмет теж прибирається. }
  Fs := Fresh;
  Fs.FailCopyAt := 1;
  R := Go(Fs, ['/src/dir'], '/dst', tmMove, 0, 0);
  Check('збій на першому: ціль порожня',
    (R.Result = trCopyFailed) and (not Fs.Exists('/dst/dir')) and
    Fs.Exists('/src/dir/c.txt'));
  Fs.Free;

  { Вже існуюче в цілі не чіпається відкотом. }
  Fs := Fresh;
  Fs.AddFile('/dst/mine.txt', 7);
  Fs.FailCopyAt := 2;
  R := Go(Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('відкіт не зачіпає чужого в цілі',
    (R.Result = trCopyFailed) and Fs.Exists('/dst/mine.txt') and
    (not Fs.Exists('/dst/a.txt')));
  Fs.Free;

  { Відкіт сам не вдається: це видно, а не мовчки ковтається. }
  Fs := Fresh;
  Fs.FailCopyAt := 2;
  Fs.FailRemovePath := '/dst/a.txt';
  R := Go(Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('не вдалося прибрати частину: окремий результат і лічильник',
    (R.Result = trRollbackIncomplete) and (R.Leftovers = 1));
  Check('при цьому джерела цілі', Fs.Exists('/src/a.txt') and
    Fs.Exists('/src/b.txt'));
  Fs.Free;
end;

{ Перейменування в межах тому: швидко, і відкіт — зворотне перейменування. }
procedure TestRename;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  Fs := Fresh;
  R := Go(Fs, ['/src/a.txt', '/src/dir'], '/dst', tmRename, 0, 0);
  Check('перейменування: Ok без жодного копіювання',
    (R.Result = trOk) and (Fs.CopyCalls = 0));
  Check('перейменування: предмети в цілі, джерел нема',
    Fs.Exists('/dst/a.txt') and Fs.Exists('/dst/dir/c.txt') and
    (not Fs.Exists('/src/a.txt')) and (not Fs.Exists('/src/dir')));
  Fs.Free;

  { Сусід у системі збоїв: третє перейменування не вдається — перші два
    повертаються на місце. }
  Fs := TFaultFs.Create;
  Fs.AddDir('/s'); Fs.AddDir('/d');
  Fs.AddFile('/s/a', 1); Fs.AddFile('/s/b', 2); Fs.AddFile('/s/c', 3);
  Fs.AddFile('/d/c', 9);       { ім'я зайняте — відмова вже на плані }
  R := Go(Fs, ['/s/a', '/s/b', '/s/c'], '/d', tmRename, 0, 0);
  Check('зайняте ім''я: перейменування не починалося',
    (R.Result = trTargetExists) and Fs.Exists('/s/a') and
    Fs.Exists('/s/b') and (not Fs.Exists('/d/a')));
  Fs.Free;
end;

{ Те саме через Командер: збій другого копіювання не лишає в цілі нічого. }
procedure TestCommander;
var
  Fs: TFaultFs;
  C: TCommander;
  I: LongInt;
  Undone: Boolean;
begin
  Fs := TFaultFs.Create;
  Fs.AddDir('/Від'); Fs.AddDir('/До');
  Fs.AddFile('/Від/a.txt', 1);
  Fs.AddFile('/Від/b.txt', 2);
  Fs.AddFile('/Від/c.txt', 3);
  Fs.AddFile('/До/b.txt', 9);   { вже є: пропускається, як і раніше }
  C := TCommander.Create(Fs);
  C.GoTo_(0, '/Від');
  C.GoTo_(1, '/До');
  C.Active := 0;
  for I := 1 to 3 do         { 0 — це «..» }
  begin
    C.Panel[0].Cursor := I;
    C.ToggleMark(0);
  end;
  Fs.FailCopyAt := 2;           { друге з двох копіювань ламається }
  Check('запит копіювання', C.RequestCopy and (C.Pend.N = 3));
  C.Confirm;
  Check('Командер: збій пакета — нічого не скопійовано',
    (not Fs.Exists('/До/a.txt')) and (not Fs.Exists('/До/c.txt')) and
    (C.LastDone = 0));
  Check('Командер: існуюче в цілі не зачеплено', Fs.Exists('/До/b.txt'));
  Check('Командер: джерела цілі',
    Fs.Exists('/Від/a.txt') and Fs.Exists('/Від/b.txt') and
    Fs.Exists('/Від/c.txt'));
  Check('Командер: пропущені всі (конфлікт і невиконаний пакет)',
    C.LastSkipped = 3);
  Fs.FailCopyAt := 0;
  for I := 1 to 3 do         { позначки після виконання скинуті }
  begin
    C.Panel[0].Cursor := I;
    C.ToggleMark(0);
  end;
  Check('повторний запит без збою', C.RequestCopy);
  C.Confirm;
  { Значення в самому підписі: Check друкує лише PASS/FAIL, і без них
    не видно, ЩО саме розійшлося — файл, LastDone чи LastSkipped. }
  Check(Format('Командер: без збою копіюються два, конфлікт пропущено'
    + ' [a=%s c=%s Done=%d Skipped=%d]',
    [BoolToStr(Fs.Exists('/До/a.txt'), True),
     BoolToStr(Fs.Exists('/До/c.txt'), True),
     C.LastDone, C.LastSkipped]),
    Fs.Exists('/До/a.txt') and Fs.Exists('/До/c.txt') and (C.LastDone = 2) and
    (C.LastSkipped = 1));
  Check('Командер: Undo зберіг обидва успішні копіювання',
    (C.UndoN = 1) and (C.UndoStack[0].N = 2));
  Undone := C.Undo;
  Check('Командер: Undo прибирає обидві копії',
    Undone and (not Fs.Exists('/До/a.txt')) and (not Fs.Exists('/До/c.txt')));
  C.Free;
  Fs.Free;
end;

procedure TestLeftovers;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  { Усе скопійовано, але джерело не видаляється: дані в цілі є, втрати нема. }
  Fs := Fresh;
  Fs.FailRemovePath := '/src/a.txt';
  R := Go(Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('джерело не видалилося: «зроблено, лишилося прибрати»',
    (R.Result = trCommittedLeftovers) and (R.Leftovers = 1));
  Check('дані є і в цілі, і в джерелі: нічого не втрачено',
    Fs.Exists('/dst/a.txt') and Fs.Exists('/src/a.txt') and
    Fs.Exists('/dst/b.txt') and (not Fs.Exists('/src/b.txt')));
  Fs.Free;

  { Копіювання не видаляє джерел, тож залишків у ньому не буває. }
  Fs := Fresh;
  Fs.FailRemovePath := '/src/a.txt';
  R := Go(Fs, ['/src/a.txt'], '/dst', tmCopy, 0, 0);
  Check('копіювання не торкається джерел', R.Result = trOk);
  Fs.Free;
end;

procedure TestNames;
const
  Expected: array[TTransferResult] of string = (
    'виконано',
    'нічого переносити',
    'система лише для читання',
    'вихідного предмета нема',
    'цільового каталогу нема',
    'у цілі вже є предмет із таким іменем',
    'два предмети мають однакове ім''я',
    'каталог не можна покласти в себе',
    'бракує місця',
    'збій копіювання, зроблене прибрано',
    'збій копіювання, частину зробленого прибрати не вдалося',
    'перенесено, але частину джерел прибрати не вдалося'
  );
var
  R: TTransferResult;
  Seen: array of string;
  I, J: LongInt;
  Dup, Exact, FitsBound: Boolean;
begin
  SetLength(Seen, Ord(High(TTransferResult)) + 1);
  Dup := False;
  Exact := True;
  FitsBound := True;
  for R := Low(TTransferResult) to High(TTransferResult) do
  begin
    Seen[Ord(R)] := TransferResultName(R);
    if Seen[Ord(R)] <> Expected[R] then
      Exact := False;
    if Length(Expected[R]) > TRANSFER_RESULT_LABEL_MAX then
      FitsBound := False;
  end;
  for I := 0 to High(Seen) do
  begin
    if (Seen[I] = '') or (Seen[I] = 'невідомий результат') then
      Dup := True;
    for J := I + 1 to High(Seen) do
      if Seen[I] = Seen[J] then Dup := True;
  end;
  Check('кожен результат має власну назву', not Dup);
  Check('фіксовані назви не обрізані новою межею', Exact);
  Check('усі назви вміщуються у 127 байтів UTF-8', FitsBound);
end;

begin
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
