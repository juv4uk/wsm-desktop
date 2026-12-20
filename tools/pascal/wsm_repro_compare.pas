{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Пор╕вняння двох зб╕рок: чи в╕дтворювана зб╕рка.

  Бере два файли й каже, чи однаковий у них SHA-256. Це перший крок до
  Diverse Double-Compiling: DDC вимага╓, щоб зб╕рка була детерм╕нованою,
  ╕накше пор╕внювати б╕нарники нема╓ сенсу.

  Сам ╕нструмент н╕чого не збира╓ - лише пор╕вню╓. Збирання робить
  Makefile або CI, щоб не викликати зовн╕шн╕х команд ╕з FPC.

  Використання: wsm-repro-compare ФАЙЛ1 ФАЙЛ2 }

program wsm_repro_compare;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, Classes, bazar_sha256;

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
    WriteLn(StdErr, 'нема╓ файлу: ', ParamStr(1));
    Halt(2);
  end;
  if not FileExists(ParamStr(2)) then
  begin
    WriteLn(StdErr, 'нема╓ файлу: ', ParamStr(2));
    Halt(2);
  end;

  A := HashFile(ParamStr(1));
  B := HashFile(ParamStr(2));

  WriteLn('  ', ParamStr(1), ': ', A);
  WriteLn('  ', ParamStr(2), ': ', B);

  if A = B then
  begin
    WriteLn('в╕дтворювано: так');
    Halt(0);
  end;
  WriteLn('в╕дтворювано: Н╤');
  Halt(1);
end.
