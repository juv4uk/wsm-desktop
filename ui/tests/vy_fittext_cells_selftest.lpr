{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ FitTextCells: обрізання в СИМВОЛАХ, а не в пікселях.

  Дефект, який це лікує: редактор давав FitText бюджет Cols*CellW
  пікселів, у який влізало більше символів, ніж тримає сітка, і
  GridPut мовчки відкидав хвіст — без трикрапки. }
program vy_fittext_cells_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_text;

var Fails, Checks: LongInt;

procedure Check(const N: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

function CellCount(const S: string): LongInt;
var P, Cp: LongInt;
begin
  Result := 0; P := 1;
  while P <= Length(S) do
  begin
    Cp := NextCodePoint(S, P);
    if Cp < 0 then Break;
    Inc(Result);
  end;
end;

var S, R: string;
begin
  Fails := 0; Checks := 0;
  WriteLn('== FitTextCells ==');

  S := 'короткий';
  Check('коротший за межу не змінюється', FitTextCells(S, 20) = S);
  Check('рівно по межі не змінюється', FitTextCells(S, 8) = S);

  S := 'Збережено  /home/wsm/projects/vyshnia/hello.pas  12:34  *  UTF-8';
  R := FitTextCells(S, 20);
  Check('довший обрізано до 20 символів', CellCount(R) = 20);
  Check('обрізано з трикрапкою', Copy(R, Length(R)-2, 3) = '...');
  { Copy у FPC рахує БАЙТИ, а «Збережено» — 18 байтів у UTF-8.
    Тому довжину беремо від самого літерала, а не числом. }
  Check('початок збережено',
    Copy(R, 1, Length('Збережено')) = 'Збережено');

  { межа 3 і менше: трикрапка не влазить, але перевищувати не можна }
  Check('межа 3 — не довше трьох', CellCount(FitTextCells(S, 3)) <= 3);
  Check('межа 1 — не довше одного', CellCount(FitTextCells(S, 1)) <= 1);
  Check('межа 0 — порожньо', FitTextCells(S, 0) = '');

  { кирилиця: один символ = два байти, рахувати треба символи }
  S := 'їїїїїїїїїї';
  Check('кирилиця: 10 символів, межа 10 — без змін', FitTextCells(S, 10) = S);
  Check('кирилиця: межа 6 дає 6 символів', CellCount(FitTextCells(S, 6)) = 6);

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Fails);
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
