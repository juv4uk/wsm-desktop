{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Пошук дій: набрав слово — знайшов команду.

  Шукає в оголошеннях дій за підписом і за ідентифікатором. Ранжує:
  спершу ті, що починаються з запиту, потім ті, що містять його.
  Регістр не має значення.

  Порожній запит повертає все — це не помилка, а «показати меню». }

unit vy_actions_search;

{$mode objfpc}{$H+}

interface

uses
  vy_actions;

const
  SearchMax = 64;

type
  TSearchHit = record
    Index: LongInt;
    Score: LongInt;
  end;

  TSearchResult = record
    Count: LongInt;
    Hits: array[0..SearchMax - 1] of TSearchHit;
  end;

function NormalizeForSearch(const S: string): string;
function SearchActions(const Registry: TActionRegistry;
  const Query: string): TSearchResult;

implementation

function NormalizeForSearch(const S: string): string;
var
  i: LongInt;
  C: Char;
begin
  Result := '';
  i := 1;
  while i <= Length(S) do
  begin
    C := S[i];
    { Кирилиця в UTF-8 — два байти. Байтовий LowerCase її псує,
      тому знижуємо регістр вручну, за парами байтів. }
    if (i < Length(S)) and (C = #$D0) and (S[i + 1] >= #$90)
       and (S[i + 1] <= #$AF) then
    begin
      { А..Я -> а..я }
      Result := Result + #$D0 + Chr(Ord(S[i + 1]) + $20);
      Inc(i, 2);
      Continue;
    end;
    if (i < Length(S)) and (C = #$D0) and (S[i + 1] = #$84) then
    begin Result := Result + #$D1 + #$94; Inc(i, 2); Continue; end; { Є }
    if (i < Length(S)) and (C = #$D0) and (S[i + 1] = #$86) then
    begin Result := Result + #$D1 + #$96; Inc(i, 2); Continue; end; { І }
    if (i < Length(S)) and (C = #$D0) and (S[i + 1] = #$87) then
    begin Result := Result + #$D1 + #$97; Inc(i, 2); Continue; end; { Ї }
    if (i < Length(S)) and (C = #$D2) and (S[i + 1] = #$90) then
    begin Result := Result + #$D2 + #$91; Inc(i, 2); Continue; end; { Ґ }
    if C in ['A'..'Z'] then
      C := Chr(Ord(C) + 32);
    Result := Result + C;
    Inc(i);
  end;
end;

function ScoreOf(const Text, Query: string): LongInt;
begin
  if Query = '' then Exit(0);
  if Pos(Query, Text) = 1 then Exit(2);
  if Pos(Query, Text) > 1 then Exit(1);
  Result := -1;
end;

function SearchActions(const Registry: TActionRegistry;
  const Query: string): TSearchResult;
var
  i, S, Best: LongInt;
  Q, Cap, Id: string;
  j, TmpI, TmpS: LongInt;
begin
  Result.Count := 0;
  Q := NormalizeForSearch(Query);

  for i := 0 to Registry.Count - 1 do
  begin
    Cap := NormalizeForSearch(Registry.Items[i].Caption);
    Id := NormalizeForSearch(Registry.Items[i].Identifier);
    S := ScoreOf(Cap, Q);
    if S < 0 then S := ScoreOf(Id, Q);
    if S < 0 then Continue;
    if Result.Count >= SearchMax then Break;
    Result.Hits[Result.Count].Index := i;
    Result.Hits[Result.Count].Score := S;
    Inc(Result.Count);
  end;

  { Сортування вставками за Score спадаюче, стабільне за Index. }
  for i := 1 to Result.Count - 1 do
  begin
    Best := i;
    for j := i + 1 to Result.Count - 1 do
      if Result.Hits[j - 1].Score < Result.Hits[Best].Score then
        Best := j - 1;
    if Best <> i then
    begin
      TmpI := Result.Hits[i].Index;
      TmpS := Result.Hits[i].Score;
      Result.Hits[i] := Result.Hits[Best];
      Result.Hits[Best].Index := TmpI;
      Result.Hits[Best].Score := TmpS;
    end;
  end;
end;

end.
