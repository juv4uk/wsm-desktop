program InlineModifier;
function Twice(X: LongInt): LongInt; inline;
begin
  Twice := X + X;
end;
begin
  Halt(Twice(21));
end.
