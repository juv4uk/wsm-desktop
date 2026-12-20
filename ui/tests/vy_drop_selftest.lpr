{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_drop_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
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
    if (Seen[I] = '') or (Seen[I] = 'нев╕домий об''╓кт') then
      Bad := True;
  end;
  for I := 0 to High(Kinds) do
    for J := I + 1 to High(Kinds) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check('кожен вид ма╓ власну назву', not Bad);
  Check('назви вид╕в р╕зняться', not Dup);

  { Нев╕доме значення мусить чесно називатися нев╕домим, а не
    порожн╕м рядком. }
  { Побудувати позад╕апазонне значення п╕д час виконання, щоб комп╕лятор
    не видавав попередження про сталий вих╕д enum за меж╕. }
  InvalidOrdinal := Ord(High(TObjectKind));
  Inc(InvalidOrdinal);
  Check('нев╕домий вид названо чесно',
    ObjectKindName(TObjectKind(InvalidOrdinal)) = 'нев╕домий об''╓кт');
end;

procedure TestContext;
var
  C: TDropContext;
begin
  DropContextInit(C);
  Check('нейтральний контекст не заважа╓',
    (DropWhy(okFile, okFolder, C) = dwOk) and
    (DropVerdictIn(okFile, okFolder, C) = dvAllow));
  Check('неприпустимий вид лиша╓ться в╕дмовою з причиною "вид"',
    DropWhy(okPackage, okProgram, C) = dwKindDenied);

  C.IntoSelfOrDescendant := True;
  Check('тека сама в себе або в нащадка - петля',
    (DropWhy(okFolder, okFolder, C) = dwIntoSelf) and
    (DropVerdictIn(okFolder, okFolder, C) = dvDeny));

  DropContextInit(C);
  C.SourceCount := 3;
  C.HasDisk := True;
  Check('диск разом з ╕ншим - в╕дмова',
    DropWhy(okFile, okFolder, C) = dwDiskWithOthers);
  C.SourceCount := 1;
  Check('один диск сам по соб╕ не в╕дмова за ц╕╓ю причиною',
    DropWhy(okFile, okFolder, C) = dwOk);

  DropContextInit(C);
  C.TargetBusy := True;
  Check('ц╕ль, яку саме коп╕юють, не прийма╓',
    DropVerdictIn(okFile, okFolder, C) = dvDeny);

  DropContextInit(C);
  C.NeededBlocks := 100;
  C.FreeBlocks := 99;
  Check('м╕сця браку╓ на один блок - в╕дмова',
    DropWhy(okFile, okDisk, C) = dwNoSpace);
  C.FreeBlocks := 100;
  Check('м╕сця р╕вно ст╕льки, ск╕льки треба - можна',
    DropWhy(okFile, okDisk, C) = dwOk);
  C.FreeBlocks := 0;
  Check('у кошик м╕сце не потр╕бне',
    DropVerdictIn(okFile, okTrash, C) = dvNeedsConfirm);

  DropContextInit(C);
  C.IntoSelfOrDescendant := True;
  C.TargetBusy := True;
  Check('к╕лька причин: першою названо петлю',
    DropWhy(okFolder, okFolder, C) = dwIntoSelf);
  Check('п╕дтвердження збер╕га╓ться, коли причин нема╓',
    (DropVerdictIn(okFile, okTrash, C) = dvDeny));
  DropContextInit(C);
  Check('кошик без причин лиша╓ться з п╕дтвердженням',
    DropVerdictIn(okFile, okTrash, C) = dvNeedsConfirm);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Fails := 0; Checks := 0;
  WriteLn('== Кидки м╕ж об''╓ктами ==');
  TestContext;

  { дозволен╕ }
  Check('пакет на диск - встановити',
    DropVerdict(okPackage, okDisk) = dvAllow);
  Check('файл у теку - покласти',
    DropVerdict(okFile, okFolder) = dvAllow);
  Check('тека в теку - покласти',
    DropVerdict(okFolder, okFolder) = dvAllow);
  Check('файл на програму - в╕дкрити',
    DropVerdict(okFile, okProgram) = dvAllow);

  { руйн╕вн╕ - з п╕дтвердженням }
  Check('файл у кошик - п╕дтвердити',
    DropVerdict(okFile, okTrash) = dvNeedsConfirm);
  Check('пакет у кошик - п╕дтвердити',
    DropVerdict(okPackage, okTrash) = dvNeedsConfirm);

  { заборонен╕ }
  Check('пристр╕й у кошик - н╕коли',
    DropVerdict(okDevice, okTrash) = dvDeny);
  Check('диск у кошик - н╕коли',
    DropVerdict(okDisk, okTrash) = dvDeny);
  Check('пристр╕й на диск - н╕коли',
    DropVerdict(okDevice, okDisk) = dvDeny);
  Check('пакет на програму - н╕коли',
    DropVerdict(okPackage, okProgram) = dvDeny);
  Check('щось на пристр╕й - н╕коли',
    DropVerdict(okFile, okDevice) = dvDeny);
  Check('на файл - н╕коли',
    DropVerdict(okFile, okFile) = dvDeny);

  { пояснення }
  Check('пояснення встановлення',
    DropReason(okPackage, okDisk) = 'встановити пакет на диск');
  Check('пояснення видалення м╕стить "незворотно"',
    Pos('незворотно', DropReason(okFile, okTrash)) > 0);
  Check('пояснення заборони назива╓ обидва',
    (Pos('пристр╕й', DropReason(okDevice, okDisk)) > 0) and
    (Pos('диск', DropReason(okDevice, okDisk)) > 0));


  { назви вид╕в }
  TestObjectKindNames;
  WriteLn;
  { Без Format: ╕з кирилицею в╕н пада╓ ENoWideStringSupport, ╕ тест
    помира╓ ДО п╕дсумку - провали не видно взагал╕. }
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Fails);
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
