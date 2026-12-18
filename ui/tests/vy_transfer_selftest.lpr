{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест атомарного перенесення: зб╕й на будь-якому кроц╕ лиша╓ вих╕дн╕
  предмети ц╕лими, а ц╕ль без нап╕вготового.

  Запуск: vy_transfer_selftest --selftest }
program vy_transfer_selftest;

{$mode objfpc}{$H+}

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
  Check('RemoveTree: '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' '#$DB#$CC#$D1#$C8' -> True', RemoveTree(Fs, '/'#$CE#$C5#$CD#$C1'/'#$DA#$CF#$D7#$D3#$A6#$CD''));

  { Реальне дерево прибира╓ться повн╕стю. }
  Fs.MakeDir('/t');
  Fs.AddFile('/t/a.txt', 1);
  Fs.MakeDir('/t/sub');
  Fs.AddFile('/t/sub/b.txt', 1);
  Check('RemoveTree: '#$C4#$C5#$D2#$C5#$D7#$CF' '#$D0#$D2#$C9#$C2#$D2#$C1#$CE#$CF'', RemoveTree(Fs, '/t'));
  Check('RemoveTree: '#$D4#$C5#$CB#$C9' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$CE#$C5#$CD#$C1'', not Fs.Exists('/t'));

  { Занадто глибоко - чесна в╕дмова, а не переповнення стека. }
  Fs.MakeDir('/'#$C7#$CC#$C9#$C2#$CF#$CB#$CF'');
  Cur := '/'#$C7#$CC#$C9#$C2#$CF#$CB#$CF'';
  for I := 1 to DepthLimit + 2 do
  begin
    Cur := Cur + '/d';
    Fs.MakeDir(Cur);
  end;
  Check('RemoveTree: '#$D0#$CF#$CE#$C1#$C4' '#$C7#$CC#$C9#$C2#$C9#$CE#$D5' -> False', not RemoveTree(Fs, '/'#$C7#$CC#$C9#$C2#$CF#$CB#$CF''));
end;

procedure TestHappy;
var
  Fs: TFaultFs;
  R: TTransferReport;
begin
  Fs := Fresh;
  R := Go(Fs, ['/src/a.txt', '/src/dir'], '/dst', tmCopy, 0, 0);
  Check(#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1': '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' Ok', R.Result = trOk);
  Check(#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1': '#$CF#$C2#$C9#$C4#$D7#$C1' '#$D0#$D2#$C5#$C4#$CD#$C5#$D4#$C9' '#$D7' '#$C3#$A6#$CC#$A6'',
    Fs.Exists('/dst/a.txt') and Fs.Exists('/dst/dir/c.txt'));
  Check(#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1': '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$A6'',
    Fs.Exists('/src/a.txt') and Fs.Exists('/src/dir/c.txt'));
  Fs.Free;

  Fs := Fresh;
  R := Go(Fs, ['/src/a.txt', '/src/dir'], '/dst', tmMove, 0, 0);
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1': '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' Ok', (R.Result = trOk) and (R.Done = 2));
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1': '#$C4#$D6#$C5#$D2#$C5#$CC' '#$CE#$C5#$CD#$C1'',
    (not Fs.Exists('/src/a.txt')) and (not Fs.Exists('/src/dir')));
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1': '#$D5#$D3#$C5' '#$D7' '#$C3#$A6#$CC#$A6'',
    Fs.Exists('/dst/a.txt') and Fs.Exists('/dst/dir/c.txt'));
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1': '#$D3#$D5#$D3#$A6#$C4#$CE#$A6#$CA' '#$C6#$C1#$CA#$CC' '#$CE#$C5' '#$DA#$C1#$DE#$C5#$D0#$CC#$C5#$CE#$CF'', Fs.Exists('/src/b.txt'));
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
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$CE#$C1#$C2#$A6#$D2'', R.Result = trNothingToDo);
  { Верхня межа набору: б╕льше за TRANSFER_MAX_ITEMS - та сама
    в╕дмова, що й порожн╕й наб╕р. Без ц╕╓╖ перев╕рки 65-й предмет
    або мовчки губився, або переповнював масив. }
  R := TransferItems(Fs, P, TRANSFER_MAX_ITEMS + 1, '/dst', tmMove, 0, 0);
  Check(#$D0#$CF#$CE#$C1#$C4' '#$CD#$C5#$D6#$D5' '#$CE#$C1#$C2#$CF#$D2#$D5'', R.Result = trNothingToDo);

  R := Go(Fs, ['/src/a.txt'], '/'#$CE#$C5#$CD#$C1'', tmMove, 0, 0);
  Check(#$C3#$A6#$CC#$A6' '#$CE#$C5#$CD#$C1'', R.Result = trTargetMissing);
  R := Go(Fs, ['/src/a.txt'], '/src/a.txt', tmMove, 0, 0);
  Check(#$C3#$A6#$CC#$D8' '#$CE#$C5' '#$CB#$C1#$D4#$C1#$CC#$CF#$C7'', R.Result = trTargetMissing);
  R := Go(Fs, ['/src/a.txt', '/src/'#$CE#$C5#$CD#$C1'.txt'], '/dst', tmMove, 0, 0);
  Check(#$C4#$D2#$D5#$C7#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$CE#$C5#$CD#$C1': '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$C4#$CF' '#$D0#$C5#$D2#$DB#$CF#$C7#$CF' '#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1'',
    (R.Result = trSourceMissing) and (R.Failed = 1) and
    (not Fs.Exists('/dst/a.txt')) and (Fs.CopyCalls = 0));
  Fs.AddFile('/dst/b.txt', 1);
  R := Go(Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check(#$A6#$CD''''#$D1' '#$D7#$D6#$C5' '#$A4' '#$D7' '#$C3#$A6#$CC#$A6': '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D3#$CB#$CF#$D0#$A6#$CA#$CF#$D7#$C1#$CE#$CF'',
    (R.Result = trTargetExists) and (R.Failed = 1) and
    (not Fs.Exists('/dst/a.txt')) and Fs.Exists('/src/a.txt'));
  Fs.AddDir('/other');
  Fs.AddFile('/other/a.txt', 5);
  R := Go(Fs, ['/src/a.txt', '/other/a.txt'], '/dst', tmCopy, 0, 0);
  Check(#$C4#$D7#$C1' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$DA' '#$CF#$C4#$CE#$C1#$CB#$CF#$D7#$C9#$CD' '#$A6#$CD#$C5#$CE#$C5#$CD'', R.Result = trDuplicateName);
  R := Go(Fs, ['/src'], '/src/dir', tmMove, 0, 0);
  Check(#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D5' '#$D3#$D7#$CF#$C7#$CF' '#$CE#$C1#$DD#$C1#$C4#$CB#$C1' - '#$D0#$C5#$D4#$CC#$D1'', R.Result = trIntoSelf);
  R := Go(Fs, ['/src'], '/src', tmCopy, 0, 0);
  Check(#$CB#$C1#$D4#$C1#$CC#$CF#$C7' '#$D3#$C1#$CD' '#$D5' '#$D3#$C5#$C2#$C5' - '#$D0#$C5#$D4#$CC#$D1'', R.Result = trIntoSelf);
  R := Go(Fs, ['/src/a.txt'], '/dst', tmCopy, 100, 99);
  Check(#$C2#$D2#$C1#$CB#$D5#$A4' '#$CD#$A6#$D3#$C3#$D1' '#$CE#$C1' '#$CF#$C4#$C9#$CE' '#$C2#$C1#$CA#$D4'', R.Result = trNoSpace);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$DA#$C1' '#$CD#$A6#$D3#$C3#$C5#$CD' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'',
    (not Fs.Exists('/dst/a.txt')) and (Fs.CopyCalls = 0));
  R := Go(Fs, ['/src/a.txt'], '/dst', tmCopy, 100, 100);
  Check(#$CD#$A6#$D3#$C3#$D1' '#$D2#$A6#$D7#$CE#$CF' '#$D3#$D4#$A6#$CC#$D8#$CB#$C9', '#$D3#$CB#$A6#$CC#$D8#$CB#$C9' '#$D4#$D2#$C5#$C2#$C1'', R.Result = trOk);
  Fs.Free;

  Fs := Fresh;
  Fs.RO := True;
  R := Go(Fs, ['/src/a.txt'], '/dst', tmMove, 0, 0);
  Check(#$D3#$C9#$D3#$D4#$C5#$CD#$C1' '#$CC#$C9#$DB#$C5' '#$C4#$CC#$D1' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1'', (R.Result = trReadOnly) and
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
  Check(#$DA#$C2#$A6#$CA' '#$CE#$C1' '#$D4#$D2#$C5#$D4#$D8#$CF#$CD#$D5': '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' "'#$DA#$D2#$CF#$C2#$CC#$C5#$CE#$C5' '#$D0#$D2#$C9#$C2#$D2#$C1#$CE#$CF'"',
    (R.Result = trCopyFailed) and (R.Failed = 2));
  Check(#$DA#$C2#$A6#$CA': '#$D5' '#$C3#$A6#$CC#$A6' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$CC#$C9#$DB#$C9#$CC#$CF#$D3#$D1'',
    (not Fs.Exists('/dst/a.txt')) and (not Fs.Exists('/dst/dir')) and
    (not Fs.Exists('/dst/dir/c.txt')) and (not Fs.Exists('/dst/e.txt')));
  Check(#$DA#$C2#$A6#$CA': '#$D5#$D3#$A6' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$C3#$A6#$CC#$A6'',
    Fs.Exists('/src/a.txt') and Fs.Exists('/src/dir/c.txt') and
    Fs.Exists('/src/e.txt'));
  Fs.Free;

  { Зб╕й на першому: нап╕вготовий предмет теж прибира╓ться. }
  Fs := Fresh;
  Fs.FailCopyAt := 1;
  R := Go(Fs, ['/src/dir'], '/dst', tmMove, 0, 0);
  Check(#$DA#$C2#$A6#$CA' '#$CE#$C1' '#$D0#$C5#$D2#$DB#$CF#$CD#$D5': '#$C3#$A6#$CC#$D8' '#$D0#$CF#$D2#$CF#$D6#$CE#$D1'',
    (R.Result = trCopyFailed) and (not Fs.Exists('/dst/dir')) and
    Fs.Exists('/src/dir/c.txt'));
  Fs.Free;

  { Вже ╕снуюче в ц╕л╕ не ч╕па╓ться в╕дкотом. }
  Fs := Fresh;
  Fs.AddFile('/dst/mine.txt', 7);
  Fs.FailCopyAt := 2;
  R := Go(Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check(#$D7#$A6#$C4#$CB#$A6#$D4' '#$CE#$C5' '#$DA#$C1#$DE#$A6#$D0#$C1#$A4' '#$DE#$D5#$D6#$CF#$C7#$CF' '#$D7' '#$C3#$A6#$CC#$A6'',
    (R.Result = trCopyFailed) and Fs.Exists('/dst/mine.txt') and
    (not Fs.Exists('/dst/a.txt')));
  Fs.Free;

  { В╕дк╕т сам не вда╓ться: це видно, а не мовчки ковта╓ться. }
  Fs := Fresh;
  Fs.FailCopyAt := 2;
  Fs.FailRemovePath := '/dst/a.txt';
  R := Go(Fs, ['/src/a.txt', '/src/b.txt'], '/dst', tmMove, 0, 0);
  Check(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$D2#$C9#$C2#$D2#$C1#$D4#$C9' '#$DE#$C1#$D3#$D4#$C9#$CE#$D5': '#$CF#$CB#$D2#$C5#$CD#$C9#$CA' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$A6' '#$CC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB'',
    (R.Result = trRollbackIncomplete) and (R.Leftovers = 1));
  Check(#$D0#$D2#$C9' '#$C3#$D8#$CF#$CD#$D5' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$C3#$A6#$CC#$A6'', Fs.Exists('/src/a.txt') and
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
  Check(#$D0#$C5#$D2#$C5#$CA#$CD#$C5#$CE#$D5#$D7#$C1#$CE#$CE#$D1': Ok '#$C2#$C5#$DA' '#$D6#$CF#$C4#$CE#$CF#$C7#$CF' '#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1'',
    (R.Result = trOk) and (Fs.CopyCalls = 0));
  Check(#$D0#$C5#$D2#$C5#$CA#$CD#$C5#$CE#$D5#$D7#$C1#$CE#$CE#$D1': '#$D0#$D2#$C5#$C4#$CD#$C5#$D4#$C9' '#$D7' '#$C3#$A6#$CC#$A6', '#$C4#$D6#$C5#$D2#$C5#$CC' '#$CE#$C5#$CD#$C1'',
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
  Check(#$DA#$C1#$CA#$CE#$D1#$D4#$C5' '#$A6#$CD''''#$D1': '#$D0#$C5#$D2#$C5#$CA#$CD#$C5#$CE#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$D0#$CF#$DE#$C9#$CE#$C1#$CC#$CF#$D3#$D1'',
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
  Fs.AddDir('/'#$F7#$A6#$C4''); Fs.AddDir('/'#$E4#$CF'');
  Fs.AddFile('/'#$F7#$A6#$C4'/a.txt', 1);
  Fs.AddFile('/'#$F7#$A6#$C4'/b.txt', 2);
  Fs.AddFile('/'#$F7#$A6#$C4'/c.txt', 3);
  Fs.AddFile('/'#$E4#$CF'/b.txt', 9);   { вже ╓: пропуска╓ться, як ╕ ран╕ше }
  C := TCommander.Create(Fs);
  C.GoTo_(0, '/'#$F7#$A6#$C4'');
  C.GoTo_(1, '/'#$E4#$CF'');
  C.Active := 0;
  for I := 1 to 3 do         { 0 - це ".." }
  begin
    C.Panel[0].Cursor := I;
    C.ToggleMark(0);
  end;
  Fs.FailCopyAt := 2;           { друге з двох коп╕ювань лама╓ться }
  Check(#$DA#$C1#$D0#$C9#$D4' '#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1'', C.RequestCopy and (C.Pend.N = 3));
  C.Confirm;
  Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$DA#$C2#$A6#$CA' '#$D0#$C1#$CB#$C5#$D4#$C1' - '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D3#$CB#$CF#$D0#$A6#$CA#$CF#$D7#$C1#$CE#$CF'',
    (not Fs.Exists('/'#$E4#$CF'/a.txt')) and (not Fs.Exists('/'#$E4#$CF'/c.txt')) and
    (C.LastDone = 0));
  Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$A6#$D3#$CE#$D5#$C0#$DE#$C5' '#$D7' '#$C3#$A6#$CC#$A6' '#$CE#$C5' '#$DA#$C1#$DE#$C5#$D0#$CC#$C5#$CE#$CF'', Fs.Exists('/'#$E4#$CF'/b.txt'));
  Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$C3#$A6#$CC#$A6'',
    Fs.Exists('/'#$F7#$A6#$C4'/a.txt') and Fs.Exists('/'#$F7#$A6#$C4'/b.txt') and
    Fs.Exists('/'#$F7#$A6#$C4'/c.txt'));
  Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$A6' '#$D7#$D3#$A6' ('#$CB#$CF#$CE#$C6#$CC#$A6#$CB#$D4' '#$A6' '#$CE#$C5#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$C9#$CA' '#$D0#$C1#$CB#$C5#$D4')',
    C.LastSkipped = 3);
  Fs.FailCopyAt := 0;
  for I := 1 to 3 do         { позначки п╕сля виконання скинут╕ }
  begin
    C.Panel[0].Cursor := I;
    C.ToggleMark(0);
  end;
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C9#$CA' '#$DA#$C1#$D0#$C9#$D4' '#$C2#$C5#$DA' '#$DA#$C2#$CF#$C0'', C.RequestCopy);
  C.Confirm;
  { Значення в самому п╕дпис╕: Check друку╓ лише PASS/FAIL, ╕ без них
    не видно, ЩО саме роз╕йшлося - файл, LastDone чи LastSkipped. }
  Check(Format(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': '#$C2#$C5#$DA' '#$DA#$C2#$CF#$C0' '#$CB#$CF#$D0#$A6#$C0#$C0#$D4#$D8#$D3#$D1' '#$C4#$D7#$C1', '#$CB#$CF#$CE#$C6#$CC#$A6#$CB#$D4' '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF''
    + ' [a=%s c=%s Done=%d Skipped=%d]',
    [BoolToStr(Fs.Exists('/'#$E4#$CF'/a.txt'), True),
     BoolToStr(Fs.Exists('/'#$E4#$CF'/c.txt'), True),
     C.LastDone, C.LastSkipped]),
    Fs.Exists('/'#$E4#$CF'/a.txt') and Fs.Exists('/'#$E4#$CF'/c.txt') and (C.LastDone = 2) and
    (C.LastSkipped = 1));
  Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': Undo '#$DA#$C2#$C5#$D2#$A6#$C7' '#$CF#$C2#$C9#$C4#$D7#$C1' '#$D5#$D3#$D0#$A6#$DB#$CE#$A6' '#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1'',
    (C.UndoN = 1) and (C.UndoStack[0].N = 2));
  Undone := C.Undo;
  Check(#$EB#$CF#$CD#$C1#$CE#$C4#$C5#$D2': Undo '#$D0#$D2#$C9#$C2#$C9#$D2#$C1#$A4' '#$CF#$C2#$C9#$C4#$D7#$A6' '#$CB#$CF#$D0#$A6#$A7'',
    Undone and (not Fs.Exists('/'#$E4#$CF'/a.txt')) and (not Fs.Exists('/'#$E4#$CF'/c.txt')));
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
  Check(#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$CE#$C5' '#$D7#$C9#$C4#$C1#$CC#$C9#$CC#$CF#$D3#$D1': "'#$DA#$D2#$CF#$C2#$CC#$C5#$CE#$CF', '#$CC#$C9#$DB#$C9#$CC#$CF#$D3#$D1' '#$D0#$D2#$C9#$C2#$D2#$C1#$D4#$C9'"',
    (R.Result = trCommittedLeftovers) and (R.Leftovers = 1));
  Check(#$C4#$C1#$CE#$A6' '#$A4' '#$A6' '#$D7' '#$C3#$A6#$CC#$A6', '#$A6' '#$D7' '#$C4#$D6#$C5#$D2#$C5#$CC#$A6': '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$D7#$D4#$D2#$C1#$DE#$C5#$CE#$CF'',
    Fs.Exists('/dst/a.txt') and Fs.Exists('/src/a.txt') and
    Fs.Exists('/dst/b.txt') and (not Fs.Exists('/src/b.txt')));
  Fs.Free;

  { Коп╕ювання не видаля╓ джерел, тож залишк╕в у ньому не бува╓. }
  Fs := Fresh;
  Fs.FailRemovePath := '/src/a.txt';
  R := Go(Fs, ['/src/a.txt'], '/dst', tmCopy, 0, 0);
  Check(#$CB#$CF#$D0#$A6#$C0#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$D4#$CF#$D2#$CB#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$D6#$C5#$D2#$C5#$CC'', R.Result = trOk);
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
    if (Seen[I] = '') or (Seen[I] = #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4'') then
      Dup := True;
    for J := I + 1 to High(Seen) do
      if Seen[I] = Seen[J] then Dup := True;
  end;
  Check(#$CB#$CF#$D6#$C5#$CE' '#$D2#$C5#$DA#$D5#$CC#$D8#$D4#$C1#$D4' '#$CD#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$D5' '#$CE#$C1#$DA#$D7#$D5'', not Dup);
end;

begin
  WriteLn('== '#$E1#$D4#$CF#$CD#$C1#$D2#$CE#$C5' '#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' ==');
  TestHappy;
  TestPlanRefusals;
  TestRollback;
  TestRename;
  TestCommander;
  TestRemoveTree;
  TestLeftovers;
  TestNames;
  WriteLn;
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Failures);
  if Failures <> 0 then Halt(1);
end.
