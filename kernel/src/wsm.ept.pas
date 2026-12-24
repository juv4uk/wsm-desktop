{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ EPT: друга трансляція адрес, якою гіпервізор бачить пам'ять гостя. Тотожне
  відображення перших 4 ГіБ великими сторінками по 2 МіБ; одну сторінку 4 КіБ
  можна зробити сторожовою, тобто забрати в неї право запису.

  Чистий модуль: таблиці лежать у записі, а фізичні адреси сторінок дає той, хто
  викликає. Тому будову перевіряє самотест на хості. }
unit wsm.ept;
{$mode objfpc}{$J-}{$CODEPAGE UTF8}

interface

const
  WsmEptDirectories = 4;               { по 1 ГіБ кожна }
  WsmEptPages = 3 + WsmEptDirectories; { PML4, PDPT, PD x4, PT }
  WsmEptPagePml4 = 0;
  WsmEptPagePdpt = 1;
  WsmEptPagePd = 2;                    { 2..5 }
  WsmEptPagePt = 6;
  WsmEptLimit = QWord(WsmEptDirectories) shl 30;

  WsmEptRead = 1;
  WsmEptWrite = 2;
  WsmEptExecute = 4;
  WsmEptRwx = 7;
  WsmEptLarge = $80;
  { Тип пам'яті в листі: WB для пам'яті, UC для вікна пристроїв під 4 ГіБ. }
  WsmEptWriteBack = 6 shl 3;
  WsmEptMmioStart = QWord($C0000000);

type
  TWsmEptTable = array[0..511] of QWord;
  PWsmEptTable = ^TWsmEptTable;

  TWsmEpt = record
    Table: array[0..WsmEptPages - 1] of PWsmEptTable;
    Phys: array[0..WsmEptPages - 1] of QWord;
    Watched: QWord;                    { фізична адреса сторожової сторінки }
    HasWatch: Boolean;
  end;

{ Table і Phys заповнює той, хто викликає. }
procedure WsmEptBuild(var E: TWsmEpt);
{ Розбиває 2 МіБ навколо Address на 4 КіБ і забирає запис в одну сторінку.
  Сторожова сторінка одна. }
function WsmEptWatch(var E: TWsmEpt; Address: QWord): Boolean;
procedure WsmEptAllowWrite(var E: TWsmEpt; Allow: Boolean);
{ Запис, який знайде процесор для Address: 0, якщо адреса не відображена. }
function WsmEptEntry(const E: TWsmEpt; Address: QWord): QWord;
function WsmEptPointer(const E: TWsmEpt): QWord;

implementation

const
  LargeSize = QWord(1) shl 21;
  AddressMask = QWord($000FFFFFFFFFF000);

function Leaf(Address: QWord): QWord;
begin
  Result := Address or WsmEptRwx;
  if Address < WsmEptMmioStart then
    Result := Result or WsmEptWriteBack;
end;

procedure WsmEptBuild(var E: TWsmEpt);
var
  I, D: LongInt;
begin
  E.HasWatch := False;
  E.Watched := 0;
  for I := 0 to WsmEptPages - 1 do
    FillChar(E.Table[I]^, SizeOf(TWsmEptTable), 0);
  E.Table[WsmEptPagePml4]^[0] := E.Phys[WsmEptPagePdpt] or WsmEptRwx;
  for D := 0 to WsmEptDirectories - 1 do
  begin
    E.Table[WsmEptPagePdpt]^[D] := E.Phys[WsmEptPagePd + D] or WsmEptRwx;
    for I := 0 to 511 do
      E.Table[WsmEptPagePd + D]^[I] :=
        Leaf((QWord(D) shl 30) + QWord(I) * LargeSize) or WsmEptLarge;
  end;
end;

function WsmEptWatch(var E: TWsmEpt; Address: QWord): Boolean;
var
  Base: QWord;
  I: LongInt;
begin
  if E.HasWatch or (Address >= WsmEptLimit) then
    Exit(False);
  Base := Address and not (LargeSize - 1);
  for I := 0 to 511 do
    E.Table[WsmEptPagePt]^[I] := Leaf(Base + QWord(I) shl 12);
  E.Table[WsmEptPagePd + (Address shr 30)]^[(Address shr 21) and 511] :=
    E.Phys[WsmEptPagePt] or WsmEptRwx;
  E.Watched := Address and AddressMask;
  E.HasWatch := True;
  WsmEptAllowWrite(E, False);
  Result := True;
end;

procedure WsmEptAllowWrite(var E: TWsmEpt; Allow: Boolean);
var
  Index: LongInt;
begin
  if not E.HasWatch then
    Exit;
  Index := (E.Watched shr 12) and 511;
  if Allow then
    E.Table[WsmEptPagePt]^[Index] := E.Table[WsmEptPagePt]^[Index] or WsmEptWrite
  else
    E.Table[WsmEptPagePt]^[Index] := E.Table[WsmEptPagePt]^[Index] and not QWord(WsmEptWrite);
end;

function WsmEptEntry(const E: TWsmEpt; Address: QWord): QWord;
var
  Pd: QWord;
begin
  if Address >= WsmEptLimit then
    Exit(0);
  Pd := E.Table[WsmEptPagePd + (Address shr 30)]^[(Address shr 21) and 511];
  if (Pd and WsmEptLarge) <> 0 then
    Exit(Pd);
  Result := E.Table[WsmEptPagePt]^[(Address shr 12) and 511];
end;

{ WB для самих таблиць, чотири рівні. }
function WsmEptPointer(const E: TWsmEpt): QWord;
begin
  Result := E.Phys[WsmEptPagePml4] or 6 or (3 shl 3);
end;

end.
