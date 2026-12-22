{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program refuse_codegen_set_type_mismatch_operation;

{$mode fpc}{$CODEPAGE UTF8}

type
  TLeftElement = (left_first, left_second);
  TRightElement = (right_first, right_second);
  TLeftSet = set of TLeftElement;
  TRightSet = set of TRightElement;

var
  LeftSet: TLeftSet;
  RightSet: TRightSet;

begin
  LeftSet := LeftSet + RightSet;
end.