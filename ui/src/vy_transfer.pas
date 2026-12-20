{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Атомарне перенесення: усе або н╕чого.

  ╤дея з вивчення Lisa (docs/UI-LISA-NOTES.md, розд╕л про Desktop Manager):
  якщо м╕сця не вистачило чи щось п╕шло не так, усе вже скоп╕йоване
  прибира╓ться, а вих╕дн╕ предмети лишаються недоторканими.

  Порядок такий, щоб дан╕ н╕коли не опинялися лише "посередин╕":
    1. План: н╕чого не зм╕ню╓ться, лише перев╕ря╓ться (джерело ╕сну╓, ╕м'я
       в╕льне, не в себе саму, м╕сця вистача╓, ╕мена в набор╕ не повторюються).
    2. Коп╕ювання кожного предмета. Шляхи, створен╕ ц╕╓ю операц╕╓ю, запам'ятано.
    3. Зб╕й коп╕ювання: створене прибира╓ться в зворотному порядку; джерела
       не ч╕пали. Прибирати можна лише те, чого до операц╕╖ не ╕снувало
       (це перев╕рено в план╕), тому в╕дк╕т не зачепить чужих даних.
    4. Ус╕ коп╕╖ на м╕сц╕, ╕ лише тод╕ (для перенесення) видаляються джерела.
       Якщо видалення джерела не вдалося, дан╕ все одно ╓ в ц╕л╕: результат
       "зроблено, лишилося прибрати", а не втрата.

  Працю╓ над будь-якою TFs (справжньою чи TMemFs). Н╕чого не кида╓. }
unit vy_transfer;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_fm;

const
  TRANSFER_MAX_ITEMS = 64;

type
  TTransferPaths = array[0..TRANSFER_MAX_ITEMS - 1] of string;

  { tmRename: перейменування в межах одного тому (як Fs.Move); швидке, без коп╕й.
    В╕дк╕т це зворотне перейменування. }
  TTransferMode = (tmCopy, tmMove, tmRename);

  TTransferResult = (
    trOk,                 { усе виконано }
    trNothingToDo,        { порожн╕й наб╕р або б╕льше за TRANSFER_MAX_ITEMS }
    trReadOnly,           { система лише для читання }
    trSourceMissing,      { одного з джерел нема }
    trTargetMissing,      { ц╕льового каталогу нема або це не каталог }
    trTargetExists,       { у ц╕л╕ вже ╓ предмет ╕з таким ╕менем }
    trDuplicateName,      { два джерела мають однакове ╕м'я }
    trIntoSelf,           { каталог у себе чи свого нащадка }
    trNoSpace,            { браку╓ м╕сця }
    trCopyFailed,         { зб╕й коп╕ювання; створене прибрано, джерела ц╕л╕ }
    trRollbackIncomplete, { зб╕й коп╕ювання, ╕ частину створеного прибрати не вдалося }
    trCommittedLeftovers  { усе скоп╕йовано, але частину джерел видалити не вдалося }
  );

  TTransferReport = record
    Result: TTransferResult;
    Done: LongInt;        { ск╕льки предмет╕в усп╕шно скоп╕йовано }
    Failed: LongInt;      { ╕ндекс предмета, що не п╕шов (-1, якщо нема) }
    Leftovers: LongInt;   { ск╕льки шлях╕в не вдалося прибрати }
  end;

{ NeededBytes - ск╕льки м╕сця потр╕бно (0, якщо нев╕домо: перев╕рку пропущено);
  FreeBytes - ск╕льки в╕льно. }
function TransferItems(Fs: TFs; const Sources: TTransferPaths; Count: LongInt;
  const DstDir: string; Mode: TTransferMode;
  NeededBytes, FreeBytes: Int64): TTransferReport;

{ Зрозум╕ла назва результату для журналу й п╕дказок. }
function TransferResultName(R: TTransferResult): string;

{ Прибрати дерево, яке створили ми. Поверта╓ False, якщо щось лишилося. }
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
  I: LongInt;
begin
  Result := True;
  if not Fs.Exists(P) then
    Exit;
  if Fs.IsDir(P) then
  begin
    if Depth >= MaxTreeDepth then
      Exit(False);
    if not Fs.List(P, E) then
      Exit(False);
    for I := 0 to High(E) do
      if (E[I].Name <> '..') and (E[I].Name <> '.') then
        if not RemoveDepth(Fs, JoinPath(P, E[I].Name), Depth + 1) then
          Result := False;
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

  { 1. План: н╕що не зм╕ню╓ться. }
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

  { 2-3. Коп╕ювання (чи перейменування) з в╕дкотом. }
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
        { Зб╕йне перейменування могло встигнути зрушити предмет: поверта╓мо. }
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
      { Прибира╓мо у зворотному порядку те, що створили; частково створений
        сам предмет теж: до операц╕╖ його не було. }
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

  { 4. Усе скоп╕йовано: для перенесення прибира╓мо джерела. }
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

function TransferResultName(R: TTransferResult): string;
begin
  case R of
    trOk: Result := 'виконано';
    trNothingToDo: Result := 'н╕чого переносити';
    trReadOnly: Result := 'система лише для читання';
    trSourceMissing: Result := 'вих╕дного предмета нема';
    trTargetMissing: Result := 'ц╕льового каталогу нема';
    trTargetExists: Result := 'у ц╕л╕ вже ╓ предмет ╕з таким ╕менем';
    trDuplicateName: Result := 'два предмети мають однакове ╕м''я';
    trIntoSelf: Result := 'каталог не можна покласти в себе';
    trNoSpace: Result := 'браку╓ м╕сця';
    trCopyFailed: Result := 'зб╕й коп╕ювання, зроблене прибрано';
    trRollbackIncomplete: Result := 'зб╕й коп╕ювання, частину зробленого прибрати не вдалося';
    trCommittedLeftovers: Result := 'перенесено, але частину джерел прибрати не вдалося';
  else
    Result := 'нев╕домий результат';
  end;
end;

end.
