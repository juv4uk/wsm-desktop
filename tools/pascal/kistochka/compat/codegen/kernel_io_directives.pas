{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ {$I-} і {$I+}: перевірка вводу-виводу навколо виклику, що може
  відмовити. Кісточка не робить перевірок вводу-виводу взагалі, тож
  директива для неї нічого не перемикає - вона гаситься лексером, як
  {$H-}/{$H+}.

  Саме ця пара стояла на заваді саморозбору власного kistochka.lpr:
  без неї Кісточка відмовляла на рядку 143. }
program kernel_io_directives;

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  G: LongInt;

function Probe(N: LongInt): LongInt;
begin
  Probe := N * 3;
end;

begin
  {$I-}
  G := Probe(5);
  {$I+}
  { Директиви навколо виклику не змінюють ні результату, ні коду
    виходу - і FPC, і Кісточка мусять дати 0. }
  if G <> 15 then Halt(1);
  {$I-}
  G := G + Probe(1);
  {$I+}
  if G <> 18 then Halt(2);
end.
