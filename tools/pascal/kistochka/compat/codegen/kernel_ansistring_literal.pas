{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ AnsiString у підмножині: незмінний рядок зі сталої.

  Стіна самозбірки: `kistochka_koi8u_literals.pas` і
  `kistochka_kernel_report.pas` оголошують `директиву H+`, і там `string` та
  `AnsiString` - керований рядок. Доти Кісточка відмовляла на самому типі
  (`ceUnsupported`), хоч FPC його приймає, - і через це не кодогенерувалися
  обидва модулі.

  Що підтримано цим кроком: змінна, параметр, результат функції та стала
  AnsiString; присвоєння рядкового літерала й іншого AnsiString; `Length`;
  `Write`/`WriteLn`; читання `S[i]`; порівняння `=`, `<>`, `<`, `>`, `<=`,
  `>=`. Літерал лягає в пул тією самою розкладкою, що в FPC: 24 байти
  заголовка (кодова сторінка, розмір елемента, лічильник посилань -1,
  довжина), далі байти й нуль. Тому `Length` читає `[S-8]`, а байти - з
  `S`, і жодного власного формату Кісточка не вводить.

  Межі (окремі відмови, не тиха підміна):
  - `S[i] := 'x'` - відмова: байти сталої лежать у пулі, писати в них не
    можна (це стереже refuse_ansistring_index_write);
  - конкатенація `S + T` - тепер підтримана, блок береться з тимчасової
    арени (objfpc_ansistring_concat), а не з пулу;
  - `SetLength` - відмова: потрібне виділення пам'яті.

  Перевіряється весь stdout побайтово й код виходу: FPC і Кісточка мусять
  дати те саме. }
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
program kernel_ansistring_literal;

var
  Greeting: AnsiString;
  Alias: AnsiString;
  Blank: AnsiString;
  NeverSet: AnsiString;
  Long: string;

procedure Show(const S: AnsiString);
begin
  WriteLn('[', S, ']', Length(S));
end;

{ Параметр за значенням: FPC передає саме посилання на рядок, не копію. }
procedure ShowValue(S: AnsiString);
begin
  WriteLn('<', S, '>', Length(S));
end;

{ Порівняння параметра з літералом усередині підпрограми: той самий шлях. }
function Same(const A, B: AnsiString): Boolean;
begin
  Same := A = B;
end;

function Pick(Flag: Boolean): AnsiString;
begin
  if Flag then
    Pick := 'yes'
  else
    Pick := 'no';
end;

begin
  Greeting := 'hello';
  Alias := Greeting;
  Blank := '';
  Show(Greeting);
  Show(Alias);
  Show(Blank);
  Show('literal');
  ShowValue('value');
  WriteLn(Length(Greeting));
  WriteLn(Length(Blank));
  { Незадана змінна в FPC - nil, і Length(nil) = 0, а WriteLn нічого не пише. }
  WriteLn(Length(NeverSet));
  WriteLn('[', NeverSet, ']');
  { Читання байта: індексація з одиниці, як у FPC. }
  WriteLn(Greeting[1], Greeting[5]);
  { Порівняння: побайтово, спершу спільний префікс, потім довжина. }
  if Greeting = 'hello' then WriteLn('eq1');
  if Greeting = Alias then WriteLn('eq2');
  if Greeting <> 'hell' then WriteLn('ne1');
  if Blank = '' then WriteLn('empty1');
  if NeverSet = '' then WriteLn('empty2');
  if 'ab' < 'abc' then WriteLn('lt1');
  if 'abc' > 'ab' then WriteLn('gt1');
  if 'abc' <= 'abc' then WriteLn('le1');
  if 'b' >= 'a' then WriteLn('ge1');
  if 'Z' < 'a' then WriteLn('lt2');
  { Порівняння з результатом функції та параметром - не `cmp` над адресами:
    незалежний розгляд коду знайшов тут тихе "різні" для однакових рядків. }
  if Pick(True) = 'yes' then WriteLn('call1');
  if Pick(True) = Pick(True) then WriteLn('call2');
  if Pick(True) <> Pick(False) then WriteLn('call3');
  if Pick(True) <> 'hello' then WriteLn('call4');
  if Same(Greeting, 'hello') then WriteLn('call5');
  if Same(Pick(False), 'no') then WriteLn('call6');
  { Результат функції - теж AnsiString. }
  Long := 'long';
  Show(Long);
  Show(Pick(True));
  Show(Pick(False));
  WriteLn(Pick(True), '/', Pick(False));
  { Переприсвоєння: вказівник міняється, стала лишається. }
  Greeting := 'bye';
  Show(Greeting);
  Show(Alias);
  Halt(Ord(Greeting[1]) - 98);
end.
