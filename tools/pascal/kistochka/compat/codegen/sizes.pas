{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program sizes;
type
  TA = record B: Byte; W: Word; L: LongInt; end;
  TB = record B: Byte; Q: Int64; C: Char; end;
  TC = record A: array[1..3] of Byte; P: ^LongInt; end;
var
  S: LongInt;
begin
  S := SizeOf(Byte) + SizeOf(Word) + SizeOf(LongInt) + SizeOf(Int64);
  S := S * 10 + SizeOf(TA);
  S := S * 10 + SizeOf(TB);
  S := S * 10 + SizeOf(TC);
  S := S * 10 + SizeOf(Boolean) + SizeOf(Char);
  Halt(S mod 256);
end.
