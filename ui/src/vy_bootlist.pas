{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Записи запуску прошивки (UEFI Boot####): прочитати перелік і сказати, з чого
  почати наступного разу (BootNext). Порядку запуску не чіпає: BootNext діє раз.
  Читання й запис дає той, хто має прошивку (ядро); тут лише розбір. }
unit vy_bootlist;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  BootMax = 16;
  BootDataMax = 2048;

type
  { Size на вході місткість, на виході довжина. }
  TBootGet = function(const Name: string; Buf: PByte; var Size: LongInt): Boolean;
  TBootSet = function(const Name: string; Buf: PByte; Size: LongInt): Boolean;

  TBootEntry = record
    Num: Word;
    Name: string;
    Current: Boolean;    { з нього запущено зараз }
  end;

  TBootList = record
    Count: LongInt;
    Item: array[0..BootMax - 1] of TBootEntry;
  end;

var
  BootGet: TBootGet = nil;
  BootSet: TBootSet = nil;

function BootAvailable: Boolean;
function BootVarName(Num: Word): string;
{ Назва з запису EFI_LOAD_OPTION; '' коли запис зіпсований або вимкнений. }
function BootEntryName(Data: PByte; Size: LongInt): string;
{ Записи в порядку BootOrder. }
procedure BootListRead(var L: TBootList);
function BootNextSet(Num: Word): Boolean;

implementation

function BootAvailable: Boolean;
begin
  BootAvailable := Assigned(BootGet) and Assigned(BootSet);
end;

function BootVarName(Num: Word): string;
const
  Hex: array[0..15] of Char = '0123456789ABCDEF';
begin
  BootVarName := 'Boot' + Hex[(Num shr 12) and 15] + Hex[(Num shr 8) and 15] +
    Hex[(Num shr 4) and 15] + Hex[Num and 15];
end;

{ EFI_LOAD_OPTION: ознаки (4 байти), довжина шляху (2), назва UCS-2 з нулем. }
function BootEntryName(Data: PByte; Size: LongInt): string;
var
  I: LongInt;
  C: Word;
begin
  BootEntryName := '';
  if (Data = nil) or (Size < 8) or ((Data[0] and 1) = 0) then
    Exit;
  I := 6;
  while I + 1 < Size do
  begin
    C := Data[I] or (Word(Data[I + 1]) shl 8);
    if C = 0 then
      Exit;
    if C < 32 then
      C := Ord('?');
    if C < $80 then
      BootEntryName := BootEntryName + Chr(C)
    else if C < $800 then
      BootEntryName := BootEntryName + Chr($C0 or (C shr 6)) + Chr($80 or (C and 63))
    else if (C >= $D800) and (C <= $DFFF) then
      BootEntryName := BootEntryName + '?'
    else
      BootEntryName := BootEntryName + Chr($E0 or (C shr 12)) + Chr($80 or ((C shr 6) and 63)) +
        Chr($80 or (C and 63));
    Inc(I, 2);
  end;
  BootEntryName := '';      { назва без кінцевого нуля: запис обрізаний }
end;

procedure BootListRead(var L: TBootList);
var
  Order: array[0..127] of Byte;
  Data: array[0..BootDataMax - 1] of Byte;
  Now: array[0..1] of Byte;
  OrderSize, Size, I: LongInt;
  Num: Word;
  Current: LongInt;
  Name: string;
begin
  L.Count := 0;
  if not BootAvailable then
    Exit;
  Current := -1;
  Size := SizeOf(Now);
  if BootGet('BootCurrent', @Now[0], Size) and (Size = 2) then
    Current := Now[0] or (Now[1] shl 8);
  OrderSize := SizeOf(Order);
  if not BootGet('BootOrder', @Order[0], OrderSize) then
    Exit;
  I := 0;
  while (I + 1 < OrderSize) and (L.Count < BootMax) do
  begin
    Num := Order[I] or (Word(Order[I + 1]) shl 8);
    Inc(I, 2);
    Size := SizeOf(Data);
    if not BootGet(BootVarName(Num), @Data[0], Size) then
      Continue;
    Name := BootEntryName(@Data[0], Size);
    if Name = '' then
      Continue;
    L.Item[L.Count].Num := Num;
    L.Item[L.Count].Name := Name;
    L.Item[L.Count].Current := Num = Current;
    Inc(L.Count);
  end;
end;

function BootNextSet(Num: Word): Boolean;
var
  Value: array[0..1] of Byte;
begin
  Value[0] := Num and 255;
  Value[1] := Num shr 8;
  BootNextSet := BootAvailable and BootSet('BootNext', @Value[0], 2);
end;

end.
