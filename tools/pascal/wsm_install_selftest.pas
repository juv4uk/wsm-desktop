{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест інсталятора: коди виходу на простих шляхах.

  Запускає сусідній wsm-install і перевіряє, що він НЕ падає
  необробленим винятком і не вдає успіх, коли працювати нічим.

  Саме ці два дефекти були: без аргументів - EProcess, а відсутній
  сусідній інструмент давав код 0.

  Використання: wsm-install-selftest [шлях до wsm-install] }

program wsm_install_selftest;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Process, cwstring;

var
  Fails, Checks: LongInt;
  Exe: string;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
begin
  Inc(Checks);
  if Ok then WriteLn('  PASS  ', Name)
  else begin WriteLn('  FAIL  ', Name, '  ', Detail); Inc(Fails); end;
end;

function RunInstall(const Args: array of string; out Code: LongInt): Boolean;
var
  P: TProcess;
  I: LongInt;
begin
  P := TProcess.Create(nil);
  try
    P.Executable := Exe;
    for I := Low(Args) to High(Args) do
      P.Parameters.Add(Args[I]);
    P.Options := [poUsePipes, poStderrToOutPut, poWaitOnExit];
    try
      P.Execute;
      { TProcess.ExitStatus на Linux - сирий статус очікування:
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
  WriteLn('== Самотест інсталятора ==');

  if ParamCount >= 1 then
    Exe := ParamStr(1)
  else
    Exe := IncludeTrailingPathDelimiter(ExtractFileDir(ParamStr(0)))
      + 'wsm-install';

  if not FileExists(Exe) then
  begin
    WriteLn('  ПРОПУЩЕНО: немає ', Exe);
    WriteLn('  (зберіть wsm-install поруч або передайте шлях)');
    Halt(0);
  end;

  Ran := RunInstall([], C);
  Check('без аргументів не падає винятком', Ran, '');
  Check('без аргументів код 2 (підказка)', Ran and (C = 2),
    Format('%d', [C]));

  Ran := RunInstall(['--вигаданий-прапорець'], C);
  Check('невідомий аргумент код 2', Ran and (C = 2), Format('%d', [C]));

  Ran := RunInstall(['--report', '/tmp/wsm-install-selftest.json'], C);
  Check('відсутній інструмент не дає 0', Ran and (C <> 0),
    Format('%d', [C]));
  Check('і не падає винятком', Ran, '');

  Ran := RunInstall(['--report', '/tmp/x.json', '--disk', ''], C);
  Check('порожній --disk - код 2', Ran and (C = 2), Format('%d', [C]));

  Ran := RunInstall(['--report', '--disk'], C);
  Check('прапорець як значення - код 2', Ran and (C = 2), Format('%d', [C]));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
