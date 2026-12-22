{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Адреса елемента `const`-параметра-агрегата: `@Buffer[I]` і `@Item.Field`.

  Стіна самозбірки: `kernel/wsm_block.pas:262` рахує контрольну суму
  `Fnv1a32(@Payload[0], PayloadLength)` від `const Payload: TBlockPayload`.
  До цієї фікстури Кісточка відмовляла (`ceTypeMismatch`), бо `@` вимагав
  права запису. Через це не кодогенерувався весь `wsm_block.pas`, а з ним
  ще тринадцять модулів ядра (`wsm_ahci`, `wsm_nvme`, `wsm_disk_list`,
  `wsm_virtio_blk_pci`, `wsm_k6_disk`, `wsm_kernel_komora_selftest` та інші).

  Чому це не «просто дозволити `@` на читання»: FPC передає `const`-скаляр
  значенням, тож `@V` для `const V: LongInt` дає адресу копії - тому
  `refuse_write_const_param_elem` і далі вимагає відмови. Агрегат (масив,
  запис) FPC передає покажчиком, тож `@Buffer[I]` - справжня адреса
  елемента. Ця фікстура закріплює саме другу половину.

  Що перевіряється:

  - `@Buffer[0]` і `@Buffer[I]` для `const`-параметра-масиву передаються як
    `PByte`, і читання через них дає ті самі байти, що в FPC;
  - адреса рахується від елемента, а не від початку масиву: зсув видно на
    ненульовому індексі;
  - те саме для поля `const`-параметра-запису (`@Item.Second`).

  Межі, що лишилися відмовою: `@` const-скаляра (адреса копії),
  `@` змінної циклу і запис через взяту адресу. }
{$mode objfpc}{$H-}{$CODEPAGE UTF8}
program kernel_const_param_address;

type
  TBuffer = array[0..7] of Byte;
  TItem = record
    First: Byte;
    Second: Byte;
  end;

function FirstByte(Data: PByte): Byte;
begin
  FirstByte := Data[0];
end;

function SumFrom(Data: PByte; Count: LongInt): LongWord;
var
  I: LongInt;
begin
  SumFrom := 0;
  for I := 0 to Count - 1 do
    SumFrom := SumFrom + Data[I];
end;

procedure ShowConst(const Buffer: TBuffer; Index: LongInt);
var
  P: PByte;
begin
  P := @Buffer[0];
  WriteLn('start=', P[0], ' ', P[1]);
  P := @Buffer[Index];
  WriteLn('at', Index, '=', P[0]);
  WriteLn('sum=', SumFrom(@Buffer[0], 4));
  WriteLn('first=', FirstByte(@Buffer[2]));
end;

procedure ShowRecordField(const Item: TItem);
var
  P: PByte;
begin
  P := @Item.First;
  WriteLn('first=', P^);
  P := @Item.Second;
  WriteLn('second=', P^);
end;

var
  Data: TBuffer;
  Item: TItem;
  I: LongInt;
begin
  for I := 0 to 7 do
    Data[I] := Byte(I * 3);
  ShowConst(Data, 5);

  Item.First := 42;
  Item.Second := 7;
  ShowRecordField(Item);
end.
