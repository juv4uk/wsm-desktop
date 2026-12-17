{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_lens_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_lens;
var Fails, Checks: LongInt; L: TLens; R: TPackageRights; A: TProgramAccess;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

begin
  Fails := 0; Checks := 0;
  WriteLn('== Чарівна лінза ==');

  { пакет, що лише читає }
  R.ReadsFiles := True; R.WritesFiles := False;
  R.UsesNetwork := False; R.RunsOtherPrograms := False;
  L := LensForPackage('читач', R);
  Check('читач: без небезпеки', not LensHasDanger(L));
  Check('читач: є безпечний факт', LensCountLevel(L, flSafe) = 1);
  Check('читач: назва збережена', L.Name = 'читач');

  { пакет, що пише в мережу }
  R.ReadsFiles := True; R.WritesFiles := True;
  R.UsesNetwork := True; R.RunsOtherPrograms := False;
  L := LensForPackage('мережевий', R);
  Check('пише + мережа: є небезпека', LensHasDanger(L));
  Check('два небезпечні факти', LensCountLevel(L, flDanger) = 2);
  Check('безпечного немає', LensCountLevel(L, flSafe) = 0);

  { пакет, що запускає інші програми }
  R.ReadsFiles := False; R.WritesFiles := False;
  R.UsesNetwork := False; R.RunsOtherPrograms := True;
  L := LensForPackage('запускач', R);
  Check('запуск інших — небезпека', LensHasDanger(L));
  Check('один небезпечний факт', LensCountLevel(L, flDanger) = 1);

  { порожні права }
  R.ReadsFiles := False; R.WritesFiles := False;
  R.UsesNetwork := False; R.RunsOtherPrograms := False;
  L := LensForPackage('тихий', R);
  Check('без прав: безпечний', not LensHasDanger(L) and
    (LensCountLevel(L, flSafe) = 1));

  { бейдж — те, що видно, коли лінза не розгорнута }
  R.ReadsFiles := True; R.WritesFiles := False;
  R.UsesNetwork := False; R.RunsOtherPrograms := False;
  L := LensForPackage('читач', R);
  Check('бейдж безпечного', LensBadge(L) = 'безпечний');
  { Читач має нейтральний факт («читає файли») і безпечний
    («нічого не змінює»). Найгірший — нейтральний: він таки щось
    робить, просто нешкідливо. Бейдж показує лише небезпеку. }
  Check('найгірший рівень — нейтральний', LensWorstLevel(L) = flInfo);

  R.WritesFiles := True; R.UsesNetwork := True; R.RunsOtherPrograms := True;
  L := LensForPackage('небезпечний', R);
  Check('бейдж трьох небезпек', LensBadge(L) = '3 небезпеки');
  Check('найгірший рівень — небезпека', LensWorstLevel(L) = flDanger);

  R.WritesFiles := True; R.UsesNetwork := False; R.RunsOtherPrograms := False;
  L := LensForPackage('один', R);
  Check('бейдж однієї небезпеки', LensBadge(L) = '1 небезпека');

  { лінза програми }
  A.ReadsFiles := True; A.WritesFiles := False; A.SeesHostFiles := False;
  L := LensForProgram('читач', A);
  Check('програма в теці: без небезпеки', not LensHasDanger(L));
  Check('програма в теці: два безпечні факти',
    LensCountLevel(L, flSafe) = 2);

  A.ReadsFiles := True; A.WritesFiles := True; A.SeesHostFiles := True;
  L := LensForProgram('всеїд', A);
  Check('бачить хост + пише: дві небезпеки',
    LensCountLevel(L, flDanger) = 2);
  Check('бейдж двох небезпек', LensBadge(L) = '2 небезпеки');

  A.ReadsFiles := False; A.WritesFiles := False; A.SeesHostFiles := False;
  L := LensForProgram('німий', A);
  Check('не читає — нейтральний факт', LensCountLevel(L, flInfo) = 1);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
