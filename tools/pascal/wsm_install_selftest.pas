{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест ╕нсталятора: коди виходу на простих шляхах.

  Запуска╓ сус╕дн╕й wsm-install ╕ перев╕ря╓, що в╕н НЕ пада╓
  необробленим винятком ╕ не вда╓ усп╕х, коли працювати н╕чим.

  Саме ц╕ два дефекти були: без аргумент╕в - EProcess, а в╕дсутн╕й
  сус╕дн╕й ╕нструмент давав код 0.

  Використання: wsm-install-selftest [шлях до wsm-install] }

program wsm_install_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Process;

var
  Fails, Checks: LongInt;
  Exe: string;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then WriteLn('  PASS  ', Name)
  else begin WriteLn('  FAIL  ', Name, '  ', Detail); Inc(Fails); end;
end;

function RunInstall(const Args: array of string; out Code: LongInt): Boolean;
var
  P: TProcess;
  I: Integer;
begin
  P := TProcess.Create(nil);
  try
    P.Executable := Exe;
    for I := Low(Args) to High(Args) do
      P.Parameters.Add(Args[I]);
    P.Options := [poUsePipes, poStderrToOutPut, poWaitOnExit];
    try
      P.Execute;
      { TProcess.ExitStatus на Linux - сирий статус оч╕кування:
        код 2 приходить як 512. Беремо старший байт. }
      Code := P.ExitStatus;
      if Code > 255 then
        Code := Code shr 8;
      Result := True;
    except
      on E: Exception do
      begin
        Code := -1;
        Result := False;
      end;
    end;
  finally
    P.Free;
  end;
end;

var
  C: LongInt;
  Ran: Boolean;
begin
  Fails := 0; Checks := 0;
  WriteLn('== Самотест ╕нсталятора ==');

  if ParamCount >= 1 then
    Exe := ParamStr(1)
  else
    Exe := IncludeTrailingPathDelimiter(ExtractFileDir(ParamStr(0)))
      + 'wsm-install';

  if not FileExists(Exe) then
  begin
    WriteLn('  ПРОПУЩЕНО: нема╓ ', Exe);
    WriteLn('  (збер╕ть wsm-install поруч або передайте шлях)');
    Halt(0);
  end;

  Ran := RunInstall([], C);
  Check('без аргумент╕в не пада╓ винятком', Ran);
  Check('без аргумент╕в код 2 (п╕дказка)', Ran and (C = 2),
    Format('%d', [C]));

  Ran := RunInstall(['--вигаданий-прапорець'], C);
  Check('нев╕домий аргумент код 2', Ran and (C = 2), Format('%d', [C]));

  Ran := RunInstall(['--report', '/tmp/wsm-install-selftest.json'], C);
  Check('в╕дсутн╕й ╕нструмент не да╓ 0', Ran and (C <> 0),
    Format('%d', [C]));
  Check('╕ не пада╓ винятком', Ran);

  Ran := RunInstall(['--report', '/tmp/x.json', '--disk', ''], C);
  Check('порожн╕й --disk - код 2', Ran and (C = 2), Format('%d', [C]));

  Ran := RunInstall(['--report', '--disk'], C);
  Check('прапорець як значення - код 2', Ran and (C = 2), Format('%d', [C]));

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
