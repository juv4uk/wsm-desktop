{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}
program inline_modifier;
{ Дві форми модифікатора: після крапки з комою і перед нею. FPC приймає
  обидві, тож Кісточка теж мусить — і так само ігнорувати його. }
function Twice(X: LongInt): LongInt inline;
begin
  Twice := X + X;
end;
begin
  Halt(Twice(21));
end.
