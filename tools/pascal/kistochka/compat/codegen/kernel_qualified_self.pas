{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
program kernel_qualified_self;
uses kmod_self_qualified;
begin
  if SelfQualifiedValue <> 37 then Halt(1);
  Halt(0);
end.
