{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Модуль B залежить від A. init: ExitCode := ExitCode * 10 + 2 (після A - 12);
  final: ExitCode := ExitCode * 2 (перед A - 24, після A - 124). }
unit kmod_init_b;

{$mode fpc}{$CODEPAGE UTF8}{$H-}

interface

uses kmod_init_a;

procedure TouchB;

implementation

procedure TouchB;
begin
  TouchA;
end;

initialization
  WriteLn('init b');
  ExitCode := ExitCode * 10 + 2;

finalization
  ExitCode := ExitCode * 2;
end.
