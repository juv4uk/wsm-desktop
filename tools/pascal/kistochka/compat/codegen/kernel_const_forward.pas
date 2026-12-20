{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_const_forward;

{ const-параметр переда╓ться дал╕ в ╕ншу п╕дпрограму. Саме так
  DirectiveIs у лексер╕ К╕сточки кличе At(L, I). }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

type
  TLexer = record
    Offset: LongInt;
    Length: LongInt;
  end;

function At(const L: TLexer; Delta: LongInt): Char;
begin
  At := Chr(L.Offset + Delta);
end;

function IsEnd(const L: TLexer; Pos_: LongInt): Boolean;
begin
  { L тут - const-параметр, ╕ в╕н ╕де дал╕ в At. }
  IsEnd := At(L, Pos_) = Chr(L.Length);
end;

var
  L: TLexer;
  Code: LongInt;
begin
  L.Offset := 10;
  L.Length := 12;

  Code := 0;
  if At(L, 0) = Chr(10) then
    Code := Code + 5;
  if IsEnd(L, 2) then
    Code := Code + 7;
  if not IsEnd(L, 0) then
    Code := Code + 3;

  Halt(Code);
end.
