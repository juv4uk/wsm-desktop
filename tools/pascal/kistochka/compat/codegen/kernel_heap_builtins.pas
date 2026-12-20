{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Купа К╕сточки: GetMem ╕ FreeMem через mmap/munmap. Перев╕ря╓мо обидв╕
  форми GetMem - з╕ зм╕нною-приймачем ╕ як вираз - ╕ те, що п╕сля
  FreeMem д╕лянку можна взяти знову. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_heap_builtins;

var
  P: PChar;
  I, Sum: LongInt;

begin
  Sum := 0;
  GetMem(P, 16);
  for I := 0 to 4 do
    P[I] := Chr(65 + I);
  P[5] := #0;
  WriteLn(P[0]);
  WriteLn(P[4]);
  for I := 0 to 4 do
    Sum := Sum + Ord(P[I]);
  WriteLn(Sum);
  FreeMem(P);

  { Друга форма: GetMem(Size) поверта╓ адресу виразом. }
  P := GetMem(8);
  P[0] := 'z';
  P[1] := #0;
  WriteLn(P[0]);
  FreeMem(P);

  WriteLn(Sum + 1);
end.
