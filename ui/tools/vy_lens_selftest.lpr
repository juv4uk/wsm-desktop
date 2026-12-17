{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_lens_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_lens;
var Fails, Checks: LongInt; L: TLens; R: TPackageRights;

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

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
