{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Модуль A для перевірки порядку initialization/finalization.
  init: ExitCode := 1; final: ExitCode := ExitCode + 100. }
unit kmod_init_a;

{$mode fpc}{$CODEPAGE UTF8}{$H-}

interface

procedure TouchA;

implementation

procedure TouchA;
begin
end;

initialization
  WriteLn('init a');
  ExitCode := 1;

finalization
  ExitCode := ExitCode + 100;
end.
