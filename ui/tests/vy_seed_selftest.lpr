{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_seed: детермінованість зірок, межі сіду, буфер.

  Модуль не мав перевірок. Покрито граничні значення сіду,
  повторюваність результату, повагу до розміру буфера й
  вироджені входи.

  Запуск: vy_seed_selftest --selftest }

program vy_seed_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_seed;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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

function SameStar(const A, B: TStar): Boolean;
begin
  SameStar := (A.WX = B.WX) and (A.WY = B.WY) and
            (A.Name = B.Name) and (A.Cls = B.Cls);
end;

var
  A, B: array[0..15] of TStar;
  Tiny: array[0..0] of TStar;
  N1, N2, N3: LongInt;
  i: LongInt;
  Same: Boolean;
  LineStar: TStar;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_seed_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Межі сіду ==');

  Check('сід 0 приймається', SeedApply(0), '');
  Check('сід 1 приймається', SeedApply(1), '');
  Check('сід SeedMax приймається', SeedApply(SeedMax), '');
  Check('від''ємний сід відхиляється', not SeedApply(-1), '');
  Check('сід понад SeedMax відхиляється', not SeedApply(SeedMax + 1), '');
  Check('великий від''ємний сід відхиляється', not SeedApply(-2147483648), '');

  WriteLn('== Детермінованість ==');

  SeedApply(12345);
  N1 := SeedCellStars(0, 0, A);
  N2 := SeedCellStars(0, 0, B);
  Check('той самий сід дає ту саму кількість', N1 = N2,
    Format('%d проти %d', [N1, N2]));

  Same := True;
  for i := 0 to N1 - 1 do
    if not SameStar(A[i], B[i]) then
      Same := False;
  Check('той самий сід дає ті самі зірки', Same, '');

  { Інший сід має дати інший вміст - інакше сід не працює. }
  SeedApply(999);
  N3 := SeedCellStars(0, 0, B);
  Same := (N1 = N3);
  if Same then
    for i := 0 to N1 - 1 do
      if not SameStar(A[i], B[i]) then
        Same := False;
  Check('інший сід дає інший вміст', not Same, '');

  WriteLn('== Розмір буфера ==');

  SeedApply(1);
  N1 := SeedCellStars(0, 0, A);
  Check('кількість не перевищує буфер', N1 <= Length(A),
    Format('%d > %d', [N1, Length(A)]));
  Check('кількість не від''ємна', N1 >= 0, '');

  { Буфер з одного елемента не мусить переповнитись. }
  N2 := SeedCellStars(0, 0, Tiny);
  Check('буфер з одного елемента не падає', (N2 >= 0) and (N2 <= 1), '');

  WriteLn('== Відстань ==');

  LineStar.WX := 0;
  LineStar.WY := 0;
  LineStar.Name := 'Sirius';
  LineStar.Cls := 'G';
  Check('рядок зірки зберігає формат і UTF-8',
    SeedLine(LineStar, 0, 0) = 'Sirius G  0,0 '#$D0#$BF#$D0#$BA, '');

  SeedApply(1);
  N1 := SeedCellStars(0, 0, A);
  if N1 > 0 then
  begin
    Check('відстань до самої себе нульова',
      SeedDistPc10(A[0], A[0].WX, A[0].WY) = 0, '');
    Check('відстань симетрична',
      SeedDistPc10(A[0], A[0].WX + 1000, A[0].WY) =
      SeedDistPc10(A[0], A[0].WX - 1000, A[0].WY), '');
    Check('відстань не від''ємна',
      SeedDistPc10(A[0], A[0].WX + 999999, A[0].WY) >= 0, '');
    Check('рядок зірки містить ім''я',
      Pos(A[0].Name, SeedLine(A[0], 0, 0)) > 0, '');
  end
  else
    Check('клітинка 0,0 не порожня', False, 'зірок немає - далі не перевірити');

  WriteLn('== Найближчі ==');

  SeedApply(7);
  N1 := SeedNearest(0, 0, A);
  Check('пошук найближчих не падає', N1 >= 0, '');
  Check('найближчих не більше за буфер', N1 <= Length(A), '');
  Check('найближчих не більше за NearMax', N1 <= NearMax,
    Format('%d > %d', [N1, NearMax]));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
