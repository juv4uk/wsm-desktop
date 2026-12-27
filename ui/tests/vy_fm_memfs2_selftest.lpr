{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест TMemFs, друга частина: ReadHead і Move.

  Перший тест TMemFs покрив додавання, копіювання, видалення й
  перелік. Тут - читання вмісту з обмеженням довжини й
  перейменування з усіма відмовами.

  Запуск: vy_fm_memfs2_selftest --selftest }

program vy_fm_memfs2_selftest;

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

  Fs := TMemFs.Create;
  Fs.AddFile('/a.txt', 100);
  Fs.AddDir('/d');

  Err := Fs.ReadHead('/a.txt', 1000, Text);
  Check('читання файла без помилки', Err = '', Err);
  Check('вміст непорожній', Text <> '', '');
  Check('вміст згадує ім''я', Pos('/a.txt', Text) > 0, '');

  Err := Fs.ReadHead('/a.txt', 5, Text);
  Check('обмеження довжини без помилки', Err = '', Err);
  Check('вміст обрізано до 5', Length(Text) = 5, Format('%d', [Length(Text)]));

  Err := Fs.ReadHead('/a.txt', 0, Text);
  Check('нульове обмеження без помилки', Err = '', Err);
  Check('нульове обмеження дає порожній вміст', Text = '',
    '"' + Text + '"');

  Err := Fs.ReadHead('/d', 100, Text);
  Check('читання теки відхиляється', Err <> '', 'помилки не було');

  Err := Fs.ReadHead('/нема', 100, Text);
  Check('читання неіснуючого відхиляється', Err <> '', 'помилки не було');

  WriteLn('== Move ==');

  Fs.Free;
  Fs := TMemFs.Create;
  Fs.AddFile('/a.txt', 10);

  Check('перейменування працює', Fs.Move('/a.txt', '/b.txt'), '');
  Check('старого імені немає', not Fs.Exists('/a.txt'), '');
  Check('нове ім''я існує', Fs.Exists('/b.txt'), '');

  Fs.AddFile('/c.txt', 10);
  Check('перейменування на зайняте ім''я відхиляється',
    not Fs.Move('/b.txt', '/c.txt'), '');
  Check('джерело лишилось', Fs.Exists('/b.txt'), '');

  Check('перейменування неіснуючого відхиляється',
    not Fs.Move('/нема', '/x.txt'), '');
  Check('перейменування в неіснуючу теку відхиляється',
    not Fs.Move('/b.txt', '/нема/b.txt'), '');

  WriteLn('== Перейменування теки ==');

  Fs.Free;
  Fs := TMemFs.Create;
  Fs.AddDir('/d');
  Fs.AddFile('/d/f.txt', 10);

  Check('перейменування теки працює', Fs.Move('/d', '/e'), '');
  Check('тека на новому місці', Fs.Exists('/e'), '');

  Fs.AddDir('/g');
  Check('теку в саму себе відхилено', not Fs.Move('/g', '/g/g'), '');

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
