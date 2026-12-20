{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Операції над множинами: + - об'єднання, * - перетин, - - різниця.
  У FPC це побітові or / and / and not над маскою, тож код виходу мусить
  збігатися з Кісточкою. Другий тип тримає біти за межами першого байта. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_set_ops;

type
  TK = (kA, kB, kC, kD, kE);
  TSet = set of TK;
  TN = (n00, n01, n02, n03, n04, n05, n06, n07, n08, n09, n10, n11);
  TNum = set of TN;

var
  S, T: TSet;
  M: TNum;
begin
  S := [kA, kB];
  T := [kB, kC];
  S := S + T;
  if S <> [kA, kB, kC] then Halt(1);
  S := S - [kB];
  if S <> [kA, kC] then Halt(2);
  S := [kA, kB, kC] * [kB, kC, kD];
  if S <> [kB, kC] then Halt(3);

  { Ті самі операції з конструкторами з обох боків: маска без типу. }
  S := [kA] + [kA];
  if S <> [kA] then Halt(4);
  S := [kA, kD] - [kD];
  if S <> [kA] then Halt(5);

  { Порожня множина як нейтральний елемент. }
  T := [];
  S := [kB, kD];
  S := S + T;
  if S <> [kB, kD] then Halt(6);
  S := S * T;
  if S <> [] then Halt(7);

  { Різниця, якої немає: результат не змінюється. }
  S := [kA, kC];
  S := S - [kD, kE];
  if S <> [kA, kC] then Halt(8);

  { Старші біти маски. }
  M := [n00, n11];
  M := M - [n11];
  if M <> [n00] then Halt(9);
  M := M + [n08];
  if not (n08 in M) then Halt(10);
  if n11 in M then Halt(11);

  Halt(41);
end.
