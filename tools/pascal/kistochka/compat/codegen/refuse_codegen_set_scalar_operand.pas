{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program refuse_codegen_set_scalar_operand;

{$mode fpc}{$CODEPAGE UTF8}

type
  TElement = (first, second);
  TSet = set of TElement;

var
  S: TSet;

begin
  S := S + 1;
end.