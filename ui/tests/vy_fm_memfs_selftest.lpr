{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест TMemFs: файлова система в пам'яті.

  Модуль vy_fm мав перевірки лише для трьох функцій шляхів.
  TMemFs - це його штатний засіб перевірок ("Для перевірок є
  TMemFs у пам'яті"), і саме він досі не покривався.

  Запуск: vy_fm_memfs_selftest --selftest }

program vy_fm_memfs_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_fm;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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

var
  Fs: TMemFs;
  E: TEntryArray;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_fm_memfs_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Порожня система ==');

  Fs := TMemFs.Create;
  Check('спочатку лише корінь', Fs.Count = 1, Format('%d', [Fs.Count]));
  Check('неіснуючого немає', not Fs.Exists('/нема'), '');

  WriteLn('== Файли й теки ==');

  Fs.AddFile('/a.txt', 10);
  Check('файл з''явився', Fs.Exists('/a.txt'), '');
  Check('файл не є текою', not Fs.IsDir('/a.txt'), '');
  Check('корінь і файл', Fs.Count = 2, Format('%d', [Fs.Count]));

  Fs.AddDir('/d');
  Check('тека з''явилась', Fs.Exists('/d'), '');
  Check('тека є текою', Fs.IsDir('/d'), '');
  Check('корінь, файл і тека', Fs.Count = 3, Format('%d', [Fs.Count]));

  Check('корінь існує', Fs.Exists('/'), '');

  WriteLn('== Створення теки ==');

  Check('нова тека створюється', Fs.MakeDir('/нова'), '');
  Check('нова тека існує', Fs.Exists('/нова'), '');
  Check('повторне створення відхиляється', not Fs.MakeDir('/нова'), '');
  Check('тека поверх файла відхиляється', not Fs.MakeDir('/a.txt'), '');

  WriteLn('== Копіювання ==');

  Check('копія файла', Fs.Copy('/a.txt', '/b.txt'), '');
  Check('копія існує', Fs.Exists('/b.txt'), '');
  Check('оригінал на місці', Fs.Exists('/a.txt'), '');
  Check('копія з неіснуючого відхиляється', not Fs.Copy('/нема', '/c.txt'), '');

  WriteLn('== Видалення ==');

  Check('файл видаляється', Fs.Remove('/b.txt'), '');
  Check('видаленого немає', not Fs.Exists('/b.txt'), '');
  Check('повторне видалення відхиляється', not Fs.Remove('/b.txt'), '');
  Check('видалення неіснуючого відхиляється', not Fs.Remove('/нема'), '');

  WriteLn('== Перелік ==');

  Check('перелік кореня працює', Fs.List('/', E), '');
  Check('перелік не порожній', Length(E) > 0, Format('%d', [Length(E)]));

  Check('перелік неіснуючої теки відхиляється', not Fs.List('/нема', E), '');

  WriteLn('== Межі ==');

  Check('порожній шлях не існує', not Fs.Exists(''), '');
  Check('порожній шлях не є текою', not Fs.IsDir(''), '');
  Check('видалення порожнього шляху відхиляється', not Fs.Remove(''), '');

  Fs.Free;

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
