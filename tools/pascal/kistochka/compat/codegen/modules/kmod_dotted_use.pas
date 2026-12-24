{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
{ Програма бачить підпрограму модуля зі складеним іменем і дає той самий
  код виходу, що FPC: 40. }
program kmod_dotted_use;

uses kmod.dotted;

begin
  if DottedValue <> 40 then
    Halt(1);
  Halt(40);
end.
