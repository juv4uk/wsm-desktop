{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_realfs: розпізнавання теки на справжніх шляхах.

  Модуль не мав перевірок. Більшість його поверхні потребує
  змонтованого образу, тож тут перевіряється лише те, що можна
  довести без нього: RealIsDir на корені, на неіснуючому шляху,
  на порожньому рядку й на символьному пристрої.

  Тест нічого не пише — лише читає ознаки шляхів.

  Запуск: vy_realfs_selftest --selftest }

program vy_realfs_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_realfs;

var
  Failures: Integer = 0;
  Checks: Integer = 0;
  Fs: TRealFs;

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

  WriteLn('== TRealFs.IsDir ==');

  Fs := TRealFs.Create('');
  try
    Check('корінь є текою', Fs.IsDir('/'));
    Check('неіснуючий шлях не є текою',
      not Fs.IsDir('/такої/теки/нема'));
    Check('порожній рядок не є текою', not Fs.IsDir(''));
    Check('символьний пристрій не є текою', not Fs.IsDir('/dev/null'));
    Check('звичайний файл не є текою', not Fs.IsDir('/etc/hostname'));
  finally
    Fs.Free;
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
