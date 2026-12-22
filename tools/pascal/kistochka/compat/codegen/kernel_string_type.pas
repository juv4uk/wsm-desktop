{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ У режимі коротких рядків ім'я `string` - це ShortString[255]: 256 байтів,
  [0] - довжина, [1..255] - байти. Кісточка має дати той самий код виходу й
  той самий stdout, що FPC.
  (* У режимі довгих рядків (директива H+ увімкнена) те саме ім'я означає
     AnsiString - там Кісточка відмовляє, див. refuse_string_type.pas.txt.
     Згадка директиви в коментарі, як оце тут, режим не міняє: кодогенератор
     сканує текст повз коментарі. *) }
{$mode fpc}{$H-}{$CODEPAGE UTF8}
program kernel_string_type;

var
  S: string;
  T: ShortString;
  C: string[4];

function Len(const A: string): LongInt;
begin
  Len := Length(A);
end;

function FirstChar(const A: string): Char;
begin
  FirstChar := A[1];
end;

function Make: string;
begin
  Make := 'xy';
end;

begin
  if SizeOf(S) <> 256 then Halt(1);
  if SizeOf(C) <> 5 then Halt(2);

  S := 'abc';
  if Length(S) <> 3 then Halt(3);
  if S[1] <> 'a' then Halt(4);
  if S[3] <> 'c' then Halt(5);
  WriteLn(S, '|', Length(S), '|', SizeOf(S));

  if Len(S) <> 3 then Halt(6);
  if Len('hello') <> 5 then Halt(7);
  if FirstChar(S) <> 'a' then Halt(8);

  T := S;
  if Length(T) <> 3 then Halt(10);
  if T[3] <> 'c' then Halt(11);
  WriteLn(T);

  S := '';
  if Length(S) <> 0 then Halt(12);

  S := Make;
  if (Length(S) <> 2) or (S[2] <> 'y') then Halt(13);
  WriteLn(S);

  S := 'abcdef';
  T := Copy(S, 2, 3);
  if (Length(T) <> 3) or (T[1] <> 'b') or (T[3] <> 'd') then Halt(14);
  WriteLn(T);

  C := 'abcdef';
  if (Length(C) <> 4) or (C[4] <> 'd') then Halt(15);
  WriteLn(C, '|', Length(C), '|', SizeOf(C));

  S := T;
  if (Length(S) <> 3) or (S[1] <> 'b') or (S[3] <> 'd') then Halt(16);
  WriteLn(S, '|', Length(S));
end.
