{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
unit kmod_self_qualified;
interface
function SelfQualifiedValue: LongInt;
implementation
var Target: LongInt;
procedure SetTarget(Target: LongInt);
begin
  kmod_self_qualified.Target := Target;
end;
function SelfQualifiedValue: LongInt;
begin
  SetTarget(37);
  SelfQualifiedValue := kmod_self_qualified.Target;
end;
end.
