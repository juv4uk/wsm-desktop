{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Exit` із результатом-ShortString: `Exit('0')`, `Exit(змінна)`, обрізання.

  Стіна: ui/src/vy_disk_view.pas:89 `Exit('0')` у `function U64: TDiskNum`
  (`TDiskNum = string[31]`). Результат-ShortString повертається прихованим
  вказівником, тож гілка `Exit(x)` ішла в ExpressionForDesc, який на
  ShortString-значенні відмовляв ceTypeMismatch (літерал там має місткість
  255, а не місткість результату). Тепер блок-джерело бере
  EmitStringOperandAddress, а копіює в буфер викликача
  EmitShortStringCopyToDest - те саме присвоєння ShortString, що й
  `Result := ...`, з обрізанням до місткості типу результату.

  Що перевіряється:

  - `Exit('літерал')`, у тому числі довший за місткість результату;
  - `Exit(змінна)` для ShortString-змінної ширшої й вужчої місткості;
  - `Exit` без аргументу після `Result := ...` (як і раніше);
  - результат виклику, прийнятий у змінну, і його довжина.

  Порівнюється весь stdout побайтово й код виходу: FPC і Кісточка мусять дати
  те саме. }
program kernel_exit_shortstring;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

type
  TNum = string[31];
  TSmall = string[4];

function Literal: TNum;
begin
  Exit('0');
end;

function LongLiteral: TSmall;
begin
  Exit('abcdefgh');
end;

function FromVar: TNum;
var
  S: TNum;
begin
  S := 'kistochka';
  Exit(S);
end;

function FromWide: TSmall;
var
  S: string[20];
begin
  S := 'vyshnia';
  Exit(S);
end;

function AfterResult: TNum;
begin
  Result := 'ok';
  Exit;
end;

var
  A, B: TNum;
  C, D: TSmall;

begin
  A := Literal;
  if A <> '0' then Halt(1);
  if Length(A) <> 1 then Halt(2);
  B := FromVar;
  if B <> 'kistochka' then Halt(3);
  C := LongLiteral;
  if C <> 'abcd' then Halt(4);
  if Length(C) <> 4 then Halt(5);
  D := FromWide;
  if D <> 'vysh' then Halt(6);
  if Length(D) <> 4 then Halt(7);
  A := AfterResult;
  if A <> 'ok' then Halt(8);

  WriteLn('[', A, '] ', Length(A));
  WriteLn('[', B, '] ', Length(B));
  WriteLn('[', C, '] ', Length(C));
  WriteLn('[', D, '] ', Length(D));
  Halt(9);
end.
