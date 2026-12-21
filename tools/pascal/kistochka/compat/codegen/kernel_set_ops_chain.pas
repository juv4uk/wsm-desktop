{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_set_ops_chain;

type
  TElement = (first, second, third);
  TSet = set of TElement;

var
  S: TSet;
begin
  S := ([first] + [second]) + S;
  if S <> [first, second] then Halt(1);

  S := S + ([second] + [third]);
  if S <> [first, second, third] then Halt(2);

  Halt(41);
end.
