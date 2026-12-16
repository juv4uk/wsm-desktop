{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_realfs: розпізнавання теки через публічний API.

  Модуль не мав перевірок. Більшість його поверхні потребує
  змонтованого образу, тож тут перевіряється лише те, що можна
  довести без нього: TRealFs.IsDir на корені, неіснуючому шляху,
  порожньому рядку, символьному пристрої та звичайному файлі.

  Тест нічого не пише — лише читає ознаки шляхів. Він навмисно
  не звертається до приватного helper-а RealIsDir.

  Запуск: vy_realfs_selftest --selftest }

program vy_realfs_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_realfs;

var
  FS: TRealFs;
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

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_realfs_selftest --selftest');
    Halt(2);
  end;

  FS := TRealFs.Create('/');
  try
    WriteLn('== TRealFs.IsDir ==');

    Check('корінь є текою', FS.IsDir('/'));
    Check('неіснуючий шлях не є текою',
      not FS.IsDir('/такої/теки/нема'));
    Check('порожній рядок не є текою', not FS.IsDir(''));
    Check('символьний пристрій не є текою', not FS.IsDir('/dev/null'));
    Check('звичайний файл не є текою', not FS.IsDir('/etc/hostname'));
  finally
    FS.Free;
  end;

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
