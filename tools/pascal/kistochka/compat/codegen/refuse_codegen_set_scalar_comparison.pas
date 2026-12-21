{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program refuse_codegen_set_scalar_comparison;

{$mode fpc}{$CODEPAGE UTF8}

type
  TElement = (first, second);
  TSet = set of TElement;

var
  S: TSet;

begin
  if S = 1 then
    Halt(1);
end.