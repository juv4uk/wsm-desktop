{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program refuse_codegen_assigned_non_pointer;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

begin
  if Assigned(1) then Halt(1);
end.