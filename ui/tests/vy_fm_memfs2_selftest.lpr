{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест TMemFs, друга частина: ReadHead і Move.

  Перший тест TMemFs покрив додавання, копіювання, видалення й
  перелік. Тут - читання вмісту з обмеженням довжини й
  перейменування з усіма відмовами.

  Запуск: vy_fm_memfs2_selftest --selftest }

program vy_fm_memfs2_selftest;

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
  Text, Err: string;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_fm_memfs2_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== ReadHead ==');

  MemFsInit(Fs);
  FF := MemFsAsFs(Fs);
  MemFsAddFile(Fs, '/a.txt', 100);
  MemFsAddDir(Fs, '/d');

  Err := FsReadHead(FF, '/a.txt', 1000, Text);
  Check('читання файла без помилки', Err = '', Err);
  Check('вміст непорожній', Text <> '', '');
  Check('вміст згадує ім''я', Pos('/a.txt', Text) > 0, '');

  Err := FsReadHead(FF, '/a.txt', 5, Text);
  Check('обмеження довжини без помилки', Err = '', Err);
  Check('вміст обрізано до 5', Length(Text) = 5, Format('%d', [Length(Text)]));

  Err := FsReadHead(FF, '/a.txt', 0, Text);
  Check('нульове обмеження без помилки', Err = '', Err);
  Check('нульове обмеження дає порожній вміст', Text = '',
    '"' + Text + '"');

  Err := FsReadHead(FF, '/d', 100, Text);
  Check('читання теки відхиляється', Err <> '', 'помилки не було');

  Err := FsReadHead(FF, '/нема', 100, Text);
  Check('читання неіснуючого відхиляється', Err <> '', 'помилки не було');

  WriteLn('== Move ==');

  MemFsInit(Fs);
  FF := MemFsAsFs(Fs);
  MemFsAddFile(Fs, '/a.txt', 10);

  Check('перейменування працює', FsMove(FF, '/a.txt', '/b.txt'), '');
  Check('старого імені немає', not FsExists(FF, '/a.txt'), '');
  Check('нове ім''я існує', FsExists(FF, '/b.txt'), '');

  MemFsAddFile(Fs, '/c.txt', 10);
  Check('перейменування на зайняте ім''я відхиляється',
    not FsMove(FF, '/b.txt', '/c.txt'), '');
  Check('джерело лишилось', FsExists(FF, '/b.txt'), '');

  Check('перейменування неіснуючого відхиляється',
    not FsMove(FF, '/нема', '/x.txt'), '');
  Check('перейменування в неіснуючу теку відхиляється',
    not FsMove(FF, '/b.txt', '/нема/b.txt'), '');

  WriteLn('== Перейменування теки ==');

  MemFsInit(Fs);
  FF := MemFsAsFs(Fs);
  MemFsAddDir(Fs, '/d');
  MemFsAddFile(Fs, '/d/f.txt', 10);

  Check('перейменування теки працює', FsMove(FF, '/d', '/e'), '');
  Check('тека на новому місці', FsExists(FF, '/e'), '');

  MemFsAddDir(Fs, '/g');
  Check('теку в саму себе відхилено', not FsMove(FF, '/g', '/g/g'), '');


  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
