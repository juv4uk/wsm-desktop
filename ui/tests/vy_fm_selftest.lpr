{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_fm: розбір шляхів - JoinPath, ParentPath, BaseName.

  Модуль (1038 рядків) не мав перевірок. Тест покриває три чисті
  функції шляхів і межує з хибними входами.

  Запуск: vy_fm_selftest --selftest }

program vy_fm_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_fm, vy_fm_fs, vy_fm_name, vy_system_icons;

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

procedure CheckEq(const Name, Got, Want: string);
begin
  Check(Name, Got = Want, '"' + Got + '" замість "' + Want + '"');
end;

var
  P: TPanel;

{ Номер рядка з цим ім'ям у панелі; -1, якщо такого нема. }
function Row(const C: TCommander; N: LongInt; const Name: string): LongInt;
var
  I: LongInt;
begin
  Row := -1;
  for I := 0 to C.Panel[N].Count - 1 do
    if C.Panel[N].E[I].Name = Name then
      begin Row := I; Exit; end;
end;

procedure TestOrder;
const
  { Навмисно перемішано; Want - порядок української абетки. }
  Want: array[0..11] of string = ('абрикос', 'гай', 'ґанок', 'ДІМ', 'екран',
    'єнот', 'жук', 'ирій', 'іній', 'їжак', 'йод', 'яблуко');
  Mix: array[0..11] of LongInt = (11, 2, 9, 5, 0, 8, 3, 10, 1, 7, 4, 6);
var
  Fs: TMemFs;
  FF: TFs;
  C: TCommander;
  I: LongInt;
begin
  WriteLn('== Порядок назв за українською абеткою ==');
  MemFsInit(Fs);
  FF := MemFsAsFs(Fs);
  MemFsAddDir(Fs, '/a');
  MemFsAddDir(Fs, '/empty');
  for I := 0 to High(Mix) do
    MemFsAddFile(Fs, '/a/' + Want[Mix[I]], 1);
  CommanderInit(C, FF);
  CheckEq('ліва панель починається з кореня', C.Panel[0].Path, '/');
  CommanderGoTo(C, 0, '/empty');
  CheckEq('порожня тека не має шляху курсора', CommanderCursorPath(C, 0), '');
  CommanderGoTo(C, 0, '/a');
  CheckEq('батьківський запис не має шляху файла', CommanderCursorPath(C, 0), '');
  I := Row(C, 0, 'яблуко');
  Check('файл у панелі знайдено для шляху курсора', I >= 0, '');
  if I >= 0 then
  begin
    C.Panel[0].Cursor := I;
    CheckEq('шлях курсора містить теку й ім''я', CommanderCursorPath(C, 0), '/a/яблуко');
  end;
  Check('не-коренева тека має батьківський запис',
    (C.Panel[0].Count > 0) and (C.Panel[0].E[0].Name = '..'), '');
  CommanderUp(C, 0);
  CheckEq('повернення до кореня', C.Panel[0].Path, '/');
  Check('створення теки відхиляє роздільник шляху',
    not CommanderRequestMkDir(C, 'a/b'), '');
  Check('створення теки відхиляє запис батька',
    not CommanderRequestMkDir(C, '..'), '');
  CommanderGoTo(C, 0, '/a');
  for I := 1 to High(Want) do
    Check(Want[I - 1] + ' перед ' + Want[I],
      (Row(C, 0, Want[I - 1]) >= 0) and (Row(C, 0, Want[I]) >= 0) and
      (Row(C, 0, Want[I - 1]) < Row(C, 0, Want[I])), '');
end;


procedure TestIcons;
const
  ImageExtensions: array[0..12] of string = (
    '.png', '.jpg', '.jpeg', '.gif', '.bmp', '.webp', '.svg',
    '.pbm', '.tif', '.tiff', '.ico', '.avif', '.heic');
  AudioExtensions: array[0..12] of string = (
    '.wav', '.mp3', '.flac', '.ogg', '.opus', '.m4a', '.mid',
    '.aac', '.aif', '.aiff', '.wma', '.ape', '.amr');
  VideoExtensions: array[0..11] of string = (
    '.mp4', '.mkv', '.webm', '.avi', '.mov', '.mpeg',
    '.mpg', '.m4v', '.3gp', '.3g2', '.wmv', '.flv');
  ArchiveExtensions: array[0..20] of string = (
    '.zip', '.tar', '.gz', '.xz', '.7z', '.rar', '.bz2',
    '.zst', '.tgz', '.tbz', '.tbz2', '.txz', '.lz', '.lzma',
    '.lz4', '.br', '.deb', '.rpm', '.pkg', '.apk', '.appimage');
  StorageExtensions: array[0..5] of string = (
    '.iso', '.img', '.dmg', '.vhd', '.vhdx', '.qcow2');
var
  E: TEntry;
  I: LongInt;
begin
  WriteLn('== Значки записів ==');
  E := Default(TEntry);
  E.IsDir := True;
  E.Name := '..';
  Check('батьківський каталог має значок повернення',
    CommanderEntryIcon(E) = SystemIconBack, '');
  E.Name := 'folder';
  Check('каталог має значок теки',
    CommanderEntryIcon(E) = SystemIconFolder, '');

  E.IsDir := False;
  for I := 0 to High(ImageExtensions) do
  begin
    E.Name := 'item' + ImageExtensions[I];
    Check('значок зображення ' + ImageExtensions[I],
      CommanderEntryIcon(E) = SystemIconImage, '');
  end;
  for I := 0 to High(AudioExtensions) do
  begin
    E.Name := 'item' + AudioExtensions[I];
    Check('значок аудіо ' + AudioExtensions[I],
      CommanderEntryIcon(E) = SystemIconAudio, '');
  end;
  for I := 0 to High(VideoExtensions) do
  begin
    E.Name := 'item' + VideoExtensions[I];
    Check('значок відео ' + VideoExtensions[I],
      CommanderEntryIcon(E) = SystemIconVideo, '');
  end;
  for I := 0 to High(ArchiveExtensions) do
  begin
    E.Name := 'item' + ArchiveExtensions[I];
    Check('значок архіву ' + ArchiveExtensions[I],
      CommanderEntryIcon(E) = SystemIconArchive, '');
  end;
  for I := 0 to High(StorageExtensions) do
  begin
    E.Name := 'item' + StorageExtensions[I];
    Check('значок носія ' + StorageExtensions[I],
      CommanderEntryIcon(E) = SystemIconStorage, '');
  end;

  E.Name := 'item.PNG';
  Check('розширення не зважає на регістр',
    CommanderEntryIcon(E) = SystemIconImage, '');
  E.Name := 'README';
  Check('невідомий тип лишається документом',
    CommanderEntryIcon(E) = SystemIconDocument, '');
  E.Name := 'item.zipx';
  Check('частковий збіг не робить файл архівом',
    CommanderEntryIcon(E) = SystemIconDocument, '');
  E.Name := 'item.notzip';
  Check('суфікс назви не робить файл архівом',
    CommanderEntryIcon(E) = SystemIconDocument, '');
  E.Name := 'item.backup.bz2';
  Check('останнє точне розширення визначає архів',
    CommanderEntryIcon(E) = SystemIconArchive, '');
end;

procedure TestDrop;
var
  Fs: TMemFs;
  FF: TFs;
  C: TCommander;
  SP, SI: LongInt;
begin
  WriteLn('== Миша й перетягування ==');
  MemFsInit(Fs);
  FF := MemFsAsFs(Fs);
  MemFsAddDir(Fs, '/a');
  MemFsAddDir(Fs, '/a/sub');
  MemFsAddDir(Fs, '/b');
  MemFsAddFile(Fs, '/a/x.txt', 1);
  CommanderInit(C, FF);
  CommanderGoTo(C, 0, '/a');
  CommanderGoTo(C, 1, '/b');
  C.Panel[0].Rows := 10;
  Check('клік ліворуч по другому рядку',
    CommanderHit(C, 400, 200, 5, 11 + 36, SP, SI) and (SP = 0) and (SI = 1), '');
  Check('клік праворуч по заголовку - панель без рядка',
    CommanderHit(C, 400, 200, 300, 3, SP, SI) and (SP = 1) and (SI = -1), '');
  Check('поза вмістом - мимо', not CommanderHit(C, 400, 200, -1, 5, SP, SI), '');
  Check('файл на другу панель можна', CommanderCanDrop(C, 0, Row(C, 0, 'x.txt'), 1, -1), '');
  Check('файл на теку поруч можна', CommanderCanDrop(C, 0, Row(C, 0, 'x.txt'), 0, Row(C, 0, 'sub')), '');
  Check('файл у власну теку - нема дії', not CommanderCanDrop(C, 0, Row(C, 0, 'x.txt'), 0, -1), '');
  Check('тека сама в себе не кладеться', not CommanderCanDrop(C, 0, Row(C, 0, 'sub'), 0, Row(C, 0, 'sub')), '');
  Check('".." не тягнеться', not CommanderCanDrop(C, 0, Row(C, 0, '..'), 1, -1), '');
  Check('запит переміщення', CommanderRequestDrop(C, 0, Row(C, 0, 'x.txt'), 0, Row(C, 0, 'sub')), '');
  CheckEq('куди переміщуємо', C.Pend.Dst[0], '/a/sub/x.txt');
  Check('до підтвердження файл на місці', FsExists(FF, '/a/x.txt'), '');
  CommanderConfirm(C);
  Check('після підтвердження переміщено', FsExists(FF, '/a/sub/x.txt') and not FsExists(FF, '/a/x.txt'), '');
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_fm_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== JoinPath ==');
  CheckEq('корінь і ім''я', JoinPath('/', 'x'), '/x');
  CheckEq('тека й ім''я', JoinPath('/a', 'x'), '/a/x');
  CheckEq('порожня тека', JoinPath('', 'x'), '/x');
  CheckEq('порожнє ім''я', JoinPath('/a', ''), '/a/');
  Check('подвійного слеша немає на простому вході',
    Pos('//', JoinPath('/a', 'x')) = 0, '');

  WriteLn('== ParentPath ==');
  CheckEq('батько глибокого шляху', ParentPath('/a/b'), '/a');
  CheckEq('батько однорівневого', ParentPath('/a'), '/');
  CheckEq('батько кореня', ParentPath('/'), '/');
  CheckEq('батько порожнього', ParentPath(''), '/');
  Check('батько завжди починається з слеша',
    (ParentPath('/a/b') = '/a') and (ParentPath('/x/y/z') = '/x/y'), '');

  WriteLn('== BaseName ==');
  CheckEq('ім''я з глибокого шляху', BaseName('/a/b'), 'b');
  CheckEq('ім''я однорівневого', BaseName('/a'), 'a');
  CheckEq('корінь без імені', BaseName('/'), '');
  CheckEq('порожній шлях', BaseName(''), '');
  CheckEq('відносне ім''я', BaseName('a'), 'a');
  CheckEq('хвостовий слеш не робить ім''я порожнім', BaseName('a/b/'), 'b');
  CheckEq('два хвостові слеші', BaseName('a/b//'), 'b');
  CheckEq('корінь із слешами', BaseName('//'), '');
  CheckEq('глибокий шлях зі слешем', BaseName('/x/y/z/'), 'z');

  WriteLn('== Узгодженість ==');
  CheckEq('JoinPath і BaseName узгоджені',
    BaseName(JoinPath('/a', 'b')), 'b');
  CheckEq('ParentPath від JoinPath повертає теку',
    ParentPath(JoinPath('/a', 'b')), '/a');

  WriteLn('== Хвостовий слеш теки ==');

  CheckEq('тека з хвостовим слешем', JoinPath('a/', 'x'), 'a/x');
  CheckEq('тека з двома слешами', JoinPath('a//', 'x'), 'a/x');
  CheckEq('корінь зі слешем', JoinPath('//', 'x'), '/x');
  Check('подвійного слеша немає', Pos('//', JoinPath('a/', 'x')) = 0, '');

  { Підсумок останньої дії: раніше його не було зовсім, і невдача
    виглядала як "нічого не сталося". }
  Check('порожній підсумок, коли дій не було',
    FmStatusLineOf('', 0, 0) = '', '');
  Check('успіх без пропусків',
    FmStatusLineOf('', 3, 0) = 'виконано 3', '');
  Check('успіх із пропусками',
    FmStatusLineOf('', 2, 1) = 'виконано 2, пропущено 1', '');
  Check('лише пропуски',
    FmStatusLineOf('', 0, 4) = 'виконано 0, пропущено 4', '');
  Check('повідомлення перемагає лічильники',
    FmStatusLineOf('не вдалося: бракує місця', 5, 2) = 'не вдалося: бракує місця', '');
  Check('нейтральне повідомлення показується як є',
    FmStatusLineOf('немає що скасовувати', 0, 0) = 'немає що скасовувати', '');

  { Порожня тека має казати "порожня", а не "0 ел.". ".." - це запис
    батьківської теки, а не вміст, тож тека з самим лише ".." порожня. }
  P.Count := 0;
  Check('порожня тека: нуль записів', PanelIsEmpty(P), '');
  SetLength(P.E, 2);
  P.Count := 1;
  P.E[0].Name := '..';
  Check('тека з самим лише ".." порожня', PanelIsEmpty(P), '');
  P.E[0].Name := 'лист.txt';
  Check('тека з файлом не порожня', not PanelIsEmpty(P), '');
  P.Count := 2;
  Check('тека з двома записами не порожня', not PanelIsEmpty(P), '');
  CheckEq('порожнє ім''я з хвостовим слешем', JoinPath('a/', ''), 'a/');

  TestDrop;
  TestOrder;
  TestIcons;

  WriteLn('== Межові випадки (інфо, без провалу) ==');
  WriteLn('  (інфо) ParentPath(''a/b'')     = "', ParentPath('a/b'), '"');
  WriteLn('  (інфо) JoinPath(''/'', '''')    = "', JoinPath('/', ''), '"');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
