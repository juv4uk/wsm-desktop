{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Односимвольний літерал як аргумент `const ShortString`.

  Стіна самозбірки: `kistochka_kernel_report.pas` кличе
  `CollectNames('.', I)`, а параметр оголошено `const Dir: ShortString`.
  Лексер віддає `'.'` як akCharacterLiteral - у позиції значення він зазвичай
  стає Char, - і шлях для літерала-аргументу брав лише akStringLiteral, тож
  Кісточка відмовляла `ceTypeMismatch`, хоч FPC приймає виклик і бачить у
  літералі рядок довжини 1. Це була єдина межа, яку попередня фікстура
  kernel_const_shortstring_arg.pas назвала, але не закрила.

  Що перевіряється:

  - `'x'` у параметрі ShortString - рядок довжини 1, а не значення 120:
    `Length` дає 1, `S[1]` - сам знак, `WriteLn` друкує `[x] 1`;
  - літерал не є самостійним виразом: `Length('z')` поза викликом лишається
    відмовою, тож `Length` перевіряється через параметр;
  - та сама стала для `#65` і для `#$41`: розбір літерала один, тож
    escape-форма не має окремої долі;
  - порожній літерал `''` лишається рядком довжини 0;
  - багатосимвольний літерал не змінився (регресія: до правки він працював);
  - літерал і змінна в одному виклику - незалежні аргументи;
  - параметр `Char` і далі отримує знак, а не рядок: та сама стала в іншій
    позиції не має перетворитися на ShortString.

  Межа, якої тут немає: літерал у `var`-параметр і далі відхиляється - це
  refuse_shortstring_literal_to_var.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode objfpc}{$H-}
{$CODEPAGE UTF8}
program kernel_shortstring_char_literal_arg;

{$IFDEF WSM_FPC_RUNTIME}
uses
  cwstring;
{$ENDIF}

var
  Bad: LongInt;

procedure Show(const S: ShortString);
begin
  WriteLn('[', S, '] ', Length(S));
end;

{ Перший байт сталої: у односимвольного літерала це сам знак. }
function FirstByte(const S: ShortString): Char;
begin
  FirstByte := S[1];
end;

{ Параметр Char - окремий випадок тієї самої сталої. }
procedure ShowChar(C: Char);
begin
  WriteLn('<', C, '> ', Ord(C));
end;

procedure Pair(const A, B: ShortString);
begin
  WriteLn(A, '|', B);
end;

var
  V: ShortString;
begin
  Bad := 0;

  Show('x');
  Show(#65);
  Show(#$41);
  Show('xy');
  Show('');

  if FirstByte('q') <> 'q' then
  begin
    WriteLn('FAIL: S[1] односимвольного літерала не той знак');
    Inc(Bad);
  end;

  V := 'tail';
  Pair('h', V);
  Pair(V, 'h');

  ShowChar('x');
  ShowChar(#10);

  if Bad <> 0 then
    Halt(Bad);
end.
