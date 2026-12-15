{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_wm: межа вікон, нульові розміри, порожній менеджер.

  Менеджер вікон не мав перевірок. Покрито місткість WinMax,
  поведінку при переповненні, вироджену геометрію й те, що
  заголовок зберігається.

  Запуск: vy_wm_selftest --selftest }

program vy_wm_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_wm, vy_frame, vy_region, vy_system_icons;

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
  Wm: TWm;
  i, Added, X, Y, Ink, Icon, IconInk, Visible, Col, Row, IconX, IconY: LongInt;
  Ok: Boolean;
  F, G: TFrame;
  Damage: TRegion;
  Mismatch: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_wm_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Порожній менеджер ==');

  WmInit(Wm, 80, 30);
  Check('після ініціалізації вікон немає', Wm.Count = 0,
    Format('%d', [Wm.Count]));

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
  Check('відʼємні координати не валять програму', True);
  WriteLn('  (інфо) WmAdd(-5,-5,10,5) = ', Ok);

  WriteLn('== Галерея системних піктограм ==');

  WmInit(Wm, 640, 480);
  SetLength(Damage, 0);
  WmSettingsOpen(Wm, Damage);
  Check('налаштування містять усі 12 сторінок',
    Wm.SetDlg.Ctl[1].ItemCount = 12);
  Wm.SetDlg.Ctl[1].Sel := 11;
  Wm.SetDlg.Result := 1;
  WmSettingsTake(Wm, Damage);
  Check('пункт «Системні значки» відкриває галерею',
    (Wm.SystemIconsId <> 0) and (Wm.Count = 1) and
    (Wm.Win[0].Kind = 10) and (Wm.Win[0].Dlg <> nil));
  FrameInit(F, 640, 480);
  WmPaintAll(Wm, F);
  Ink := 0;
  for Y := 0 to FrameH(F) - 1 do
    for X := 0 to FrameW(F) - 1 do
      if FrameGet(F, X, Y) then
        Inc(Ink);
  Check('галерея справді малює атлас у кадр', Ink > 1000, IntToStr(Ink) + ' пікселів');
  Visible := 0;
  for Icon := 0 to SystemIconCount - 1 do
  begin
    Col := Icon mod 4;
    Row := Icon div 4;
    IconX := Wm.Win[0].X + 10 + Col * 138;
    IconY := Wm.Win[0].Y + TitleH + 20 + Row * 48;
    IconInk := 0;
    for Y := 0 to SystemIconSize - 1 do
      for X := 0 to SystemIconSize - 1 do
        if FrameGet(F, IconX + X, IconY + Y) then
          Inc(IconInk);
    if IconInk > 0 then
      Inc(Visible);
  end;
  Check('у галереї видно всі 32 гліфи', Visible = SystemIconCount,
    IntToStr(Visible) + ' з ' + IntToStr(SystemIconCount));


  { Навмисно псуємо пікселі вікна й відновлюємо їх лише його регіоном. }
  FrameClone(F, G);
  for Y := Wm.Win[0].Y to Wm.Win[0].Y + Wm.Win[0].H - 1 do
    for X := Wm.Win[0].X to Wm.Win[0].X + Wm.Win[0].W - 1 do
      FrameSet(G, X, Y, not FrameGet(G, X, Y));
  SetLength(Damage, 0);
  RgnAddRect(Damage, MakeRect(Wm.Win[0].X, Wm.Win[0].Y,
    Wm.Win[0].X + Wm.Win[0].W, Wm.Win[0].Y + Wm.Win[0].H));
  WmPaint(Wm, G, Damage);
  Mismatch := 0;
  for Y := 0 to FrameH(F) - 1 do
    for X := 0 to FrameW(F) - 1 do
      if FrameGet(F, X, Y) <> FrameGet(G, X, Y) then
        Inc(Mismatch);
  Check('часткове перемалювання галереї збігається з повним',
    Mismatch = 0, IntToStr(Mismatch) + ' різних пікселів');

  Wm.SystemIconsDlg.Result := 1;
  WmSystemIconsTake(Wm, Damage);
  Check('галерея закривається своєю дією',
    (Wm.SystemIconsId = 0) and (Wm.Count = 0));

  WriteLn('== Повторна ініціалізація ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 0, 0, 10, 5, 0, 'а');
  WmInit(Wm, 40, 20);
  Check('повторна ініціалізація очищає вікна', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
