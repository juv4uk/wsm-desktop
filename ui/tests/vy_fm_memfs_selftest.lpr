{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест TMemFs: файлова система в пам'ят╕.

  Модуль vy_fm мав перев╕рки лише для трьох функц╕й шлях╕в.
  TMemFs - це його штатний зас╕б перев╕рок ("Для перев╕рок ╓
  TMemFs у пам'ят╕"), ╕ саме в╕н дос╕ не покривався.

  Запуск: vy_fm_memfs_selftest --selftest }

program vy_fm_memfs_selftest;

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
  E: TEntryArray;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_fm_memfs_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Порожня система ==');

  Fs := TMemFs.Create;
  Check('спочатку лише кор╕нь', Fs.Count = 1, Format('%d', [Fs.Count]));
  Check('не╕снуючого нема╓', not Fs.Exists('/нема'));

  WriteLn('== Файли й теки ==');

  Fs.AddFile('/a.txt', 10);
  Check('файл з''явився', Fs.Exists('/a.txt'));
  Check('файл не ╓ текою', not Fs.IsDir('/a.txt'));
  Check('кор╕нь ╕ файл', Fs.Count = 2, Format('%d', [Fs.Count]));

  Fs.AddDir('/d');
  Check('тека з''явилась', Fs.Exists('/d'));
  Check('тека ╓ текою', Fs.IsDir('/d'));
  Check('кор╕нь, файл ╕ тека', Fs.Count = 3, Format('%d', [Fs.Count]));

  Check('кор╕нь ╕сну╓', Fs.Exists('/'));

  WriteLn('== Створення теки ==');

  Check('нова тека створю╓ться', Fs.MakeDir('/нова'));
  Check('нова тека ╕сну╓', Fs.Exists('/нова'));
  Check('повторне створення в╕дхиля╓ться', not Fs.MakeDir('/нова'));
  Check('тека поверх файла в╕дхиля╓ться', not Fs.MakeDir('/a.txt'));

  WriteLn('== Коп╕ювання ==');

  Check('коп╕я файла', Fs.Copy('/a.txt', '/b.txt'));
  Check('коп╕я ╕сну╓', Fs.Exists('/b.txt'));
  Check('ориг╕нал на м╕сц╕', Fs.Exists('/a.txt'));
  Check('коп╕я з не╕снуючого в╕дхиля╓ться', not Fs.Copy('/нема', '/c.txt'));

  WriteLn('== Видалення ==');

  Check('файл видаля╓ться', Fs.Remove('/b.txt'));
  Check('видаленого нема╓', not Fs.Exists('/b.txt'));
  Check('повторне видалення в╕дхиля╓ться', not Fs.Remove('/b.txt'));
  Check('видалення не╕снуючого в╕дхиля╓ться', not Fs.Remove('/нема'));

  WriteLn('== Перел╕к ==');

  Check('перел╕к кореня працю╓', Fs.List('/', E));
  Check('перел╕к не порожн╕й', Length(E) > 0, Format('%d', [Length(E)]));

  Check('перел╕к не╕снуючо╖ теки в╕дхиля╓ться', not Fs.List('/нема', E));

  WriteLn('== Меж╕ ==');

  Check('порожн╕й шлях не ╕сну╓', not Fs.Exists(''));
  Check('порожн╕й шлях не ╓ текою', not Fs.IsDir(''));
  Check('видалення порожнього шляху в╕дхиля╓ться', not Fs.Remove(''));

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
