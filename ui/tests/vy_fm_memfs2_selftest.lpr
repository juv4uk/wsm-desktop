{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест TMemFs, друга частина: ReadHead ╕ Move.

  Перший тест TMemFs покрив додавання, коп╕ювання, видалення й
  перел╕к. Тут - читання вм╕сту з обмеженням довжини й
  перейменування з ус╕ма в╕дмовами.

  Запуск: vy_fm_memfs2_selftest --selftest }

program vy_fm_memfs2_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_fm;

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

var
  Fs: TMemFs;
  Text, Err: string;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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
  Check('вм╕ст непорожн╕й', Text <> '');
  Check('вм╕ст згаду╓ ╕м''я', Pos('/a.txt', Text) > 0);

  Err := Fs.ReadHead('/a.txt', 5, Text);
  Check('обмеження довжини без помилки', Err = '', Err);
  Check('вм╕ст обр╕зано до 5', Length(Text) = 5, Format('%d', [Length(Text)]));

  Err := Fs.ReadHead('/a.txt', 0, Text);
  Check('нульове обмеження без помилки', Err = '', Err);
  Check('нульове обмеження да╓ порожн╕й вм╕ст', Text = '',
    '"' + Text + '"');

  Err := Fs.ReadHead('/d', 100, Text);
  Check('читання теки в╕дхиля╓ться', Err <> '', 'помилки не було');

  Err := Fs.ReadHead('/нема', 100, Text);
  Check('читання не╕снуючого в╕дхиля╓ться', Err <> '', 'помилки не було');

  WriteLn('== Move ==');

  Fs.Free;
  Fs := TMemFs.Create;
  Fs.AddFile('/a.txt', 10);

  Check('перейменування працю╓', Fs.Move('/a.txt', '/b.txt'));
  Check('старого ╕мен╕ нема╓', not Fs.Exists('/a.txt'));
  Check('нове ╕м''я ╕сну╓', Fs.Exists('/b.txt'));

  Fs.AddFile('/c.txt', 10);
  Check('перейменування на зайняте ╕м''я в╕дхиля╓ться',
    not Fs.Move('/b.txt', '/c.txt'));
  Check('джерело лишилось', Fs.Exists('/b.txt'));

  Check('перейменування не╕снуючого в╕дхиля╓ться',
    not Fs.Move('/нема', '/x.txt'));
  Check('перейменування в не╕снуючу теку в╕дхиля╓ться',
    not Fs.Move('/b.txt', '/нема/b.txt'));

  WriteLn('== Перейменування теки ==');

  Fs.Free;
  Fs := TMemFs.Create;
  Fs.AddDir('/d');
  Fs.AddFile('/d/f.txt', 10);

  Check('перейменування теки працю╓', Fs.Move('/d', '/e'));
  Check('тека на новому м╕сц╕', Fs.Exists('/e'));

  Fs.AddDir('/g');
  Check('теку в саму себе в╕дхилено', not Fs.Move('/g', '/g/g'));

  Fs.Free;

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
