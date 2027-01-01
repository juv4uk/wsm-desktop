{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Стала-рядок: `const M: ShortString = '...'`, `const B: string[4] = '...'`
  і `const M = '...'` без типу.

  Кісточка відмовляла на кожній із них (ceTypeMismatch), хоч FPC приймає:
  ShortString - це dkArray 0..255 of Char, тож стала потрапляла до гілки
  сталої-масиву й чекала 256 елементів замість одного 256-байтового блока.
  У власних джерелах ця конструкція є: `kistochka_kernel_report.pas` має
  `ProbeProgramText = 'program KistochkaKernelCoverage; begin end.';`.

  Тут перевіряються саме межі сталої: типізована й нетипізована форма,
  порожній рядок, місткість string[4] (FPC мовчки обрізає довший літерал),
  літерал з одного знака (`const Letter = 'A'` лишається Char - на ньому
  стоять `named_constants` і `Ord`), escape-послідовності, подвоєні лапки
  й кириличні байти в UTF-8 (записані кодами, щоб фікстура не залежала від
  кодової сторінки компілятора).

  Друк іде в stdout, а не лише в код виходу: harness порівнює stdout байт
  у байт, тож видно і довжину, і самі байти сталої. Порівняння рядків
  (`S = 'abc'`, `S = T`) тут не вживається: це окрема, ще не підтримана
  конструкція - фікстура перевіряє саму сталу, а не її. Так само не
  передаємо `string[4]` у параметр `const ShortString`: передача обмеженої
  сталої в ширший параметр - окрема межа, не ця. }
{$mode fpc}{$H-}{$CODEPAGE UTF8}
program kernel_shortstring_const;

type
  TBounded4 = string[4];

const
  Typed: ShortString = 'abc';
  Untyped = 'xyz';
  Empty: ShortString = '';
  Bounded: TBounded4 = 'ab';
  Truncated: TBounded4 = 'abcdef';
  Escaped: ShortString = 'a'#10'b';
  Doubled: ShortString = 'it''s';
  Cyrillic: ShortString = #$D0#$BF#$D1#$80#$D0#$B8#$D0#$B2#$D1#$96#$D1#$82;
  Long: ShortString = 'program KistochkaKernelCoverage; begin end.';
  Letter = 'A';

var
  Code: LongInt;

{ Сталу-рядок не можна змінити: перевіряємо лише читання, як у FPC. }
function FirstOf(const S: ShortString): Char;
begin
  FirstOf := S[1];
end;

begin
  Code := 0;
  WriteLn(Typed, ' ', Length(Typed));
  WriteLn(Untyped, ' ', Length(Untyped));
  WriteLn('[', Empty, '] ', Length(Empty));
  WriteLn(Bounded, ' ', Length(Bounded));
  WriteLn(Truncated, ' ', Length(Truncated));
  WriteLn(Length(Escaped), ' ', Length(Doubled));
  WriteLn(Doubled[3], Doubled[4]);
  WriteLn(Length(Cyrillic));
  WriteLn(Long);
  WriteLn(Letter, Ord(Letter));
  WriteLn(FirstOf(Typed), FirstOf(Untyped));

  if (Typed[1] = 'a') and (Typed[2] = 'b') then
    Code := Code + 1;
  if Length(Empty) = 0 then
    Code := Code + 2;
  if Bounded[2] = 'b' then
    Code := Code + 4;
  if Length(Truncated) = 4 then
    Code := Code + 8;
  if (Typed[3] = 'c') and (Length(Typed) = 3) then
    Code := Code + 16;
  if Length(Long) = 43 then
    Code := Code + 32;
  Halt(Code);
end.
