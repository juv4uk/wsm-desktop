{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_wm: межа вікон, нульові розміри, порожній менеджер.

  Менеджер вікон не мав перевірок. Покрито місткість WinMax,
  поведінку при переповненні, вироджену геометрію й те, що
  заголовок зберігається.

  Запуск: vy_wm_selftest --selftest }

program vy_wm_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_region, vy_os, vy_wm_pages, vy_wm_settings, vy_fm, vy_fm_fs, vy_wm_commander, vy_wm_syswin, vy_wm_core;

var
  DragFs: TMemFs;
  DragFF: TFs;
  DragFm: TCommander;
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string); overload;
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

procedure Check(const Name: string; Ok: Boolean); overload;
begin
  Check(Name, Ok, '');
end;

var
  HwFakeLines: LongInt = 0;

{ Підставне ядро для вікна "Залізо": стільки рядків, скільки скаже тест. }
function HwFake(Index: LongInt; var Line: string): Boolean;
begin
  HwFake := Index < HwFakeLines;
  if HwFake then
    Line := 'рядок ' + IntToStr(Index);
end;

procedure HwPress(var Wm: TWm; Cmd: LongInt; var Damage: TRegion);
begin
  Wm.HwDlg.Result := Cmd;
  WmHardwareTake(Wm, Damage);
end;

