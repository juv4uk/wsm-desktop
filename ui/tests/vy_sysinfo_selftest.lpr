{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_sysinfo: зняття коментарів і розбір тексту без диска.
  SysRead не перевіряється — він читає справжню систему. }
program vy_sysinfo_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_sysinfo;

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

var
  Info: TSysInfo;
  R: string;
begin
  Failures := 0;

  { 1. Порожній текст не валить зняття коментарів. }
  Check(SysStripComments('') = '', 'порожній текст → порожній');

  { 2. Рядок без коментаря лишається. }
  Check(Pos('рядок', SysStripComments('рядок')) > 0, 'рядок без коментаря лишається');

  { 3. Рядок-коментар зникає. }
  Check(Pos('коментар', SysStripComments('# коментар' + #10 + 'рядок')) = 0,
        'рядок-коментар зникає');

  { 4. Після зняття коментаря змістовний рядок лишається. }
  Check(Pos('рядок', SysStripComments('# коментар' + #10 + 'рядок')) > 0,
        'змістовний рядок лишається після коментаря');

  { 5. Текст із самих коментарів дає порожній результат. }
  Check(Trim(SysStripComments('# один' + #10 + '# два')) = '',
        'текст із самих коментарів → порожній');

  { 6. Розбір порожнього тексту не падає й не вигадує аргументів. }
  FillChar(Info, SizeOf(Info), 0);
  R := SysParseParameters('', Info);
  Check(R = '' , 'порожні параметри розбираються без помилки');
  Check(Info.ArgCount = 0, 'порожні параметри дають нуль аргументів');

  { 7. Розбір порожнього маніфесту не падає. }
  FillChar(Info, SizeOf(Info), 0);
  R := SysParseManifest('', Info);
  Check(R = '', 'порожній маніфест розбирається без помилки');
  Check(Info.PkgCount = 0, 'порожній маніфест дає нуль пакетів');

  WriteLn('vy_sysinfo selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
