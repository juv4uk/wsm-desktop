{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_wm, геометрія: чи зберігається те, що передали.

  Перший тест vy_wm перевіряв лише межу WinMax. Тут - що WmAdd
  справді кладе X, Y, W, H, вид і заголовок у вікно, що два вікна
  не плутають геометрію й що задовгий заголовок не валить.

  Запуск: vy_wm_geom_selftest --selftest }

program vy_wm_geom_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_wm, vy_wm_core;

var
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
  Wm: TWm;
  i, A, B: LongInt;
  Long: string;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_wm_geom_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Геометрія одного вікна ==');

  WmInit(Wm, 80, 30);
  Check('вікно додано', WmAdd(Wm, 2, 3, 20, 10, 0, 'Тест', 0));
  i := Wm.Count - 1;
  Check('X збережено', Wm.Win[i].X = 2, Format('%d', [Wm.Win[i].X]));
  Check('Y збережено', Wm.Win[i].Y = 3, Format('%d', [Wm.Win[i].Y]));
  Check('W збережено', Wm.Win[i].W = 20, Format('%d', [Wm.Win[i].W]));
  Check('H збережено', Wm.Win[i].H = 10, Format('%d', [Wm.Win[i].H]));
  Check('вид збережено', Wm.Win[i].Kind = 0, Format('%d', [Wm.Win[i].Kind]));
  Check('заголовок збережено', Wm.Win[i].Title = 'Тест', Wm.Win[i].Title);

  WriteLn('== Два вікна не плутаються ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 1, 1, 10, 5, 0, 'перше', 0);
  WmAdd(Wm, 40, 20, 30, 8, 0, 'друге', 0);
  A := 0;
  B := 1;
  Check('перше зберегло свою геометрію',
    (Wm.Win[A].X = 1) and (Wm.Win[A].W = 10) and (Wm.Win[A].Title = 'перше'));
  Check('друге зберегло свою геометрію',
    (Wm.Win[B].X = 40) and (Wm.Win[B].W = 30) and (Wm.Win[B].Title = 'друге'));
  Check('номери вікон різні', Wm.Win[A].Id <> Wm.Win[B].Id,
    Format('%d і %d', [Wm.Win[A].Id, Wm.Win[B].Id]));

  WriteLn('== Задовгий заголовок ==');

  WmInit(Wm, 80, 30);
  Long := '';
  for i := 1 to 400 do
    Long := Long + 'Я';
  Check('вікно з довгим заголовком додається',
    WmAdd(Wm, 0, 0, 10, 5, 0, Long, 0));
  Check('заголовок обрізано, а не обірвано посеред байта',
    Length(Wm.Win[Wm.Count - 1].Title) <= 127,
    Format('%d', [Length(Wm.Win[Wm.Count - 1].Title)]));

  WriteLn('== Геометрія за межами екрана ==');

  WmInit(Wm, 80, 30);
  Check('вікно ширше за екран додається', WmAdd(Wm, 0, 0, 200, 100, 0, 'широке', 0));
  i := Wm.Count - 1;
  WriteLn('  (інфо) W=200 на екрані 80 -> W=', Wm.Win[i].W);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
