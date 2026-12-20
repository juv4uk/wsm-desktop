{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ {$I-} ╕ {$I+}: перев╕рка вводу-виводу навколо виклику, що може
  в╕дмовити. К╕сточка не робить перев╕рок вводу-виводу взагал╕, тож
  директива для не╖ н╕чого не перемика╓ - вона гаситься лексером, як
  {$H-}/{$H+}.

  Саме ця пара стояла на завад╕ саморозбору власного kistochka.lpr:
  без не╖ К╕сточка в╕дмовляла на рядку 143. }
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
  { Директиви навколо виклику не зм╕нюють н╕ результату, н╕ коду
    виходу - ╕ FPC, ╕ К╕сточка мусять дати 0. }
  if G <> 15 then Halt(1);
  {$I-}
  G := G + Probe(1);
  {$I+}
  if G <> 18 then Halt(2);
end.
