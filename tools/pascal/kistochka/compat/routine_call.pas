{ Kistochka shared-subset fixture: typed function parameters and result. }
program KistochkaRoutineCall;

function AddValues(LeftValue, RightValue: LongInt): LongInt;
begin
  AddValues := LeftValue + RightValue;
end;

begin
  if AddValues(19, 23) <> 42 then
    Halt(1);
end.
