{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_shortstring_copy_expr;

{ Copy(ShortString, Index, Count) як ЗНАЧЕННЯ, а не лише в місце призначення.
  Дзеркало ui/src/vy_ctrl.pas:214:
  `TextWidthUtf8(Copy(C.Text, BytePos[StartChar - 1], ...))` з
  C.Text: string[127] і параметром `const S: RawByteString`. Доти Copy
  обмеженого ShortString жив лише на шляху призначення (`X := Copy(...)`),
  і сім модулів ядра відмовляли ceUnsupported. }

{$mode fpc}{$H+}{$CODEPAGE UTF8}

type
  TCtrl = record
    Text: string[127];
    Caret: LongInt;
  end;

function Width(const S: RawByteString): LongInt;
begin
  Width := Length(S);
end;

function WidthS(const S: string): LongInt;
begin
  WidthS := Length(S);
end;

function Twice(const A, B: ShortString): LongInt;
begin
  Twice := Length(A) * 100 + Length(B);
end;

var
  C: TCtrl;
  S: ShortString;
  T: string;

begin
  C.Text := 'hello world';
  C.Caret := 5;

  if Width(Copy(C.Text, 1, 5)) <> 5 then Halt(1);
  if Width(Copy(C.Text, C.Caret + 1, 3)) <> 3 then Halt(2);
  if WidthS(Copy(C.Text, 7, 5)) <> 5 then Halt(3);
  if Length(Copy(C.Text, 1, 5)) <> 5 then Halt(4);
  if Copy(C.Text, 7, 5) <> 'world' then Halt(5);

  { Два Copy в одному виразі не залежать один від одного. }
  if Twice(Copy(C.Text, 1, 2), Copy(C.Text, 7, 5)) <> 205 then Halt(6);

  { Межі, як у FPC: Index < 1 зводиться до 1, Index за кінцем і Count <= 0
    дають порожній рядок, Count обрізається до лишку. }
  if Copy(C.Text, 0, 3) <> 'hel' then Halt(7);
  if Copy(C.Text, 50, 3) <> '' then Halt(8);
  if Copy(C.Text, 1, 0) <> '' then Halt(9);
  if Copy(C.Text, 10, 99) <> 'ld' then Halt(10);

  S := 'abcdef';
  T := Copy(S, 3, 2);
  if T <> 'cd' then Halt(11);
  if Copy(S, 2, 3) <> 'bcd' then Halt(12);

  { Той самий вираз, що в vy_ctrl: Copy від поля запису в const-параметр. }
  if Width(Copy(C.Text, 1, C.Caret)) <> 5 then Halt(13);

  { Copy як аргумент WriteLn - те, що раніше стережено відмовою. }
  WriteLn(Copy(C.Text, 1, 5));
  WriteLn('ok');
end.
