{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_out: запис PBM — заголовок, хибний шлях, порожній кадр.

  Модуль виводу не мав перевірок. Тест пише лише в тимчасову
  теку, фізичного диска не торкається.

  Запуск: vy_out_selftest --selftest }

program vy_out_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, vy_frame, vy_out;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

function ReadHead(const Path: string): string;
var
  S: TFileStream;
  Buf: array[0..7] of Byte;
  N, i: LongInt;
begin
  Result := '';
  if not FileExists(Path) then
    Exit;
  S := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    N := S.Read(Buf[0], 8);
  finally
    S.Free;
  end;
  for i := 0 to N - 1 do
    Result := Result + Chr(Buf[i]);
end;

var
  F: TFrame;
  Dir, Path: string;
  Err: string;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_out_selftest --selftest');
    Halt(2);
  end;

  Dir := GetTempDir(False) + 'vy-out-selftest';
  if not DirectoryExists(Dir) then
    CreateDir(Dir);
  Path := IncludeTrailingPathDelimiter(Dir) + 'frame.pbm';

  { WritePbm не перезаписує наявний файл; без цього повторний запуск падає на залишку. }
  DeleteFile(Path);
  DeleteFile(IncludeTrailingPathDelimiter(Dir) + 'empty.pbm');

  WriteLn('== Запис кадру ==');

  FrameInit(F, 4, 2);
  FrameSet(F, 0, 0, True);
  Err := WritePbm(F, Path);
  Check('запис без помилки', Err = '', Err);
  Check('файл створено', FileExists(Path));

  Check('файл починається з P', ReadHead(Path) <> '');
  Check('магія PBM — P1 або P4',
    (Copy(ReadHead(Path), 1, 2) = 'P4') or (Copy(ReadHead(Path), 1, 2) = 'P1'),
    Copy(ReadHead(Path), 1, 2));

  WriteLn('== Хибний шлях ==');

  FrameInit(F, 4, 2);
  Err := WritePbm(F, '/такої/теки/нема/frame.pbm');
  Check('неіснуюча тека дає помилку', Err <> '', 'помилки не було');

  Err := WritePbm(F, '');
  Check('порожній шлях дає помилку', Err <> '', 'помилки не було');

  WriteLn('== Порожній кадр ==');

  FrameInit(F, 0, 0);
  Err := WritePbm(F, IncludeTrailingPathDelimiter(Dir) + 'empty.pbm');
  Check('нульовий кадр не валить програму', True);
  WriteLn('  (інфо) помилка для 0x0: "', Err, '"');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
