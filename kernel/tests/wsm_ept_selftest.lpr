{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ EPT на хості: тотожність, типи пам'яті, сторожова сторінка. }
program wsm_ept_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  wsm.ept;

const
  Frame = QWord($000FFFFFFFFFF000);

type
  TRegion = packed record
    Start, Stop: QWord;
    Kind, Pad: LongWord;
  end;

const
  GiB = QWord(1) shl 30;
  { навмисно не за порядком; 0x9F000..0x100000 не пам'ять; 5..6 ГіБ над 4 ГіБ }
  Map: array[0..4] of TRegion = (
    (Start: $100000000; Stop: $180000000; Kind: 0; Pad: 0),
    (Start: $1000;      Stop: $9F000;     Kind: 0; Pad: 0),
    (Start: $100000;    Stop: $40000000;  Kind: 0; Pad: 0),
    (Start: $40000000;  Stop: $7F000000;  Kind: 1; Pad: 0),
    (Start: $7F000000;  Stop: $80000000;  Kind: 2; Pad: 0));

var
  E: TWsmEpt;
  Store: array[0..WsmEptPages - 1] of TWsmEptTable;
  Checks, Failed: LongInt;
  I: LongInt;
  Watched: QWord;
  Far: TRegion;

procedure Check(Ok: Boolean; const What: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failed);
    WriteLn('ПРОВАЛ: ', What);
  end;
end;

begin
  for I := 0 to WsmEptPages - 1 do
  begin
    E.Table[I] := @Store[I];
    E.Phys[I] := QWord($100000) + QWord(I) * 4096;
  end;
  Check(WsmEptBuild(E, @Map, Length(Map)), 'карту прийнято');
  Check(E.Table[WsmEptPagePml4]^[0] = E.Phys[WsmEptPagePdpt] or 7, 'PML4 веде в PDPT');
  Check(E.Directories = 6, 'PD: чотири перші гігабайти й два з пам''яттю вище');
  Check(WsmEptEntry(E, $00400000) = QWord($00400000) or 7 or WsmEptWriteBack or WsmEptLarge, 'пам''ять тотожно, WB');
  Check(WsmEptEntry(E, 0) = QWord(7) or WsmEptLarge, 'перші 2 МіБ з дірками без кешу');
  Check((WsmEptEntry(E, $40200000) and (7 shl 3)) = WsmEptWriteBack, 'пам''ять ядра теж WB');
  Check((WsmEptEntry(E, $7F000000) and (7 shl 3)) = 0, 'зарезервоване без кешу');
  Check((WsmEptEntry(E, $FEE00000) and (7 shl 3)) = 0, 'вікно пристроїв без кешу');
  Check(WsmEptEntry(E, $100200000) = QWord($100200000) or 7 or WsmEptWriteBack or WsmEptLarge, 'пам''ять над 4 ГіБ');
  Check(WsmEptEntry(E, $180000000) = QWord($180000000) or 7 or WsmEptLarge, 'далі гігабайт одним шматком без кешу');
  Check(WsmEptEntry(E, $3800000000 + 5) = QWord($3800000000) or 7 or WsmEptLarge, '64-бітне вікно пристроїв накрите');
  Check(WsmEptEntry(E, WsmEptLimit) = 0, 'за 512 ГіБ нічого нема');
  Check(WsmEptPointer(E) = E.Phys[0] or $1E, 'вказівник EPT: WB, чотири рівні');
  Check(not WsmEptWatch(E, $3800000000), 'сторожову не ставимо на гігабайтну сторінку');

  Watched := $00345678;
  Check(WsmEptWatch(E, Watched), 'сторожову сторінку поставлено');
  Check(WsmEptEntry(E, Watched) = QWord($00345000) or WsmEptRead or WsmEptExecute or WsmEptWriteBack,
    'у неї нема права запису');
  Check(WsmEptEntry(E, $00346000) = QWord($00346000) or 7 or WsmEptWriteBack, 'сусідня пишеться');
  Check(WsmEptEntry(E, $00200000) = QWord($00200000) or 7 or WsmEptWriteBack, 'початок 2 МіБ цілий');
  Check((WsmEptEntry(E, $00400000) and WsmEptLarge) <> 0, 'решта лишилась великими');
  WsmEptAllowWrite(E, True);
  Check((WsmEptEntry(E, Watched) and WsmEptWrite) <> 0, 'запис тимчасово дозволено');
  WsmEptAllowWrite(E, False);
  Check((WsmEptEntry(E, Watched) and WsmEptWrite) = 0, 'і знову забрано');
  Check(not WsmEptWatch(E, $00800000), 'друга сторожова не приймається');
  Check(not WsmEptBuild(E, nil, 0), 'без карти таблиці не будуються');
  Far.Start := WsmEptLimit; Far.Stop := WsmEptLimit + GiB; Far.Kind := 0; Far.Pad := 0;
  Check(not WsmEptBuild(E, @Far, 1), 'пам''ять за 512 ГіБ: чесна відмова');
  Far.Start := 4 * GiB; Far.Stop := 200 * GiB;
  Check(not WsmEptBuild(E, @Far, 1), 'більше пам''яті, ніж таблиць: чесна відмова');

  if Failed <> 0 then
  begin
    WriteLn('EPT: провалів ', Failed, ' з ', Checks);
    Halt(1);
  end;
  WriteLn('EPT=PASS checks=', Checks);
end.
