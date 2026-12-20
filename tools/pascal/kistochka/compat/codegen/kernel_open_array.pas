{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program kernel_open_array;

type
  TDev = record Bus, Dev: Byte; end;

var
  Devs: array[0..3] of TDev;
  Nums: array[0..4] of LongInt;

procedure FillDevs(var List: array of TDev; Count: LongInt);
var I: LongInt;
begin
  for I := 0 to Count - 1 do
  begin
    List[I].Bus := I;
    List[I].Dev := I + 10;
  end;
end;

function Sum(var List: array of LongInt): LongInt;
var I, S: LongInt;
begin
  S := 0;
  for I := 0 to High(List) do
    S := S + List[I];
  Sum := S;
end;

var
  I: LongInt;
begin
  FillDevs(Devs, 4);
  for I := 0 to 3 do
    if Devs[I].Bus <> I then Halt(1);
  if Devs[2].Dev <> 12 then Halt(2);

  for I := 0 to High(Nums) do Nums[I] := I + 1;
  if Sum(Nums) <> 15 then Halt(3);
  if High(Nums) <> 4 then Halt(4);
end.
