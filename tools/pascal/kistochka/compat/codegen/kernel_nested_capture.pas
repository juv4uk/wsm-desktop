{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вкладена підпрограма бачить змінні обвідної через статичну ланку:
  читання, запис, виклик сусіда (ще одна вкладена в ту саму обвідну) і
  два рівні вкладеності. FPC - еталон: той самий код виходу. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_nested_capture;

var
  Total: LongInt;

function Outer(A: LongInt): LongInt;
var
  Base: LongInt;
  Calls: LongInt;
  Got: LongInt;

  procedure Bump(Step: LongInt);
  begin
    Base := Base + Step;
    Calls := Calls + 1;
  end;

  function Inner: LongInt;
  begin
    { Сусід: рамка обвідної береться з власної ланки, а не з rbp. }
    Bump(1);
    Inner := Base + A + 1;
  end;

  function Deep: LongInt;
    function Deeper: LongInt;
    begin
      { Два рівні вгору: ланка ланки. }
      Deeper := Base * 2;
    end;
  begin
    Deep := Deeper;
  end;

begin
  Base := A;
  Calls := 0;
  Bump(10);
  { Виклик змінює Base: спершу значення, потім додавання - інакше
    результат залежав би від порядку обчислення операндів. }
  Got := Inner;
  Base := Base + Got;
  Got := Deep;
  Base := Base + Got;
  Outer := Base + Calls;
end;

begin
  Total := Outer(5);
  if Total <> 116 then Halt(1);
end.
