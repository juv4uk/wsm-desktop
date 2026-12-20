{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_ptr_to_int;

{ Приведення вказівника до цілого: PtrUInt(P), QWord(P), LongInt(P).
  Ядро рахує так адреси блоків (wsm.kheap, рядок 104:
  Address := PtrUInt(P)). Код не генерується - міняється лише тип. }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

type
  TBuf = array[0..7] of Byte;

var
  Buf: TBuf;
  P, Q: PByte;
  Addr, Base: PtrUInt;
  Wide: QWord;
  Code: LongInt;
begin
  Buf[0] := 1;
  P := @Buf[0];
  Base := PtrUInt(P);

  Code := 0;
  { Приведення туди й назад дає той самий вказівник. }
  Addr := PtrUInt(P);
  if Addr = Base then
    Code := Code + 1;

  Wide := QWord(P);
  if Wide = Base then
    Code := Code + 2;

  { Адреса, узята з масиву, дорівнює адресі його нульового елемента. }
  Q := @Buf[0];
  if PtrUInt(Q) = PtrUInt(P) then
    Code := Code + 4;

  { Туди й назад: адреса в цілому, потім знову вказівник і
    розіменування. Раніше це було refuse_cast_deref - тепер працює,
    і саме так ядро дістає байт за фізичною адресою. }
  Addr := PtrUInt(P);
  Q := PByte(Addr);
  if Q^ = 1 then
    Code := Code + 8;

  { Зворотний бік: ціле у вказівник через Pointer(X). }
  Addr := PtrUInt(P);
  Q := Pointer(Addr);
  if Q^ = 1 then
    Code := Code + 16;

  Wide := PtrUInt(P);
  Q := Pointer(Wide);
  if Q^ = 1 then
    Code := Code + 32;

  Halt(Code);
end.
