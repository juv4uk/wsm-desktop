{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `SetLength(A, 0)` над динамічним масивом лишає в слоті nil, як FPC.

  FPC після `SetLength(A, 0)` звільняє блок і кладе в змінну nil, тож
  `A = nil` істинне й `High(A) = -1`. Кісточка тримала в слоті вказівник на
  порожній блок із заголовком (арена не звільняє), тож `A = nil` було хибним:
  код, який після очищення перевіряє `A = nil` або передає масив далі як
  nil, поводився інакше, ніж у FPC.

  Що перевіряється:

  - `A = nil` після `SetLength(A, 0)` (і після повторного нуля);
  - `Length(A) = 0`, `High(A) = -1`;
  - `SetLength(A, 0)` над уже nil-масивом не падає й лишає nil;
  - повторне зростання після нуля: довжина, `High`, і свіжий (занулений)
    елемент — старі дані не переносяться;
  - те саме для `array of string` (елементи - вказівники AnsiString).

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. Літерали ASCII: цей крок - про межу SetLength, не про кодування. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_dynarray_setlength_zero;

type
  TNums = array of LongInt;
  TNames = array of string;

procedure ShowNums(const Tag: string; const A: TNums);
begin
  if A = nil then
    WriteLn(Tag, ' nil len=', Length(A), ' high=', High(A))
  else
    WriteLn(Tag, ' nonnil len=', Length(A), ' high=', High(A));
end;

procedure ShowNames(const Tag: string; const A: TNames);
begin
  if A = nil then
    WriteLn(Tag, ' nil len=', Length(A), ' high=', High(A))
  else
    WriteLn(Tag, ' nonnil len=', Length(A), ' high=', High(A));
end;

var
  N: TNums;
  S: TNames;
begin
  ShowNums('start', N);
  SetLength(N, 2);
  N[0] := 5;
  N[1] := 6;
  ShowNums('two', N);

  { Очищення: слот мусить стати nil, як у FPC. }
  SetLength(N, 0);
  ShowNums('zero', N);

  { Повторний нуль над nil - не помилка. }
  SetLength(N, 0);
  ShowNums('zero again', N);

  { Зростання після нуля: свіжий блок, старі значення не переносяться. }
  SetLength(N, 3);
  ShowNums('regrown', N);
  WriteLn('regrown v0=', N[0], ' v1=', N[1], ' v2=', N[2]);

  { Той самий шлях для масиву рядків. }
  ShowNames('names start', S);
  SetLength(S, 2);
  S[0] := 'ab';
  S[1] := 'cd';
  ShowNames('names two', S);
  SetLength(S, 0);
  ShowNames('names zero', S);
  SetLength(S, 1);
  ShowNames('names regrown', S);
  WriteLn('names regrown s0=[', S[0], ']');
end.
