{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_wm: межа вікон, нульові розміри, порожній менеджер.

  Менеджер вікон не мав перевірок. Покрито місткість WinMax,
  поведінку при переповненні, вироджену геометрію й те, що
  заголовок зберігається.

  Запуск: vy_wm_selftest --selftest }

program vy_wm_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_region, vy_wm, vy_fm;

var
  DragFs: TMemFs;
  DragFm: TCommander;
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
  DragFs := TMemFs.Create;
  DragFs.AddDir('/a');
  DragFs.AddDir('/b');
  DragFs.AddFile('/a/x.txt', 1);
  DragFm := TCommander.Create(DragFs);
  DragFm.GoTo_(0, '/a');
  DragFm.GoTo_(1, '/b');
  DragFm.Panel[0].Rows := 5;
  Check('вікно Командера', WmAddCommander(Wm, 10, 20, 400, 200, DragFm, 'Файли', 0));
  RgnClear(Damage);
  { Вміст з x=11, y=30; другий рядок (x.txt після "..") з y=30+11+36. }
  FmPointerDown(Wm, 20, 80, False, Damage);
  Check('натиск вибирає рядок', (DragFm.Active = 0) and (DragFm.Panel[0].Cursor = 1));
  FmPointerMove(Wm, 300, 150, Damage);
  Check('законна ціль підсвічена', DragFm.HintPanel = 1);
  FmPointerUp(Wm, 300, 150, Damage);
  Check('відпускання питає підтвердження', (Wm.FmId <> 0) and (DragFm.Pend.Dst[0] = '/b/x.txt'));
  Check('без підтвердження файл на місці', DragFs.Exists('/a/x.txt'));
  Check('підсвітка знята', DragFm.HintPanel = -1);
  WmInit(Wm, 80, 30);
  Check('після ініціалізації вікон немає', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  WriteLn('== Вікно системних налаштувань ==');
  WmInit(Wm, 480, 270);
  Damage := nil;
  WmSettingsOpen(Wm, Damage);
  Check('вікно налаштувань відкривається', Wm.SetId <> 0);
  Check('заголовок повідомлення відповідає режиму збірки',
    Wm.SetDlg.Ctl[0].Text = WmSettingsTitleText, Wm.SetDlg.Ctl[0].Text);
  Check('доступні всі сторінки налаштувань',
    Wm.SetDlg.Ctl[1].ItemCount = 12,
    Format('%d', [Wm.SetDlg.Ctl[1].ItemCount]));

  WriteLn('== Додавання ==');

  WmInit(Wm, 80, 30);
  Check('перше вікно додається', WmAdd(Wm, 1, 1, 20, 10, 0, 'Тест'));
  Check('лічильник стався 1', Wm.Count = 1, Format('%d', [Wm.Count]));
  Check('заголовок збережено', Wm.Win[Wm.Count - 1].Title = 'Тест',
    Wm.Win[Wm.Count - 1].Title);

  WriteLn('== Межа WinMax ==');

  WmInit(Wm, 80, 30);
  Added := 0;
  for i := 1 to WinMax + 8 do
    if WmAdd(Wm, 0, 0, 10, 5, 0, 'В' + IntToStr(i)) then
      Inc(Added);
  Check('додано рівно WinMax вікон', Added = WinMax,
    Format('%d замість %d', [Added, WinMax]));
  Check('лічильник не перевищує WinMax', Wm.Count <= WinMax,
    Format('%d', [Wm.Count]));
  Check('понад межу вікно не додається',
    not WmAdd(Wm, 0, 0, 10, 5, 0, 'зайве'));

  WriteLn('== Вироджена геометрія ==');

  WmInit(Wm, 80, 30);
  Ok := WmAdd(Wm, 0, 0, 0, 0, 0, 'нуль');
  Check('нульовий розмір не валить програму', True);
  WriteLn('  (інфо) WmAdd(0,0,0,0) = ', Ok);

  WmInit(Wm, 80, 30);
  Ok := WmAdd(Wm, -5, -5, 10, 5, 0, 'мінус');
  Check('від''ємні координати не валять програму', True);
  WriteLn('  (інфо) WmAdd(-5,-5,10,5) = ', Ok);

  WriteLn('== Повторна ініціалізація ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 0, 0, 10, 5, 0, 'а');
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
