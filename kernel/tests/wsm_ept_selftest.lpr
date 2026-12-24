{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ EPT на хості: тотожність, типи пам'яті, сторожова сторінка. }
program wsm_ept_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  wsm.ept;

const
  Frame = QWord($000FFFFFFFFFF000);

var
  E: TWsmEpt;
  Store: array[0..WsmEptPages - 1] of TWsmEptTable;
  Checks, Failed: LongInt;
  I: LongInt;
  Watched: QWord;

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
  WsmEptBuild(E);
  Check(E.Table[WsmEptPagePml4]^[0] = E.Phys[WsmEptPagePdpt] or 7, 'PML4 веде в PDPT');
  Check(E.Table[WsmEptPagePdpt]^[3] = E.Phys[WsmEptPagePd + 3] or 7, 'четверта PD на місці');
  Check(WsmEptEntry(E, 0) = QWord(7) or WsmEptWriteBack or WsmEptLarge, 'нуль тотожно, WB');
  Check((WsmEptEntry(E, $40200000) and Frame and not QWord($1FFFFF)) = $40200000, 'другий ГіБ тотожно');
  Check((WsmEptEntry(E, $FEE00000) and (7 shl 3)) = 0, 'вікно пристроїв без кешу');
  Check(WsmEptEntry(E, WsmEptLimit) = 0, 'за 4 ГіБ нічого нема');
  Check(WsmEptPointer(E) = E.Phys[0] or $1E, 'вказівник EPT: WB, чотири рівні');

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

  if Failed <> 0 then
  begin
    WriteLn('EPT: провалів ', Failed, ' з ', Checks);
    Halt(1);
  end;
  WriteLn('EPT=PASS checks=', Checks);
end.
