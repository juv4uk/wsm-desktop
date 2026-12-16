{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест пошуку дій у всіх програмах каркаса. }
program vy_app_search_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_actions, vy_app;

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

procedure BlankDraw; begin end;

var
  A, B: LongInt;
  R: TAppSearchResult;
begin
  Failures := 0;

  A := AppDefine('Перша', 4, 2, @BlankDraw);
  B := AppDefine('Друга', 4, 2, @BlankDraw);
  Check((A > 0) and (B > 0), 'обидві програми оголошено');

  AppAction(A, 'one.copy', 'Файл', 'Копіювати', '', nil);
  AppAction(A, 'one.paste', 'Файл', 'Вставити', '', nil);
  AppAction(B, 'two.copy', 'Файл', 'Копіювати', '', nil);

  { 1. Порожній запит — нічого. }
  R := AppSearchActions('');
  Check(R.Count = 0, 'порожній запит → нічого');

  { 2. «Копіювати» є в обох програмах. }
  R := AppSearchActions('Копіювати');
  Check(R.Count = 2, '«Копіювати» знайдено у двох програмах');
  Check(R.Hits[0].App <> R.Hits[1].App, 'збіги з різних програм');

  { 3. Результат каже, у якій програмі дія. }
  Check((R.Hits[0].App = A) or (R.Hits[0].App = B), 'номер програми заповнено');

  { 4. Унікальна дія знаходиться одна. }
  R := AppSearchActions('Вставити');
  Check(R.Count = 1, '«Вставити» → одна дія');
  Check(R.Hits[0].App = A, 'і саме в першій програмі');

  { 5. Немає збігу — нічого. }
  R := AppSearchActions('нічого такого');
  Check(R.Count = 0, 'немає збігу → нічого');

  WriteLn('vy_app_search selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
