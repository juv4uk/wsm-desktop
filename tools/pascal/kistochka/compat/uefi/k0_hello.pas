{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перше ядро, з╕бране К╕сточкою: EFI-застосунок, що пише рядок у налагоджувальну
  консоль QEMU (порт $E9) ╕ виходить через isa-debug-exit (порт $F4).
}
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
{$asmmode intel}
program k0_hello;

var
  Digit: LongInt;

procedure Put(Value: Byte);
begin
  asm
    mov al, Value
    mov dx, 233
    out dx, al
  end;
end;

begin
  Put(Ord('K')); Put(Ord('I')); Put(Ord('S')); Put(Ord('T')); Put(Ord('O'));
  Put(Ord('C')); Put(Ord('H')); Put(Ord('K')); Put(Ord('A')); Put(32);
  Put(Ord('U')); Put(Ord('E')); Put(Ord('F')); Put(Ord('I')); Put(32);
  for Digit := 0 to 9 do
    Put(Ord('0') + Digit);
  Put(10);
  asm
    mov al, 33
    out 244, al
  end;
  asm
  @stop:
    hlt
    jmp @stop
  end;
end.
