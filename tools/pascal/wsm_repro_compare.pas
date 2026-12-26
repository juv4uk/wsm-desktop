{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порівняння двох збірок: чи відтворювана збірка.

  Бере два файли й каже, чи однаковий у них SHA-256. Це перший крок до
  Diverse Double-Compiling: DDC вимагає, щоб збірка була детермінованою,
  інакше порівнювати бінарники немає сенсу.

  Сам інструмент нічого не збирає - лише порівнює. Збирання робить
  Makefile або CI, щоб не викликати зовнішніх команд із FPC.

  Використання: wsm-repro-compare ФАЙЛ1 ФАЙЛ2 }

program wsm_repro_compare;

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, bazar_sha256, cwstring;

function HashFile(const Path: string): string;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    Result := Sha256Stream(F);
  finally
    F.Free;
  end;
end;

var
  A, B: string;
begin
  if ParamCount < 2 then
  begin
    WriteLn('Використання: wsm-repro-compare ФАЙЛ1 ФАЙЛ2');
    Halt(2);
  end;

  if not FileExists(ParamStr(1)) then
  begin
    WriteLn(StdErr, 'немає файлу: ', ParamStr(1));
    Halt(2);
  end;
  if not FileExists(ParamStr(2)) then
  begin
    WriteLn(StdErr, 'немає файлу: ', ParamStr(2));
    Halt(2);
  end;

  A := HashFile(ParamStr(1));
  B := HashFile(ParamStr(2));

  WriteLn('  ', ParamStr(1), ': ', A);
  WriteLn('  ', ParamStr(2), ': ', B);

  if A = B then
  begin
    WriteLn('відтворювано: так');
    Halt(0);
  end;
  WriteLn('відтворювано: НІ');
  Halt(1);
end.
