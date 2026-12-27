{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Подієвий самотест віконного редактора: клавіатура, виділення, скасування й збереження. }
program vy_editor_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_region, vy_events, vy_editor, vy_editor_lex, vy_editor_host, vy_editbuf, vy_editfile,
  vy_frame, vy_out, vy_wm_paint, vy_wm_windows, vy_wm_core;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Path, Err: string;
  I: LongInt;
  B: PEditBuf;
  Verify: TEditBuf;
  F: TFrame;
  SnapshotPath: string;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL ', Name);
  end;
end;

procedure Key(KeyCode, Mods: LongInt);
begin
  EditorHandleKey(Wm, KeyCode, Mods, Damage);
end;

procedure TestPascalKeywordProjection;
begin
  Check(EditorTokenIsKeyword('begin'), 'підсвічування зберігає ключове слово FPC');
  Check(EditorTokenIsKeyword('program'), 'підсвічування зберігає program');
  Check(EditorTokenIsKeyword('початок'), 'українське початок розпізнається');
  Check(EditorTokenIsKeyword('ПРОГРАМА'), 'українські ключові слова не чутливі до регістру');
  Check(EditorTokenIsKeyword('ЗМІННІ'), 'кириличний І коректно зводиться до нижнього регістру');
  Check(EditorTokenIsKeyword('ФУНКЦІЯ'), 'українська функція розпізнається');
  Check(EditorTokenIsKeyword('КІНЕЦЬ'), 'кириличні великі літери коректно зводяться');
  Check(EditorTokenIsKeyword('вниз'), 'перша частина фрази "вниз до" підсвічується');
  Check(EditorTokenIsKeyword('йти'), 'перша частина фрази "йти до" підсвічується');
  Check(EditorTokenIsKeyword('ДО'), 'друга частина ALGO-фрази розпізнається');
  Check(not EditorTokenIsKeyword('початок_даних'),
    'підрядок українського ключового слова не підсвічується');
  Check(not EditorTokenIsKeyword('мійпочаток'),
    'ключове слово всередині імені не підсвічується');
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  { Знімок вікна пишеться в ui/build (з кореня сховища) або в build (з теки
    ui). З іншої теки тест падав аж наприкінці, після тридцяти перевірок, і
    виглядав як звичайна вада, тож питаємося про теку зразу. }
  if DirectoryExists('ui/build') then
    SnapshotPath := 'ui/build/editor-window.pbm'
  else if DirectoryExists('build') then
    SnapshotPath := 'build/editor-window.pbm'
  else
  begin
    WriteLn(StdErr, 'ЗАПУСК НЕ З КОРЕНЯ СХОВИЩА І НЕ З ui: немає ui', PathDelim,
      'build і немає build.');
    WriteLn(StdErr, 'Запусти з кореня сховища (ui/build/editor-selftest --selftest)');
    WriteLn(StdErr, 'або з теки ui (build/editor-selftest --selftest).');
    Halt(2);
  end;
  Checks := 0;
  Failed := 0;
  TestPascalKeywordProjection;
  WmInit(Wm, 480, 270);
  SetLength(Damage, 0);
  EditorHostBind;
  Check(not EditorRequestOpen(Wm, '', Damage), 'порожній шлях відхиляється');
  WmAdd(Wm, 12, 12, 80, 40, 3, 'Демо "Про систему"', AppEditor);
  Check(not EditorIsActive(Wm), 'інше вікно з AppEditor не є редактором');

  EditorOpenMemory(Wm, '', '', Damage);
  Check(EditorIsActive(Wm), 'власна клітинкова поверхня визначає редактор');
  Check(WmFindApp(Wm, AppEditor) >= 0, 'редактор відкриває системне вікно');
  EditorOpenMemory(Wm, 'demo.pas',
    'program Demo;'#10'var'#10'  Total: Integer;'#10'begin'#10+
    '  Total := 42; // приклад'#10'end.'#10, Damage);
  FrameInit(F, Wm.ScreenW, Wm.ScreenH);
  WmPaintAll(Wm, F);
  DeleteFile(SnapshotPath);
  Err := WritePbm(F, SnapshotPath);
  Check(Err = '', '1-бітний знімок вікна редактора створено');
  EditorOpenMemory(Wm, '', '', Damage);
  Key(Ord('b'), 0);
  Key(Ord('e'), 0);
  Key(Ord('g'), 0);
  Key(Ord('i'), 0);
  Key(Ord('n'), 0);
  Check(EditGetText(EditorBuffer^) = 'begin', 'клавіатурні події вставляють текст');
  Key(kLeft, modShift);
  Key(kLeft, modShift);
  Check(EditHasSelection(EditorBuffer^), 'Shift+стрілка створює виділення');
  Key(Ord('x'), 0);
  Check(EditGetText(EditorBuffer^) = 'begx', 'набір замінює виділений проміжок');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditGetText(EditorBuffer^) = 'begin', 'undo відновлює виділений текст');
  EditorCommand(Wm, EditorCmdSelectAll, Damage);
  Key(Ord('x'), 0);
  Check(EditGetText(EditorBuffer^) = 'x', 'Ctrl+A та набір замінюють документ');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditGetText(EditorBuffer^) = 'begin', 'undo повертає документ');

  { Скасування й повтор мають називати свій підсумок. Раніше результат
    EditUndo/EditRedo відкидався, і Ctrl+Z на порожній історії давав
    повну тишу - людина не знала, чи натиснула взагалі. }
  { Спустошуємо історію: доки скасування не скаже, що робити нічого. }
  for I := 1 to 20 do
    EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(Pos('нічого', EditorStatusText) > 0,
    'порожнє скасування називає причину');
  EditorCommand(Wm, EditorCmdRedo, Damage);
  Check(Pos('Повторено', EditorStatusText) > 0,
    'успішний повтор каже про це');
  for I := 1 to 20 do
    EditorCommand(Wm, EditorCmdRedo, Damage);
  Check(Pos('нічого', EditorStatusText) > 0,
    'порожній повтор називає причину');

  Path := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'vy-editor-' + IntToStr(GetTickCount64) + '.pas';
  B := EditorBuffer;
  EditSetText(B^, 'unit Demo;'#10'begin'#10'end.'#10);
  Err := EditSaveFile(Path, B^);
  Check(Err = '', 'host створює файл атомарним записом');
  Check(EditorRequestOpen(Wm, Path, Damage), 'редактор приймає Pascal-файл');
  EditorPump(Wm, Damage);
  Check(EditGetText(B^) = 'unit Demo;'#10'begin'#10'end.'#10, 'host завершив відкриття файла');
  Key(Ord('x'), 0);
  EditorRequestSave;
  EditorPump(Wm, Damage);
  Check(not EditModified(B^), 'Save позначає буфер незміненим');
  EditInit(Verify);
  Err := EditLoadFile(Path, Verify);
  Check((Err = '') and (Pos('xunit Demo;', EditGetText(Verify)) = 1),
    'збережений файл читається назад');
  DeleteFile(Path);

  Check(EditorSupportsPath('src/unit.pas') and EditorSupportsPath('main.lpr') and
        EditorSupportsPath('notes.txt') and not EditorSupportsPath('notes.bin'), 'фільтр типів файлів');
  WriteLn('перевірок: ', Checks, ', помилок: ', Failed);
  if Failed > 0 then
    Halt(1);
end.
