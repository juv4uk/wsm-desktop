{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_drop_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_drop;
var Fails, Checks: LongInt;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;


procedure TestObjectKindNames;
const
  Kinds: array[0..6] of TObjectKind = (
    okFile, okFolder, okPackage, okProgram, okDevice, okDisk, okTrash);
var
  I, J, InvalidOrdinal: LongInt;
  Seen: array[0..6] of string;
  Bad, Dup: Boolean;
begin
  { Кожен вид мусить мати власну назву: п╕дказка п╕д курсором не ма╓
    показувати порожнечу або чуже слово. }
  Bad := False;
  Dup := False;
  for I := 0 to High(Kinds) do
  begin
    Seen[I] := ObjectKindName(Kinds[I]);
    if (Seen[I] = '') or (Seen[I] = #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CF#$C2#$27#$A4#$CB#$D4) then
      Bad := True;
  end;
  for I := 0 to High(Kinds) do
    for J := I + 1 to High(Kinds) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check(#$CB#$CF#$D6#$C5#$CE' '#$D7#$C9#$C4' '#$CD#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$D5' '#$CE#$C1#$DA#$D7#$D5, not Bad);
  Check(#$CE#$C1#$DA#$D7#$C9' '#$D7#$C9#$C4#$A6#$D7' '#$D2#$A6#$DA#$CE#$D1#$D4#$D8#$D3#$D1, not Dup);

  { Нев╕доме значення мусить чесно називатися нев╕домим, а не
    порожн╕м рядком. }
  { Побудувати позад╕апазонне значення п╕д час виконання, щоб комп╕лятор
    не видавав попередження про сталий вих╕д enum за меж╕. }
  InvalidOrdinal := Ord(High(TObjectKind));
  Inc(InvalidOrdinal);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D7#$C9#$C4' '#$CE#$C1#$DA#$D7#$C1#$CE#$CF' '#$DE#$C5#$D3#$CE#$CF,
    ObjectKindName(TObjectKind(InvalidOrdinal)) = #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CF#$C2#$27#$A4#$CB#$D4);
end;

procedure TestContext;
var
  C: TDropContext;
begin
  DropContextInit(C);
  Check(#$CE#$C5#$CA#$D4#$D2#$C1#$CC#$D8#$CE#$C9#$CA' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4' '#$CE#$C5' '#$DA#$C1#$D7#$C1#$D6#$C1#$A4,
    (DropWhy(okFile, okFolder, C) = dwOk) and
    (DropVerdictIn(okFile, okFolder, C) = dvAllow));
  Check(#$CE#$C5#$D0#$D2#$C9#$D0#$D5#$D3#$D4#$C9#$CD#$C9#$CA' '#$D7#$C9#$C4' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$CF#$C0' '#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$CF#$C0' '#$22#$D7#$C9#$C4#$22,
    DropWhy(okPackage, okProgram, C) = dwKindDenied);

  C.IntoSelfOrDescendant := True;
  Check(#$D4#$C5#$CB#$C1' '#$D3#$C1#$CD#$C1' '#$D7' '#$D3#$C5#$C2#$C5' '#$C1#$C2#$CF' '#$D7' '#$CE#$C1#$DD#$C1#$C4#$CB#$C1' '#$2D' '#$D0#$C5#$D4#$CC#$D1,
    (DropWhy(okFolder, okFolder, C) = dwIntoSelf) and
    (DropVerdictIn(okFolder, okFolder, C) = dvDeny));

  DropContextInit(C);
  C.SourceCount := 3;
  C.HasDisk := True;
  Check(#$C4#$C9#$D3#$CB' '#$D2#$C1#$DA#$CF#$CD' '#$DA' '#$A6#$CE#$DB#$C9#$CD' '#$2D' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1,
    DropWhy(okFile, okFolder, C) = dwDiskWithOthers);
  C.SourceCount := 1;
  Check(#$CF#$C4#$C9#$CE' '#$C4#$C9#$D3#$CB' '#$D3#$C1#$CD' '#$D0#$CF' '#$D3#$CF#$C2#$A6' '#$CE#$C5' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$DA#$C1' '#$C3#$A6#$A4#$C0' '#$D0#$D2#$C9#$DE#$C9#$CE#$CF#$C0,
    DropWhy(okFile, okFolder, C) = dwOk);

  DropContextInit(C);
  C.TargetBusy := True;
  Check(#$C3#$A6#$CC#$D8', '#$D1#$CB#$D5' '#$D3#$C1#$CD#$C5' '#$CB#$CF#$D0#$A6#$C0#$C0#$D4#$D8', '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4,
    DropVerdictIn(okFile, okFolder, C) = dvDeny);

  DropContextInit(C);
  C.NeededBlocks := 100;
  C.FreeBlocks := 99;
  Check(#$CD#$A6#$D3#$C3#$D1' '#$C2#$D2#$C1#$CB#$D5#$A4' '#$CE#$C1' '#$CF#$C4#$C9#$CE' '#$C2#$CC#$CF#$CB' '#$2D' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1,
    DropWhy(okFile, okDisk, C) = dwNoSpace);
  C.FreeBlocks := 100;
  Check(#$CD#$A6#$D3#$C3#$D1' '#$D2#$A6#$D7#$CE#$CF' '#$D3#$D4#$A6#$CC#$D8#$CB#$C9', '#$D3#$CB#$A6#$CC#$D8#$CB#$C9' '#$D4#$D2#$C5#$C2#$C1' '#$2D' '#$CD#$CF#$D6#$CE#$C1,
    DropWhy(okFile, okDisk, C) = dwOk);
  C.FreeBlocks := 0;
  Check(#$D5' '#$CB#$CF#$DB#$C9#$CB' '#$CD#$A6#$D3#$C3#$C5' '#$CE#$C5' '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$C5,
    DropVerdictIn(okFile, okTrash, C) = dvNeedsConfirm);

  DropContextInit(C);
  C.IntoSelfOrDescendant := True;
  C.TargetBusy := True;
  Check(#$CB#$A6#$CC#$D8#$CB#$C1' '#$D0#$D2#$C9#$DE#$C9#$CE': '#$D0#$C5#$D2#$DB#$CF#$C0' '#$CE#$C1#$DA#$D7#$C1#$CE#$CF' '#$D0#$C5#$D4#$CC#$C0,
    DropWhy(okFolder, okFolder, C) = dwIntoSelf);
  Check(#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1', '#$CB#$CF#$CC#$C9' '#$D0#$D2#$C9#$DE#$C9#$CE' '#$CE#$C5#$CD#$C1#$A4,
    (DropVerdictIn(okFile, okTrash, C) = dvDeny));
  DropContextInit(C);
  Check(#$CB#$CF#$DB#$C9#$CB' '#$C2#$C5#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1#$CD,
    DropVerdictIn(okFile, okTrash, C) = dvNeedsConfirm);
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== '#$EB#$C9#$C4#$CB#$C9' '#$CD#$A6#$D6' '#$CF#$C2#$27#$A4#$CB#$D4#$C1#$CD#$C9' ==');
  TestContext;

  { дозволен╕ }
  Check(#$D0#$C1#$CB#$C5#$D4' '#$CE#$C1' '#$C4#$C9#$D3#$CB' '#$2D' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9,
    DropVerdict(okPackage, okDisk) = dvAllow);
  Check(#$C6#$C1#$CA#$CC' '#$D5' '#$D4#$C5#$CB#$D5' '#$2D' '#$D0#$CF#$CB#$CC#$C1#$D3#$D4#$C9,
    DropVerdict(okFile, okFolder) = dvAllow);
  Check(#$D4#$C5#$CB#$C1' '#$D7' '#$D4#$C5#$CB#$D5' '#$2D' '#$D0#$CF#$CB#$CC#$C1#$D3#$D4#$C9,
    DropVerdict(okFolder, okFolder) = dvAllow);
  Check(#$C6#$C1#$CA#$CC' '#$CE#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$2D' '#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$C9,
    DropVerdict(okFile, okProgram) = dvAllow);

  { руйн╕вн╕ - з п╕дтвердженням }
  Check(#$C6#$C1#$CA#$CC' '#$D5' '#$CB#$CF#$DB#$C9#$CB' '#$2D' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$C9#$D4#$C9,
    DropVerdict(okFile, okTrash) = dvNeedsConfirm);
  Check(#$D0#$C1#$CB#$C5#$D4' '#$D5' '#$CB#$CF#$DB#$C9#$CB' '#$2D' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$C9#$D4#$C9,
    DropVerdict(okPackage, okTrash) = dvNeedsConfirm);

  { заборонен╕ }
  Check(#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' '#$D5' '#$CB#$CF#$DB#$C9#$CB' '#$2D' '#$CE#$A6#$CB#$CF#$CC#$C9,
    DropVerdict(okDevice, okTrash) = dvDeny);
  Check(#$C4#$C9#$D3#$CB' '#$D5' '#$CB#$CF#$DB#$C9#$CB' '#$2D' '#$CE#$A6#$CB#$CF#$CC#$C9,
    DropVerdict(okDisk, okTrash) = dvDeny);
  Check(#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' '#$CE#$C1' '#$C4#$C9#$D3#$CB' '#$2D' '#$CE#$A6#$CB#$CF#$CC#$C9,
    DropVerdict(okDevice, okDisk) = dvDeny);
  Check(#$D0#$C1#$CB#$C5#$D4' '#$CE#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5' '#$2D' '#$CE#$A6#$CB#$CF#$CC#$C9,
    DropVerdict(okPackage, okProgram) = dvDeny);
  Check(#$DD#$CF#$D3#$D8' '#$CE#$C1' '#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' '#$2D' '#$CE#$A6#$CB#$CF#$CC#$C9,
    DropVerdict(okFile, okDevice) = dvDeny);
  Check(#$CE#$C1' '#$C6#$C1#$CA#$CC' '#$2D' '#$CE#$A6#$CB#$CF#$CC#$C9,
    DropVerdict(okFile, okFile) = dvDeny);

  { пояснення }
  Check(#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1' '#$D7#$D3#$D4#$C1#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1,
    DropReason(okPackage, okDisk) = #$D7#$D3#$D4#$C1#$CE#$CF#$D7#$C9#$D4#$C9' '#$D0#$C1#$CB#$C5#$D4' '#$CE#$C1' '#$C4#$C9#$D3#$CB);
  Check(#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1' '#$D7#$C9#$C4#$C1#$CC#$C5#$CE#$CE#$D1' '#$CD#$A6#$D3#$D4#$C9#$D4#$D8' '#$22#$CE#$C5#$DA#$D7#$CF#$D2#$CF#$D4#$CE#$CF#$22,
    Pos(#$CE#$C5#$DA#$D7#$CF#$D2#$CF#$D4#$CE#$CF, DropReason(okFile, okTrash)) > 0);
  Check(#$D0#$CF#$D1#$D3#$CE#$C5#$CE#$CE#$D1' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C9' '#$CE#$C1#$DA#$C9#$D7#$C1#$A4' '#$CF#$C2#$C9#$C4#$D7#$C1,
    (Pos(#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA, DropReason(okDevice, okDisk)) > 0) and
    (Pos(#$C4#$C9#$D3#$CB, DropReason(okDevice, okDisk)) > 0));


  { назви вид╕в }
  TestObjectKindNames;
  WriteLn;
  { Без Format: ╕з кирилицею в╕н пада╓ ENoWideStringSupport, ╕ тест
    помира╓ ДО п╕дсумку - провали не видно взагал╕. }
  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, ', '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': ', Fails);
  if Fails > 0 then begin WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL'); Halt(1); end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
