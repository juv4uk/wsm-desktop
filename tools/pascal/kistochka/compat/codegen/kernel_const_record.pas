{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_const_record;

{ Запис як const-параметр - форма `At(const L: TLexer)`, з яко╖
  почина╓ться лексер К╕сточки. Переда╓ться за посиланням, чита╓ться
  через вказ╕вник; писати в нього заборонено. }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

type
  TLexer = record
    Offset: LongInt;
    Length: LongInt;
  end;

function At(const L: TLexer; Delta: LongInt): LongInt;
begin
  At := L.Offset + Delta;
end;

function Total(const L: TLexer): LongInt;
begin
  Total := L.Offset + L.Length;
end;

var
  L: TLexer;
  Code: LongInt;
begin
  L.Offset := 10;
  L.Length := 5;

  Code := At(L, 3);        { 13 }
  if Code = 13 then
    Code := Total(L);      { 15 }
  if Code = 15 then
    Code := Code * 2;      { 30 }

  Halt(Code);
end.
