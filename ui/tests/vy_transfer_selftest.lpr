{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест атомарного перенесення: зб╕й на будь-якому кроц╕ лиша╓ вих╕дн╕
  предмети ц╕лими, а ц╕ль без нап╕вготового.

  Запуск: vy_transfer_selftest --selftest }
program vy_transfer_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_fm, vy_transfer;

type
  { Система з уколами збо╖в: N-те коп╕ювання "лама╓ться" п╕сля того, як
    уже створило ц╕льовий предмет (найг╕рший випадок: нап╕вготове). }
  TFaultFs = class(TMemFs)
  public
    CopyCalls: LongInt;
    FailCopyAt: LongInt;       { 0 - не ламати }
    FailRemovePath: string;    { шлях, який не видаля╓ться }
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
    Result := False;           { створено, але пов╕домлено про зб╕й }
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
  { Те саме число, що MaxTreeDepth у vy_transfer.pas:76 - воно там
    не експортоване, тож трима╓мо коп╕ю й стежимо, щоб не роз╕йтись. }
  DepthLimit = 64;
var
  Fs: TFaultFs;
  Cur: string;
  I: LongInt;
begin
  Fs := Fresh;

  { В╕дсутн╕й шлях - не помилка: прибирати н╕чого. False тут означав би,
    що "прибери, якщо ╓" зв╕ту╓ про зб╕й на порожньому м╕сц╕. }
  Check('RemoveTree: в╕дсутн╕й шлях -> True', RemoveTree(Fs, '/нема/зовс╕м'));

  { Реальне дерево прибира╓ться повн╕стю. }
  Fs.MakeDir('/t');
  Fs.AddFile('/t/a.txt', 1);
  Fs.MakeDir('/t/sub');
  Fs.AddFile('/t/sub/b.txt', 1);
  Check('RemoveTree: дерево прибрано', RemoveTree(Fs, '/t'));
  Check('RemoveTree: теки б╕льше нема', not Fs.Exists('/t'));

  { Занадто глибоко - чесна в╕дмова, а не переповнення стека. }
  Fs.MakeDir('/глибоко');
  Cur := '/глибоко';
  for I := 1 to DepthLimit + 2 do
  begin
    Cur := Cur + '/d';
    Fs.MakeDir(Cur);
  end;
  Check('RemoveTree: понад глибину -> False', not RemoveTree(Fs, '/глибоко'));
end;

