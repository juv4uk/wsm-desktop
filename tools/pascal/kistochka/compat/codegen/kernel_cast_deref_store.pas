{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Приведення типу в ц╕л╕ присво╓ння: PByte(X + I)^ := v. Це типовий для
  ядра спос╕б занулити буфер за ф╕зичною адресою без RTL. Адреса раху╓ться
  р╕вно один раз, тип ц╕л╕ береться з типу приведення. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_cast_deref_store;

type
  PByte = ^Byte;
  PLongWord = ^LongWord;

var
  Buf: array[0..7] of Byte;
  Words: array[0..1] of LongWord;
  Base: PtrUInt;
  Idx: PtrUInt;
  Sum: LongInt;

begin
  for Idx := 0 to 7 do
    Buf[Idx] := 5;

  Base := PtrUInt(@Buf[0]);
  Idx := 0;
  while Idx < 8 do
  begin
    PByte(Base + Idx)^ := 0;
    Idx := Idx + 1;
  end;

  Sum := 0;
  for Idx := 0 to 7 do
    Sum := Sum + Buf[Idx];
  if Sum <> 0 then
    Halt(1);

  { Зсув у сам╕й адрес╕: пише саме туди, а не в початок буфера. }
  Buf[3] := 0;
  PByte(Base + 3)^ := 200;
  if Buf[3] <> 200 then
    Halt(2);

  { Ширший тип приведення: ц╕ла довжина ц╕л╕, не байт. }
  Words[0] := 0;
  PLongWord(PtrUInt(@Words[0]))^ := $11223344;
  if Words[0] <> $11223344 then
    Halt(3);

  { Вбудоване ╕м'я типу, а не оголошене в програм╕. }
  Buf[5] := 0;
  PByte(Base + 5)^ := 77;
  if Buf[5] <> 77 then
    Halt(4);
end.
