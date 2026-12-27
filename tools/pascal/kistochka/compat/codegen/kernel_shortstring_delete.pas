{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_shortstring_delete;

{ Delete(S, Index, Count) для ShortString-призначення. Дзеркало
  ui/src/vy_ctrl.pas:406 `Delete(C.Text, P, C.Caret - P + 1)` з
  C.Text: string[127]. Доти Delete знав лише AnsiString. }

{$mode fpc}{$H+}{$CODEPAGE UTF8}

type
  TCtrl = record
    Text: string[127];
    Caret: LongInt;
  end;

var
  C: TCtrl;
  S: ShortString;
  P: LongInt;

begin
  C.Text := 'hello world';
  Delete(C.Text, 6, 6);
  if C.Text <> 'hello' then Halt(1);

  C.Text := 'hello world';
  { Index < 1 - нічого (перевірено на FPC 3.2.2). }
  Delete(C.Text, 0, 2);
  if C.Text <> 'hello world' then Halt(2);
  C.Text := 'hello world';

  { Index за кінцем і Count <= 0 - нічого. }
  Delete(C.Text, 50, 1);
  if C.Text <> 'llo world' then Halt(3);
  Delete(C.Text, 2, 0);
  if C.Text <> 'llo world' then Halt(4);
  Delete(C.Text, 2, -5);
  if C.Text <> 'llo world' then Halt(5);

  { Count обрізається до лишку. }
  Delete(C.Text, 4, 99);
  if C.Text <> 'llo' then Halt(6);

  { Українська літера - два байти: той самий цикл, що у vy_ctrl. }
  S := 'abc';
  P := Length(S);
  Delete(S, P, 1);
  if S <> 'ab' then Halt(7);
  Delete(S, 1, 5);
  if S <> '' then Halt(8);

  S := 'abcdef';
  Delete(S, 3, 2);
  if S <> 'abef' then Halt(9);
  if Length(S) <> 4 then Halt(10);

  WriteLn('ok');
end.
