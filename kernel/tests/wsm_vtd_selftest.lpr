{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ VT-d без заліза: DMAR, таблиці перекладу з дірками, запис відмови. }
program wsm_vtd_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$H+}{$CODEPAGE UTF8}

uses
  wsm.vtd;

var
  Checks, Failed: LongInt;

procedure Check(Ok: Boolean; const What: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Failed);
    WriteLn('ПРОВАЛ: ', What);
  end;
end;

var
  Dmar: array[0..127] of Byte;
  D: TWsmDmar;
  V: TWsmVtdTables;
  Pool: array[0..WsmVtdPages - 1] of TWsmVtdTable;
  F: TWsmVtdFault;
  Phys: QWord;
  I: LongInt;
begin
  FillChar(Dmar, SizeOf(Dmar), 0);
  Move(PAnsiChar('DMAR')^, Dmar[0], 4);
  Dmar[36] := 38;
  { DRHD: тип 0, довжина 16, регістри за $FED90000; RMRR: тип 1, довжина 24 }
  Dmar[50] := 16; Dmar[57] := $00; Dmar[58] := $D9; Dmar[59] := $FE;
  Dmar[64] := 1; Dmar[66] := 24;
  Check(WsmDmarParse(@Dmar[0], 88, D), 'DMAR розібрано');
  Check((D.Units = 1) and (D.Registers[0] = QWord($FED90000)), 'блок перекладу й адреса');
  Check((D.Reserved = 1) and (D.HostBits = 39), 'RMRR і ширина адреси');
  Dmar[50] := 0;
  Check(not WsmDmarParse(@Dmar[0], 88, D), 'нульова довжина відхиляється');
  Dmar[50] := 16;
  Check(not WsmDmarParse(@Dmar[0], 60, D), 'обрізаний блок відхиляється');
  Dmar[0] := Ord('X');
  Check(not WsmDmarParse(@Dmar[0], 88, D), 'чужа таблиця');

  for I := 0 to WsmVtdPages - 1 do
  begin
    V.Table[I] := @Pool[I];
    V.Phys[I] := QWord($100000) + QWord(I) * 4096;
  end;
  Check(not WsmVtdBuild(V, 5, 1), 'п''ять рівнів не будуємо');
  Check(not WsmVtdBuild(V, 3, QWord(65) shl 30), 'понад стелю не будуємо');
  Check(WsmVtdBuild(V, 3, QWord(4) shl 30), 'три рівні');
  Check((V.Table[1]^[0] = V.Phys[3] or 1) and (V.Table[1]^[1] = $101), 'контекст: PDPT і ширина 1');
  Check((V.Table[0]^[0] = V.Phys[1] or 1) and (V.Table[0]^[510] = V.Phys[1] or 1), 'усі шини в один контекст');
  Check(WsmVtdRootPhys(V) = V.Phys[0], 'корінь');
  Check(WsmVtdTranslate(V, $12345678, Phys) and (Phys = $12345678), 'тотожно');
  Check(not WsmVtdTranslate(V, QWord(5) shl 30, Phys), 'поза межею нема');
  Check(WsmVtdProtect(V, $00345678), 'захистили сторінку');
  Check(not WsmVtdTranslate(V, $00345000, Phys) and not WsmVtdTranslate(V, $00345FFF, Phys), 'вона закрита');
  Check(WsmVtdTranslate(V, $00344FFF, Phys) and (Phys = $00344FFF), 'сусідня ліворуч відкрита');
  Check(WsmVtdTranslate(V, $00346000, Phys) and (Phys = $00346000), 'і праворуч');
  Check(WsmVtdProtect(V, $00346000) and (V.Holes = 1), 'друга в тих самих 2 МіБ без нової таблиці');
  Check(not WsmVtdTranslate(V, $00345000, Phys), 'перша лишилась закритою');
  for I := 1 to 7 do
    Check(WsmVtdProtect(V, QWord(I) * QWord($800000)), 'ще дірка');
  Check(not WsmVtdProtect(V, $20000000), 'таблиці дірок скінчились: відмова, не мовчанка');
  Check(WsmVtdBuild(V, 4, QWord(1) shl 30) and (V.Table[1]^[0] = V.Phys[2] or 1) and
    (V.Table[1]^[1] = $102), 'чотири рівні: PML4 і ширина 2');

  F := WsmVtdFaultDecode($00345000, (QWord(1) shl 63) or (QWord(5) shl 32) or $0018);
  Check(F.Valid and (F.Address = $00345000) and (F.Source = $18) and (F.Reason = 5) and not F.IsRead,
    'відмова на записі');
  Check(WsmVtdFaultDecode(0, QWord(3) shl 62).IsRead, 'біт читання');
  Check(not WsmVtdFaultDecode($1000, 0).Valid, 'порожній запис');

  if Failed <> 0 then
  begin
    WriteLn('VTD: провалів ', Failed, ' з ', Checks);
    Halt(1);
  end;
  WriteLn('VTD=PASS checks=', Checks);
end.
