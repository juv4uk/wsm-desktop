{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Inc/Dec ╕з беззнаковим кроком: `Inc(Cursor, BlockBytes)`, де Cursor ╕
  BlockBytes - PtrUInt (це буквальний код wsm.kheap:217).

  Ран╕ше IncDec вимагав, щоб крок був знаковий (E.Cls = ecS), ╕ на PtrUInt
  в╕дмовляв ceTypeMismatch. Додавання в рег╕стр╕ в╕д знаковост╕ не
  залежить, тож беззнаковий крок мусить працювати так само, як FPC.
}
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_inc_unsigned;

var
  Cursor: PtrUInt;
  Step: LongWord;
  I: LongInt;
  Sum: LongInt;

begin
  Sum := 0;

  { Беззнаковий крок у беззнакову ц╕ль - випадок ╕з wsm.kheap. }
  Cursor := 0;
  Step := 4096;
  Inc(Cursor, Step);
  if Cursor = 4096 then
    Sum := Sum + 1;
  Inc(Cursor, Step);
  if Cursor = 8192 then
    Sum := Sum + 2;
  Dec(Cursor, Step);
  if Cursor = 4096 then
    Sum := Sum + 4;

  { Беззнаковий крок у знакову ц╕ль. }
  I := 100;
  Step := 5;
  Inc(I, Step);
  if I = 105 then
    Sum := Sum + 8;

  { Знаковий крок лиша╓ться як був. }
  I := 10;
  Dec(I, 3);
  if I = 7 then
    Sum := Sum + 16;

  if Sum <> 31 then
    Halt(1);
  Halt(0);
end.
