{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Множина як значення: [a, b] ╕ [] праворуч в╕д присво╓ння та присво╓ння
  множини множин╕. Кожен крок зв╕ря╓ться з л╕тералом: у FPC це р╕вн╕сть
  множин, у К╕сточки - р╕вн╕сть масок LongWord, тож код виходу мусить
  зб╕гатися. Другий тип (12 член╕в) трима╓ б╕ти за межами першого байта. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_set_value;

type
  TK = (kA, kB, kC, kD, kE);
  TSet = set of TK;
  TN = (n00, n01, n02, n03, n04, n05, n06, n07, n08, n09, n10, n11);
  TNum = set of TN;

var
  S, T: TSet;
  M: TNum;
begin
  S := [kA, kC];
  if S <> [kA, kC] then Halt(1);
  S := [];
  if S <> [] then Halt(2);
  T := [kB, kD];
  if T <> [kB, kD] then Halt(3);
  S := T;
  if S <> [kB, kD] then Halt(4);
  if S = [kA, kC] then Halt(5);
  M := [n00, n11];
  if M <> [n00, n11] then Halt(6);
  if M = [n00] then Halt(7);
  Halt(41);
end.
