{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Copy(S, Index, Count) над ShortString як ЗНАЧЕННЯ, а не як присвоєння.

  Стіна: ui/src/vy_ctrl.pas:214 -
  `TextWidthUtf8(Copy(C.Text, BytePos[StartChar - 1], ...))`, де C.Text -
  string[127], а параметр - `const S: RawByteString`. Доти Copy над
  ShortString працювала лише там, де місце призначення вже відоме
  (`X := Copy(...)`), а в аргументі відмовляла ceUnsupported.

  Що перевіряється: Copy ShortString-поля й змінної як аргумент
  `const RawByteString` і `const ShortString`, як значення AnsiString-
  змінної; Index < 1 зводиться до 1, Count за лишком обрізається, Index
  за кінцем і Count <= 0 дають порожній рядок; два Copy в одному виразі
  незалежні.

  Порівнюється весь stdout побайтово й код виходу. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_copy_value;

type
  TC = record
    Text: string[127];
  end;

function Width(const S: RawByteString): LongInt;
begin
  Width := Length(S);
end;

function Narrow(const S: ShortString): LongInt;
begin
  Narrow := Length(S);
end;

var
  C: TC;
  T: string;

begin
  C.Text := 'hello world';
  WriteLn(Width(Copy(C.Text, 1, 5)));
  WriteLn(Width(Copy(C.Text, 7, 5)));
  WriteLn(Narrow(Copy(C.Text, 2, 3)));
  T := Copy(C.Text, 2, 3);
  WriteLn(T, ' ', Length(T));
  WriteLn(Width(Copy(C.Text, 0, 3)));
  WriteLn(Width(Copy(C.Text, 20, 3)), '|');
  WriteLn(Width(Copy(C.Text, 1, 0)), '|');
  WriteLn(Width(Copy(C.Text, 1, 100)));
  WriteLn(Width(Copy(C.Text, 3, 2)), ' ', Width(Copy(C.Text, 5, 4)));
end.