var
  Wm: TWm;
  Damage: TRegion;
  i, Added: LongInt;
  Ok: Boolean;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_wm_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Порожній менеджер ==');

  { Перетягування файла на другу панель Командера відкриває підтвердження. }
  WmInit(Wm, 480, 270);
  MemFsInit(DragFs);
  DragFF := MemFsAsFs(DragFs);
  MemFsAddDir(DragFs, '/a');
  MemFsAddDir(DragFs, '/b');
  MemFsAddFile(DragFs, '/a/x.txt', 1);
  CommanderInit(DragFm, DragFF);
  CommanderGoTo(DragFm, 0, '/a');
  CommanderGoTo(DragFm, 1, '/b');
  DragFm.Panel[0].Rows := 5;
  Check('вікно Командера', WmAddCommander(Wm, 10, 20, 400, 200, @DragFm, 'Файли', 0));
  RgnClear(Damage);
  { Вміст з x=11, y=30; другий рядок (x.txt після "..") з y=30+11+36. }
  FmPointerDown(Wm, 20, 80, False, Damage);
  Check('натиск вибирає рядок', (DragFm.Active = 0) and (DragFm.Panel[0].Cursor = 1));
  FmPointerMove(Wm, 300, 150, Damage);
  Check('законна ціль підсвічена', DragFm.HintPanel = 1);
  FmPointerUp(Wm, 300, 150, Damage);
  Check('відпускання питає підтвердження', (Wm.FmId <> 0) and (DragFm.Pend.Dst[0] = '/b/x.txt'));
  Check('без підтвердження файл на місці', FsExists(DragFF, '/a/x.txt'));
  Check('підсвітка знята', DragFm.HintPanel = -1);
  WmInit(Wm, 80, 30);
  Check('після ініціалізації вікон немає', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  WriteLn('== Вікно системних налаштувань ==');
  WmInit(Wm, 480, 270);
  RgnClear(Damage);
  WmSettingsOpen(Wm, Damage);
  Check('вікно налаштувань відкривається', Wm.SetId <> 0);
  Check('заголовок повідомлення відповідає режиму збірки',
    Wm.SetDlg.Ctl[0].Text = WmSettingsTitleText, Wm.SetDlg.Ctl[0].Text);
  Check('доступні всі сторінки налаштувань',
    Wm.SetDlg.Ctl[1].ItemCount = 12,
    Format('%d', [Wm.SetDlg.Ctl[1].ItemCount]));

  WriteLn('== Вікно заліза ==');
  WmInit(Wm, 480, 270);
  RgnClear(Damage);
  OsSetHardwareHook(nil);
  WmHardwareOpen(Wm, Damage);
  Check('без ядра вікно відкривається й каже про це',
    (Wm.HwId <> 0) and (Wm.HwDlg.Ctl[1].ItemCount = 1), Format('%d', [Wm.HwDlg.Ctl[1].ItemCount]));
  HwPress(Wm, 2, Damage);
  Check('Закрити прибирає вікно', (Wm.HwId = 0) and (Wm.Count = 0), Format('%d', [Wm.Count]));

  HwFakeLines := 30;
  OsSetHardwareHook(@HwFake);
  Check('30 рядків це три сторінки', WmHardwarePages = 3, Format('%d', [WmHardwarePages]));
  WmHardwareOpen(Wm, Damage);
  Check('перша сторінка: 12 рядків з нульового',
    (Wm.HwDlg.Ctl[1].ItemCount = 12) and (Wm.HwDlg.Ctl[1].Items[0] = 'рядок 0'),
    Format('%d', [Wm.HwDlg.Ctl[1].ItemCount]));
  HwPress(Wm, 7, Damage);
  Check('Далі веде на другу', (Wm.HwPage = 1) and (Wm.HwDlg.Ctl[1].Items[0] = 'рядок 12') and
    (Wm.Count = 1), Format('%d', [Wm.HwPage]));
  HwPress(Wm, 7, Damage);
  Check('третя сторінка: решта шість', Wm.HwDlg.Ctl[1].ItemCount = 6,
    Format('%d', [Wm.HwDlg.Ctl[1].ItemCount]));
  HwPress(Wm, 7, Damage);
  Check('з останньої Далі вертає на першу', Wm.HwPage = 0, Format('%d', [Wm.HwPage]));
  HwPress(Wm, 6, Damage);
  Check('з першої Назад веде на останню', Wm.HwPage = 2, Format('%d', [Wm.HwPage]));
  HwPress(Wm, 2, Damage);

  WmSystemOpen(Wm, Damage);
  Wm.SysDlg.Result := 5;
  WmSystemTake(Wm, Damage);
  Check('кнопка "Залізо" у вікні "Система" відкриває перелік з першої сторінки',
    (Wm.HwId <> 0) and (Wm.HwPage = 0) and (Wm.SysId <> 0), Format('%d', [Wm.HwId]));
  OsSetHardwareHook(nil);

  WriteLn('== Додавання ==');

  WmInit(Wm, 80, 30);
  Check('перше вікно додається', WmAdd(Wm, 1, 1, 20, 10, 0, 'Тест', 0));
  Check('лічильник стався 1', Wm.Count = 1, Format('%d', [Wm.Count]));
  Check('заголовок збережено', Wm.Win[Wm.Count - 1].Title = 'Тест',
    Wm.Win[Wm.Count - 1].Title);

  WriteLn('== Межа WinMax ==');

  WmInit(Wm, 80, 30);
  Added := 0;
  for i := 1 to WinMax + 8 do
    if WmAdd(Wm, 0, 0, 10, 5, 0, 'В' + IntToStr(i), 0) then
      Inc(Added);
  Check('додано рівно WinMax вікон', Added = WinMax,
    Format('%d замість %d', [Added, WinMax]));
  Check('лічильник не перевищує WinMax', Wm.Count <= WinMax,
    Format('%d', [Wm.Count]));
  Check('понад межу вікно не додається',
    not WmAdd(Wm, 0, 0, 10, 5, 0, 'зайве', 0));

  WriteLn('== Вироджена геометрія ==');

  WmInit(Wm, 80, 30);
  Ok := WmAdd(Wm, 0, 0, 0, 0, 0, 'нуль', 0);
  Check('нульовий розмір не валить програму', True);
  WriteLn('  (інфо) WmAdd(0,0,0,0) = ', Ok);

  WmInit(Wm, 80, 30);
  Ok := WmAdd(Wm, -5, -5, 10, 5, 0, 'мінус', 0);
  Check('від''ємні координати не валять програму', True);
  WriteLn('  (інфо) WmAdd(-5,-5,10,5) = ', Ok);

  WriteLn('== Повторна ініціалізація ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 0, 0, 10, 5, 0, 'а', 0);
  WmInit(Wm, 40, 20);
  Check('повторна ініціалізація очищає вікна', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  { Порожній Диспетчер завдань має пояснити, що вікон немає, а не
    показувати порожню рамку. Заглушка не є вікном: TaskCount = 0,
    тож "Закрити вікно" на ній нічого не робить. }
  WriteLn('== Порожній диспетчер завдань ==');
  WmTaskOpen(Wm, Damage);
  Check('вікон немає', Wm.TaskCount = 0, '');
  Check('показано пояснювальний рядок',
    Wm.TaskDlg.Ctl[0].ItemCount = 1, '');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
