program InitializedVariables;
var
  GlobalCounter: LongInt = 7;
begin
  if GlobalCounter <> 7 then Halt(1);
end.
