{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SetLength над AnsiString: FPC виділяє новий блок і зберігає початок
  рядка. Кісточка тепер робить те саме: блок береться з bump-купи в .bss,
  заголовок 24 байти як у сталої з пулу, старі байти копіюються до
  min(стара, нова). Перевіряємо ріст, обрізання, нуль, від'ємну довжину
  (у FPC це порожній рядок), елемент масиву, результат функції й довжину
  понад 232 байти - межу тимчасової арени конкатенації. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_ansistring_setlength;
var
  S, T: AnsiString;
  Arr: array[0..1] of AnsiString;
  Buf: array[0..299] of Byte;
  P: PChar;
  I: LongInt;

function Make(N: LongInt): AnsiString;
var
  Q: PChar;
begin
  Result := '';
  SetLength(Result, N);
  Q := PChar(Result);
  Move(Buf[0], Q[0], N);
end;

begin
  Buf[0] := Ord('X');
  Buf[1] := Ord('Y');
  S := 'abc';
  SetLength(S, 5);
  WriteLn(Length(S), ' ', S[1], S[2], S[3]);
  P := PChar(S);
  Move(Buf[0], P[3], 2);
  WriteLn(S);
  SetLength(S, 2);
  WriteLn(S, ' ', Length(S));
  SetLength(S, Length(S) + 1);
  WriteLn(Length(S));
  SetLength(S, 0);
  WriteLn(Length(S), '|', S, '|');
  S := 'xyz';
  SetLength(S, -2);
  WriteLn(Length(S));
  for I := 0 to 299 do
    Buf[I] := Ord('a') + (I mod 26);
  SetLength(Arr[1], 3);
  P := PChar(Arr[1]);
  Move(Buf[0], P[0], 3);
  WriteLn(Arr[1], ' ', Length(Arr[1]));
  WriteLn(Length(Make(4)), ' ', Make(4));
  T := 'keep';
  SetLength(S, 300);
  P := PChar(S);
  Move(Buf[0], P[0], 300);
  WriteLn(Length(S), ' ', S[1], S[300]);
  WriteLn(T);
end.
