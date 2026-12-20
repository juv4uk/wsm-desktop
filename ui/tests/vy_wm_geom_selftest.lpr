{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_wm, геометр╕я: чи збер╕га╓ться те, що передали.

  Перший тест vy_wm перев╕ряв лише межу WinMax. Тут - що WmAdd
  справд╕ кладе X, Y, W, H, вид ╕ заголовок у в╕кно, що два в╕кна
  не плутають геометр╕ю й що задовгий заголовок не валить.

  Запуск: vy_wm_geom_selftest --selftest }

program vy_wm_geom_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_wm;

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
  i, A, B: LongInt;
  Long: string;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_wm_geom_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Геометр╕я одного в╕кна ==');

  WmInit(Wm, 80, 30);
  Check('в╕кно додано', WmAdd(Wm, 2, 3, 20, 10, 0, 'Тест'));
  i := Wm.Count - 1;
  Check('X збережено', Wm.Win[i].X = 2, Format('%d', [Wm.Win[i].X]));
  Check('Y збережено', Wm.Win[i].Y = 3, Format('%d', [Wm.Win[i].Y]));
  Check('W збережено', Wm.Win[i].W = 20, Format('%d', [Wm.Win[i].W]));
  Check('H збережено', Wm.Win[i].H = 10, Format('%d', [Wm.Win[i].H]));
  Check('вид збережено', Wm.Win[i].Kind = 0, Format('%d', [Wm.Win[i].Kind]));
  Check('заголовок збережено', Wm.Win[i].Title = 'Тест', Wm.Win[i].Title);

  WriteLn('== Два в╕кна не плутаються ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 1, 1, 10, 5, 0, 'перше');
  WmAdd(Wm, 40, 20, 30, 8, 0, 'друге');
  A := 0;
  B := 1;
  Check('перше зберегло свою геометр╕ю',
    (Wm.Win[A].X = 1) and (Wm.Win[A].W = 10) and (Wm.Win[A].Title = 'перше'));
  Check('друге зберегло свою геометр╕ю',
    (Wm.Win[B].X = 40) and (Wm.Win[B].W = 30) and (Wm.Win[B].Title = 'друге'));
  Check('номери в╕кон р╕зн╕', Wm.Win[A].Id <> Wm.Win[B].Id,
    Format('%d ╕ %d', [Wm.Win[A].Id, Wm.Win[B].Id]));

  WriteLn('== Задовгий заголовок ==');

  WmInit(Wm, 80, 30);
  Long := '';
  for i := 1 to 400 do
    Long := Long + 'Я';
  Check('в╕кно з довгим заголовком дода╓ться',
    WmAdd(Wm, 0, 0, 10, 5, 0, Long));
  Check('заголовок обр╕зано, а не об╕рвано посеред байта',
    Length(Wm.Win[Wm.Count - 1].Title) <= 127,
    Format('%d', [Length(Wm.Win[Wm.Count - 1].Title)]));

  WriteLn('== Геометр╕я за межами екрана ==');

  WmInit(Wm, 80, 30);
  Check('в╕кно ширше за екран дода╓ться', WmAdd(Wm, 0, 0, 200, 100, 0, 'широке'));
  i := Wm.Count - 1;
  WriteLn('  (╕нфо) W=200 на екран╕ 80 -> W=', Wm.Win[i].W);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
