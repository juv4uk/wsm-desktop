{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ High/Low над динамічним масивом: поле запису, елемент-масив, вказівник на
  запис і відкритий масив-параметр. Low - завжди 0, High - Length - 1.
  Доти High/Low знали лише голе ім'я й тип, а Low динамічного масиву
  повертав довжину замість нуля. }
program kernel_dynarray_bounds;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TRow = record
    Cells: array of LongInt;
  end;
  TGrid = record
    Rows: array of array of LongInt;
  end;
  TSet = record
    Items: array of string;
    Count: LongInt;
  end;
  TSetPtr = ^TSet;
  TFixed = record
    Nums: array[0..4] of LongInt;
  end;

function HighOpen(const A: array of LongInt): LongInt;
begin
  Result := High(A);
end;

function LowOpen(const A: array of LongInt): LongInt;
begin
  Result := Low(A);
end;

var
  S: TSet;
  P: TSetPtr;
  G: TGrid;
  R: TRow;
  F: TFixed;
  A: array of LongInt;
  Fixed: array[0..3] of LongInt;
begin
  { порожній динамічний масив: Low 0, High -1 }
  if Low(A) <> 0 then Halt(1);
  if High(A) <> -1 then Halt(2);
  SetLength(A, 4);
  if Low(A) <> 0 then Halt(3);
  if High(A) <> 3 then Halt(4);

  { поле запису }
  if Low(S.Items) <> 0 then Halt(5);
  if High(S.Items) <> -1 then Halt(6);
  SetLength(S.Items, 6);
  if Low(S.Items) <> 0 then Halt(7);
  if High(S.Items) <> 5 then Halt(8);

  { через вказівник на запис }
  P := @S;
  if Low(P^.Items) <> 0 then Halt(9);
  if High(P^.Items) <> 5 then Halt(10);

  { вкладений масив: межі елемента-масиву }
  SetLength(G.Rows, 2);
  SetLength(G.Rows[0], 3);
  SetLength(G.Rows[1], 5);
  if Low(G.Rows[1]) <> 0 then Halt(11);
  if High(G.Rows[1]) <> 4 then Halt(12);
  SetLength(G.Rows[0], 0);
  if Low(G.Rows[0]) <> 0 then Halt(13);
  if High(G.Rows[0]) <> -1 then Halt(14);

  { поле-динамічний масив у записі }
  SetLength(R.Cells, 7);
  if Low(R.Cells) <> 0 then Halt(15);
  if High(R.Cells) <> 6 then Halt(16);

  { поле статичного масиву: межі з дескриптора типу }
  if Low(F.Nums) <> 0 then Halt(17);
  if High(F.Nums) <> 4 then Halt(18);

  { відкритий масив-параметр: Low 0, High Length - 1 }
  if LowOpen(Fixed) <> 0 then Halt(19);
  if HighOpen(Fixed) <> 3 then Halt(20);
end.
