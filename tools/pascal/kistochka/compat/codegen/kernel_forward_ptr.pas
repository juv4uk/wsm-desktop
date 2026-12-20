{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_forward_ptr;

{ Вказівник на тип, названий пізніше: `PRec = ^TRec` перед самим
  TRec. Саме так починається kistochka_ast.pas (PAstArena). }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

type
  PNode = ^TNode;
  TNode = record
    Value: LongInt;
    Next: PNode;
  end;

var
  A, B: TNode;
  P: PNode;
  Code: LongInt;
begin
  A.Value := 7;
  B.Value := 11;
  A.Next := @B;
  B.Next := nil;

  P := @A;
  Code := P^.Value;              { 7 }
  if P^.Next <> nil then
    Code := Code + P^.Next^.Value;   { + 11 = 18 }
  if P^.Next^.Next = nil then
    Code := Code + 24;           { + 24 = 42 }

  Halt(Code);
end.
