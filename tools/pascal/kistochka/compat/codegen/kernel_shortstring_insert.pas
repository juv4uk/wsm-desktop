{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_shortstring_insert;

{ Insert(T, S, Index) для ShortString-призначення (у тому числі поля запису).
  Дзеркало ui/src/vy_ctrl.pas:393 `Insert(T, C.Text, C.Caret + 1)` з
  C.Text: string[127] і T: string (AnsiString у режимі H+). }

{$mode fpc}{$H+}{$CODEPAGE UTF8}

type
  TCtrl = record
    Text: string[127];
    Caret: LongInt;
  end;

var
  C: TCtrl;
  S: ShortString;
  T: string;

begin
  C.Text := 'hello world';
  C.Caret := 5;
  T := 'XYZ';
  Insert(T, C.Text, C.Caret + 1);
  if C.Text <> 'helloXYZ world' then Halt(1);

  { Літерал, початок, кінець і позиція поза межами. }
  Insert('<', C.Text, 1);
  if C.Text <> '<helloXYZ world' then Halt(2);
  Insert('!', C.Text, 99);
  if C.Text <> '<helloXYZ world!' then Halt(3);
  Insert('0', C.Text, 0);
  if C.Text <> '0<helloXYZ world!' then Halt(4);

  S := 'abc';
  Insert('de', S, 2);
  if S <> 'adebc' then Halt(5);

  { Обрізання до місткості string[127]: 127 байтів, не більше. }
  S := 'abc';
  S := 'x';
  C.Text := '';
  { Заповнимо 120 символів, тоді вставимо 20 - лишиться 127. }
  while Length(C.Text) < 120 do
    Insert('a', C.Text, Length(C.Text) + 1);
  Insert('bbbbbbbbbbbbbbbbbbbb', C.Text, 1);
  if Length(C.Text) <> 127 then Halt(6);
  if C.Text[1] <> 'b' then Halt(7);

  WriteLn('ok');
end.
