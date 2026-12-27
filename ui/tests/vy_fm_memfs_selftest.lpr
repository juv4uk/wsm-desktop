{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест TMemFs: файлова система в пам'яті.

  Модуль vy_fm мав перевірки лише для трьох функцій шляхів.
  TMemFs - це його штатний засіб перевірок ("Для перевірок є
  TMemFs у пам'яті"), і саме він досі не покривався.

  Запуск: vy_fm_memfs_selftest --selftest }

program vy_fm_memfs_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_fm, vy_fm_fs;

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
  FF: TFs;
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

  MemFsInit(Fs);
  FF := MemFsAsFs(Fs);
  Check('спочатку лише корінь', MemFsCount(Fs) = 1, Format('%d', [MemFsCount(Fs)]));
  Check('неіснуючого немає', not FsExists(FF, '/нема'), '');

  WriteLn('== Файли й теки ==');

  MemFsAddFile(Fs, '/a.txt', 10);
  Check('файл з''явився', FsExists(FF, '/a.txt'), '');
  Check('файл не є текою', not FsIsDir(FF, '/a.txt'), '');
  Check('корінь і файл', MemFsCount(Fs) = 2, Format('%d', [MemFsCount(Fs)]));

  MemFsAddDir(Fs, '/d');
  Check('тека з''явилась', FsExists(FF, '/d'), '');
  Check('тека є текою', FsIsDir(FF, '/d'), '');
  Check('корінь, файл і тека', MemFsCount(Fs) = 3, Format('%d', [MemFsCount(Fs)]));

  Check('корінь існує', FsExists(FF, '/'), '');

  WriteLn('== Створення теки ==');

  Check('нова тека створюється', FsMakeDir(FF, '/нова'), '');
  Check('нова тека існує', FsExists(FF, '/нова'), '');
  Check('повторне створення відхиляється', not FsMakeDir(FF, '/нова'), '');
  Check('тека поверх файла відхиляється', not FsMakeDir(FF, '/a.txt'), '');

  WriteLn('== Копіювання ==');

  Check('копія файла', FsCopy(FF, '/a.txt', '/b.txt'), '');
  Check('копія існує', FsExists(FF, '/b.txt'), '');
  Check('оригінал на місці', FsExists(FF, '/a.txt'), '');
  Check('копія з неіснуючого відхиляється', not FsCopy(FF, '/нема', '/c.txt'), '');

  WriteLn('== Видалення ==');

  Check('файл видаляється', FsRemove(FF, '/b.txt'), '');
  Check('видаленого немає', not FsExists(FF, '/b.txt'), '');
  Check('повторне видалення відхиляється', not FsRemove(FF, '/b.txt'), '');
  Check('видалення неіснуючого відхиляється', not FsRemove(FF, '/нема'), '');

  WriteLn('== Перелік ==');

  Check('перелік кореня працює', FsList(FF, '/', E), '');
  Check('перелік не порожній', Length(E) > 0, Format('%d', [Length(E)]));

  Check('перелік неіснуючої теки відхиляється', not FsList(FF, '/нема', E), '');

  WriteLn('== Межі ==');

  Check('порожній шлях не існує', not FsExists(FF, ''), '');
  Check('порожній шлях не є текою', not FsIsDir(FF, ''), '');
  Check('видалення порожнього шляху відхиляється', not FsRemove(FF, ''), '');


  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
