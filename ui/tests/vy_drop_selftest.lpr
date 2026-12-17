{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_drop_selftest;
{$mode objfpc}{$H+}{$codepage utf8}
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
  { Кожен вид мусить мати власну назву: підказка під курсором не має
    показувати порожнечу або чуже слово. }
  Bad := False;
  Dup := False;
  for I := 0 to High(Kinds) do
  begin
    Seen[I] := ObjectKindName(Kinds[I]);
    if (Seen[I] = '') or (Seen[I] = 'невідомий обʼєкт') then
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
    ObjectKindName(TObjectKind(InvalidOrdinal)) = 'невідомий обʼєкт');
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Кидки між обʼєктами ==');

  { дозволені }
  Check('пакет на диск — встановити',
    DropVerdict(okPackage, okDisk) = dvAllow);
  Check('файл у теку — покласти',
    DropVerdict(okFile, okFolder) = dvAllow);
  Check('тека в теку — покласти',
    DropVerdict(okFolder, okFolder) = dvAllow);
  Check('файл на програму — відкрити',
    DropVerdict(okFile, okProgram) = dvAllow);

  { руйнівні — з підтвердженням }
  Check('файл у кошик — підтвердити',
    DropVerdict(okFile, okTrash) = dvNeedsConfirm);
  Check('пакет у кошик — підтвердити',
    DropVerdict(okPackage, okTrash) = dvNeedsConfirm);

  { заборонені }
  Check('пристрій у кошик — ніколи',
    DropVerdict(okDevice, okTrash) = dvDeny);
  Check('диск у кошик — ніколи',
    DropVerdict(okDisk, okTrash) = dvDeny);
  Check('пристрій на диск — ніколи',
    DropVerdict(okDevice, okDisk) = dvDeny);
  Check('пакет на програму — ніколи',
    DropVerdict(okPackage, okProgram) = dvDeny);
  Check('щось на пристрій — ніколи',
    DropVerdict(okFile, okDevice) = dvDeny);
  Check('на файл — ніколи',
    DropVerdict(okFile, okFile) = dvDeny);

  { пояснення }
  Check('пояснення встановлення',
    DropReason(okPackage, okDisk) = 'встановити пакет на диск');
  Check('пояснення видалення містить «незворотно»',
    Pos('незворотно', DropReason(okFile, okTrash)) > 0);
  Check('пояснення заборони називає обидва',
    (Pos('пристрій', DropReason(okDevice, okDisk)) > 0) and
    (Pos('диск', DropReason(okDevice, okDisk)) > 0));


  { назви видів }
  TestObjectKindNames;
  WriteLn;
  { Без Format: із кирилицею він падає ENoWideStringSupport, і тест
    помирає ДО підсумку — провали не видно взагалі. }
  WriteLn('Перевірок: ', Checks, ', провалів: ', Fails);
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
