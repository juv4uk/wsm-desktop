{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Рядковий літерал як байти KOI8-U: кожен байт літерала — один байт образу.

  Кісточка не перекодовує літерали: #$xx дає рівно цей байт, а типізована
  стала-вказівник тримає байти без змін. Тут закріплено саме байти KOI8-U
  (RFC 2319), а не текст у будь-якому іншому кодуванні: «Привіт» =
  F0 D2 C9 D7 A6 D4, «Ґанок» = BD C1 CE CF CB. Байти 0xA6 (і) і 0xBD (Ґ)
  — ті самі, якими KOI8-U відрізняється від KOI8-R, тож перевірка ловить
  випадкове перекодування в KOI8-R або UTF-8. }
program kernel_koi8u_literal;

{$mode objfpc}{$H-}{$J-}

const
  { «Привіт» у KOI8-U. }
  Pryvit: PChar = #$F0#$D2#$C9#$D7#$A6#$D4;
  { «Ґанок» у KOI8-U: Ґ = 0xBD, якого немає в KOI8-R. }
  Ganok: PChar = #$BD#$C1#$CE#$CF#$CB;

function ByteAt(S: PChar; Index: LongInt): Byte;
begin
  ByteAt := PByte(PtrUInt(S) + PtrUInt(Index))^;
end;

function TextLength(S: PChar): LongInt;
var
  I: LongInt;
begin
  I := 0;
  while ByteAt(S, I) <> 0 do
    I := I + 1;
  TextLength := I;
end;

var
  Code, I, Sum: LongInt;
begin
  Code := 0;

  if TextLength(Pryvit) <> 6 then
    Halt(1);
  if TextLength(Ganok) <> 5 then
    Halt(2);

  { Кожен байт — рівно той, що в KOI8-U. }
  if ByteAt(Pryvit, 0) <> $F0 then Halt(3);   { П }
  if ByteAt(Pryvit, 1) <> $D2 then Halt(4);   { р }
  if ByteAt(Pryvit, 2) <> $C9 then Halt(5);   { и }
  if ByteAt(Pryvit, 3) <> $D7 then Halt(6);   { в }
  if ByteAt(Pryvit, 4) <> $A6 then Halt(7);   { і — не 0xB3, як у KOI8-R }
  if ByteAt(Pryvit, 5) <> $D4 then Halt(8);   { т }
  if ByteAt(Ganok, 0) <> $BD then Halt(9);    { Ґ — немає в KOI8-R }
  if ByteAt(Ganok, 4) <> $CB then Halt(10);   { к }

  { Жоден байт не став двобайтовим UTF-8 і жоден не зник. }
  Sum := 0;
  for I := 0 to TextLength(Pryvit) - 1 do
    Sum := Sum + ByteAt(Pryvit, I);
  if Sum <> $F0 + $D2 + $C9 + $D7 + $A6 + $D4 then
    Halt(11);

  Sum := 0;
  for I := 0 to TextLength(Ganok) - 1 do
    Sum := Sum + ByteAt(Ganok, I);
  if Sum <> $BD + $C1 + $CE + $CF + $CB then
    Halt(12);

  { Термінатор рівно один, одразу за останнім байтом. }
  if ByteAt(Pryvit, 6) <> 0 then
    Halt(13);
  if ByteAt(Ganok, 5) <> 0 then
    Halt(14);

  Code := 41;
  Halt(Code);
end.
