{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_seed: детермінованість генератора зір, межі вибірки,
  формат рядка. Без диска й мережі. }
program vy_seed_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_seed;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

var
  A, B: array[0..31] of TStar;
  N1, N2, I: LongInt;
  Same: Boolean;
  Near: array[0..15] of TStar;
begin
  Failures := 0;

  { 1. SeedApply приймає додатне значення і відхиляє від'ємне. }
  Check(SeedApply(42), 'додатний сід приймається');
  Check(not SeedApply(-1), 'від''ємний сід відхиляється');

  { 2. Той самий сід дає той самий набір зір — детермінованість. }
  SeedApply(7);
  N1 := SeedCellStars(0, 0, A);
  SeedApply(7);
  N2 := SeedCellStars(0, 0, B);
  Check(N1 = N2, 'той самий сід дає ту саму кількість зір');
  Same := N1 = N2;
  for I := 0 to N1 - 1 do
    if (A[I].WX <> B[I].WX) or (A[I].WY <> B[I].WY) or (A[I].Name <> B[I].Name) then
      Same := False;
  Check(Same, 'той самий сід дає ті самі зорі');

  { 3. Кількість зір не перевищує розмір масиву. }
  Check(N1 <= Length(A), 'кількість зір у межах масиву');
  Check(N1 >= 0, 'кількість зір не від''ємна');

  { 4. Відстань не від'ємна. }
  Check(SeedDistPc10(A[0], 0, 0) >= 0, 'відстань не від''ємна');

  { 5. Рядок містить одиницю виміру і клас. }
  Check(Pos('пк', SeedLine(A[0], 0, 0)) > 0, 'рядок містить «пк»');
  Check(Pos(A[0].Cls, SeedLine(A[0], 0, 0)) > 0, 'рядок містить спектральний клас');

  { 6. Ближчі зорі: кількість у межах NearMax. }
  Check(SeedNearest(0, 0, Near) <= NearMax, 'кількість ближчих у межах NearMax');

  WriteLn('vy_seed selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
