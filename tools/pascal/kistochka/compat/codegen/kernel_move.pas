{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вбудована `Move(Src, Dest, Count)`: `rep movsb`, як у RTL.
  Порядок аргумент╕в - як у FPC: `procedure Move(const source; var dest;
  count: SizeInt)`. Перший аргумент - ДЖЕРЕЛО, другий - призначення.
  Форма з ядра: `Move(P^, Fresh^, Old)` у `wsm.kheap.pas` (рядок 278).
  Приймач ╕ джерело навмисно мають Р╤ЗН╤ значення, а приймач - нул╕:
  якщо кодогенератор переплута╓ б╕к, приймач лишиться нулями ╕ перша ж
  перев╕рка спинить програму (#2485). Стара верс╕я ц╕╓╖ ф╕кстури брала
  два однаков╕ нульов╕ масиви, тому проходила й на зламаному генератор╕.
  Перекриття д╕лянок не п╕дтриму╓ться - коп╕ю╓мо вперед. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_move;

var
  A, B: array[0..3] of LongInt;
  Src, Dst: array[0..7] of Byte;
  P: PByte;
  Start: PtrUInt;

begin
  { 1. Масив -> масив: увесь обсяг, 16 байт╕в. }
  A[0] := 11; A[1] := 22; A[2] := 33; A[3] := 44;
  B[0] := 0; B[1] := 0; B[2] := 0; B[3] := 0;
  Move(A, B, 16);
  if B[0] <> 11 then Halt(1);
  if B[1] <> 22 then Halt(2);
  if B[2] <> 33 then Halt(3);
  if B[3] <> 44 then Halt(4);
  { Джерело мусить лишитися недоторканим: ╕накше коп╕ювали в ╕нший б╕к. }
  if A[0] <> 11 then Halt(5);
  if A[3] <> 44 then Halt(6);

  { 2. Частина масиву: 8 байт╕в - це два перш╕ LongInt, решта не ч╕па╓мо. }
  B[0] := 0; B[1] := 0; B[2] := 77; B[3] := 88;
  Move(A, B, 8);
  if B[0] <> 11 then Halt(7);
  if B[1] <> 22 then Halt(8);
  if B[2] <> 77 then Halt(9);
  if B[3] <> 88 then Halt(10);

  { 3. Масив -> `P^`: приймач - те, на що вказу╓ вказ╕вник, а не сам вказ╕вник. }
  Start := PtrUInt(@B[0]);
  P := PByte(Start);
  B[0] := 0; B[1] := 0;
  Move(A, P^, 8);
  if PtrUInt(P) <> Start then Halt(11);
  if B[0] <> 11 then Halt(12);
  if B[1] <> 22 then Halt(13);

  { 4. Нуль байт╕в - н╕чого не робить. }
  B[0] := 5; B[1] := 6;
  Move(A, B, 0);
  if B[0] <> 5 then Halt(14);
  if B[1] <> 6 then Halt(15);

  { 5. Байтов╕ масиви з непарним обсягом: коп╕юються саме байти, не елементи. }
  Src[0] := 1; Src[1] := 2; Src[2] := 3; Src[3] := 4; Src[4] := 5;
  Src[5] := 6; Src[6] := 7; Src[7] := 8;
  Dst[0] := 0; Dst[1] := 0; Dst[2] := 0; Dst[3] := 0;
  Dst[4] := 90; Dst[5] := 91; Dst[6] := 92; Dst[7] := 93;
  Move(Src, Dst, 5);
  if Dst[0] <> 1 then Halt(16);
  if Dst[4] <> 5 then Halt(17);
  if Dst[5] <> 91 then Halt(18);
  if Dst[7] <> 93 then Halt(19);

  { 6. `P^` як джерело й масив як приймач. }
  Start := PtrUInt(@A[0]);
  P := PByte(Start);
  B[0] := 0; B[1] := 0;
  Move(P^, B, 8);
  if PtrUInt(P) <> Start then Halt(20);
  if B[0] <> 11 then Halt(21);
  if B[1] <> 22 then Halt(22);
end.
