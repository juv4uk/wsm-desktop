{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_fm: розбір шляхів — JoinPath, ParentPath, BaseName.

  Модуль (1038 рядків) не мав перевірок. Тест покриває три чисті
  функції шляхів і межує з хибними входами.

  Запуск: vy_fm_selftest --selftest }

program vy_fm_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_fm, vy_frame, vy_system_icons;

var
  Failures: Integer = 0;
  Checks: Integer = 0;
  Entry: TEntry;
  Mem: TMemFs;
  Commander: TCommander;
  F: TFrame;
  X, Y, Ink: LongInt;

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

procedure CheckEq(const Name, Got, Want: string);
begin
  Check(Name, Got = Want, '"' + Got + '" замість "' + Want + '"');
end;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_fm_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== JoinPath ==');
  CheckEq('корінь і імʼя', JoinPath('/', 'x'), '/x');
  CheckEq('тека й імʼя', JoinPath('/a', 'x'), '/a/x');
  CheckEq('порожня тека', JoinPath('', 'x'), '/x');
  CheckEq('порожнє імʼя', JoinPath('/a', ''), '/a/');
  Check('подвійного слеша немає на простому вході',
    Pos('//', JoinPath('/a', 'x')) = 0);

  WriteLn('== ParentPath ==');
  CheckEq('батько глибокого шляху', ParentPath('/a/b'), '/a');
  CheckEq('батько однорівневого', ParentPath('/a'), '/');
  CheckEq('батько кореня', ParentPath('/'), '/');
  CheckEq('батько порожнього', ParentPath(''), '/');
  Check('батько завжди починається з слеша',
    (ParentPath('/a/b') = '/a') and (ParentPath('/x/y/z') = '/x/y'));

  WriteLn('== BaseName ==');
  CheckEq('імʼя з глибокого шляху', BaseName('/a/b'), 'b');
  CheckEq('імʼя однорівневого', BaseName('/a'), 'a');
  CheckEq('корінь без імені', BaseName('/'), '');
  CheckEq('порожній шлях', BaseName(''), '');
  CheckEq('відносне імʼя', BaseName('a'), 'a');

  WriteLn('== Узгодженість ==');
  CheckEq('JoinPath і BaseName узгоджені',
    BaseName(JoinPath('/a', 'b')), 'b');
  CheckEq('ParentPath від JoinPath повертає теку',
    ParentPath(JoinPath('/a', 'b')), '/a');

  WriteLn('== Категорії системних піктограм ==');
  Entry.IsDir := True;
  Entry.Name := 'Проєкти';
  Check('тека отримує піктограму теки',
    CommanderEntryIcon(Entry) = SystemIconFolder);
  Entry.Name := '..';
  Check('перехід до батьківської теки має стрілку назад',
    CommanderEntryIcon(Entry) = SystemIconBack);
  Entry.IsDir := False;
  Entry.Name := 'photo.PNG';
  Check('зображення визначається без урахування регістру',
    CommanderEntryIcon(Entry) = SystemIconImage);
  Entry.Name := 'voice.flac';
  Check('аудіо отримує піктограму звуку',
    CommanderEntryIcon(Entry) = SystemIconAudio);
  Entry.Name := 'film.webm';
  Check('відео отримує піктограму відео',
    CommanderEntryIcon(Entry) = SystemIconVideo);
  Entry.Name := 'backup.tar.gz';
  Check('архів отримує піктограму архіву',
    CommanderEntryIcon(Entry) = SystemIconArchive);
  Entry.Name := 'notes.md';
  Check('звичайний документ має типову піктограму документа',
    CommanderEntryIcon(Entry) = SystemIconDocument);
  Entry.Name := 'scan.tiff';
  Check('TIFF також є зображенням',
    CommanderEntryIcon(Entry) = SystemIconImage);
  Entry.Name := 'cover.HEIC';
  Check('HEIC визначається без урахування регістру',
    CommanderEntryIcon(Entry) = SystemIconImage);
  Entry.Name := 'voice.aiff';
  Check('AIFF є аудіо',
    CommanderEntryIcon(Entry) = SystemIconAudio);
  Entry.Name := 'voice.aac';
  Check('AAC є аудіо',
    CommanderEntryIcon(Entry) = SystemIconAudio);
  Entry.Name := 'clip.m4v';
  Check('M4V є відео',
    CommanderEntryIcon(Entry) = SystemIconVideo);
  Entry.Name := 'clip.3gp';
  Check('3GP є відео',
    CommanderEntryIcon(Entry) = SystemIconVideo);
  Entry.Name := 'bundle.tbz2';
  Check('TBZ2 є архівом',
    CommanderEntryIcon(Entry) = SystemIconArchive);
  Entry.Name := 'package.appimage';
  Check('AppImage має піктограму пакета',
    CommanderEntryIcon(Entry) = SystemIconArchive);
  Entry.Name := 'disk.qcow2';
  Check('образ диска має піктограму накопичувача',
    CommanderEntryIcon(Entry) = SystemIconStorage);
  Entry.Name := 'disk.ISO';
  Check('ISO визначається без урахування регістру',
    CommanderEntryIcon(Entry) = SystemIconStorage);

  WriteLn('== Малювання файлового менеджера ==');
  Mem := TMemFs.Create;
  Mem.AddDir('/Тека');
  Mem.AddFile('/Документ.txt', 1234);
  Commander := TCommander.Create(Mem);
  FrameInit(F, 640, 360);
  DrawCommander(F, 0, 0, 640, 360, Commander);
  Ink := 0;
  for Y := 13 to 44 do
    for X := 4 to 35 do
      if FrameGet(F, X, Y) then
        Inc(Ink);
  Check('вибрана тека має білий 32×32 гліф на темному тлі',
    Ink = 32 * 32 - SystemIconInkCount(SystemIconFolder),
    'чорних пікселів: ' + IntToStr(Ink));
  Ink := 0;
  for Y := 49 to 80 do
    for X := 4 to 35 do
      if FrameGet(F, X, Y) then
        Inc(Ink);
  Check('звичайний файл має чорний 32×32 гліф на світлому тлі',
    Ink = SystemIconInkCount(SystemIconDocument),
    'чорних пікселів: ' + IntToStr(Ink));
  Check('великі піктограми зменшують число видимих рядків до розміру кадру',
    Commander.Panel[0].Rows = 9,
    'рядків: ' + IntToStr(Commander.Panel[0].Rows));
  Commander.Free;
  Mem.Free;

  { На вузькому або низькому вікні піктограми вимикаються,
    а рядки не перекривають нижню смугу стану. }
  Mem := TMemFs.Create;
  Mem.AddDir('/Тека');
  Mem.AddFile('/Документ.txt', 1234);
  Commander := TCommander.Create(Mem);
  FrameInit(F, 120, 48);
  DrawCommander(F, 0, 0, 120, 48, Commander);
  Check('вузька панель переходить у компактний режим',
    Commander.Panel[0].Rows = 2,
    'рядків: ' + IntToStr(Commander.Panel[0].Rows));
  Check('нижня смуга не перекрита рядком або 32×32 гліфом',
    FrameGet(F, 30, 37),
    'піксель смуги стану мав бути чорним');

  FrameInit(F, 120, 24);
  DrawCommander(F, 0, 0, 120, 24, Commander);
  Check('надто низька панель не малює неповний рядок',
    Commander.Panel[0].Rows = 0,
    'рядків: ' + IntToStr(Commander.Panel[0].Rows));
  Check('межа стану залишається видимою у низькому вікні',
    FrameGet(F, 30, 13),
    'піксель смуги стану мав бути чорним');
  Commander.Free;
  Mem.Free;

  WriteLn('== Межові випадки (інфо, без провалу) ==');
  WriteLn('  (інфо) JoinPath(''a/'', ''x'')  = "', JoinPath('a/', 'x'), '"');
  WriteLn('  (інфо) ParentPath(''a/b'')     = "', ParentPath('a/b'), '"');
  WriteLn('  (інфо) BaseName(''a/b/'')      = "', BaseName('a/b/'), '"');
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
