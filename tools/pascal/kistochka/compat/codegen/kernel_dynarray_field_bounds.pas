{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `Length`/`High`/`Low` над полем запису, що є динамічним масивом:
  `Length(S.Items)`, `High(S.Items)`, `Low(S.Items)`.

  Саме цю форму вживає `ui/src/vy_os.pas` (`TOsStringSet.Items`, рядок 289) і
  через неї стояли шість модулів ядра: `wsm.boot_desktop`, `wsm.desktop`,
  `wsm.entry`, `wsm.kernel_disks`, `wsm.kernel_power`, `wsm.scene_bridge`.
  `Length` над змінною-динамічним масивом Кісточка вміла, а поле запису йшло
  в загальну гілку `Expression`, де приймалися лише `AnsiString` і
  `ShortString`, - звідси `ceUnsupported` на `vy_os.pas:289`. Тепер опис
  динамічного масиву приймається в усіх трьох гілках (змінна, елемент масиву,
  будь-який вираз, що лишає вказівник у rax), а `High`/`Low` так само бачать
  поле запису й елемент масиву. Довжина - у заголовку `[ptr-8]`, nil - 0.

  Дорогою: `Low` над динамічним масивом і відкритим масивом-параметром
  повертав довжину (на одиницю множила лише гілка `High`), а має 0.

  Фікстура друкує числа й завершується кодом суми; harness звіряє stdout і
  код виходу з FPC. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_dynarray_field_bounds;

type
  TSet = record
    Count: LongInt;
    Items: array of LongInt;
  end;
  TWrap = record
    Inner: TSet;
    Tag: LongInt;
  end;

var
  S: TSet;
  W: TWrap;
  Arr: array[0..1] of TSet;
  B: array[0..2] of LongInt;
  I, Sum: LongInt;

procedure Add(var T: TSet; V: LongInt);
begin
  if T.Count >= Length(T.Items) then
    SetLength(T.Items, Length(T.Items) * 2 + 4);
  T.Items[T.Count] := V;
  Inc(T.Count);
end;

function Total(const T: TSet): LongInt;
var
  K: LongInt;
begin
  Result := 0;
  for K := 0 to High(T.Items) do
    Result := Result + T.Items[K];
end;

function OpenLow(const A: array of LongInt): LongInt;
begin
  Result := Low(A) * 100 + High(A);
end;

begin
  Sum := 0;
  { Порожнє (nil) поле: Length 0, High -1, Low 0 - як у порожнього масиву. }
  if Length(S.Items) <> 0 then Halt(1);
  if High(S.Items) <> -1 then Halt(2);
  if Low(S.Items) <> 0 then Halt(3);

  { Поле як змінна-параметр: Length росте разом із SetLength. }
  Add(S, 5);
  Add(S, 7);
  if Length(S.Items) <> 4 then Halt(4);   { SetLength(0 * 2 + 4) }
  if S.Count <> 2 then Halt(5);
  if Total(S) <> 12 then Halt(6);
  if High(S.Items) <> 3 then Halt(7);
  if Low(S.Items) <> 0 then Halt(8);

  { Вкладене поле й поле елемента масиву. }
  SetLength(W.Inner.Items, 3);
  if Length(W.Inner.Items) <> 3 then Halt(9);
  if High(W.Inner.Items) <> 2 then Halt(10);
  SetLength(Arr[0].Items, 5);
  SetLength(Arr[1].Items, 2);
  for I := 0 to 1 do
    WriteLn(Length(Arr[I].Items));
  if Length(Arr[0].Items) + Length(Arr[1].Items) <> 7 then Halt(11);

  { Low динамічного масиву й відкритого масиву-параметра - 0, не довжина. }
  if Low(S.Items) <> 0 then Halt(12);
  if OpenLow(B) <> 2 then Halt(13);       { Low(B) = 0, High(B) = 2 }
  if Low(Arr[1].Items) <> 0 then Halt(14);

  Sum := Length(S.Items) + High(S.Items) + Length(W.Inner.Items) +
    Length(Arr[0].Items) + Length(Arr[1].Items);
  WriteLn(Sum);
  Halt(Sum);
end.
