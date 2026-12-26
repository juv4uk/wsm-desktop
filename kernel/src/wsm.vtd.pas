{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Intel VT-d, частина без заліза: розбір ACPI-таблиці DMAR, таблиці перекладу
  адрес пристроїв і запис відмови. Усі пристрої живуть в одному домені з
  тотожним відображенням; захищені сторінки з нього вирізані. Тому одна таблиця
  контекстів служить усім шинам. Перевіряється на хості. }
unit wsm.vtd;

{$mode fpc}{$J-}{$CODEPAGE UTF8}

interface

const
  WsmVtdMaxUnits = 8;
  WsmVtdGiB = 64;                      { стеля тотожного відображення }
  WsmVtdHoleTables = 8;                { PT для 2 МіБ, у яких є захищене }
  WsmVtdPages = 4 + WsmVtdGiB + WsmVtdHoleTables; { root, context, PML4, PDPT, PD, PT }

type
  TWsmDmar = record
    Units: LongInt;
    Registers: array[0..WsmVtdMaxUnits - 1] of QWord;
    Reserved: LongInt;                 { областей RMRR }
    HostBits: Byte;                    { скільки бітів адреси пам'яті }
  end;

  PWsmVtdTable = ^TWsmVtdTable;
  TWsmVtdTable = array[0..511] of QWord;

  TWsmVtdTables = record
    { заповнює той, хто викликає, до WsmVtdBuild }
    Table: array[0..WsmVtdPages - 1] of PWsmVtdTable;
    Phys: array[0..WsmVtdPages - 1] of QWord;
    Levels: Byte;                      { 3 або 4 }
    Holes: LongInt;                    { скільки PT зайнято }
    Limit: QWord;
  end;

  TWsmVtdFault = record
    Valid: Boolean;
    Address: QWord;
    Source: Word;                      { шина, пристрій, функція }
    Reason: Byte;
    IsRead: Boolean;
  end;

{ False: не DMAR, зіпсована довжина або жодного блоку перекладу. }
function WsmDmarParse(Table: PByte; Length: LongWord; var D: TWsmDmar): Boolean;
function WsmVtdBuild(var V: TWsmVtdTables; Levels: Byte; Limit: QWord): Boolean;
function WsmVtdRootPhys(const V: TWsmVtdTables): QWord;
{ Забирає сторінку 4 КіБ, де лежить Address, у всіх пристроїв. }
function WsmVtdProtect(var V: TWsmVtdTables; Address: QWord): Boolean;
{ Те, що побачить блок перекладу: True і фізична адреса, коли доступ дозволено. }
function WsmVtdTranslate(const V: TWsmVtdTables; Address: QWord; var Phys: QWord): Boolean;
function WsmVtdFaultDecode(Low, High: QWord): TWsmVtdFault;

implementation

const
  GiB = QWord(1) shl 30;
  LargeSize = QWord(1) shl 21;
  AddressMask = QWord($000FFFFFFFFFF000);
  ReadWrite = QWord(3);
  Large = QWord(1) shl 7;
  PageRoot = 0;
  PageContext = 1;
  PagePml4 = 2;
  PagePdpt = 3;
  PagePd = 4;
  PagePt = PagePd + WsmVtdGiB;

function Read16(P: PByte): LongWord;
begin
  Read16 := LongWord(P[0]) or (LongWord(P[1]) shl 8);
end;

function Read64(P: PByte): QWord;
var
  I: LongInt;
begin
  Read64 := 0;
  for I := 0 to 7 do
    Read64 := Read64 or (QWord(P[I]) shl (8 * I));
end;

function WsmDmarParse(Table: PByte; Length: LongWord; var D: TWsmDmar): Boolean;
var
  At, Size: LongWord;
begin
  FillChar(D, SizeOf(D), 0);
  if (Table = nil) or (Length < 48) or (Table[0] <> Ord('D')) or (Table[1] <> Ord('M')) or
     (Table[2] <> Ord('A')) or (Table[3] <> Ord('R')) then
    Exit(False);
  D.HostBits := Table[36] + 1;
  At := 48;
  while At + 4 <= Length do
  begin
    Size := Read16(Table + At + 2);
    { нульова чи обрізана довжина зациклила б розбір }
    if (Size < 4) or (At + Size > Length) then
      Exit(False);
    case Read16(Table + At) of
      0:
        { зайві блоки не можна пропустити мовчки: пристрій за ним лишився б без захисту }
        if (Size < 16) or (D.Units = WsmVtdMaxUnits) then
          Exit(False)
        else
        begin
          D.Registers[D.Units] := Read64(Table + At + 8);
          Inc(D.Units);
        end;
      1: Inc(D.Reserved);
    end;
    Inc(At, Size);
  end;
  WsmDmarParse := D.Units > 0;
end;

function WsmVtdBuild(var V: TWsmVtdTables; Levels: Byte; Limit: QWord): Boolean;
var
  I, J, Count: LongInt;
  Top: QWord;
begin
  if ((Levels <> 3) and (Levels <> 4)) or (Limit = 0) or (Limit > WsmVtdGiB * GiB) then
    Exit(False);
  for I := 0 to WsmVtdPages - 1 do
    FillChar(V.Table[I]^, SizeOf(TWsmVtdTable), 0);
  V.Levels := Levels;
  V.Holes := 0;
  Count := (Limit + GiB - 1) div GiB;
  V.Limit := QWord(Count) * GiB;
  for I := 0 to Count - 1 do
  begin
    for J := 0 to 511 do
      V.Table[PagePd + I]^[J] := (QWord(I) * GiB + QWord(J) * LargeSize) or Large or ReadWrite;
    V.Table[PagePdpt]^[I] := V.Phys[PagePd + I] or ReadWrite;
  end;
  V.Table[PagePml4]^[0] := V.Phys[PagePdpt] or ReadWrite;
  if Levels = 4 then
    Top := V.Phys[PagePml4]
  else
    Top := V.Phys[PagePdpt];
  for I := 0 to 255 do
  begin
    { контекст: присутній, переклад за таблицями; ширина 1 = три рівні, 2 = чотири; домен 1 }
    V.Table[PageContext]^[2 * I] := Top or 1;
    V.Table[PageContext]^[2 * I + 1] := QWord(Levels - 2) or (QWord(1) shl 8);
    V.Table[PageRoot]^[2 * I] := V.Phys[PageContext] or 1;
  end;
  WsmVtdBuild := True;
end;

function WsmVtdRootPhys(const V: TWsmVtdTables): QWord;
begin
  WsmVtdRootPhys := V.Phys[PageRoot];
end;

function HoleTable(const V: TWsmVtdTables; Entry: QWord): PWsmVtdTable;
var
  I: LongInt;
begin
  for I := PagePt to PagePt + V.Holes - 1 do
    if V.Phys[I] = (Entry and AddressMask) then
      Exit(V.Table[I]);
  HoleTable := nil;
end;

function WsmVtdProtect(var V: TWsmVtdTables; Address: QWord): Boolean;
var
  Pd, Pt: PWsmVtdTable;
  Slot, I: LongInt;
  Base: QWord;
begin
  if Address >= V.Limit then
    Exit(True);                        { поза відображенням пристрій і так не дістане }
  Pd := V.Table[PagePd + Address div GiB];
  Slot := (Address shr 21) and 511;
  if (Pd^[Slot] and Large) <> 0 then
  begin
    if V.Holes = WsmVtdHoleTables then
      Exit(False);
    Pt := V.Table[PagePt + V.Holes];
    Base := Address and not (LargeSize - 1);
    for I := 0 to 511 do
      Pt^[I] := (Base + QWord(I) shl 12) or ReadWrite;
    Pd^[Slot] := V.Phys[PagePt + V.Holes] or ReadWrite;
    Inc(V.Holes);
  end;
  Pt := HoleTable(V, Pd^[Slot]);
  if Pt = nil then
    Exit(False);
  Pt^[(Address shr 12) and 511] := 0;
  WsmVtdProtect := True;
end;

function WsmVtdTranslate(const V: TWsmVtdTables; Address: QWord; var Phys: QWord): Boolean;
var
  Entry: QWord;
  Pt: PWsmVtdTable;
begin
  Phys := 0;
  if Address >= V.Limit then
    Exit(False);
  Entry := V.Table[PagePd + Address div GiB]^[(Address shr 21) and 511];
  if (Entry and Large) <> 0 then
  begin
    Phys := (Entry and AddressMask and not (LargeSize - 1)) or (Address and (LargeSize - 1));
    Exit(True);
  end;
  Pt := HoleTable(V, Entry);
  if Pt = nil then
    Exit(False);
  Entry := Pt^[(Address shr 12) and 511];
  WsmVtdTranslate := (Entry and ReadWrite) <> 0;
  if WsmVtdTranslate then
    Phys := (Entry and AddressMask) or (Address and $FFF);
end;

function WsmVtdFaultDecode(Low, High: QWord): TWsmVtdFault;
begin
  WsmVtdFaultDecode.Valid := (High shr 63) <> 0;
  WsmVtdFaultDecode.Address := Low and not QWord($FFF);
  WsmVtdFaultDecode.Source := High and $FFFF;
  WsmVtdFaultDecode.Reason := (High shr 32) and $FF;
  WsmVtdFaultDecode.IsRead := ((High shr 62) and 1) <> 0;
end;

end.
