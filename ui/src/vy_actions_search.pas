{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Пошук дій: набрав слово - знайшов команду (#1703).

  Шукає за підписом і за ідентифікатором. Регістр не має значення, але
  лише для ASCII: українські літери порівнюються точно, бо розкладка
  може дати іншу літеру, і вгадувати тут небезпечніше, ніж не знайти.

  Ранжування просте й передбачуване: збіг з початку підпису кращий за
  збіг з початку слова, а той - за збіг усередині. Недоступні дії
  знаходяться, але йдуть після доступних: людина має бачити, що дія є,
  і чому вона сіра. }

unit vy_actions_search;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_actions;

const
  ActionSearchMax = 64;
  ActionSearchQueryMax = 63;

type
  TActionSearchHit = record
    Index: LongInt;      { індекс у реєстрі }
    Score: LongInt;      { більше - краще }
  end;

  TActionSearchResult = record
    Count: LongInt;
    Hits: array[0..ActionSearchMax - 1] of TActionSearchHit;
  end;

{ Порожній запит дає порожній результат: показати всі дії - це не пошук. }
function ActionSearch(const Registry: TActionRegistry;
  const Query: ShortString): TActionSearchResult;

implementation

function LowerAscii(C: Char): Char;
begin
  if (C >= 'A') and (C <= 'Z') then
    LowerAscii := Chr(Ord(C) + 32)
  else
    LowerAscii := C;
end;

function Fits(const Haystack, Needle: ShortString): Boolean;
begin
  Fits := Length(Needle) <= Length(Haystack);
end;

{ Позиція першого входження без урахування регістру для ASCII; 0 - немає. }
function FindFold(const Haystack, Needle: ShortString): LongInt;
var
  I, J: LongInt;
  Ok: Boolean;
begin
  FindFold := 0;
  if (Needle = '') or not Fits(Haystack, Needle) then
    Exit;
  for I := 1 to Length(Haystack) - Length(Needle) + 1 do
  begin
    Ok := True;
    for J := 1 to Length(Needle) do
      if LowerAscii(Haystack[I + J - 1]) <> LowerAscii(Needle[J]) then
      begin
        Ok := False;
        Break;
      end;
    if Ok then
    begin
      FindFold := I;
      Exit;
    end;
  end;
end;

{ Чи стоїть збіг на початку слова: перед ним пробіл, крапка, дефіс або нічого. }
function AtWordStart(const Haystack: ShortString; Pos: LongInt): Boolean;
begin
  if Pos <= 1 then
    AtWordStart := True
  else
    AtWordStart := Haystack[Pos - 1] in [' ', '.', '-', '_', '/'];
end;

{ Оцінка одного поля: 0 - не знайдено. }
function ScoreField(const Value, Query: ShortString; Weight: LongInt): LongInt;
var
  P: LongInt;
begin
  ScoreField := 0;
  P := FindFold(Value, Query);
  if P = 0 then
    Exit;
  if (P = 1) and (Length(Query) = Length(Value)) then
    ScoreField := Weight * 4              { точний збіг }
  else if P = 1 then
    ScoreField := Weight * 3              { з початку }
  else if AtWordStart(Value, P) then
    ScoreField := Weight * 2              { з початку слова }
  else
    ScoreField := Weight;                 { усередині }
end;

function ScoreAction(const Spec: TActionSpec; const Query: ShortString): LongInt;
var
  ByCaption, ById: LongInt;
begin
  ByCaption := ScoreField(Spec.Caption, Query, 3);
  ById := ScoreField(Spec.Identifier, Query, 1);
  if ById > ByCaption then
    ScoreAction := ById
  else
    ScoreAction := ByCaption;
  { Недоступна дія знаходиться, але опускається нижче доступних. }
  if (ScoreAction > 0) and (Spec.Availability = aaDisabled) then
    ScoreAction := ScoreAction - 1;
  if ScoreAction < 0 then
    ScoreAction := 0;
end;

procedure InsertHit(var R: TActionSearchResult; Index, Score: LongInt);
var
  I: LongInt;
begin
  if R.Count >= ActionSearchMax then
    Exit;
  { Спершу за оцінкою, потім за порядком у реєстрі - щоб результат був стабільний. }
  I := R.Count;
  while (I > 0) and (R.Hits[I - 1].Score < Score) do
  begin
    R.Hits[I] := R.Hits[I - 1];
    Dec(I);
  end;
  R.Hits[I].Index := Index;
  R.Hits[I].Score := Score;
  Inc(R.Count);
end;

function ActionSearch(const Registry: TActionRegistry;
  const Query: ShortString): TActionSearchResult;
var
  I, S: LongInt;
begin
  ActionSearch.Count := 0;
  if (Query = '') or (Length(Query) > ActionSearchQueryMax) then
    Exit;
  for I := 0 to Registry.Count - 1 do
  begin
    S := ScoreAction(Registry.Items[I], Query);
    if S > 0 then
      InsertHit(ActionSearch, I, S);
  end;
end;

end.
