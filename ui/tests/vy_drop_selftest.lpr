{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_drop_selftest;
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, vy_drop;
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
  { Кожен вид мусить мати власну назву: підказка під курсором не має
    показувати порожнечу або чуже слово. }
  Bad := False;
  Dup := False;
  for I := 0 to High(Kinds) do
  begin
    Seen[I] := ObjectKindName(Kinds[I]);
    if (Seen[I] = '') or (Seen[I] = 'невідомий об''єкт') then
      Bad := True;
  end;
  for I := 0 to High(Kinds) do
    for J := I + 1 to High(Kinds) do
      if Seen[I] = Seen[J] then
        Dup := True;
  Check('кожен вид має власну назву', not Bad);
  Check('назви видів різняться', not Dup);

  { Невідоме значення мусить чесно називатися невідомим, а не
    порожнім рядком. }
  { Побудувати позадіапазонне значення під час виконання, щоб компілятор
    не видавав попередження про сталий вихід enum за межі. }
  InvalidOrdinal := Ord(High(TObjectKind));
  Inc(InvalidOrdinal);
  Check('невідомий вид названо чесно',
    ObjectKindName(TObjectKind(InvalidOrdinal)) = 'невідомий об''єкт');
end;

procedure TestContext;
var
  C: TDropContext;
begin
  DropContextInit(C);
  Check('нейтральний контекст не заважає',
    (DropWhy(okFile, okFolder, C) = dwOk) and
    (DropVerdictIn(okFile, okFolder, C) = dvAllow));
  Check('неприпустимий вид лишається відмовою з причиною "вид"',
    DropWhy(okPackage, okProgram, C) = dwKindDenied);

  C.IntoSelfOrDescendant := True;
  Check('тека сама в себе або в нащадка - петля',
    (DropWhy(okFolder, okFolder, C) = dwIntoSelf) and
    (DropVerdictIn(okFolder, okFolder, C) = dvDeny));

  DropContextInit(C);
  C.SourceCount := 3;
  C.HasDisk := True;
  Check('диск разом з іншим - відмова',
    DropWhy(okFile, okFolder, C) = dwDiskWithOthers);
  C.SourceCount := 1;
  Check('один диск сам по собі не відмова за цією причиною',
    DropWhy(okFile, okFolder, C) = dwOk);

  DropContextInit(C);
  C.TargetBusy := True;
  Check('ціль, яку саме копіюють, не приймає',
    DropVerdictIn(okFile, okFolder, C) = dvDeny);

  DropContextInit(C);
  C.NeededBlocks := 100;
  C.FreeBlocks := 99;
  Check('місця бракує на один блок - відмова',
    DropWhy(okFile, okDisk, C) = dwNoSpace);
  C.FreeBlocks := 100;
  Check('місця рівно стільки, скільки треба - можна',
    DropWhy(okFile, okDisk, C) = dwOk);
  C.FreeBlocks := 0;
  Check('у кошик місце не потрібне',
    DropVerdictIn(okFile, okTrash, C) = dvNeedsConfirm);

  DropContextInit(C);
  C.IntoSelfOrDescendant := True;
  C.TargetBusy := True;
  Check('кілька причин: першою названо петлю',
    DropWhy(okFolder, okFolder, C) = dwIntoSelf);
  Check('підтвердження зберігається, коли причин немає',
    (DropVerdictIn(okFile, okTrash, C) = dvDeny));
  DropContextInit(C);
  Check('кошик без причин лишається з підтвердженням',
    DropVerdictIn(okFile, okTrash, C) = dvNeedsConfirm);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Fails := 0; Checks := 0;
  WriteLn('== Кидки між об''єктами ==');
  TestContext;

  { дозволені }
  Check('пакет на диск - встановити',
    DropVerdict(okPackage, okDisk) = dvAllow);
  Check('файл у теку - покласти',
    DropVerdict(okFile, okFolder) = dvAllow);
  Check('тека в теку - покласти',
    DropVerdict(okFolder, okFolder) = dvAllow);
  Check('файл на програму - відкрити',
    DropVerdict(okFile, okProgram) = dvAllow);

  { руйнівні - з підтвердженням }
  Check('файл у кошик - підтвердити',
    DropVerdict(okFile, okTrash) = dvNeedsConfirm);
  Check('пакет у кошик - підтвердити',
    DropVerdict(okPackage, okTrash) = dvNeedsConfirm);

  { заборонені }
  Check('пристрій у кошик - ніколи',
    DropVerdict(okDevice, okTrash) = dvDeny);
  Check('диск у кошик - ніколи',
    DropVerdict(okDisk, okTrash) = dvDeny);
  Check('пристрій на диск - ніколи',
    DropVerdict(okDevice, okDisk) = dvDeny);
  Check('пакет на програму - ніколи',
    DropVerdict(okPackage, okProgram) = dvDeny);
  Check('щось на пристрій - ніколи',
    DropVerdict(okFile, okDevice) = dvDeny);
  Check('на файл - ніколи',
    DropVerdict(okFile, okFile) = dvDeny);

  { пояснення }
  Check('пояснення встановлення',
    DropReason(okPackage, okDisk) = 'встановити пакет на диск');
  Check('пояснення видалення містить "незворотно"',
    Pos('незворотно', DropReason(okFile, okTrash)) > 0);
  Check('пояснення заборони називає обидва',
    (Pos('пристрій', DropReason(okDevice, okDisk)) > 0) and
    (Pos('диск', DropReason(okDevice, okDisk)) > 0));


  { назви видів }
  TestObjectKindNames;
  WriteLn;
  { Без Format: із кирилицею він падає ENoWideStringSupport, і тест
    помирає ДО підсумку - провали не видно взагалі. }
  WriteLn('Перевірок: ', Checks, ', провалів: ', Fails);
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
