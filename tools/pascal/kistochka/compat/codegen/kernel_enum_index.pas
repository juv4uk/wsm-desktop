{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Масив, ╕ндексований перел╕ком: `array[TColor] of LongInt`.
  FPC бере меж╕ вим╕ру з д╕апазону значень типу (0..High(TColor));
  К╕сточка мусить дати той самий образ ╕ той самий код виходу.
  Другий масив (4 члени) перев╕ря╓, що межа не прибита до 3. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_enum_index;

type
  TColor = (cRed, cGreen, cBlue);
  TQuad = (q0, q1, q2, q3);

var
  A: array[TColor] of LongInt;
  Q: array[TQuad] of Byte;
  C: TColor;

begin
  A[cRed] := 5;
  A[cGreen] := 7;
  A[cBlue] := 11;
  C := cGreen;
  A[C] := A[C] + 1;
  if A[cRed] <> 5 then Halt(1);
  if A[cGreen] <> 8 then Halt(2);
  if A[cBlue] <> 11 then Halt(3);
  if SizeOf(A) <> 12 then Halt(4);

  Q[q0] := 1;
  Q[q1] := 2;
  Q[q2] := 4;
  Q[q3] := 8;
  if SizeOf(Q) <> 4 then Halt(5);
  if Q[q3] <> 8 then Halt(6);
  if Q[q1] <> 2 then Halt(7);

  Halt(A[cRed] + A[C] + A[cBlue] + Q[q2]);  { 5 + 8 + 11 + 4 = 28 }
end.
