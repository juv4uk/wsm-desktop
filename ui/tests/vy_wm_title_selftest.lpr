{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_wm: заголовок вікна не рветься посеред UTF-8 символа.

  Title - string[127]. Пряме присвоєння ріже на 127-му байті, а
  кирилична літера займає два. У результаті останній байт стає
  продовженням без старту - той самий дефект, що його знайшов
  тест vy_star зі string[24].

  Запуск: vy_wm_title_selftest --selftest }

program vy_wm_title_selftest;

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

{ Чи є останній байт продовженням UTF-8 без старту. }
function EndsMidChar(const S: string): Boolean;
var
  N, i: LongInt;
begin
  EndsMidChar := False;
  N := Length(S);
  if N = 0 then
    Exit;
  if (Ord(S[N]) and $C0) <> $80 then
    Exit;
  { Останній байт - продовження. Шукаємо його стартовий байт. }
  i := N;
  while (i > 0) and ((Ord(S[i]) and $C0) = $80) do
    Dec(i);
  EndsMidChar := i = 0;
end;

var
  Wm: TWm;
  Long: string;
  i: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_wm_title_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Короткий заголовок не чіпається ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 0, 0, 10, 5, 0, 'Стіл', 0);
  Check('короткий кириличний заголовок цілий',
    Wm.Win[Wm.Count - 1].Title = 'Стіл', Wm.Win[Wm.Count - 1].Title);

  WriteLn('== Довгий кириличний заголовок ==');

  WmInit(Wm, 80, 30);
  Long := '';
  for i := 1 to 100 do
    Long := Long + 'Я';
  WmAdd(Wm, 0, 0, 10, 5, 0, Long, 0);
  Check('заголовок обрізано до 127 байтів',
    Length(Wm.Win[Wm.Count - 1].Title) <= 127,
    Format('%d', [Length(Wm.Win[Wm.Count - 1].Title)]));
  Check('обрізано не посеред символа',
    not EndsMidChar(Wm.Win[Wm.Count - 1].Title),
    Format('довжина %d', [Length(Wm.Win[Wm.Count - 1].Title)]));
  Check('обрізано до парної кількості байтів',
    (Length(Wm.Win[Wm.Count - 1].Title) mod 2) = 0,
    Format('%d', [Length(Wm.Win[Wm.Count - 1].Title)]));

  WriteLn('== Мішаний заголовок ==');

  WmInit(Wm, 80, 30);
  Long := '';
  for i := 1 to 60 do
    Long := Long + 'aЯ';
  WmAdd(Wm, 0, 0, 10, 5, 0, Long, 0);
  Check('мішаний заголовок не рветься посеред символа',
    not EndsMidChar(Wm.Win[Wm.Count - 1].Title));

  WriteLn('== Порожній заголовок ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 0, 0, 10, 5, 0, '', 0);
  Check('порожній заголовок лишається порожнім',
    Wm.Win[Wm.Count - 1].Title = '');

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
