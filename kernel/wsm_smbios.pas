{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  SMBIOS: що прошивка знає про плату, BIOS і модулі пам'яті (DMTF DSP0134).

  Чиста логіка без заліза: на вході байти точки входу й таблиці, на виході запис.
  Таблицю пише прошивка, тож їй не довіряють: кожне читання перевіряє межу, зіпсована
  структура зупиняє розбір.

  Серійні номери, UUID і інвентарні мітки навмисно не читаються: вікно ~Залізо~ фотографують
  і пересилають, а для визначення заліза вони не потрібні.
}
unit wsm_smbios;

{$mode fpc}{$H+}{$J-}{$CODEPAGE UTF8}

interface

const
  WsmSmbiosModuleMax = 16;
  { Більшої таблиці ядро не читає: на настільних платах вона кілька кілобайтів. }
  WsmSmbiosTableMax = 65536;

type
  TWsmSmbiosText = string[64];

  TWsmSmbiosModule = record
    Slot: TWsmSmbiosText;       { напис гнізда на платі }
    Maker: TWsmSmbiosText;
    Part: TWsmSmbiosText;       { модель модуля }
    SizeMiB: LongWord;          { 0: прошивка не знає }
    SpeedMT: LongWord;          { на якій швидкості працює; 0: невідомо }
    Kind: Byte;                 { код типу пам'яті SMBIOS }
  end;

  TWsmSmbios = record
    BiosVendor, BiosVersion, BiosDate: TWsmSmbiosText;
    SystemMaker, SystemProduct: TWsmSmbiosText;
    BoardMaker, BoardProduct: TWsmSmbiosText;
    Slots: LongInt;             { гнізд пам'яті в таблиці }
    ModuleCount: LongInt;       { з них зайнятих (і записаних у Modules) }
    Modules: array[0..WsmSmbiosModuleMax - 1] of TWsmSmbiosModule;
  end;

{ Точка входу ~_SM3_~ або ~_SM_~: де таблиця і скільки в ній байтів (для ~_SM3_~ це
  найбільша можлива довжина). False, якщо підпис, довжина чи контрольна сума не сходяться. }
function WsmSmbiosEntry(Data: PByte; Avail: LongWord; var TableAddress: QWord;
  var TableLength: LongWord): Boolean;

{ Розбирає Len байтів таблиці. Info спершу очищується. }
procedure WsmSmbiosParse(Data: PByte; Len: LongWord; var Info: TWsmSmbios);

{ Назва типу пам'яті; порожньо для невідомого коду. }
function WsmSmbiosMemoryKind(Code: Byte): string;

implementation

function SumOk(Data: PByte; Count: LongWord): Boolean;
var
  I: LongWord;
  S: Byte;
begin
  S := 0;
  I := 0;
  while I < Count do
  begin
    S := Byte(S + Data[I]);
    Inc(I);
  end;
  SumOk := S = 0;
end;

function Matches(Data: PByte; const Anchor: ShortString): Boolean;
var
  I: LongInt;
begin
  Matches := False;
  for I := 1 to Length(Anchor) do
    if Data[I - 1] <> Byte(Anchor[I]) then
      Exit;
  Matches := True;
end;

{ Числа в таблиці молодшим байтом уперед і не вирівняні: читаємо по байту. }
function LE(Data: PByte; Count: LongInt): QWord;
var
  I: LongInt;
begin
  LE := 0;
  for I := Count - 1 downto 0 do
    LE := (LE shl 8) or Data[I];
end;

function WsmSmbiosEntry(Data: PByte; Avail: LongWord; var TableAddress: QWord;
  var TableLength: LongWord): Boolean;
var
  Size: LongWord;
begin
  TableAddress := 0;
  TableLength := 0;
  WsmSmbiosEntry := False;
  if (Data = nil) or (Avail < $18) then
    Exit;
  if Matches(Data, '_SM3_') then
  begin
    Size := Data[$06];
    if (Size < $18) or (Size > Avail) or not SumOk(Data, Size) then
      Exit;
    TableLength := LongWord(LE(Data + $0C, 4));
    TableAddress := LE(Data + $10, 8);
  end
  else if Matches(Data, '_SM_') then
  begin
    if Avail < $1F then
      Exit;
    Size := Data[$05];
    { Версія 2.1 помилково називала довжину $1E. }
    if Size = $1E then
      Size := $1F;
    if (Size < $1F) or (Size > Avail) or not SumOk(Data, Size) then
      Exit;
    TableLength := LongWord(LE(Data + $16, 2));
    TableAddress := LE(Data + $18, 4);
  end
  else
    Exit;
  WsmSmbiosEntry := (TableAddress <> 0) and (TableLength >= 4);
end;

function WsmSmbiosMemoryKind(Code: Byte): string;
begin
  case Code of
    $0F: WsmSmbiosMemoryKind := 'SDRAM';
    $12: WsmSmbiosMemoryKind := 'DDR';
    $13: WsmSmbiosMemoryKind := 'DDR2';
    $18: WsmSmbiosMemoryKind := 'DDR3';
    $1A: WsmSmbiosMemoryKind := 'DDR4';
    $1B: WsmSmbiosMemoryKind := 'LPDDR';
    $1C: WsmSmbiosMemoryKind := 'LPDDR2';
    $1D: WsmSmbiosMemoryKind := 'LPDDR3';
    $1E: WsmSmbiosMemoryKind := 'LPDDR4';
    $22: WsmSmbiosMemoryKind := 'DDR5';
    $23: WsmSmbiosMemoryKind := 'LPDDR5';
  else
    WsmSmbiosMemoryKind := '';
  end;
end;

function Lower(const S: TWsmSmbiosText): TWsmSmbiosText;
var
  I: LongInt;
  Buf: TWsmSmbiosText;
begin
  { Кісточка не присвоює елемент імені функції: спершу місцева змінна. }
  Buf := S;
  for I := 1 to Length(Buf) do
    if (Buf[I] >= 'A') and (Buf[I] <= 'Z') then
      Buf[I] := Chr(Ord(Buf[I]) + 32);
  Lower := Buf;
end;

{ Заглушки, які виробники лишають замість справжньої назви. }
function Placeholder(const S: TWsmSmbiosText): Boolean;
var
  L: TWsmSmbiosText;
begin
  L := Lower(S);
  Placeholder := (L = 'to be filled by o.e.m.') or (L = 'default string') or
    (L = 'system manufacturer') or (L = 'system product name') or
    (L = 'system version') or (L = 'not specified') or (L = 'not available') or
    (L = 'unknown') or (L = 'none') or (L = 'undefined') or (L = 'empty');
end;

type
  { Одна структура: форматована частина і набір рядків за нею. }
  TStruct = record
    Data: PByte;          { початок структури }
    Size: LongWord;       { довжина форматованої частини }
    Strings: LongWord;    { зсув набору рядків від Data }
    Total: LongWord;      { разом із рядками та завершальними нулями }
  end;

{ Рядок номер Index (з одиниці) набору; Index = 0 означає "нема". }
function Text(const S: TStruct; Index: Byte): TWsmSmbiosText;
var
  P, Stop: LongWord;
  N: LongInt;
  Ch: Byte;
  Space: Boolean;
  Buf: TWsmSmbiosText;
begin
  { Кісточка не присвоює елемент імені функції: спершу місцева змінна.
    Text := '' стоїть до ранніх Exit: без нього порожній результат не задано. }
  Buf := '';
  Text := '';
  if Index = 0 then
    Exit;
  P := S.Strings;
  Stop := S.Total - 1;
  N := 1;
  while (N < Index) and (P < Stop) do
  begin
    if S.Data[P] = 0 then
      Inc(N);
    Inc(P);
  end;
  if N <> Index then
    Exit;
  Space := False;
  while (P < Stop) and (S.Data[P] <> 0) do
  begin
    Ch := S.Data[P];
    Inc(P);
    if Ch = 32 then
    begin
      Space := Buf <> '';
      Continue;
    end;
    if (Ch < 32) or (Ch > 126) then
      Continue;
    if Space and (Length(Buf) < High(Buf)) then
      Buf := Buf + ' ';
    Space := False;
    if Length(Buf) < High(Buf) then
    begin
      { Кісточка не клеїть рядок із Chr(): спершу місце, тоді сам символ. }
      Buf := Buf + ' ';
      Buf[Length(Buf)] := Chr(Ch);
    end;
  end;
  if Placeholder(Buf) then
    Buf := '';
  Text := Buf;
end;

function ByteAt(const S: TStruct; Offset: LongWord): Byte;
begin
  if Offset < S.Size then
    ByteAt := S.Data[Offset]
  else
    ByteAt := 0;
end;

function NumberAt(const S: TStruct; Offset, Count: LongWord): LongWord;
begin
  if Offset + Count <= S.Size then
    NumberAt := LongWord(LE(S.Data + Offset, Count))
  else
    NumberAt := 0;
end;

procedure ReadModule(const S: TStruct; var Info: TWsmSmbios);
var
  Size, Extended: LongWord;
  M: LongInt;
begin
  if S.Size < $15 then
    Exit;
  Inc(Info.Slots);
  Size := NumberAt(S, $0C, 2);
  if Size = 0 then
    Exit;                                     { порожнє гніздо }
  M := Info.ModuleCount;
  if M >= WsmSmbiosModuleMax then
    Exit;
  Inc(Info.ModuleCount);
  if Size = $FFFF then
    Info.Modules[M].SizeMiB := 0              { є, але розмір невідомий }
  else if Size = $7FFF then
  begin
    Extended := NumberAt(S, $1C, 4);
    Info.Modules[M].SizeMiB := Extended and $7FFFFFFF;
  end
  else if (Size and $8000) <> 0 then
    Info.Modules[M].SizeMiB := (Size and $7FFF) shr 10   { одиниця КіБ }
  else
    Info.Modules[M].SizeMiB := Size;
  Info.Modules[M].Slot := Text(S, ByteAt(S, $10));
  Info.Modules[M].Kind := ByteAt(S, $12);
  Info.Modules[M].Maker := Text(S, ByteAt(S, $17));
  Info.Modules[M].Part := Text(S, ByteAt(S, $1A));
  { Налаштована швидкість (на якій працює), а як її нема, паспортна. }
  Info.Modules[M].SpeedMT := NumberAt(S, $20, 2);
  if (Info.Modules[M].SpeedMT = 0) or (Info.Modules[M].SpeedMT = $FFFF) then
    Info.Modules[M].SpeedMT := NumberAt(S, $15, 2);
  if Info.Modules[M].SpeedMT = $FFFF then
    Info.Modules[M].SpeedMT := 0;
end;

procedure Clear(var Info: TWsmSmbios);
var
  I: LongInt;
begin
  Info.BiosVendor := '';
  Info.BiosVersion := '';
  Info.BiosDate := '';
  Info.SystemMaker := '';
  Info.SystemProduct := '';
  Info.BoardMaker := '';
  Info.BoardProduct := '';
  Info.Slots := 0;
  Info.ModuleCount := 0;
  for I := 0 to WsmSmbiosModuleMax - 1 do
  begin
    Info.Modules[I].Slot := '';
    Info.Modules[I].Maker := '';
    Info.Modules[I].Part := '';
    Info.Modules[I].SizeMiB := 0;
    Info.Modules[I].SpeedMT := 0;
    Info.Modules[I].Kind := 0;
  end;
end;

procedure WsmSmbiosParse(Data: PByte; Len: LongWord; var Info: TWsmSmbios);
var
  At, P: LongWord;
  S: TStruct;
  Kind: Byte;
  Board: Boolean;
begin
  Clear(Info);
  if Data = nil then
    Exit;
  if Len > WsmSmbiosTableMax then
    Len := WsmSmbiosTableMax;
  Board := False;
  At := 0;
  while At + 4 <= Len do
  begin
    S.Data := Data + At;
    Kind := S.Data[0];
    S.Size := S.Data[1];
    if (S.Size < 4) or (At + S.Size > Len) then
      Exit;
    { Набір рядків кінчається двома нулями поспіль. }
    P := S.Size;
    while (At + P + 1 < Len) and not ((S.Data[P] = 0) and (S.Data[P + 1] = 0)) do
      Inc(P);
    if At + P + 1 >= Len then
      Exit;
    S.Strings := S.Size;
    S.Total := P + 2;
    case Kind of
      0:
        begin
          Info.BiosVendor := Text(S, ByteAt(S, $04));
          Info.BiosVersion := Text(S, ByteAt(S, $05));
          Info.BiosDate := Text(S, ByteAt(S, $08));
        end;
      1:
        begin
          Info.SystemMaker := Text(S, ByteAt(S, $04));
          Info.SystemProduct := Text(S, ByteAt(S, $05));
        end;
      2:
        if not Board then
        begin
          { Перша плата: головна. Далі можуть іти карти-розширювачі. }
          Board := True;
          Info.BoardMaker := Text(S, ByteAt(S, $04));
          Info.BoardProduct := Text(S, ByteAt(S, $05));
        end;
      17:
        ReadModule(S, Info);
      127:
        Exit;
    end;
    At := At + S.Total;
  end;
end;

end.
