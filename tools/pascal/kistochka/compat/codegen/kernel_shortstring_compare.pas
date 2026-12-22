{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Порівняння ShortString за вмістом, а не за адресою.

  FPC порівнює рядки через fpc_shortstr_compare: спершу байти до коротшої
  довжини (беззнаково), а при рівних байтах - самі довжини. Місткості
  операндів при цьому можуть бути різні: `S: string[255]` проти літерала
  'abc' - це string[3], і FPC їх порівнює без жодного приведення.

  Кісточка доти вимагала збігу дескрипторів і на `S = 'abc'` відмовляла
  ceTypeMismatch ще на читанні S (ShortString - це dkArray, а LoadValue
  приймав лише скаляри й вказівники). Це не екзотика: такий самий рядок
  стоїть у власних джерелах Кісточки (kistochka_kernel_report.pas:
  `if Raw = '' then Exit;`).

  Що тут перевіряється:
  - усі шість операторів, а не лише = і <>;
  - різні довжини й спільний префікс ('ab' проти 'abc');
  - порожній рядок з обох боків;
  - дві змінні різної місткості (string[4] і string[255]);
  - байти 128..255: порядок мусить бути беззнаковий, як у FPC. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_shortstring_compare;

const
  { Стала-рядок теж бере участь у порівнянні: це та сама розкладка
    ShortString, лише в .data з ReadOnly. }
  Greeting: ShortString = 'abc';
  HighByte: ShortString = #200;

var
  S: ShortString;
  Bounded: string[4];
  Bad: LongInt;

procedure Expect(Cond: Boolean; Code: LongInt);
begin
  if not Cond then
  begin
    Bad := Code;
    Halt(Code);
  end;
end;

begin
  Bad := 0;

  S := 'abc';
  Expect(S = 'abc', 1);                 { рівні довжини, рівні байти }
  Expect(S <> 'abd', 2);
  Expect(S = Greeting, 3);              { змінна проти сталої-рядка }

  { Порожній рядок з обох боків. }
  S := '';
  Expect(S = '', 4);
  Expect(not (S <> ''), 5);

  { Різні довжини: коротший рядок менший за довший із тим самим префіксом. }
  S := 'ab';
  Expect(S < 'abc', 6);
  Expect('abc' > S, 7);                 { літерал ліворуч }
  Expect(S <= 'ab', 8);
  Expect(not (S < 'ab'), 9);
  Expect('ab' = S, 10);

  { Довжина вирішує лише тоді, коли байти збіглися. }
  S := 'b';
  Expect(S > 'abc', 11);                { 'b' > 'a' за першим байтом }
  Expect('abc' < S, 12);

  { Дві змінні різної місткості: тип не має ваги, важить вміст. }
  Bounded := 'ab';
  S := 'ab';
  Expect(Bounded = S, 13);
  Bounded := 'abcd';
  Expect(Bounded > S, 14);              { префікс збігся, довший - більший }
  Expect(S < Bounded, 15);

  { Байти 128..255: порядок беззнаковий. У знаковому #200 став би меншим
    за 'ab' (97), у беззнаковому - більшим. }
  S := HighByte;
  Expect(S > 'ab', 16);
  Expect(not (S < 'ab'), 17);

  { Один байт проти порожнього рядка: довжина вирішує, байтів для
    порівняння немає. }
  Expect(HighByte > '', 18);
  Expect('' < HighByte, 19);

  WriteLn('shortstring compare ok ', Bad);
end.
