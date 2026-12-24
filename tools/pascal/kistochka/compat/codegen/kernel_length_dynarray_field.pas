{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Length(<поле запису>)` для динамічного масиву, AnsiString і ShortString.

  Стіна: ui/src/vy_os.pas:289 - `Length(S.Items)`, де `Items: array of string`
  лежить у записі TOsStringSet. Доти Кісточка приймала в `Length` лише просте
  ім'я, індекс і вираз-результат; поле запису відмовляло ceUnsupported, хоч
  FPC рахує довжину поля так само, як змінної: довжина в заголовку за
  вказівником даних ([ptr-8]), nil - нуль.

  Що перевіряється:

  - поле-динамічний масив: nil (0), після SetLength, після запису елементів;
  - два поля-масиви в одному записі - кожне має власну довжину;
  - вкладений запис (`R.Inner.Items`) і елемент масиву записів (`A[I].Items`);
  - `const`- і `var`-параметр запису, у тому числі SetLength поля в підпрограмі;
  - поле-ShortString (байт [0]) і поле-AnsiString (заголовок, nil - 0).

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. Літерали ASCII: цей крок - про `Length`, не про кодування. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_length_dynarray_field;

type
  TInner = record
    Items: array of LongInt;
  end;
  TOuter = record
    Inner: TInner;
    Count: LongInt;
  end;
  TBag = record
    Items: array of string;
    Nums: array of LongInt;
    Short: ShortString;
    Long: AnsiString;
  end;

procedure FillNums(var B: TBag; N: LongInt);
var
  I: LongInt;
begin
  SetLength(B.Nums, N);
  for I := 0 to N - 1 do
    B.Nums[I] := I * 2 + 1;
end;

function SumNums(const B: TBag): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to Length(B.Nums) - 1 do
    Result := Result + B.Nums[I];
end;

function SumOuter(const A: array of TOuter): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to High(A) do
    Result := Result + Length(A[I].Inner.Items);
end;

var
  B: TBag;
  A: array[0..1] of TOuter;
begin
  { Порожній запис: усі поля nil, довжина нуль. }
  WriteLn('nil items=', Length(B.Items), ' nums=', Length(B.Nums));
  WriteLn('nil short=', Length(B.Short), ' long=', Length(B.Long));

  { Поле-масив рядків: та сама форма, що у vy_os.pas. }
  SetLength(B.Items, 0);
  WriteLn('empty items=', Length(B.Items));
  SetLength(B.Items, 3);
  B.Items[0] := 'alpha';
  B.Items[1] := 'beta';
  B.Items[2] := 'gamma';
  WriteLn('items=', Length(B.Items), ' last=', B.Items[Length(B.Items) - 1]);

  { Два поля-масиви в одному записі не плутають довжини. }
  FillNums(B, 4);
  WriteLn('nums=', Length(B.Nums), ' items=', Length(B.Items), ' sum=', SumNums(B));
  SetLength(B.Items, Length(B.Items) * 2 + 8);
  WriteLn('grown items=', Length(B.Items), ' nums=', Length(B.Nums));

  { Поле-ShortString: довжина в байті [0]. }
  B.Short := 'kistochka';
  WriteLn('short=', Length(B.Short));
  B.Short := '';
  WriteLn('short empty=', Length(B.Short));

  { Поле-AnsiString: довжина в заголовку, nil - нуль. }
  WriteLn('long nil=', Length(B.Long));
  B.Long := 'length';
  WriteLn('long=', Length(B.Long));

  { Вкладений запис: поле запису всередині поля запису. }
  SetLength(A[0].Inner.Items, 2);
  A[0].Count := Length(A[0].Inner.Items);
  SetLength(A[1].Inner.Items, 5);
  A[1].Count := Length(A[1].Inner.Items);
  WriteLn('outer=', A[0].Count, ' ', A[1].Count, ' total=', SumOuter(A));
  WriteLn('nested nil=', Length(A[0].Inner.Items) - 2, ' elem=', Length(A[1].Inner.Items));

  { Поле-масив у const- і var-параметрі запису. }
  WriteLn('const param nums=', Length(B.Nums), ' items=', Length(B.Items));
end.
