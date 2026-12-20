{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Конструкції, на яких стоїть kernel/src: типізовані const, PByte з індексами,
  Inc/Dec для вказівників, const-параметри, AnsiChar, SizeInt. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_constructs;
const
  Mask: LongWord = $FF;
  Shift: Byte = 8;
var
  Buf: array[0..7] of Byte;
  P: PByte;
  I: LongInt;
  R: LongWord;
  C: AnsiChar;
  N: SizeInt;
function ReadU32(Q: PByte): LongWord;
begin
  Result := LongWord(Q[0]) or (LongWord(Q[1]) shl 8) or (LongWord(Q[2]) shl 16) or
    (LongWord(Q[3]) shl 24);
end;
function Sum(const A: LongInt; B: LongInt): LongInt;
begin
  Result := A + B;
end;
begin
  for I := 0 to 7 do
    Buf[I] := I + 1;
  P := @Buf[0];
  R := ReadU32(P);                       { $04030201 }
  Inc(P);
  Inc(P, 2);
  Dec(P);
  C := 'k';
  N := 3;
  if P^ <> 3 then Halt(1);
  if (R shr Shift) and Mask <> 2 then Halt(2);
  if C <> 'k' then Halt(3);
  Halt(Sum(Ord(P^), N));                 { 6 }
end.