procedure TestHappy;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  Fs := Fresh;
  R := Go(Fs, ['/src/a.txt', '/src/dir'], '/dst', tmCopy, 0, 0);
  Check('коп╕ювання: результат Ok', R.Result = trOk);
  Check('коп╕ювання: обидва предмети в ц╕л╕',
    Fs.Exists('/dst/a.txt') and Fs.Exists('/dst/dir/c.txt'));
  Check('коп╕ювання: джерела на м╕сц╕',
    Fs.Exists('/src/a.txt') and Fs.Exists('/src/dir/c.txt'));
  Fs.Free;

  Fs := Fresh;
  R := Go(Fs, ['/src/a.txt', '/src/dir'], '/dst', tmMove, 0, 0);
  Check('перенесення: результат Ok', (R.Result = trOk) and (R.Done = 2));
  Check('перенесення: джерел нема',
    (not Fs.Exists('/src/a.txt')) and (not Fs.Exists('/src/dir')));
  Check('перенесення: усе в ц╕л╕',
    Fs.Exists('/dst/a.txt') and Fs.Exists('/dst/dir/c.txt'));
  Check('перенесення: сус╕дн╕й файл не зачеплено', Fs.Exists('/src/b.txt'));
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
  Check('порожн╕й наб╕р', R.Result = trNothingToDo);
  { Верхня межа набору: б╕льше за TRANSFER_MAX_ITEMS - та сама
    в╕дмова, що й порожн╕й наб╕р. Без ц╕╓╖ перев╕рки 65-й предмет
    або мовчки губився, або переповнював масив. }
  R := TransferItems(Fs, P, TRANSFER_MAX_ITEMS + 1, '/dst', tmMove, 0, 0);
  Check('понад межу набору', R.Result = trNothingToDo);

  R := Go(Fs, ['/src/a.txt'], '/нема', tmMove, 0, 0);
  Check('ц╕л╕ нема', R.Result = trTargetMissing);
  R := Go(Fs, ['/src/a.txt'], '/src/a.txt', tmMove, 0, 0);
  Check('ц╕ль не каталог', R.Result = trTargetMissing);
  R := Go(Fs, ['/src/a.txt', '/src/нема.txt'], '/dst', tmMove, 0, 0);
  Check('другого джерела нема: в╕дмова до першого коп╕ювання',
    (R.Result = trSourceMissing) and (R.Failed = 1) and
    (not Fs.Exists('/dst/a.txt')) and (Fs.CopyCalls = 0));
  Fs.AddFile('/dst/b.txt', 1);
  R := Go(Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('╕м''я вже ╓ в ц╕л╕: н╕чого не скоп╕йовано',
    (R.Result = trTargetExists) and (R.Failed = 1) and
    (not Fs.Exists('/dst/a.txt')) and Fs.Exists('/src/a.txt'));
  Fs.AddDir('/other');
  Fs.AddFile('/other/a.txt', 5);
  R := Go(Fs, ['/src/a.txt', '/other/a.txt'], '/dst', tmCopy, 0, 0);
  Check('два джерела з однаковим ╕менем', R.Result = trDuplicateName);
  R := Go(Fs, ['/src'], '/src/dir', tmMove, 0, 0);
  Check('каталог у свого нащадка - петля', R.Result = trIntoSelf);
  R := Go(Fs, ['/src'], '/src', tmCopy, 0, 0);
  Check('каталог сам у себе - петля', R.Result = trIntoSelf);
  R := Go(Fs, ['/src/a.txt'], '/dst', tmCopy, 100, 99);
  Check('браку╓ м╕сця на один байт', R.Result = trNoSpace);
  Check('п╕сля в╕дмови за м╕сцем н╕чого не створено',
    (not Fs.Exists('/dst/a.txt')) and (Fs.CopyCalls = 0));
  R := Go(Fs, ['/src/a.txt'], '/dst', tmCopy, 100, 100);
  Check('м╕сця р╕вно ст╕льки, ск╕льки треба', R.Result = trOk);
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
  { Зб╕й на третьому предмет╕: перш╕ два вже скоп╕йован╕ й мають зникнути. }
  Fs := Fresh;
  Fs.AddFile('/src/e.txt', 5);
  Fs.FailCopyAt := 3;
  R := Go(Fs, ['/src/a.txt', '/src/dir', '/src/e.txt'], '/dst',
    tmMove, 0, 0);
  Check('зб╕й на третьому: результат "зроблене прибрано"',
    (R.Result = trCopyFailed) and (R.Failed = 2));
  Check('зб╕й: у ц╕л╕ н╕чого не лишилося',
    (not Fs.Exists('/dst/a.txt')) and (not Fs.Exists('/dst/dir')) and
    (not Fs.Exists('/dst/dir/c.txt')) and (not Fs.Exists('/dst/e.txt')));
  Check('зб╕й: ус╕ джерела ц╕л╕',
    Fs.Exists('/src/a.txt') and Fs.Exists('/src/dir/c.txt') and
    Fs.Exists('/src/e.txt'));
  Fs.Free;

  { Зб╕й на першому: нап╕вготовий предмет теж прибира╓ться. }
  Fs := Fresh;
  Fs.FailCopyAt := 1;
  R := Go(Fs, ['/src/dir'], '/dst', tmMove, 0, 0);
  Check('зб╕й на першому: ц╕ль порожня',
    (R.Result = trCopyFailed) and (not Fs.Exists('/dst/dir')) and
    Fs.Exists('/src/dir/c.txt'));
  Fs.Free;

  { Вже ╕снуюче в ц╕л╕ не ч╕па╓ться в╕дкотом. }
  Fs := Fresh;
  Fs.AddFile('/dst/mine.txt', 7);
  Fs.FailCopyAt := 2;
  R := Go(Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('в╕дк╕т не зач╕па╓ чужого в ц╕л╕',
    (R.Result = trCopyFailed) and Fs.Exists('/dst/mine.txt') and
    (not Fs.Exists('/dst/a.txt')));
  Fs.Free;

  { В╕дк╕т сам не вда╓ться: це видно, а не мовчки ковта╓ться. }
  Fs := Fresh;
  Fs.FailCopyAt := 2;
  Fs.FailRemovePath := '/dst/a.txt';
  R := Go(Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('не вдалося прибрати частину: окремий результат ╕ л╕чильник',
    (R.Result = trRollbackIncomplete) and (R.Leftovers = 1));
  Check('при цьому джерела ц╕л╕', Fs.Exists('/src/a.txt') and
    Fs.Exists('/src/b.txt'));
  Fs.Free;
end;

{ Перейменування в межах тому: швидко, ╕ в╕дк╕т - зворотне перейменування. }
procedure TestRename;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  Fs := Fresh;
  R := Go(Fs, ['/src/a.txt', '/src/dir'], '/dst', tmRename, 0, 0);
  Check('перейменування: Ok без жодного коп╕ювання',
    (R.Result = trOk) and (Fs.CopyCalls = 0));
  Check('перейменування: предмети в ц╕л╕, джерел нема',
    Fs.Exists('/dst/a.txt') and Fs.Exists('/dst/dir/c.txt') and
    (not Fs.Exists('/src/a.txt')) and (not Fs.Exists('/src/dir')));
  Fs.Free;

  { Сус╕д у систем╕ збо╖в: трет╓ перейменування не вда╓ться - перш╕ два
    повертаються на м╕сце. }
  Fs := TFaultFs.Create;
  Fs.AddDir('/s'); Fs.AddDir('/d');
  Fs.AddFile('/s/a', 1); Fs.AddFile('/s/b', 2); Fs.AddFile('/s/c', 3);
  Fs.AddFile('/d/c', 9);       { ╕м'я зайняте - в╕дмова вже на план╕ }
  R := Go(Fs, ['/s/a', '/s/b', '/s/c'], '/d', tmRename, 0, 0);
  Check('зайняте ╕м''я: перейменування не починалося',
    (R.Result = trTargetExists) and Fs.Exists('/s/a') and
    Fs.Exists('/s/b') and (not Fs.Exists('/d/a')));
  Fs.Free;
end;

{ Те саме через Командер: зб╕й другого коп╕ювання не лиша╓ в ц╕л╕ н╕чого. }
procedure TestCommander;
var
  Fs: TFaultFs;
  C: TCommander;
  I: LongInt;
  Undone: Boolean;
begin
  Fs := TFaultFs.Create;
  Fs.AddDir('/В╕д'); Fs.AddDir('/До');
  Fs.AddFile('/В╕д/a.txt', 1);
  Fs.AddFile('/В╕д/b.txt', 2);
  Fs.AddFile('/В╕д/c.txt', 3);
  Fs.AddFile('/До/b.txt', 9);   { вже ╓: пропуска╓ться, як ╕ ран╕ше }
  C := TCommander.Create(Fs);
  C.GoTo_(0, '/В╕д');
  C.GoTo_(1, '/До');
  C.Active := 0;
  for I := 1 to 3 do         { 0 - це ".." }
  begin
    C.Panel[0].Cursor := I;
    C.ToggleMark(0);
  end;
  Fs.FailCopyAt := 2;           { друге з двох коп╕ювань лама╓ться }
  Check('запит коп╕ювання', C.RequestCopy and (C.Pend.N = 3));
  C.Confirm;
  Check('Командер: зб╕й пакета - н╕чого не скоп╕йовано',
    (not Fs.Exists('/До/a.txt')) and (not Fs.Exists('/До/c.txt')) and
    (C.LastDone = 0));
  Check('Командер: ╕снуюче в ц╕л╕ не зачеплено', Fs.Exists('/До/b.txt'));
  Check('Командер: джерела ц╕л╕',
    Fs.Exists('/В╕д/a.txt') and Fs.Exists('/В╕д/b.txt') and
    Fs.Exists('/В╕д/c.txt'));
  Check('Командер: пропущен╕ вс╕ (конфл╕кт ╕ невиконаний пакет)',
    C.LastSkipped = 3);
  Fs.FailCopyAt := 0;
  for I := 1 to 3 do         { позначки п╕сля виконання скинут╕ }
  begin
    C.Panel[0].Cursor := I;
    C.ToggleMark(0);
  end;
  Check('повторний запит без збою', C.RequestCopy);
  C.Confirm;
  { Значення в самому п╕дпис╕: Check друку╓ лише PASS/FAIL, ╕ без них
    не видно, ЩО саме роз╕йшлося - файл, LastDone чи LastSkipped. }
  Check(Format('Командер: без збою коп╕юються два, конфл╕кт пропущено'
    + ' [a=%s c=%s Done=%d Skipped=%d]',
    [BoolToStr(Fs.Exists('/До/a.txt'), True),
     BoolToStr(Fs.Exists('/До/c.txt'), True),
     C.LastDone, C.LastSkipped]),
    Fs.Exists('/До/a.txt') and Fs.Exists('/До/c.txt') and (C.LastDone = 2) and
    (C.LastSkipped = 1));
  Check('Командер: Undo збер╕г обидва усп╕шн╕ коп╕ювання',
    (C.UndoN = 1) and (C.UndoStack[0].N = 2));
  Undone := C.Undo;
  Check('Командер: Undo прибира╓ обидв╕ коп╕╖',
    Undone and (not Fs.Exists('/До/a.txt')) and (not Fs.Exists('/До/c.txt')));
  C.Free;
  Fs.Free;
end;

procedure TestLeftovers;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  { Усе скоп╕йовано, але джерело не видаля╓ться: дан╕ в ц╕л╕ ╓, втрати нема. }
  Fs := Fresh;
  Fs.FailRemovePath := '/src/a.txt';
  R := Go(Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check('джерело не видалилося: "зроблено, лишилося прибрати"',
    (R.Result = trCommittedLeftovers) and (R.Leftovers = 1));
  Check('дан╕ ╓ ╕ в ц╕л╕, ╕ в джерел╕: н╕чого не втрачено',
    Fs.Exists('/dst/a.txt') and Fs.Exists('/src/a.txt') and
    Fs.Exists('/dst/b.txt') and (not Fs.Exists('/src/b.txt')));
  Fs.Free;

  { Коп╕ювання не видаля╓ джерел, тож залишк╕в у ньому не бува╓. }
  Fs := Fresh;
  Fs.FailRemovePath := '/src/a.txt';
  R := Go(Fs, ['/src/a.txt'], '/dst', tmCopy, 0, 0);
  Check('коп╕ювання не торка╓ться джерел', R.Result = trOk);
  Fs.Free;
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
    if (Seen[I] = '') or (Seen[I] = 'нев╕домий результат') then
      Dup := True;
    for J := I + 1 to High(Seen) do
      if Seen[I] = Seen[J] then Dup := True;
  end;
  Check('кожен результат ма╓ власну назву', not Dup);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Failures);
  if Failures <> 0 then Halt(1);
end.
