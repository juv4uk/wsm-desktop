{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Подієвий самотест вікна Pascal-редактора (#1473). }
program vy_editor_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_region, vy_wm, vy_cells, vy_events, vy_editor, vy_editor_host,
  vy_editbuf, vy_editfile;

var
  Wm: TWm;
  Damage: TRegion;
  E: TEvent;
  Path, Err, Text: string;
  App, Cmd, I: LongInt;
  Buffer: TEditBuf;
  Checks, Fails: LongInt;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if not Ok then
  begin
    Inc(Fails);
    WriteLn('НЕ ПРОЙШЛО: ', Name);
  end;
end;

begin
  Checks := 0;
  Fails := 0;
  SetLength(Damage, 0);
  WmInit(Wm, 800, 600);

  Check(EditorIsPascalKeyword('function'), 'підсвітка: function');
  Check(EditorIsPascalKeyword('procedure'), 'підсвітка: procedure');
  Check(EditorIsPascalKeyword('interface'), 'підсвітка: interface');
  Check(EditorIsPascalKeyword('implementation'), 'підсвітка: implementation');
  Check(EditorIsPascalKeyword('constructor'), 'підсвітка: constructor');
  Check(EditorIsPascalKeyword('destructor'), 'підсвітка: destructor');
  Check(EditorIsPascalKeyword('private'), 'підсвітка: private');
  Check(EditorIsPascalKeyword('property'), 'підсвітка: property');
  Check(EditorIsPascalKeyword('downto'), 'підсвітка: downto');
  Check(EditorIsPascalKeyword('cdecl'), 'підсвітка: cdecl');
  Check(EditorIsPascalKeyword('reintroduce'), 'підсвітка: reintroduce');
  Check(EditorIsPascalKeyword('finalization'), 'підсвітка: finalization');
  Check(EditorIsPascalKeyword('initialization'), 'підсвітка: initialization');
  Check(EditorIsPascalKeyword('resourcestring'), 'підсвітка: resourcestring');
  Check(EditorIsPascalKeyword('dispinterface'), 'підсвітка: dispinterface');
  Check(not EditorIsPascalKeyword('procedural'), 'підсвітка: невідоме слово не ключове');

  EditorNew(Wm, Damage);
  I := WmFindApp(Wm, EditorApp);
  Check((I >= 0) and (Wm.Win[I].Kind = 6), 'редактор це вікно системи з сіткою');
  Check(EditorCurrentPath = '', 'новий документ без шляху');

  E := MakeKey(Ord('a'), 0);
  Check(EditorHandleKey(Wm, E, Damage), 'перша клавіша оброблена редактором');
  E := MakeKey(Ord('b'), 0);
  EditorHandleKey(Wm, E, Damage);
  E := MakeKey(kLeft, 0);
  EditorHandleKey(Wm, E, Damage);
  E := MakeKey(Ord('c'), 0);
  EditorHandleKey(Wm, E, Damage);
  Check(EditorText = 'acb', 'клавіші й курсор змінюють спільний UTF-8 буфер');

  EditorCommand(Wm, EditorCmdSelectAll, Damage);
  E := MakeKey(Ord('x'), 0);
  EditorHandleKey(Wm, E, Damage);
  Check(EditorText = 'x', 'набір замінює виділений текст');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditorText = 'acb', 'скасування повертає попередній текст');
  EditorCommand(Wm, EditorCmdRedo, Damage);
  Check(EditorText = 'x', 'повторення відновлює зміну');

  Check(EditorBlockClose(Wm, Damage), 'незбережений документ захищено від Alt+F4');
  I := WmFindApp(Wm, EditorApp);
  Check(EditorBlocksCloseClick(Wm, Wm.Win[I].X + Wm.Win[I].W - 2,
    Wm.Win[I].Y + 3, Damage), 'незбережений документ захищено від кнопки закриття');

  E := MakeKey(Ord('s'), modCtrl);
  Check(EditorHandleKey(Wm, E, Damage), 'Ctrl+S прийнято як скорочення програми');
  Check(WmTakeAppCmd(Wm, App, Cmd) and (App = EditorApp) and (Cmd = EditorCmdSave),
    'Ctrl+S потрапляє до спільної черги меню з повним ID');
  EditorHostCommand(Wm, App, Cmd, Damage);
  I := WmFindApp(Wm, EditorApp);
  Check((I >= 0) and (Wm.Win[I].Kind = 7),
    'Ctrl+S без шляху відкриває системний діалог Save As');
  Check(WmDialogKey(Wm, kEsc, 0, Damage), 'Esc доступний у діалозі Save As');
  EditorTake(Wm, Damage);
  Check(WmFindApp(Wm, EditorApp) >= 0, 'скасування Save As лишає редактор відкритим');
  EditorHostPoll(Wm, Damage);

  Path := 'vy-editor-selftest.tmp.pas';
  EditorRequestSave(Path);
  EditorHostPoll(Wm, Damage);
  Check(FileExists(Path), 'host записав файл');
  Check(not EditorModified and (EditorCurrentPath = Path), 'після запису документ позначений збереженим');
  Err := EditLoadFile(Path, Buffer);
  Check((Err = '') and (EditGetText(Buffer) = 'x'), 'файл можна прочитати через файловий host');

  EditorOpenPath(Wm, Path, Damage);
  EditorHostPoll(Wm, Damage);
  Check(EditorText = 'x', 'відкриття знову завантажує збережений текст');

  E := MakeKey(Ord('o'), modCtrl);
  Check(EditorHandleKey(Wm, E, Damage), 'Ctrl+O приймається редактором');
  Check(WmTakeAppCmd(Wm, App, Cmd) and (App = EditorApp) and (Cmd = EditorCmdOpen),
    'Ctrl+O доходить до host із повним ID');
  EditorHostCommand(Wm, App, Cmd, Damage);
  Check(WmFindApp(Wm, AppCommander) >= 0, 'Відкрити показує системний Командер');
  Check(WmRaiseApp(Wm, EditorApp, Damage), 'редактор можна повернути на передній план');

  { Клацання, протягування й Backspace проходять через події того самого вікна. }
  I := WmFindApp(Wm, EditorApp);
  E := MakeMouse(evMouseDown, Wm.Win[I].X + 1 + 4 * CellW,
    Wm.Win[I].Y + 10 + 2);
  EditorHandleMouse(Wm, E, Damage);
  E := MakeMouse(evMouseMove, Wm.Win[I].X + 1 + 5 * CellW,
    Wm.Win[I].Y + 10 + 2);
  EditorHandleMouse(Wm, E, Damage);
  E := MakeMouse(evMouseUp, Wm.Win[I].X + 1 + 5 * CellW,
    Wm.Win[I].Y + 10 + 2);
  EditorHandleMouse(Wm, E, Damage);
  E := MakeKey(kBackspace, 0);
  EditorHandleKey(Wm, E, Damage);
  Check(EditorText = '', 'миша виділяє текст, Backspace видаляє виділення');
  EditorCommand(Wm, EditorCmdUndo, Damage);
  Check(EditorText = 'x', 'скасування відновлює видалене мишею');

  DeleteFile(Path);
  if Fails = 0 then
    WriteLn('vy_editor: усі ', Checks, ' перевірок пройшли')
  else
  begin
    WriteLn('vy_editor: не пройшло ', Fails, ' з ', Checks);
    Halt(1);
  end;
end.
