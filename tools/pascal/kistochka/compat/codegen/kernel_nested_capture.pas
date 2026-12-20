{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вкладена п╕дпрограма бачить зм╕нн╕ обв╕дно╖ через статичну ланку:
  читання, запис, виклик сус╕да (ще одна вкладена в ту саму обв╕дну) ╕
  два р╕вн╕ вкладеност╕. FPC - еталон: той самий код виходу. }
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
    { Сус╕д: рамка обв╕дно╖ береться з власно╖ ланки, а не з rbp. }
    Bump(1);
    Inner := Base + A + 1;
  end;

  function Deep: LongInt;
    function Deeper: LongInt;
    begin
      { Два р╕вн╕ вгору: ланка ланки. }
      Deeper := Base * 2;
    end;
  begin
    Deep := Deeper;
  end;

begin
  Base := A;
  Calls := 0;
  Bump(10);
  { Виклик зм╕ню╓ Base: спершу значення, пот╕м додавання - ╕накше
    результат залежав би в╕д порядку обчислення операнд╕в. }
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
