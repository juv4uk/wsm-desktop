{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_out: WritePbm пише справжній PBM і не перезаписує наявний
  файл. Пише лише в тимчасовий каталог, прибирає за собою. }
program vy_out_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_frame, vy_out;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function ReadHead(const Path: string; N: LongInt): string;
var
  H: File;
  I: LongInt;
  Buf: array of Byte;
begin
  Result := '';
  AssignFile(H, Path);
  {$I-}
  Reset(H, 1);
  {$I+}
  if IOResult <> 0 then
    Exit;
  SetLength(Buf, N);
  BlockRead(H, Buf[0], N);
  CloseFile(H);
  Result := '';
  if N > 0 then
    for I := 0 to N - 1 do
      Result := Result + Chr(Buf[I]);
end;

var
  F: TFrame;
  Path, R: string;
  Size1: Int64;
begin
  Failures := 0;

  Path := IncludeTrailingPathDelimiter(GetTempDir(False)) +
          'vy_out_selftest_' + IntToStr(Random(1000000)) + '.pbm';
  if FileExists(Path) then
    DeleteFile(Path);

  FrameInit(F, 8, 4);

  { 1. Запис у вільний шлях проходить без помилки. }
  R := WritePbm(F, Path);
  Check(R = '', 'запис у вільний шлях без помилки');
  Check(FileExists(Path), 'файл створено');

  { 2. Заголовок справжнього PBM: P4, далі розміри. }
  Check(Copy(ReadHead(Path, 2), 1, 2) = 'P4', 'заголовок починається з P4');
  Check(Pos('8 4', ReadHead(Path, 32)) > 0, 'у заголовку розміри 8 4');

  { 3. Повторний запис у той самий шлях відмовляє. }
  Size1 := FileSize(Path);
  R := WritePbm(F, Path);
  Check(R <> '', 'повторний запис відхиляється');
  Check(Pos('уже існує', R) > 0, 'причина відмови — файл уже існує');
  Check(FileSize(Path) = Size1, 'наявний файл не перезаписано');

  { 4. Запис у недоступний каталог відмовляє, а не падає. }
  R := WritePbm(F, '/nonexistent-dir-xyz/out.pbm');
  Check(R <> '', 'запис у недоступний каталог відхиляється');

  if FileExists(Path) then
    DeleteFile(Path);

  WriteLn('vy_out selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
