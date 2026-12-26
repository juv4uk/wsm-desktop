{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Приведення AnsiString-значення до AnsiString/RawByteString: RawByteString(S)
  і AnsiString(S), де S - уже AnsiString.

  Стіна: ui/src/vy_text.pas:88 - `NextUtf8CodePoint(RawByteString(S), Pos)`,
  де S: string у модулі з {$H+}, тобто AnsiString. Кісточка відмовляла
  ceTypeMismatch: AnsiCastExpr приймав лише вказівник на Char (PChar/PAnsiChar)
  і копіював байти до нуля, а AnsiString-значення відправляв у відмову.

  Правило FPC 3.2.2: RawByteString(S) для AnsiString-значення - те саме
  значення (та сама розкладка: вказівник на дані, довжина в заголовку перед
  ними; копії немає), лише без кодової сторінки. Тож кодогенератор бере
  операнд як є - без нового блоку й без копіювання байтів.

  Що перевіряється: приведення змінної, параметра, поля запису, елемента
  масиву й результату функції; AnsiString(S) і RawByteString(S); Length,
  порівняння з літералом, конкатенація з приведенням, порожній рядок і
  nil-вказівник у заголовку не читається; подвійне приведення
  RawByteString(AnsiString(S)); результат у ShortString-приймачі.
  Вивід і код виходу звіряються з FPC побайтово. }
{$mode fpc}{$CODEPAGE UTF8}{$H+}
program kernel_ansistring_self_cast;

type
  TEntry = record
    Name: AnsiString;
    Size: LongInt;
  end;

var
  S, T, R, A: AnsiString;
  Sh: ShortString;
  Names: array[0..1] of AnsiString;
  E: TEntry;
  Empty: AnsiString;

function Pick(N: LongInt): AnsiString;
begin
  if N = 0 then
    Pick := 'zero'
  else
    Pick := 'one';
end;

procedure Show(const Title: AnsiString);
begin
  WriteLn('[', Title, '] ', Length(RawByteString(Title)));
end;

begin
  S := 'abc';
  R := RawByteString(S);
  WriteLn('[', R, '] ', Length(R));
  if R <> 'abc' then Halt(1);

  A := AnsiString(S);
  WriteLn('[', A, '] ', Length(A));
  if A <> 'abc' then Halt(2);

  { Приведення не копіює: старе значення лишається за посиланням. }
  T := RawByteString(S);
  S := 'changed';
  WriteLn('[', T, '] ', Length(T));
  if T <> 'abc' then Halt(3);
  if S <> 'changed' then Halt(4);

  { Приведення бере участь у конкатенації й порівнянні як AnsiString. }
  T := RawByteString(S) + '!';
  WriteLn('[', T, '] ', Length(T));
  if T <> 'changed!' then Halt(5);
  if RawByteString(S) <> 'changed' then Halt(6);
  if RawByteString(S) + '?' <> 'changed?' then Halt(7);

  { Порожній рядок і порожнє приведення. }
  Empty := '';
  R := RawByteString(Empty);
  WriteLn('empty=', Length(R));
  if Length(R) <> 0 then Halt(8);
  if R <> '' then Halt(9);

  { Поле запису, елемент масиву, результат функції. }
  E.Name := 'entry';
  E.Size := 7;
  WriteLn('[', RawByteString(E.Name), '] ', Length(RawByteString(E.Name)));
  if RawByteString(E.Name) <> 'entry' then Halt(10);

  Names[0] := 'left';
  Names[1] := 'right';
  T := RawByteString(Names[0]) + '|' + RawByteString(Names[1]);
  WriteLn('[', T, '] ', Length(T));
  if T <> 'left|right' then Halt(11);

  WriteLn('[', RawByteString(Pick(0)), '] ', Length(RawByteString(Pick(1))));
  if RawByteString(Pick(1)) <> 'one' then Halt(12);

  { Подвійне приведення й приведення параметра. }
  T := RawByteString(AnsiString(S));
  WriteLn('[', T, '] ', Length(T));
  if T <> 'changed' then Halt(13);

  Show('param');

  { Результат у ShortString-приймачі. }
  Sh := RawByteString(S);
  WriteLn('[', Sh, '] ', Length(Sh));
  if Sh <> 'changed' then Halt(14);

  WriteLn('ok');
  Halt(0);
end.
