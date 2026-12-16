{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host самотест FPC runner (#1474): fake compiler, stdout/stderr, nonblocking poll, cancel.
  Тест Linux-only, бо desktop host і TProcess використовують Linux runner у CI.
}
program vy_fpc_host_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_fpc_host, vy_fpc_output;

var
  Checks, Failed: LongInt;
  Args: array of string;
  ErrorText, Line: string;
  Finished, HasLine: Boolean;
  ExitCode, I, Errors, Warnings: LongInt;
  D: TFpcDiagnostic;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL ', Name);
  end;
end;

begin
  Checks := 0;
  Failed := 0;
  Errors := 0;
  Warnings := 0;

  {$IFDEF UNIX}
  SetLength(Args, 2);
  Args[0] := '-c';
  Args[1] :=
    'printf "%s\n" "/tmp/тестовий проєкт/головний.pas(12,4) Error: синтаксична помилка"; ' +
    'printf "%s\n" "/tmp/тестовий проєкт/допоміжний.pas(3,2) Warning: попередження" >&2; ' +
    'sleep 0.15; exit 2';
  FpcHostStartCommand('/bin/sh', Args, GetCurrentDir, ErrorText);
  Check('fake compiler запускається без помилки', ErrorText = '');
  Check('процес працює асинхронно', FpcHostActive);

  Finished := False;
  ExitCode := -1;
  for I := 1 to 500 do
  begin
    HasLine := FpcHostPoll(Line, Finished, ExitCode);
    if HasLine and FpcParseDiagnostic(Line, D) then
    begin
      if D.Severity = fpcError then
      begin
        Inc(Errors);
        Check('UTF-8 path помилки передано без змін',
          D.Path = '/tmp/тестовий проєкт/головний.pas');
        Check('координати помилки збережені', (D.Line = 12) and (D.Column = 4));
      end
      else if D.Severity = fpcWarning then
      begin
        Inc(Warnings);
        Check('stderr попередження потрапив у спільний потік',
          (D.Path = '/tmp/тестовий проєкт/допоміжний.pas') and
          (D.Line = 3) and (D.Column = 2));
      end;
    end;
    if Finished then Break;
    Sleep(5);
  end;
  Check('fake compiler завершився', Finished);
  Check('ненульовий exit code не губиться', ExitCode = 2);
  Check('обидві діагностики отримані', (Errors = 1) and (Warnings = 1));

  SetLength(Args, 2);
  Args[0] := '-c';
  Args[1] := 'exec sleep 30';
  FpcHostStartCommand('/bin/sh', Args, GetCurrentDir, ErrorText);
  Check('другий процес стартував', (ErrorText = '') and FpcHostActive);
  FpcHostCancel;
  Finished := False;
  for I := 1 to 300 do
  begin
    FpcHostPoll(Line, Finished, ExitCode);
    if Finished then Break;
    Sleep(10);
  end;
  Check('збірку можна перервати без очікування її таймауту', Finished);
  Check('ознака скасування зберігається', FpcHostWasCancelled);
  {$ELSE}
  Check('FPC host runner працює на платформі CI', False);
  {$ENDIF}

  WriteLn('перевірок: ', Checks, ', помилок: ', Failed);
  if Failed <> 0 then Halt(1);
end.
