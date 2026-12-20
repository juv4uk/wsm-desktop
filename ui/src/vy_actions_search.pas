{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Пошук д╕й: набрав слово - знайшов команду (#1703).

  Шука╓ за п╕дписом ╕ за ╕дентиф╕катором. Рег╕стр не ма╓ значення, але
  лише для ASCII: укра╖нськ╕ л╕тери пор╕внюються точно, бо розкладка
  може дати ╕ншу л╕теру, ╕ вгадувати тут небезпечн╕ше, н╕ж не знайти.

  Ранжування просте й передбачуване: зб╕г з початку п╕дпису кращий за
  зб╕г з початку слова, а той - за зб╕г усередин╕. Недоступн╕ д╕╖
  знаходяться, але йдуть п╕сля доступних: людина ма╓ бачити, що д╕я ╓,
  ╕ чому вона с╕ра. }

unit vy_actions_search;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  vy_actions;

const
  ActionSearchMax = 64;
  ActionSearchQueryMax = 63;

type
  TActionSearchHit = record
    Index: LongInt;      { ╕ндекс у ре╓стр╕ }
    Score: LongInt;      { б╕льше - краще }
  end;

  TActionSearchResult = record
    Count: LongInt;
    Hits: array[0..ActionSearchMax - 1] of TActionSearchHit;
  end;

{ Порожн╕й запит да╓ порожн╕й результат: показати вс╕ д╕╖ - це не пошук. }
function ActionSearch(const Registry: TActionRegistry;
  const Query: ShortString): TActionSearchResult;

implementation

function LowerAscii(C: Char): Char;
begin
  if (C >= 'A') and (C <= 'Z') then
    Result := Chr(Ord(C) + 32)
  else
    Result := C;
end;

function Fits(const Haystack, Needle: ShortString): Boolean;
begin
  Result := Length(Needle) <= Length(Haystack);
end;

{ Позиц╕я першого входження без урахування рег╕стру для ASCII; 0 - нема╓. }
function FindFold(const Haystack, Needle: ShortString): LongInt;
var
  I, J: LongInt;
  Ok: Boolean;
begin
  Result := 0;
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
      Result := I;
      Exit;
    end;
  end;
end;

{ Чи сто╖ть зб╕г на початку слова: перед ним проб╕л, крапка, деф╕с або н╕чого. }
function AtWordStart(const Haystack: ShortString; Pos: LongInt): Boolean;
begin
  if Pos <= 1 then
    Result := True
  else
    Result := Haystack[Pos - 1] in [' ', '.', '-', '_', '/'];
end;

{ Оц╕нка одного поля: 0 - не знайдено. }
function ScoreField(const Value, Query: ShortString; Weight: LongInt): LongInt;
var
  P: LongInt;
begin
  Result := 0;
  P := FindFold(Value, Query);
  if P = 0 then
    Exit;
  if (P = 1) and (Length(Query) = Length(Value)) then
    Result := Weight * 4              { точний зб╕г }
  else if P = 1 then
    Result := Weight * 3              { з початку }
  else if AtWordStart(Value, P) then
    Result := Weight * 2              { з початку слова }
  else
    Result := Weight;                 { усередин╕ }
end;

function ScoreAction(const Spec: TActionSpec; const Query: ShortString): LongInt;
var
  ByCaption, ById: LongInt;
begin
  ByCaption := ScoreField(Spec.Caption, Query, 3);
  ById := ScoreField(Spec.Identifier, Query, 1);
  if ById > ByCaption then
    Result := ById
  else
    Result := ByCaption;
  { Недоступна д╕я знаходиться, але опуска╓ться нижче доступних. }
  if (Result > 0) and (Spec.Availability = aaDisabled) then
    Result := Result - 1;
  if Result < 0 then
    Result := 0;
end;

procedure InsertHit(var R: TActionSearchResult; Index, Score: LongInt);
var
  I: LongInt;
begin
  if R.Count >= ActionSearchMax then
    Exit;
  { Спершу за оц╕нкою, пот╕м за порядком у ре╓стр╕ - щоб результат був стаб╕льний. }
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
  Result.Count := 0;
  if (Query = '') or (Length(Query) > ActionSearchQueryMax) then
    Exit;
  for I := 0 to Registry.Count - 1 do
  begin
    S := ScoreAction(Registry.Items[I], Query);
    if S > 0 then
      InsertHit(Result, I, S);
  end;
end;

end.
