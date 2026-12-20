{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program inline_modifier;
{ Дв╕ форми модиф╕катора: п╕сля крапки з комою ╕ перед нею. FPC прийма╓
  обидв╕, тож К╕сточка теж мусить - ╕ так само ╕гнорувати його. }
function Twice(X: LongInt): LongInt inline;
begin
  Twice := X + X;
end;
begin
  Halt(Twice(21));
end.
