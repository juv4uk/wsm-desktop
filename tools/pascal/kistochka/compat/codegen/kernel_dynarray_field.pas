{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Динамічний масив як поле запису: Length/High/Low, SetLength, індексація й
  присвоєння елементів, вкладений масив. }
program kernel_dynarray_field;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TSet = record
    Items: array of string;
    Count: LongInt;
  end;
  TGrid = record
    Rows: array of array of LongInt;
  end;
  TSetPtr = ^TSet;

procedure Add(var S: TSet; const V: string);
var
  I: LongInt;
begin
  if S.Count >= Length(S.Items) then
    SetLength(S.Items, Length(S.Items) * 2 + 8);
  for I := S.Count downto 1 do
    S.Items[I] := S.Items[I - 1];
  S.Items[0] := V;
  Inc(S.Count);
end;

function At(const S: TSet; Index: LongInt): string;
begin
  Result := S.Items[Index];
end;

var
  S: TSet;
  P: TSetPtr;
  G: TGrid;
  I, J: LongInt;
begin
  { порожній масив: Length 0, High -1, Low 0 }
  S.Count := 0;
  if Length(S.Items) <> 0 then Halt(1);
  if High(S.Items) <> -1 then Halt(2);
  if Low(S.Items) <> 0 then Halt(3);

  Add(S, 'b');
  Add(S, 'a');
  if Length(S.Items) <> 8 then Halt(4);
  if High(S.Items) <> 7 then Halt(5);
  if Low(S.Items) <> 0 then Halt(6);
  if S.Count <> 2 then Halt(7);
  if At(S, 0) <> 'a' then Halt(8);
  if At(S, 1) <> 'b' then Halt(9);
  if S.Items[0] > S.Items[1] then Halt(10);

  { через вказівник на запис }
  P := @S;
  if Length(P^.Items) <> 8 then Halt(11);
  if High(P^.Items) <> 7 then Halt(12);
  if Low(P^.Items) <> 0 then Halt(13);
  P^.Items[1] := 'c';
  if S.Items[1] <> 'c' then Halt(14);

  { вкладений динамічний масив: Length/High/Low елемента-масиву }
  SetLength(G.Rows, 2);
  SetLength(G.Rows[0], 3);
  SetLength(G.Rows[1], 5);
  if Length(G.Rows) <> 2 then Halt(15);
  if Length(G.Rows[0]) <> 3 then Halt(16);
  if Length(G.Rows[1]) <> 5 then Halt(17);
  if High(G.Rows[1]) <> 4 then Halt(18);
  if Low(G.Rows[1]) <> 0 then Halt(19);
  for I := 0 to High(G.Rows) do
    for J := 0 to High(G.Rows[I]) do
      G.Rows[I][J] := I * 10 + J;
  if G.Rows[1][4] <> 14 then Halt(20);
  SetLength(G.Rows[0], 0);
  if Length(G.Rows[0]) <> 0 then Halt(21);
  if High(G.Rows[0]) <> -1 then Halt(22);
  if Low(G.Rows[0]) <> 0 then Halt(23);
end.
