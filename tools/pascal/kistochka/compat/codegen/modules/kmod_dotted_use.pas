{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
{ Програма бачить п╕дпрограму модуля з╕ складеним ╕менем ╕ да╓ той самий
  код виходу, що FPC: 40. }
program kmod_dotted_use;

uses kmod.dotted;

begin
  if DottedValue <> 40 then
    Halt(1);
  Halt(40);
end.
