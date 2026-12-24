{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$CODEPAGE UTF8}
program kernel_packrecords;
{ PACKRECORDS 8 і DEFAULT: той самий розклад, що й у FPC. }
{$PACKRECORDS 8}
type
  TState = record
    Flag: Byte;
    Saved: QWord;
    Count: Word;
  end;
{$PACKRECORDS DEFAULT}
  TPair = record
    A: Byte;
    B: LongWord;
  end;
begin
  Halt(SizeOf(TState) * 4 + SizeOf(TPair));
end.
