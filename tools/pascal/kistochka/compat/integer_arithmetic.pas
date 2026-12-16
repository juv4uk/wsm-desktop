{ Kistochka shared-subset fixture: integer arithmetic and conditional. }
program KistochkaArithmetic;

var
  LeftValue, RightValue, Total: LongInt;

begin
  LeftValue := 19;
  RightValue := 23;
  Total := LeftValue + RightValue;
  if Total <> 42 then
    Halt(1);
end.
