{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_wm: межа в╕кон, нульов╕ розм╕ри, порожн╕й менеджер.

  Менеджер в╕кон не мав перев╕рок. Покрито м╕стк╕сть WinMax,
  повед╕нку при переповненн╕, вироджену геометр╕ю й те, що
  заголовок збер╕га╓ться.

  Запуск: vy_wm_selftest --selftest }

program vy_wm_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_region, vy_wm;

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
  Damage: TRegion;
  i, Added: LongInt;
  Ok: Boolean;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_wm_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Порожн╕й менеджер ==');

  WmInit(Wm, 80, 30);
  Check('п╕сля ╕н╕ц╕ал╕зац╕╖ в╕кон нема╓', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  WriteLn('== Додавання ==');

  WmInit(Wm, 80, 30);
  Check('перше в╕кно дода╓ться', WmAdd(Wm, 1, 1, 20, 10, 0, 'Тест'));
  Check('л╕чильник стався 1', Wm.Count = 1, Format('%d', [Wm.Count]));
  Check('заголовок збережено', Wm.Win[Wm.Count - 1].Title = 'Тест',
    Wm.Win[Wm.Count - 1].Title);

  WriteLn('== Межа WinMax ==');

  WmInit(Wm, 80, 30);
  Added := 0;
  for i := 1 to WinMax + 8 do
    if WmAdd(Wm, 0, 0, 10, 5, 0, 'В' + IntToStr(i)) then
      Inc(Added);
  Check('додано р╕вно WinMax в╕кон', Added = WinMax,
    Format('%d зам╕сть %d', [Added, WinMax]));
  Check('л╕чильник не перевищу╓ WinMax', Wm.Count <= WinMax,
    Format('%d', [Wm.Count]));
  Check('понад межу в╕кно не дода╓ться',
    not WmAdd(Wm, 0, 0, 10, 5, 0, 'зайве'));

  WriteLn('== Вироджена геометр╕я ==');

  WmInit(Wm, 80, 30);
  Ok := WmAdd(Wm, 0, 0, 0, 0, 0, 'нуль');
  Check('нульовий розм╕р не валить програму', True);
  WriteLn('  (╕нфо) WmAdd(0,0,0,0) = ', Ok);

  WmInit(Wm, 80, 30);
  Ok := WmAdd(Wm, -5, -5, 10, 5, 0, 'м╕нус');
  Check('в╕д''╓мн╕ координати не валять програму', True);
  WriteLn('  (╕нфо) WmAdd(-5,-5,10,5) = ', Ok);

  WriteLn('== Повторна ╕н╕ц╕ал╕зац╕я ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 0, 0, 10, 5, 0, 'а');
  WmInit(Wm, 40, 20);
  Check('повторна ╕н╕ц╕ал╕зац╕я очища╓ в╕кна', Wm.Count = 0,
    Format('%d', [Wm.Count]));

  { Порожн╕й Диспетчер завдань ма╓ пояснити, що в╕кон нема╓, а не
    показувати порожню рамку. Заглушка не ╓ в╕кном: TaskCount = 0,
    тож "Закрити в╕кно" на н╕й н╕чого не робить. }
  WriteLn('== Порожн╕й диспетчер завдань ==');
  WmTaskOpen(Wm, Damage);
  Check('в╕кон нема╓', Wm.TaskCount = 0, '');
  Check('показано пояснювальний рядок',
    Wm.TaskDlg.Ctl[0].ItemCount = 1, '');

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
