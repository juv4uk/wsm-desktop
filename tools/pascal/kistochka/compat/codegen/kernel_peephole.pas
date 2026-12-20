{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
{
  Печхол "запис -> читання того самого слота": п╕сля запису в зм╕нну
  наступний оператор чита╓ ╖╖ ж. Кодогенератор ма╓ право не читати
  пам'ять удруге (значення вже в rax), але результат мусить лишитися
  тим самим, що да╓ FPC: з тим самим обр╕занням розрядност╕ й тим самим
  розширенням при читанн╕.

  Тому тут перев╕ряються вс╕ розрядност╕, як╕ печхол склею╓ по-р╕зному:
  Byte/Word (нульове розширення), ShortInt/SmallInt (знакове), LongWord,
  LongInt, QWord/Int64 (читання взагал╕ не потр╕бне), а також межа
  г╕лки: м╕тка переходу м╕ж записом ╕ читанням забороня╓ склеювання.
}
{$mode objfpc}{$H-}
program kernel_peephole;

var
  R: LongInt;
  B: Byte;
  W: Word;
  M: SmallInt;
  S: ShortInt;
  Q: QWord;
  J: Int64;
  I, Acc: LongInt;
  F: Boolean;
  Sum: LongInt;

begin
  Sum := 0;

  { LongInt: двадцять "R := R + 1" посп╕ль - саме той випадок, що давав
    пару "запис/читання" на кожен оператор. }
  R := 0;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  R := R + 1;
  Sum := Sum + R;

  { Byte: 200 + 100 обр╕за╓ться до 44. }
  B := 200;
  B := B + 100;
  if B = 44 then
    Sum := Sum + 1;

  { Word: 65535 + 2 обр╕за╓ться до 1. }
  W := 65535;
  W := W + 2;
  if W = 1 then
    Sum := Sum + 2;

  { SmallInt: переповнення вниз. }
  M := 32767;
  M := M + 1;
  if M < 0 then
    Sum := Sum + 4;

  { ShortInt: -128 - 1 обр╕за╓ться до 127. }
  S := -128;
  S := S - 1;
  if S = 127 then
    Sum := Sum + 8;

  { QWord: 0 - 1 - ус╕ б╕ти. }
  Q := 0;
  Q := Q - 1;
  if Q > 1 then
    Sum := Sum + 16;

  { Int64: запис у старш╕ 32 б╕ти, пот╕м читання. }
  J := 1;
  J := J shl 33;
  if J > 0 then
    Sum := Sum + 32;

  { Boolean. }
  F := False;
  F := F or True;
  if F then
    Sum := Sum + 64;

  { М╕тка переходу м╕ж записом ╕ читанням: значення не можна переносити
    через межу г╕лки, бо сюди можна прийти, минаючи запис. }
  R := 0;
  if Sum < 0 then
    R := 5
  else
    R := 6;
  Sum := Sum + R;

  { Цикл: умова while - ц╕ль переходу назад, тож перша ╕нструкц╕я умови не
    ма╓ права спиратися на rax в╕д запису перед циклом. }
  Acc := 0;
  I := 0;
  while I < 5 do
  begin
    I := I + 1;
    Acc := Acc + I;
  end;
  if Acc <> 15 then
    Halt(1);
  Sum := Sum + Acc;

  if Sum <> 168 then
    Halt(1);
  Halt(0);
end.
