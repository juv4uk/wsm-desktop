{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Стала-рядок: `const M = '...'` без типу і `const M: ShortString = '...'`.

  Стіна самозбірки: `kistochka_kernel_report.pas` має
  `ProbeProgramText = 'program ...'` без типу, а `kistochka.lpr` - типізовані
  сталі. До цієї фікстури Кісточка відмовляла на самому оголошенні
  (ceTypeMismatch), хоч FPC його приймає. Причина була не в `{$J-}`:
  ShortString - це `dkArray 0..255 of Char`, тож стала йшла в гілку
  сталої-масиву й чекала 256 елементів замість одного блока.

  Що перевіряється:

  - стала має ту саму 256-байтову розкладку, що змінна ShortString:
    [0] - довжина, [1..255] - байти, решта - нулі, тож `Length`, `M[i]` і
    `WriteLn` бачать рівно те, що бачить FPC;
  - порожній рядок дає довжину 0;
  - сталу можна передати в `const ShortString`-параметр;
  - кириличні байти задано escape-послідовностями (#$D0...), тож фікстура
    не залежить від того, яку кодову сторінку зашиває компілятор;
  - стала незмінна: `M := ...` лишається відмовою поза цією фікстурою.

  Межа: AnsiString-стала (`{$H+}` або явний тип) лишається відмовою - це
  виключений тип підмножини (compat/excluded_ansistring.pas). }
{$mode fpc}{$H-}
program kernel_shortstring_const;

const
  { Без типу: у FPC mode під {$H-} дає ShortString. }
  Untyped = 'abc';
  { З типом. }
  Typed: ShortString = 'hello';
  Empty: ShortString = '';
  { "Укр" у UTF-8, задане байтами. }
  Cyrillic: ShortString = #$D0#$A3#$D0#$BA#$D1#$80;
  Digits: ShortString = '0123456789';

procedure Show(const S: ShortString);
begin
  WriteLn('[', S, '] ', Length(S));
end;

var
  I, Sum: LongInt;

begin
  Show(Untyped);
  Show(Typed);
  Show(Empty);
  Show(Cyrillic);
  Show(Digits);
  WriteLn('first=', Typed[1], ' tail=', Typed[Length(Typed)]);
  Sum := 0;
  for I := 1 to Length(Digits) do
    Sum := Sum + (Ord(Digits[I]) - Ord('0'));
  WriteLn('sum=', Sum);
  WriteLn('lens=', Length(Untyped), ',', Length(Typed), ',', Length(Empty));
  Halt(0);
end.
